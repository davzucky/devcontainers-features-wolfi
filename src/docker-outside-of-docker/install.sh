#!/bin/sh

set -e

# Parse options from feature configuration in devcontainer.json
INSTALLDOCKER=${INSTALLDOCKER:-"true"}
INSTALLBUILDX=${INSTALLBUILDX:-"true"}
INSTALLDOCKERCOMPOSE=${INSTALLDOCKERCOMPOSE:-"true"}
ENABLE_NONROOT_DOCKER=${ENABLE_NONROOT_DOCKER:-"true"}
SOURCE_SOCKET=/var/run/docker-host.sock
TARGET_SOCKET=/var/run/docker.sock
USERNAME="${USERNAME:-"${_REMOTE_USER:-"automatic"}"}"

resolve_username() {
    CANDIDATE="$1"
    RESOLVED=""

    if [ -z "${CANDIDATE}" ] || [ "${CANDIDATE}" = "auto" ] || [ "${CANDIDATE}" = "automatic" ] || [ "${CANDIDATE}" = "0" ]; then
        CANDIDATE="root"
    fi

    case "${CANDIDATE}" in
        ''|*[!0-9]*)
            ;;
        *)
            RESOLVED="$(getent passwd "${CANDIDATE}" | cut -d: -f1)"
            case "${RESOLVED}" in
                ''|*[!0-9]*)
                    if [ -n "${RESOLVED}" ]; then
                        echo "${RESOLVED}"
                        return
                    fi
                    ;;
            esac
            echo "root"
            return
            ;;
    esac

    if id -u "${CANDIDATE}" >/dev/null 2>&1; then
        echo "${CANDIDATE}"
        return
    fi

    RESOLVED="$(getent passwd "${CANDIDATE}" | cut -d: -f1)"
    case "${RESOLVED}" in
        ''|*[!0-9]*)
            if [ -n "${RESOLVED}" ]; then
                echo "${RESOLVED}"
                return
            fi
            ;;
    esac

    echo "root"
}

FEATURE_USER="$(resolve_username "${USERNAME}")"

echo "Activating feature 'docker-outside-of-docker'"

apk update

# Checks if packages are installed and installs them if not
install_if_not() {
    if [ -z "$(apk list -I "$@")" ]; then
        echo "Install package $*"
        apk add --no-cache "$@"
    fi
}

if [ "${INSTALLDOCKER}" = "true" ]; then
    apk --no-cache add docker-cli
fi

if [ "${INSTALLBUILDX}" = "true" ]; then
    apk --no-cache add docker-cli-buildx
fi

if [ "${INSTALLDOCKERCOMPOSE}" = "true" ]; then
    apk --no-cache add docker-compose
fi

# Install requirements to run docker-init.sh
install_if_not socat
install_if_not sudo
install_if_not shadow

# Setup a docker group in the event the docker socket's group is not root
if ! grep -qE '^docker:' /etc/group; then
    echo "(*) Creating missing docker group..."
    groupadd --system docker
fi

echo "Using user '${FEATURE_USER}' for docker-outside-of-docker setup"

usermod -aG docker "${FEATURE_USER}"

DOCKER_GID="$(grep -E '^docker:x:[^:]+' /etc/group | cut -d: -f3)"

if [ "${FEATURE_USER}" != "root" ]; then
    mkdir -p /etc/sudoers.d
    echo "${FEATURE_USER} ALL=(ALL) NOPASSWD: ALL" > "/etc/sudoers.d/${FEATURE_USER}"
    chmod 0440 "/etc/sudoers.d/${FEATURE_USER}"
fi

# If init file already exists, skip regenerating it
if [ -f "/usr/local/share/docker-init.sh" ]; then
    echo "Docker init script already exists; skipping entrypoint setup"
    echo 'Done!'
    exit 0
fi

mkdir -p "$(dirname "${SOURCE_SOCKET}")"
touch "${SOURCE_SOCKET}"
ln -sf "${SOURCE_SOCKET}" "${TARGET_SOCKET}"

chown -h "${FEATURE_USER}":root "${TARGET_SOCKET}"

## Setup entrypoint script
mkdir -p /usr/local/share

tee /usr/local/share/docker-init.sh > /dev/null \
<< EOF
#!/bin/sh
#-------------------------------------------------------------------------------------------------------------
# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License. See https://go.microsoft.com/fwlink/?linkid=2090316 for license information.
#-------------------------------------------------------------------------------------------------------------
# Extracted from https://github.com/devcontainers/features/blob/main/src/docker-outside-of-docker/install.sh

