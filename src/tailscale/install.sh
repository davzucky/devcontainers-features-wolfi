#!/bin/sh
set -e

AUTO_START=${AUTOSTART:-"false"}
STATE_DIR=${STATEDIR:-"/persist/devpod-t3/tailscale"}
AUTH_KEY_ENV_VAR=${AUTHKEYENVVAR:-"TS_AUTHKEY"}
TAILSCALE_DEFAULT_HOSTNAME=${HOSTNAME:-""}
ADVERTISE_TAGS=${ADVERTISETAGS:-""}
TUN_MODE=${TUNMODE:-"userspace-networking"}
SERVE_TARGET=${SERVETARGET:-""}
SERVE_HTTPS_PORT=${SERVEHTTPSPORT:-"443"}

CONTAINER_HOSTNAME=$(uname -n 2>/dev/null || true)
if [ -n "${TAILSCALE_DEFAULT_HOSTNAME}" ] && [ "${TAILSCALE_DEFAULT_HOSTNAME}" = "${CONTAINER_HOSTNAME}" ]; then
    TAILSCALE_DEFAULT_HOSTNAME=""
fi

validate_boolean() {
    VARIABLE_NAME="$1"
    VARIABLE_VALUE="$2"
    case "${VARIABLE_VALUE}" in
        true|false)
            ;;
        *)
            echo "Unsupported boolean value for ${VARIABLE_NAME}: ${VARIABLE_VALUE}" >&2
            exit 1
            ;;
    esac
}

validate_env_var_name() {
    VAR_NAME="$1"
    case "${VAR_NAME}" in
        ""|[0-9]*|*[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_]*)
            echo "Unsupported authKeyEnvVar name: ${VAR_NAME}" >&2
            exit 1
            ;;
    esac
}

validate_boolean AUTO_START "${AUTO_START}"
validate_env_var_name "${AUTH_KEY_ENV_VAR}"

case "${TUN_MODE}" in
    userspace-networking|auto)
        ;;
    *)
        echo "Unsupported Tailscale tun mode: ${TUN_MODE}" >&2
        exit 1
        ;;
esac

case "${SERVE_HTTPS_PORT}" in
    ''|*[!0-9]*)
        echo "serveHttpsPort must be numeric: ${SERVE_HTTPS_PORT}" >&2
        exit 1
        ;;
esac

apk update
apk add --no-cache ca-certificates tailscale

if ! command -v tailscale >/dev/null 2>&1; then
    echo "tailscale installation failed" >&2
    exit 1
fi

if ! command -v tailscaled >/dev/null 2>&1; then
    echo "tailscaled installation failed" >&2
    exit 1
fi

mkdir -p /usr/local/share

# Quote values as shell literals, including values containing quotes or spaces.
write_setting() {
    printf "%s='%s'\n" "$1" "$(printf '%s' "$2" | sed "s/'/'\\\\''/g")"
}

{
    write_setting DEFAULT_AUTO_START "${AUTO_START}"
    write_setting DEFAULT_STATE_DIR "${STATE_DIR}"
    write_setting DEFAULT_AUTH_KEY_ENV_VAR "${AUTH_KEY_ENV_VAR}"
    write_setting DEFAULT_HOSTNAME "${TAILSCALE_DEFAULT_HOSTNAME}"
    write_setting DEFAULT_ADVERTISE_TAGS "${ADVERTISE_TAGS}"
    write_setting DEFAULT_TUN_MODE "${TUN_MODE}"
    write_setting DEFAULT_SERVE_TARGET "${SERVE_TARGET}"
    write_setting DEFAULT_SERVE_HTTPS_PORT "${SERVE_HTTPS_PORT}"
} > /usr/local/share/tailscale-devpod.env

cat <<'HOOK_EOF' > /usr/local/share/tailscale-devpod-start.sh
#!/bin/sh
set -e

. /usr/local/share/tailscale-devpod.env

AUTO_START="${TAILSCALE_AUTO_START:-${DEFAULT_AUTO_START}}"
STATE_DIR="${TAILSCALE_STATE_DIR:-${DEFAULT_STATE_DIR}}"
AUTH_KEY_ENV_VAR="${TAILSCALE_AUTH_KEY_ENV_VAR:-${DEFAULT_AUTH_KEY_ENV_VAR}}"
TAILSCALE_HOSTNAME="${TAILSCALE_HOSTNAME:-${DEFAULT_HOSTNAME}}"
ADVERTISE_TAGS="${TAILSCALE_ADVERTISE_TAGS:-${DEFAULT_ADVERTISE_TAGS}}"
TUN_MODE="${TAILSCALE_TUN_MODE:-${DEFAULT_TUN_MODE}}"
SERVE_TARGET="${TAILSCALE_SERVE_TARGET:-${DEFAULT_SERVE_TARGET}}"
SERVE_HTTPS_PORT="${TAILSCALE_SERVE_HTTPS_PORT:-${DEFAULT_SERVE_HTTPS_PORT}}"

