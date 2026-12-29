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
check "invalid runtime authKeyEnvVar rejected with diagnostic" bash -c '
    err=$(TAILSCALE_AUTO_START=true TAILSCALE_AUTH_KEY_ENV_VAR="BAD;id" /usr/local/share/tailscale-devpod-start.sh 2>&1 >/dev/null)
    status=$?
    [ "${status}" -ne 0 ] && printf "%s\n" "${err}" | grep -Fq "Unsupported TAILSCALE_AUTH_KEY_ENV_VAR name: BAD;id"
'
check "AUTH_KEY env var name works without collision" bash -ec '
    tmpdir=$(mktemp -d)
    trap "rm -rf \"${tmpdir}\"" EXIT
    cat > "${tmpdir}/tailscale" <<"STUB"
#!/bin/sh
case "$2" in
    version) exit 0 ;;
    status) exit 1 ;;
    up)
        printf "%s\n" "$@" > "${TS_STUB_ARGS_FILE}"
        exit 0
        ;;
    serve) exit 0 ;;
esac
exit 0
STUB
    chmod +x "${tmpdir}/tailscale"
    TS_STUB_ARGS_FILE="${tmpdir}/args.txt" \
    PATH="${tmpdir}:${PATH}" \
    TAILSCALE_AUTO_START=true \
    TAILSCALE_STATE_DIR="${tmpdir}/state" \
    TAILSCALE_AUTH_KEY_ENV_VAR=AUTH_KEY \
    AUTH_KEY="tskey-test-123" \
    /usr/local/share/tailscale-devpod-start.sh
    grep -Fxq -- "--auth-key=tskey-test-123" "${tmpdir}/args.txt"
    grep -Fxq -- "--hostname=t3-hawk" "${tmpdir}/args.txt"
    grep -Fxq -- "--advertise-tags=tag:devpod-t3" "${tmpdir}/args.txt"
'

reportResults
