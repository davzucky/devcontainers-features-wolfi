#!/bin/bash
set -e

source dev-container-features-test-lib

check "tailscale installed" tailscale version
check "startup hook installed" test -x /usr/local/share/tailscale-devpod-start.sh
check "defaults env file installed" test -f /usr/local/share/tailscale-devpod.env
check "configured state dir present in defaults" grep -q "DEFAULT_STATE_DIR='/tmp/devpod-t3/tailscale'" /usr/local/share/tailscale-devpod.env
check "configured hostname present in defaults" grep -q "DEFAULT_HOSTNAME='t3-hawk'" /usr/local/share/tailscale-devpod.env
check "configured tag present in defaults" grep -q "DEFAULT_ADVERTISE_TAGS='tag:devpod-t3'" /usr/local/share/tailscale-devpod.env
check "configured serve target present in defaults" grep -q "DEFAULT_SERVE_TARGET='http://127.0.0.1:3773'" /usr/local/share/tailscale-devpod.env
check "invalid runtime authKeyEnvVar rejected" bash -c '! TAILSCALE_AUTO_START=true TAILSCALE_AUTH_KEY_ENV_VAR="BAD;id" /usr/local/share/tailscale-devpod-start.sh 2>/dev/null'

reportResults
