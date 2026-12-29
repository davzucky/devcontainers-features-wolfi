#!/bin/bash

set -e

# Optional: Import test library bundled with the devcontainer CLI
source dev-container-features-test-lib

# Feature-specific tests
check "running as root" bash -lc '[ "$(id -un)" = "root" ]'
check "root uid is 0" bash -lc '[ "$(id -u)" = "0" ]'
check "no root sudoers drop-in" test ! -f /etc/sudoers.d/root
check "no vscode user exists" bash -c '! grep -q "^vscode:" /etc/passwd'

# Report result
reportResults