set -e

SOCAT_PATH_BASE=/tmp/vscr-docker-from-docker
SOCAT_LOG=\${SOCAT_PATH_BASE}.log
SOCAT_PID=\${SOCAT_PATH_BASE}.pid

# Wrapper function to only use sudo if not already root
sudoIf()
{
    if [ "\$(id -u)" -ne 0 ]; then
        sudo "\$@"
    else
        "\$@"
    fi
}

# Log messages
log()
{
    printf '[%s] %s\n' "\$(date)" "\$*" | sudoIf tee -a "\${SOCAT_LOG}" > /dev/null
}

printf '\n** %s **\n' "\$(date)" | sudoIf tee -a "\${SOCAT_LOG}" > /dev/null
log "Ensuring ${FEATURE_USER} has access to ${SOURCE_SOCKET} via ${TARGET_SOCKET}"

# If enabled, try to update the docker group with the right GID. If the group is root,
# fall back on using socat to forward the docker socket to another unix socket so
# that we can set permissions on it without affecting the host.
if [ "${ENABLE_NONROOT_DOCKER}" = "true" ] && [ "${SOURCE_SOCKET}" != "${TARGET_SOCKET}" ] && [ "${FEATURE_USER}" != "root" ] && [ "${FEATURE_USER}" != "0" ]; then
    SOCKET_GID=\$(stat -c '%g' "${SOURCE_SOCKET}")
    if [ "\${SOCKET_GID}" != "0" ] && [ "\${SOCKET_GID}" != "${DOCKER_GID}" ] && ! grep -qE "^[^:]+:x:\${SOCKET_GID}:" /etc/group; then
        sudoIf groupmod --gid "\${SOCKET_GID}" docker
    else
        # Enable proxy if not already running
        is_socat_proxy_pid()
        {
            CHECK_PID="\$1"
            [ -n "\${CHECK_PID}" ] || return 1
            sudoIf kill -0 "\${CHECK_PID}" 2>/dev/null || return 1
            CMDLINE=\$(sudoIf sh -c 'test -r "/proc/\$1/cmdline" && tr "\0" " " < "/proc/\$1/cmdline"' _ "\${CHECK_PID}" 2>/dev/null || true)
            case "\${CMDLINE}" in
                *socat*"UNIX-LISTEN:${TARGET_SOCKET},fork,mode=660,user=${FEATURE_USER},backlog=128 UNIX-CONNECT:${SOURCE_SOCKET}"*)
                    return 0
                    ;;
                *)
                    return 1
                    ;;
            esac
        }

        SOCAT_PID_VAL=""
        if [ -f "\${SOCAT_PID}" ]; then
            SOCAT_PID_VAL=\$(cat "\${SOCAT_PID}" 2>/dev/null || true)
        fi
        if ! is_socat_proxy_pid "\${SOCAT_PID_VAL}" || [ ! -S "${TARGET_SOCKET}" ]; then
            if is_socat_proxy_pid "\${SOCAT_PID_VAL}"; then
                sudoIf kill "\${SOCAT_PID_VAL}" 2>/dev/null || true
            fi
            log "Enabling socket proxy."
            log "Proxying ${SOURCE_SOCKET} to ${TARGET_SOCKET} for ${FEATURE_USER}"
            sudoIf rm -rf "${TARGET_SOCKET}"
            sudoIf sh -c 'socat "UNIX-LISTEN:\$1,fork,mode=660,user=\$2,backlog=128" "UNIX-CONNECT:\$3" >>"\$4" 2>&1 </dev/null & printf "%s\n" "\$!" >"\$5"' _ "${TARGET_SOCKET}" "${FEATURE_USER}" "${SOURCE_SOCKET}" "\${SOCAT_LOG}" "\${SOCAT_PID}"
        else
            log "Socket proxy already running."
        fi
    fi
    log "Success"
fi

# Execute whatever commands were passed in (if any). This allows us
# to set this script to ENTRYPOINT while still executing the default CMD.
set +e
exec "\$@"
EOF

chmod +x /usr/local/share/docker-init.sh
chown "${FEATURE_USER}":root /usr/local/share/docker-init.sh

echo 'Done!'
