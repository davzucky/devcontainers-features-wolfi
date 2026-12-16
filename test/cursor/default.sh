#!/bin/bash

set -e

source dev-container-features-test-lib

check "agent installed" agent --version
check "cursor-agent installed" cursor-agent --version
check "mise resolves cursor-agent" mise which cursor-agent
check "agent follows cursor-agent" test "$(agent --version)" = "$(cursor-agent --version)"
check "no bundled Node shim" test ! -e /usr/local/share/mise/shims/node
check "cursor-agent filter_bins configured" grep -q 'filter_bins="cursor-agent,agent"' /etc/mise/conf.d/cursor.toml
check "cursor-agent version pinned in mise config" grep -Eq '^cursor-agent = "[a-zA-Z0-9.+-]+"$' /etc/mise/conf.d/cursor.toml
check "cursor-agent not pinned to latest" sh -c '! grep -q "^cursor-agent = \"latest\"" /etc/mise/conf.d/cursor.toml'

reportResults
