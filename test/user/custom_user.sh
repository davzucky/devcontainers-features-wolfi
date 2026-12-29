#!/bin/bash

set -e

# Optional: Import test library bundled with the devcontainer CLI
source dev-container-features-test-lib

# Feature-specific tests
USERNAME="testuser"
USER_ID="2000"

check "custom user exists" id "${USERNAME}"
check "custom user has correct UID" [ "$(id -u "${USERNAME}")" = "${USER_ID}" ]
check "custom user has correct GID" [ "$(id -g "${USERNAME}")" = "${USER_ID}" ]
check "custom user in sudo group" bash -lc "id -nG '${USERNAME}' | tr ' ' '\n' | grep -qx sudo"
check "custom user has home directory" test -d "/home/${USERNAME}"
check "sudoers file for custom user" test -f "/etc/sudoers.d/${USERNAME}"
check "sudo works for custom user" sudo -u "${USERNAME}" sudo -n true

# Report result
reportResults
