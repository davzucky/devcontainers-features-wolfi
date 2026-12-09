#!/bin/bash
set -e

source dev-container-features-test-lib

check "auto-update disabled" sh -c '[ "${AGY_CLI_DISABLE_AUTO_UPDATE}" = "true" ]'
check "pinned agy version" sh -c '[ "$(agy --version)" = "1.5.24" ]'
check "pinned antigravity version" sh -c '[ "$(antigravity --version)" = "1.5.24" ]'
check "pinned mise default" sh -c '[ "$(mise current antigravity-cli)" = "1.5.24" ]'
check "antigravity-cli aqua backend pinned" grep -Fxq 'antigravity-cli = "aqua:google-antigravity/antigravity-cli"' /etc/mise/conf.d/antigravity.toml
check "agy aqua backend pinned" grep -Fxq 'agy = "aqua:google-antigravity/antigravity-cli"' /etc/mise/conf.d/antigravity.toml

reportResults
