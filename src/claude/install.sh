#!/bin/sh
set -e

VERSION=${VERSION:-"latest"}
COPY_SETTINGS=${COPYSETTINGS:-"false"}

case "${VERSION}" in
    latest|stable)
        ;;
    *)
        RESOLVED_VERSION=${VERSION#v}
        case "${RESOLVED_VERSION}" in
            ''|latest|stable|*[!a-zA-Z0-9.+-]*)
                printf '%s\n' "Unsupported Claude Code version: ${VERSION}" >&2
                exit 1
                ;;
        esac
        ;;
esac

resolve_latest_version() {
    MISE_LATEST_STATUS=0
    RESOLVED_VERSION=$(mise latest claude) || MISE_LATEST_STATUS=$?
    if [ "${MISE_LATEST_STATUS}" -ne 0 ] || [ -z "${RESOLVED_VERSION}" ]; then
        MISE_VERSION_INFO=$(mise --version 2>/dev/null | tail -n 1 || true)
        printf '%s\n' "Failed to resolve latest Claude Code version via 'mise latest claude' (exit status: ${MISE_LATEST_STATUS}, mise: ${MISE_VERSION_INFO:-unknown})." >&2
        printf '%s\n' "Diagnostics (MISE_DEBUG=1 mise latest claude):" >&2
        MISE_DEBUG=1 mise latest claude >&2 || true
        printf '%s\n' "Hint: Verify network/proxy access to mise-versions.jdx.dev and storage.googleapis.com, or pin an explicit 'version' option (for example: '2.1.2')." >&2
        exit 1
    fi
    case "${RESOLVED_VERSION}" in
        latest|stable|*[!a-zA-Z0-9.+-]*)
            MISE_VERSION_INFO=$(mise --version 2>/dev/null | tail -n 1 || true)
            printf '%s\n' "Failed to resolve latest Claude Code version: 'mise latest claude' returned unexpected value '${RESOLVED_VERSION}' (mise: ${MISE_VERSION_INFO:-unknown})." >&2
            printf '%s\n' "Hint: Verify network/proxy access to mise-versions.jdx.dev and storage.googleapis.com, or pin an explicit 'version' option (for example: '2.1.2')." >&2
            exit 1
            ;;
    esac
}

apk update
apk add --no-cache ca-certificates curl libgcc libstdc++ ripgrep

if [ "${VERSION}" = "stable" ]; then
    CURL_STATUS=0
    RESOLVED_VERSION=$(curl -fsSL https://storage.googleapis.com/claude-code-dist-86c565f3-f756-42ad-8dfa-d59b1c096819/claude-code-releases/stable) || CURL_STATUS=$?
    if [ "${CURL_STATUS}" -ne 0 ] || [ -z "${RESOLVED_VERSION}" ]; then
        printf '%s\n' "Failed to resolve stable Claude Code version from storage.googleapis.com (exit status: ${CURL_STATUS})." >&2
        printf '%s\n' "Hint: Verify network/proxy access to storage.googleapis.com, or pin an explicit 'version' option (for example: '2.1.2')." >&2
        exit 1
    fi
    RESOLVED_VERSION=${RESOLVED_VERSION#v}
    case "${RESOLVED_VERSION}" in
        ''|latest|stable|*[!a-zA-Z0-9.+-]*)
            printf '%s\n' "Failed to resolve stable Claude Code version: upstream returned unexpected value '${RESOLVED_VERSION}'." >&2
            printf '%s\n' "Hint: Verify network/proxy access to storage.googleapis.com, or pin an explicit 'version' option (for example: '2.1.2')." >&2
            exit 1
            ;;
    esac
fi

# The HTTP backend verifies upstream manifest checksums for older releases too.
cat > /etc/mise/conf.d/claude.toml <<'EOF'
[tool_alias]
claude = "http:claude"
EOF
if [ "${VERSION}" = "latest" ]; then
    resolve_latest_version
fi
printf '\n[tools]\nclaude = "%s"\n' "${RESOLVED_VERSION}" >> /etc/mise/conf.d/claude.toml
mise install --system claude
mise reshim --system
export PATH="/usr/local/share/mise/shims:${PATH}"
command -v claude
claude --version

echo "Installing Claude Code settings copy hook"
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

cat << EOF > /usr/local/share/claude-settings-copy.sh
#!/bin/sh
set -e

SOURCE_SETTINGS="/tmp/claude-host-tmp/settings.json"
FLAG_FILE="/usr/local/share/claude-copysettings.flag"
TARGET_USER="${RESOLVED_TARGET_USER}"
TARGET_HOME="${RESOLVED_TARGET_HOME}"

TARGET_DIR="\${CLAUDE_CONFIG_DIR:-\${TARGET_HOME}/.claude}"
TARGET_SETTINGS="\${TARGET_DIR}/settings.json"

if [ -f "\${FLAG_FILE}" ] && [ -f "\${SOURCE_SETTINGS}" ]; then
    mkdir -p "\${TARGET_DIR}"
    cp "\${SOURCE_SETTINGS}" "\${TARGET_SETTINGS}"

    if [ "\$(id -u)" = "0" ] && [ -n "\${TARGET_USER}" ] && id -u "\${TARGET_USER}" >/dev/null 2>&1; then
        TARGET_GROUP=\$(id -gn "\${TARGET_USER}" 2>/dev/null || true)
        if [ -n "\${TARGET_GROUP}" ]; then
            chown "\${TARGET_USER}:\${TARGET_GROUP}" "\${TARGET_DIR}" "\${TARGET_SETTINGS}"
        else
            chown "\${TARGET_USER}" "\${TARGET_DIR}" "\${TARGET_SETTINGS}"
        fi
    fi

    chmod 700 "\${TARGET_DIR}"
    chmod 600 "\${TARGET_SETTINGS}"
fi

EOF

chmod +x /usr/local/share/claude-settings-copy.sh

if [ "${COPY_SETTINGS}" = "true" ]; then
    echo "Enabling Claude Code settings copy"
    : > /usr/local/share/claude-copysettings.flag
else
    rm -f /usr/local/share/claude-copysettings.flag
fi

echo "Claude Code installed successfully"
