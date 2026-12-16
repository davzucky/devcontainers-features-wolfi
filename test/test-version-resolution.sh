#!/bin/sh
set -e

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)

docker run --rm -i -v "${ROOT}/src:/work/src:ro" chainguard/wolfi-base:latest sh -e -u <<'EOF'
mkdir -p /etc/mise/conf.d /tmp/fakebin

cat > /tmp/fakebin/apk <<'STUB'
#!/bin/sh
if [ "${STUB_APK_FAIL_IF_CALLED:-0}" = "1" ]; then
    echo "ERROR: apk should not have been called for invalid user version" >&2
    exit 99
fi
exit 0
STUB

cat > /tmp/fakebin/fc-match <<'STUB'
#!/bin/sh
echo "/usr/share/fonts/liberation/LiberationSans-Regular.ttf"
STUB

cat > /tmp/fakebin/curl <<'STUB'
#!/bin/sh
case "${STUB_CURL_MODE:-ok}" in
    empty)
        exit 0
        ;;
    fail)
        echo "curl: (22) The requested URL returned error: 503" >&2
        exit 22
        ;;
    html)
        printf '%s\n' "<html>proxy block</html>"
        exit 0
        ;;
    *)
        echo "2.1.2"
        exit 0
        ;;
esac
STUB

cat > /tmp/fakebin/mise <<'STUB'
#!/bin/sh
if [ "${1:-}" = "--version" ]; then
    echo "2026.12.7 linux-x64 (2026-12-12)"
    exit 0
fi
if [ "${1:-}" = "latest" ]; then
    TOOL="${2:-}"
    if [ "${MISE_DEBUG:-}" = "1" ]; then
        echo "DEBUG Version: 2026.12.7 linux-x64 (2026-12-12)" >&2
        echo "DEBUG ARGS: mise latest ${TOOL}" >&2
        echo "DEBUG simulated resolution failure (${STUB_MISE_MODE:-empty})" >&2
    fi
    case "${STUB_MISE_MODE:-empty}" in
        empty)
            exit 0
            ;;
        fail)
            echo "mise ERROR simulated network error" >&2
            exit 1
            ;;
        html)
            printf '%s\n' "<html>challenge</html>"
            exit 0
            ;;
        literal_latest)
            printf '%s\n' "latest"
            exit 0
            ;;
        *)
            echo "1.2.3"
            exit 0
            ;;
    esac
fi
exit 0
STUB

chmod +x /tmp/fakebin/apk /tmp/fakebin/fc-match /tmp/fakebin/curl /tmp/fakebin/mise
export PATH="/tmp/fakebin:${PATH}"

PASS_COUNT=0

assert_contains() {
    HAYSTACK="$1"
    NEEDLE="$2"
    LABEL="$3"
    if ! printf '%s\n' "${HAYSTACK}" | grep -Fq "${NEEDLE}"; then
        printf 'FAIL [%s]: expected output to contain: %s\n--- output ---\n%s\n--------------\n' \
            "${LABEL}" "${NEEDLE}" "${HAYSTACK}" >&2
        exit 1
    fi
}

assert_not_contains() {
    HAYSTACK="$1"
    NEEDLE="$2"
    LABEL="$3"
    if printf '%s\n' "${HAYSTACK}" | grep -Fq "${NEEDLE}"; then
        printf 'FAIL [%s]: did not expect output to contain: %s\n--- output ---\n%s\n--------------\n' \
            "${LABEL}" "${NEEDLE}" "${HAYSTACK}" >&2
        exit 1
    fi
}

run_expect_fail() {
    LABEL="$1"
    SCRIPT="$2"
    shift 2
    STATUS=0
    OUTPUT=$(env "$@" sh "${SCRIPT}" 2>&1) || STATUS=$?
    if [ "${STATUS}" -eq 0 ]; then
        printf 'FAIL [%s]: expected non-zero exit status, got 0\n--- output ---\n%s\n--------------\n' \
            "${LABEL}" "${OUTPUT}" >&2
        exit 1
    fi
}

