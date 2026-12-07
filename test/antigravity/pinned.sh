#!/bin/bash
set -e

source dev-container-features-test-lib

check "pinned agy version" sh -c '[ "$(agy --version)" = "1.5.24" ]'
check "pinned antigravity version" sh -c '[ "$(antigravity --version)" = "1.5.24" ]'
check "pinned mise default" sh -c '[ "$(mise current antigravity-cli)" = "1.5.24" ]'

reportResults
