#!/bin/bash

set -e

# Optional: Import test library bundled with the devcontainer CLI
source dev-container-features-test-lib

# Feature-specific tests
check "remote user alice exists" id -u alice
check "running as alice" bash -lc '[ "$(id -un)" = "alice" ]'
check "alice in sudo group" bash -lc "id -nG alice | tr ' ' '\n' | grep -qx sudo"
check "alice has home directory" test -d /home/alice
check "sudo works for alice" sudo -n true
check "sudoers file for alice" sudo test -f /etc/sudoers.d/alice

# Report result
reportResults
