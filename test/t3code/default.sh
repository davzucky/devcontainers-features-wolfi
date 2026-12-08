#!/bin/bash
set -e

source dev-container-features-test-lib

check "mise on PATH" mise --version
check "t3 uses mise shim" bash -c 'test "$(command -v t3)" = /usr/local/share/mise/shims/t3'
check "t3 installed" t3 --version
check "Node not installed" sh -c '! command -v node'
check "npm not installed" sh -c '! command -v npm'
check "native backend pinned" grep -q 't3 = "github:pingdotgg/t3code' /etc/mise/conf.d/t3code.toml
check "no build toolchain installed" bash -c '! command -v gcc && ! command -v make && ! command -v python3'
check "startup hook installed" test -x /usr/local/share/t3code-devpod-start.sh
check "startup hook is disabled by default" /usr/local/share/t3code-devpod-start.sh

SYSTEM_VERSION=$(t3 --version)
adduser -D t3-test
check "t3 available without root" su t3-test -s /bin/sh -c 't3 --version'
check "project version installs without Node" su t3-test -s /bin/sh -c '
    set -e
    cd "$HOME"
    mkdir project
    cd project
    printf "[tools]\nt3 = \"0.1.13\"\n" > mise.toml
    mise trust
    mise install t3
    [ "$(t3 --version)" = "t3 v0.1.13" ]
    case "$(mise which t3)" in "$HOME"/*) ;; *) exit 1 ;; esac
    ! command -v node
'
check "system default unchanged" test "$(t3 --version)" = "${SYSTEM_VERSION}"

reportResults