case "${AUTO_START}" in
    false)
        exit 0
        ;;
    true)
        ;;
    *)
        echo "Unsupported TAILSCALE_AUTO_START value: ${AUTO_START}" >&2
        exit 1
        ;;
esac

case "${AUTH_KEY_ENV_VAR}" in
    ""|[0-9]*|*[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_]*)
        echo "Unsupported TAILSCALE_AUTH_KEY_ENV_VAR name: ${AUTH_KEY_ENV_VAR}" >&2
        exit 1
        ;;
esac

case "${TUN_MODE}" in
    userspace-networking|auto)
        ;;
    *)
        echo "Unsupported TAILSCALE_TUN_MODE value: ${TUN_MODE}" >&2
        exit 1
        ;;
esac

case "${SERVE_HTTPS_PORT}" in
    ''|*[!0-9]*)
        echo "TAILSCALE_SERVE_HTTPS_PORT must be numeric: ${SERVE_HTTPS_PORT}" >&2
        exit 1
        ;;
esac

mkdir -p "${STATE_DIR}"
chmod 700 "${STATE_DIR}" 2>/dev/null || true

STATE_FILE="${STATE_DIR}/tailscaled.state"
SOCKET_FILE="${STATE_DIR}/tailscaled.sock"
PID_FILE="${STATE_DIR}/tailscaled.pid"
LOG_FILE="${STATE_DIR}/tailscaled.log"

daemon_ready() {
    tailscale --socket="${SOCKET_FILE}" version --daemon >/dev/null 2>&1
}

authenticated() {
    tailscale --socket="${SOCKET_FILE}" status --peers=false >/dev/null 2>&1
}

if ! daemon_ready; then
    OLD_PID=$(cat "${PID_FILE}" 2>/dev/null || true)
    if [ -n "${OLD_PID}" ] && kill -0 "${OLD_PID}" 2>/dev/null; then
        kill "${OLD_PID}" 2>/dev/null || true
    fi

    echo "Starting tailscaled with state ${STATE_FILE}"
    nohup tailscaled --tun="${TUN_MODE}" --state="${STATE_FILE}" --socket="${SOCKET_FILE}" >"${LOG_FILE}" 2>&1 < /dev/null &
    echo "$!" > "${PID_FILE}"

    READY=0
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if daemon_ready; then
            READY=1
            break
        fi
        sleep 1
    done

    if [ "${READY}" != "1" ]; then
        echo "tailscaled did not become ready; recent log output follows" >&2
        tail -n 80 "${LOG_FILE}" >&2 2>/dev/null || true
        exit 1
    fi
fi

AUTH_KEY=""
if command -v printenv >/dev/null 2>&1; then
    AUTH_KEY=$(printenv "${AUTH_KEY_ENV_VAR}" 2>/dev/null || true)
else
    eval "AUTH_KEY=\${${AUTH_KEY_ENV_VAR}:-}"
fi

if ! authenticated && [ -n "${AUTH_KEY}" ]; then
    set -- --auth-key="${AUTH_KEY}"
    if [ -n "${TAILSCALE_HOSTNAME}" ]; then
        set -- "$@" --hostname="${TAILSCALE_HOSTNAME}"
    fi
    if [ -n "${ADVERTISE_TAGS}" ]; then
        set -- "$@" --advertise-tags="${ADVERTISE_TAGS}"
    fi
    tailscale --socket="${SOCKET_FILE}" up "$@"
fi

if [ -n "${SERVE_TARGET}" ]; then
    if ! authenticated; then
        echo "Tailscale is not authenticated; skipping Tailscale Serve setup" >&2
        exit 0
    fi
    tailscale --socket="${SOCKET_FILE}" serve --bg --https="${SERVE_HTTPS_PORT}" "${SERVE_TARGET}"
fi
HOOK_EOF

chmod +x /usr/local/share/tailscale-devpod-start.sh

echo "Tailscale installed successfully"
