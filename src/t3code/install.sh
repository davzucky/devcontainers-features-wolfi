#!/bin/sh
set -e

VERSION=${VERSION:-"latest"}
AUTO_START=${AUTOSTART:-"false"}
BASE_DIR=${BASEDIR:-"/persist/devpod-t3/t3"}
HOST=${HOST:-"127.0.0.1"}
PORT=${PORT:-"3773"}
WORKSPACE_DIR=${WORKSPACEDIR:-""}

case "${VERSION}" in
    latest)
        ;;
    *)
        RESOLVED_VERSION=${VERSION#v}
        case "${RESOLVED_VERSION}" in
            ''|latest|*[!a-zA-Z0-9.+-]*)
                printf '%s\n' "Unsupported T3 Code version: ${VERSION}" >&2
                exit 1
                ;;
        esac
        ;;
esac

validate_boolean() {
    VARIABLE_NAME="$1"
    VARIABLE_VALUE="$2"
    case "${VARIABLE_VALUE}" in
        true|false)
            ;;
        *)
            echo "Unsupported boolean value for ${VARIABLE_NAME}: ${VARIABLE_VALUE}"
            exit 1
            ;;
    esac
}

validate_boolean AUTO_START "${AUTO_START}"

case "${PORT}" in
    ''|*[!0-9]*)
        echo "port must be numeric: ${PORT}"
        exit 1
        ;;
esac

case "$(uname -m)" in
    x86_64) ARCH="x64" ;;
    aarch64|arm64) ARCH="arm64" ;;
    *)
        echo "Unsupported T3 Code architecture: $(uname -m)"
        exit 1
        ;;
esac

apk update
apk add --no-cache \
    ca-certificates \
    curl \
    libatomic \
    libgcc \
    libstdc++ \
    alsa-lib \
    at-spi2-core \
    dbus-libs \
    font-liberation \
    fontconfig \
    glib \
    libatk-1.0 \
    libatk-bridge-2.0 \
    libexpat1 \
    libnspr \
    libnss \
    libudev \
    libx11-6 \
    libxcb \
    libxcomposite \
    libxdamage \
    libxext6 \
    libxfixes \
    libxkbcommon \
    libxrandr \
    mesa-gbm

command -v fc-match >/dev/null 2>&1
if [ -z "$(fc-match --format='%{file}' sans-serif)" ]; then
    echo "Failed to resolve a default sans-serif font via fontconfig"
    exit 1
fi

# Keep image and project installs on the native GitHub release tarball backend.
cat > /etc/mise/conf.d/t3code.toml <<EOF
[tool_alias]
t3 = "github:pingdotgg/t3code[version_prefix=v,asset_pattern=t3-*-linux-${ARCH}.tar.gz]"
EOF

resolve_latest_version() {
    MISE_LATEST_STATUS=0
    RESOLVED_VERSION=$(mise latest t3) || MISE_LATEST_STATUS=$?
    if [ "${MISE_LATEST_STATUS}" -ne 0 ] || [ -z "${RESOLVED_VERSION}" ]; then
        MISE_VERSION_INFO=$(mise --version 2>/dev/null | tail -n 1 || true)
        printf '%s\n' "Failed to resolve latest T3 Code version via 'mise latest t3' (exit status: ${MISE_LATEST_STATUS}, mise: ${MISE_VERSION_INFO:-unknown})." >&2
        printf '%s\n' "Diagnostics (MISE_DEBUG=1 mise latest t3):" >&2
        MISE_DEBUG=1 mise latest t3 >&2 || true
        printf '%s\n' "Hint: Verify network/proxy access to mise-versions.jdx.dev and github.com/pingdotgg/t3code, or pin an explicit 'version' option (for example: '0.1.13')." >&2
        exit 1
    fi
    case "${RESOLVED_VERSION}" in
        latest|*[!a-zA-Z0-9.+-]*)
            MISE_VERSION_INFO=$(mise --version 2>/dev/null | tail -n 1 || true)
            printf '%s\n' "Failed to resolve latest T3 Code version: 'mise latest t3' returned unexpected value '${RESOLVED_VERSION}' (mise: ${MISE_VERSION_INFO:-unknown})." >&2
            printf '%s\n' "Hint: Verify network/proxy access to mise-versions.jdx.dev and github.com/pingdotgg/t3code, or pin an explicit 'version' option (for example: '0.1.13')." >&2
            exit 1
            ;;
    esac
}

