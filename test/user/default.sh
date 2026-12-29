#!/bin/bash

set -e

# Optional: Import test library bundled with the devcontainer CLI
source dev-container-features-test-lib

# Feature-specific tests
check "default user exists" id -u vscode
check "default user in sudo group" bash -lc "id -nG vscode | tr ' ' '\n' | grep -qx sudo"
check "default user has home directory" test -d /home/vscode
check "sudo works for default user" sudo -n true
check "sudoers file for vscode" sudo test -f /etc/sudoers.d/vscode

# Report result
reportResults
