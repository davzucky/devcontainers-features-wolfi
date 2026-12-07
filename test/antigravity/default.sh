#!/bin/bash
set -e

source dev-container-features-test-lib

check "mise on PATH" mise --version
check "agy installed" agy --version
check "antigravity alias installed" antigravity --version
check "agy CLI loads" agy --help
check "bash installed" bash --version
check "git installed" git --version
check "ripgrep installed" rg --version
check "no Node dependency" sh -c '! command -v node'

adduser -D antigravity-test
check "agy available without root" su antigravity-test -s /bin/sh -c 'agy --version && antigravity --version'
check "project version installs without root" su antigravity-test -s /bin/sh -c '
    set -e
    cd "$HOME"
    mkdir project
    cd project
    printf "[tools]\nantigravity-cli = \"1.5.24\"\n" > mise.toml
    mise trust
    mise install antigravity-cli
    [ "$(agy --version)" = "1.5.24" ]
    [ "$(antigravity --version)" = "1.5.24" ]
'

reportResults