if [ "${VERSION}" = "latest" ]; then
    resolve_latest_version
fi
printf '\n[tools]\nt3 = "%s"\n' "${RESOLVED_VERSION}" >> /etc/mise/conf.d/t3code.toml
mise install --system t3
mise reshim --system
export PATH="/usr/local/share/mise/shims:${PATH}"
command -v t3
t3 --version

mkdir -p /usr/local/share

cat <<'HOOK_EOF' > /usr/local/share/t3code-devpod-start.sh
#!/bin/sh
set -e

AUTO_START="__AUTO_START__"
DEFAULT_BASE_DIR="__BASE_DIR__"
DEFAULT_HOST="__HOST__"
DEFAULT_PORT="__PORT__"
DEFAULT_WORKSPACE_DIR="__WORKSPACE_DIR__"

AUTO_START="${T3CODE_AUTO_START:-${AUTO_START}}"
BASE_DIR="${T3CODE_BASE_DIR:-${DEFAULT_BASE_DIR}}"
HOST="${T3CODE_HOST:-${DEFAULT_HOST}}"
PORT="${T3CODE_PORT:-${DEFAULT_PORT}}"
WORKSPACE_DIR="${T3CODE_WORKSPACE_DIR:-${DEFAULT_WORKSPACE_DIR}}"

if [ "${AUTO_START}" != "true" ]; then
    exit 0
fi

if [ -z "${WORKSPACE_DIR}" ]; then
    WORKSPACE_DIR=$(pwd)
fi

mkdir -p "${BASE_DIR}" "${BASE_DIR}/run"
chmod 700 "${BASE_DIR}" 2>/dev/null || true

PID_FILE="${BASE_DIR}/run/t3code.pid"
LOG_FILE="${BASE_DIR}/run/t3code.log"

is_running() {
    PID=$(cat "${PID_FILE}" 2>/dev/null || true)
    if [ -z "${PID}" ] || ! kill -0 "${PID}" 2>/dev/null; then
        return 1
    fi
    curl --connect-timeout 1 --max-time 2 -fsS "http://${HOST}:${PORT}/" >/dev/null 2>&1
}

if is_running; then
    echo "T3 Code server is already running on ${HOST}:${PORT}"
    exit 0
fi

OLD_PID=$(cat "${PID_FILE}" 2>/dev/null || true)
if [ -n "${OLD_PID}" ] && kill -0 "${OLD_PID}" 2>/dev/null; then
    kill "${OLD_PID}" 2>/dev/null || true
fi

mkdir -p "${WORKSPACE_DIR}"

echo "Starting T3 Code server on ${HOST}:${PORT} with base directory ${BASE_DIR}"
if command -v setsid >/dev/null 2>&1; then
    setsid env T3CODE_NO_BROWSER=1 t3 serve --host "${HOST}" --port "${PORT}" --base-dir "${BASE_DIR}" "${WORKSPACE_DIR}" >"${LOG_FILE}" 2>&1 < /dev/null &
else
    nohup env T3CODE_NO_BROWSER=1 t3 serve --host "${HOST}" --port "${PORT}" --base-dir "${BASE_DIR}" "${WORKSPACE_DIR}" >"${LOG_FILE}" 2>&1 < /dev/null &
fi
echo "$!" > "${PID_FILE}"

READY=0
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    if curl --connect-timeout 1 --max-time 2 -fsS "http://${HOST}:${PORT}/" >/dev/null 2>&1; then
        READY=1
        break
    fi
    sleep 1
done

if [ "${READY}" != "1" ]; then
    echo "T3 Code server did not become ready; recent log output follows" >&2
    tail -n 80 "${LOG_FILE}" >&2 2>/dev/null || true
    exit 1
fi
HOOK_EOF

sed -i \
    -e "s#__AUTO_START__#${AUTO_START}#g" \
    -e "s#__BASE_DIR__#${BASE_DIR}#g" \
    -e "s#__HOST__#${HOST}#g" \
    -e "s#__PORT__#${PORT}#g" \
    -e "s#__WORKSPACE_DIR__#${WORKSPACE_DIR}#g" \
    /usr/local/share/t3code-devpod-start.sh

chmod +x /usr/local/share/t3code-devpod-start.sh

echo "T3 Code installed successfully"
