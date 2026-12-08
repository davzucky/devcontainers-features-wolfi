#!/bin/sh
set -e

VERSION=${VERSION:-"latest"}

apk update
apk add --no-cache ca-certificates bash git ripgrep

echo "Installing Antigravity CLI with mise (${VERSION})"
# Keep image and project installs on the native binary backend.
cat > /etc/mise/conf.d/antigravity.toml <<'EOF'
[tool_alias]
antigravity-cli = "aqua:google-antigravity/antigravity-cli"
agy = "aqua:google-antigravity/antigravity-cli"
EOF

mise install --system "antigravity-cli@${VERSION#v}"
mise use --pin --path /etc/mise/conf.d/antigravity.toml "antigravity-cli@${VERSION#v}"
mise reshim --system
export PATH="/usr/local/share/mise/shims:${PATH}"
command -v agy
command -v antigravity
agy --version

echo "Antigravity CLI installed successfully"
