#!/bin/sh
set -e

USERNAME="${USERNAME:-"automatic"}"
USER_UID="${USERUID:-"automatic"}"
USER_GID="${USERGID:-"automatic"}"

# Checks if packages are installed and installs them if not
install_if_not() {
    if [ -z "$(apk list -I "$@")" ]; then
        echo "Install package $*"
        apk add --no-cache "$@"
    fi
}

# Update package list
apk update

install_if_not sudo
install_if_not shadow

echo "remote user _REMOTE_USER: ${_REMOTE_USER:-}"
echo "username: ${USERNAME}"
# If in automatic mode, determine if a user already exists, if not use vscode
if [ "${USERNAME}" = "auto" ] || [ "${USERNAME}" = "automatic" ]; then
    USERNAME=""
    if [ -n "${_REMOTE_USER:-}" ] && [ "${_REMOTE_USER}" != "root" ] && [ "${_REMOTE_USER}" != "0" ]; then
        case "${_REMOTE_USER}" in
            *[!0-9]*)
                if ! id -u "${_REMOTE_USER}" >/dev/null 2>&1 || [ "$(id -u "${_REMOTE_USER}")" != "0" ]; then
                    USERNAME="${_REMOTE_USER}"
                fi
                ;;
            *)
                RESOLVED_REMOTE_USER="$(awk -v val="${_REMOTE_USER}" -F ":" '$3==val{print $1; exit}' /etc/passwd)"
                if [ -n "${RESOLVED_REMOTE_USER}" ] && [ "${RESOLVED_REMOTE_USER}" != "root" ]; then
                    USERNAME="${RESOLVED_REMOTE_USER}"
                fi
                ;;
        esac
    fi

    if [ "${USERNAME}" = "" ]; then
        POSSIBLE_USERS="devcontainer vscode node codespace $(awk -v val=1000 -F ":" '$3==val{print $1}' /etc/passwd)"
        for CURRENT_USER in ${POSSIBLE_USERS}; do
            if id -u "${CURRENT_USER}" >/dev/null 2>&1; then
                USERNAME="${CURRENT_USER}"
                break
            fi
        done
    fi

    if [ "${USERNAME}" = "" ]; then
        USERNAME="vscode"
    fi
elif [ "${USERNAME}" = "none" ]; then
    USERNAME="root"
    USER_UID=0
    USER_GID=0
fi

echo "remote user _REMOTE_USER: ${_REMOTE_USER:-}"
echo "username: ${USERNAME}"
# Create or update a non-root user to match UID/GID.
group_name="${USERNAME}"
if id -u "${USERNAME}" >/dev/null 2>&1; then
    # User exists, update if needed
    if [ "${USER_GID}" != "automatic" ] && [ "${USER_GID}" != "$(id -g "${USERNAME}")" ]; then
        group_name="$(id -gn "${USERNAME}")"
        groupmod --gid "${USER_GID}" "${group_name}"
        usermod --gid "${USER_GID}" "${USERNAME}"
    fi
    if [ "${USER_UID}" != "automatic" ] && [ "${USER_UID}" != "$(id -u "${USERNAME}")" ]; then
        usermod --uid "${USER_UID}" "${USERNAME}"
    fi
else
    # Create user
    if [ "${USER_GID}" = "automatic" ]; then
        echo "Add group ${USERNAME}"
        groupadd "${USERNAME}"
    else
        echo "Add group ${USERNAME} with id ${USER_GID}"
        groupadd --gid "${USER_GID}" "${USERNAME}"
    fi
    if [ "${USER_UID}" = "automatic" ]; then
        useradd -s /bin/bash --gid "${USERNAME}" -m "${USERNAME}"
        USER_UID=$(id -u "${USERNAME}")
    else
        useradd -s /bin/bash --uid "${USER_UID}" --gid "${USERNAME}" -m "${USERNAME}"
    fi
    echo "Extract GID and UID for user ${USERNAME}"
    USER_GID=$(id -g "${USERNAME}")
    USER_UID=$(id -u "${USERNAME}")
fi

echo "remote user _REMOTE_USER: ${_REMOTE_USER:-}"
echo "username: ${USERNAME}"
# Add sudo support for non-root user
if [ "${USERNAME}" != "root" ]; then
    if ! awk -F: '$1=="sudo" { found=1 } END { exit(found ? 0 : 1) }' /etc/group; then
        echo "Creating sudo group..."
        groupadd sudo
    fi

    echo "Adding ${USERNAME} to sudo group..."
    usermod -aG sudo "${USERNAME}"

    echo "Configuring passwordless sudo for ${USERNAME}..."
    mkdir -p /etc/sudoers.d
    echo "${USERNAME} ALL=(root) NOPASSWD:ALL" > "/etc/sudoers.d/${USERNAME}"
    chmod 0440 "/etc/sudoers.d/${USERNAME}"
fi

echo "Done!"
