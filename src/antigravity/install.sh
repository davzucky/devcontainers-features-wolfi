#!/bin/sh
set -e

VERSION=${VERSION:-"latest"}

apk update
apk add --no-cache ca-certificates bash git ripgrep

echo "Installing Antigravity CLI with mise (${VERSION})"
mise install --system "antigravity-cli@${VERSION#v}"
mise use --pin --path /etc/mise/conf.d/antigravity.toml "antigravity-cli@${VERSION#v}"
mise reshim --system
export PATH="/usr/local/share/mise/shims:${PATH}"
command -v agy
command -v antigravity
agy --version

echo "Antigravity CLI installed successfully"