check_feature() {
    FEATURE="$1"
    TOOL_NAME="$2"
    DISPLAY_NAME="$3"
    UNSUPPORTED_PREFIX="$4"
    UPSTREAM_HINT="$5"
    INVALID_VER="$6"
    SCRIPT="/work/src/${FEATURE}/install.sh"

    # 1. Invalid user-supplied VERSION must fail before apk runs.
    run_expect_fail "${FEATURE}:invalid-user-version" "${SCRIPT}" \
        VERSION="${INVALID_VER}" STUB_APK_FAIL_IF_CALLED=1
    assert_contains "${OUTPUT}" "${UNSUPPORTED_PREFIX}: ${INVALID_VER}" "${FEATURE}:invalid-user-version"
    assert_not_contains "${OUTPUT}" "apk should not have been called" "${FEATURE}:invalid-user-version"
    assert_not_contains "${OUTPUT}" "Failed to resolve latest" "${FEATURE}:invalid-user-version"
    PASS_COUNT=$((PASS_COUNT + 1))

    # 2. Invalid 'vlatest' user input must fail before apk runs.
    run_expect_fail "${FEATURE}:invalid-vlatest" "${SCRIPT}" \
        VERSION="vlatest" STUB_APK_FAIL_IF_CALLED=1
    assert_contains "${OUTPUT}" "${UNSUPPORTED_PREFIX}: vlatest" "${FEATURE}:invalid-vlatest"
    assert_not_contains "${OUTPUT}" "apk should not have been called" "${FEATURE}:invalid-vlatest"
    PASS_COUNT=$((PASS_COUNT + 1))

    # 3. Silent empty stdout (exit 0) from 'mise latest' must report clear resolution failure + diagnostics.
    run_expect_fail "${FEATURE}:mise-latest-empty" "${SCRIPT}" \
        VERSION="latest" STUB_MISE_MODE="empty"
    assert_contains "${OUTPUT}" "Failed to resolve latest ${DISPLAY_NAME} version via 'mise latest ${TOOL_NAME}' (exit status: 0, mise: 2026.12.7 linux-x64 (2026-12-12))." "${FEATURE}:mise-latest-empty"
    assert_contains "${OUTPUT}" "Diagnostics (MISE_DEBUG=1 mise latest ${TOOL_NAME}):" "${FEATURE}:mise-latest-empty"
    assert_contains "${OUTPUT}" "DEBUG simulated resolution failure (empty)" "${FEATURE}:mise-latest-empty"
    assert_contains "${OUTPUT}" "${UPSTREAM_HINT}" "${FEATURE}:mise-latest-empty"
    assert_contains "${OUTPUT}" "pin an explicit 'version' option" "${FEATURE}:mise-latest-empty"
    assert_not_contains "${OUTPUT}" "${UNSUPPORTED_PREFIX}" "${FEATURE}:mise-latest-empty"
    PASS_COUNT=$((PASS_COUNT + 1))

    # 4. Non-zero exit from 'mise latest' must report exit status + diagnostics.
    run_expect_fail "${FEATURE}:mise-latest-fail" "${SCRIPT}" \
        VERSION="latest" STUB_MISE_MODE="fail"
    assert_contains "${OUTPUT}" "Failed to resolve latest ${DISPLAY_NAME} version via 'mise latest ${TOOL_NAME}' (exit status: 1, mise: 2026.12.7 linux-x64 (2026-12-12))." "${FEATURE}:mise-latest-fail"
    assert_contains "${OUTPUT}" "DEBUG simulated resolution failure (fail)" "${FEATURE}:mise-latest-fail"
    assert_not_contains "${OUTPUT}" "${UNSUPPORTED_PREFIX}" "${FEATURE}:mise-latest-fail"
    PASS_COUNT=$((PASS_COUNT + 1))

    # 5. Unexpected string from 'mise latest' must report the returned value, not 'latest'.
    run_expect_fail "${FEATURE}:mise-latest-html" "${SCRIPT}" \
        VERSION="latest" STUB_MISE_MODE="html"
    assert_contains "${OUTPUT}" "Failed to resolve latest ${DISPLAY_NAME} version: 'mise latest ${TOOL_NAME}' returned unexpected value '<html>challenge</html>'" "${FEATURE}:mise-latest-html"
    assert_contains "${OUTPUT}" "${UPSTREAM_HINT}" "${FEATURE}:mise-latest-html"
    assert_not_contains "${OUTPUT}" "${UNSUPPORTED_PREFIX}" "${FEATURE}:mise-latest-html"
    PASS_COUNT=$((PASS_COUNT + 1))

    # 6. Literal 'latest' returned by 'mise latest' must be rejected as unexpected.
    run_expect_fail "${FEATURE}:mise-latest-literal-latest" "${SCRIPT}" \
        VERSION="latest" STUB_MISE_MODE="literal_latest"
    assert_contains "${OUTPUT}" "returned unexpected value 'latest'" "${FEATURE}:mise-latest-literal-latest"
    assert_not_contains "${OUTPUT}" "${UNSUPPORTED_PREFIX}" "${FEATURE}:mise-latest-literal-latest"
    PASS_COUNT=$((PASS_COUNT + 1))
}

check_feature cursor cursor-agent "cursor-agent" "Unsupported cursor-agent version" "cursor.com/install" "bad version"
check_feature claude claude "Claude Code" "Unsupported Claude Code version" "storage.googleapis.com" "bad version"
check_feature orca orca "Orca" "Unsupported Orca version" "github.com/stablyai/orca" "not-a-semver"
check_feature t3code t3 "T3 Code" "Unsupported T3 Code version" "github.com/pingdotgg/t3code" "bad version"

# Additional Claude 'stable' resolution failure checks.
run_expect_fail "claude:stable-empty" "/work/src/claude/install.sh" \
    VERSION="stable" STUB_CURL_MODE="empty"
assert_contains "${OUTPUT}" "Failed to resolve stable Claude Code version from storage.googleapis.com (exit status: 0)." "claude:stable-empty"
assert_not_contains "${OUTPUT}" "Unsupported Claude Code version" "claude:stable-empty"
PASS_COUNT=$((PASS_COUNT + 1))

run_expect_fail "claude:stable-fail" "/work/src/claude/install.sh" \
    VERSION="stable" STUB_CURL_MODE="fail"
assert_contains "${OUTPUT}" "Failed to resolve stable Claude Code version from storage.googleapis.com (exit status: 22)." "claude:stable-fail"
assert_not_contains "${OUTPUT}" "Unsupported Claude Code version" "claude:stable-fail"
PASS_COUNT=$((PASS_COUNT + 1))

run_expect_fail "claude:stable-html" "/work/src/claude/install.sh" \
    VERSION="stable" STUB_CURL_MODE="html"
assert_contains "${OUTPUT}" "Failed to resolve stable Claude Code version: upstream returned unexpected value '<html>proxy block</html>'." "claude:stable-html"
assert_not_contains "${OUTPUT}" "Unsupported Claude Code version" "claude:stable-html"
PASS_COUNT=$((PASS_COUNT + 1))

printf 'All %s version-resolution failure-mode checks passed.\n' "${PASS_COUNT}"
EOF
