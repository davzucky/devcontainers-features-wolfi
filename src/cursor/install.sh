#!/bin/sh
set -e

VERSION=${VERSION:-"latest"}
COPY_AUTH=${COPYAUTH:-"false"}

case "${VERSION}" in
    latest)
        ;;
    *)
        RESOLVED_VERSION=${VERSION#v}
        case "${RESOLVED_VERSION}" in
            ''|latest|*[!a-zA-Z0-9.+-]*)
                printf '%s\n' "Unsupported cursor-agent version: ${VERSION}" >&2
                exit 1
                ;;
        esac
        ;;
esac

resolve_latest_version() {
    MISE_LATEST_STATUS=0
    RESOLVED_VERSION=$(mise latest cursor-agent) || MISE_LATEST_STATUS=$?
    if [ "${MISE_LATEST_STATUS}" -ne 0 ] || [ -z "${RESOLVED_VERSION}" ]; then
        MISE_VERSION_INFO=$(mise --version 2>/dev/null | tail -n 1 || true)
        printf '%s\n' "Failed to resolve latest cursor-agent version via 'mise latest cursor-agent' (exit status: ${MISE_LATEST_STATUS}, mise: ${MISE_VERSION_INFO:-unknown})." >&2
        printf '%s\n' "Diagnostics (MISE_DEBUG=1 mise latest cursor-agent):" >&2
        MISE_DEBUG=1 mise latest cursor-agent >&2 || true
        printf '%s\n' "Hint: Verify network/proxy access to mise-versions.jdx.dev and cursor.com/install, or pin an explicit 'version' option (for example: '2026.01.28-fd13201')." >&2
        exit 1
    fi
    case "${RESOLVED_VERSION}" in
        latest|*[!a-zA-Z0-9.+-]*)
            MISE_VERSION_INFO=$(mise --version 2>/dev/null | tail -n 1 || true)
            printf '%s\n' "Failed to resolve latest cursor-agent version: 'mise latest cursor-agent' returned unexpected value '${RESOLVED_VERSION}' (mise: ${MISE_VERSION_INFO:-unknown})." >&2
            printf '%s\n' "Hint: Verify network/proxy access to mise-versions.jdx.dev and cursor.com/install, or pin an explicit 'version' option (for example: '2026.01.28-fd13201')." >&2
            exit 1
            ;;
    esac
}

apk update
apk add --no-cache ca-certificates bash libgcc libstdc++

# Expose only Cursor commands, keeping its bundled Node off PATH.
# A backend alias also applies these options to project-selected versions.
cat > /etc/mise/conf.d/cursor.toml <<'EOF'
[tool_alias]
cursor-agent = '''http:cursor-agent[bin_path=bin,filter_bins="cursor-agent,agent",postinstall='mkdir -p "$MISE_TOOL_INSTALL_PATH/bin" && ln -sf ../dist-package/cursor-agent "$MISE_TOOL_INSTALL_PATH/bin/cursor-agent" && ln -sf ../dist-package/cursor-agent "$MISE_TOOL_INSTALL_PATH/bin/agent"']'''
EOF

if [ "${VERSION}" = "latest" ]; then
    resolve_latest_version
fi
printf '\n[tools]\ncursor-agent = "%s"\n' "${RESOLVED_VERSION}" >> /etc/mise/conf.d/cursor.toml
mise install --system cursor-agent
mise reshim --system
export PATH="/usr/local/share/mise/shims:${PATH}"
command -v cursor-agent
command -v agent
cursor-agent --version

echo "Installing Cursor auth copy hook"
mkdir -p /usr/local/share

RESOLVED_TARGET_USER="${_REMOTE_USER:-}"
RESOLVED_TARGET_HOME=""

if [ -n "${_REMOTE_USER_HOME:-}" ]; then
    RESOLVED_TARGET_HOME="${_REMOTE_USER_HOME}"
elif [ -n "${RESOLVED_TARGET_USER}" ] && id -u "${RESOLVED_TARGET_USER}" >/dev/null 2>&1; then
    RESOLVED_TARGET_HOME=$(awk -F: -v user="${RESOLVED_TARGET_USER}" '$1==user{print $6}' /etc/passwd)
fi

if [ -z "${RESOLVED_TARGET_HOME}" ]; then
    RESOLVED_TARGET_HOME="${HOME}"
fi

if [ -z "${RESOLVED_TARGET_USER}" ] || [ -z "${RESOLVED_TARGET_HOME}" ] || [ "${RESOLVED_TARGET_HOME}" = "/root" ]; then
    FALLBACK_USER=$(awk -F: '$3>=1000 && $1!="nobody" {print $1; exit}' /etc/passwd)
    if [ -n "${FALLBACK_USER}" ] && id -u "${FALLBACK_USER}" >/dev/null 2>&1; then
        RESOLVED_TARGET_USER="${FALLBACK_USER}"
        RESOLVED_TARGET_HOME=$(awk -F: -v user="${RESOLVED_TARGET_USER}" '$1==user{print $6}' /etc/passwd)
    fi
fi

if [ -z "${RESOLVED_TARGET_USER}" ] && [ -n "${RESOLVED_TARGET_HOME}" ]; then
    RESOLVED_TARGET_USER=$(awk -F: -v home="${RESOLVED_TARGET_HOME}" '$6==home{print $1; exit}' /etc/passwd)
fi

if [ -z "${RESOLVED_TARGET_HOME}" ]; then
    RESOLVED_TARGET_HOME="/root"
fi

cat << EOF > /usr/local/share/cursor-auth-copy.sh
#!/bin/sh
set -e

SOURCE_AUTH="/tmp/cursor-host-tmp/auth.json"
FLAG_FILE="/usr/local/share/cursor-copyauth.flag"
TARGET_USER="${RESOLVED_TARGET_USER}"
TARGET_HOME="${RESOLVED_TARGET_HOME}"

TARGET_AUTH="\${TARGET_HOME}/.config/cursor/auth.json"

if [ -f "\${FLAG_FILE}" ] && [ -f "\${SOURCE_AUTH}" ]; then
    TARGET_DIR=\$(dirname "\${TARGET_AUTH}")
    mkdir -p "\${TARGET_DIR}"
    cp "\${SOURCE_AUTH}" "\${TARGET_AUTH}"

    if [ "\$(id -u)" = "0" ] && [ -n "\${TARGET_USER}" ] && id -u "\${TARGET_USER}" >/dev/null 2>&1; then
        TARGET_GROUP=\$(id -gn "\${TARGET_USER}" 2>/dev/null || true)
        if [ -n "\${TARGET_GROUP}" ]; then
            chown "\${TARGET_USER}:\${TARGET_GROUP}" "\${TARGET_DIR}" "\${TARGET_AUTH}"
        else
            chown "\${TARGET_USER}" "\${TARGET_DIR}" "\${TARGET_AUTH}"
        fi
    fi

    chmod 700 "\${TARGET_DIR}"
    chmod 600 "\${TARGET_AUTH}"
fi

EOF

chmod +x /usr/local/share/cursor-auth-copy.sh

if [ "${COPY_AUTH}" = "true" ]; then
    echo "Enabling Cursor auth copy"
    : > /usr/local/share/cursor-copyauth.flag
else
    rm -f /usr/local/share/cursor-copyauth.flag
fi
