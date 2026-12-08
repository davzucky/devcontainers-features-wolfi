#!/bin/bash
set -e

source dev-container-features-test-lib

check "mise on PATH" mise --version

check "pi command exists" command -v pi
check "pi version works" pi --version
check "Node not installed" sh -c '! command -v node'
check "npm not installed" sh -c '! command -v npm'
check "native backend pinned" grep -q 'pi = "aqua:earendil-works/pi"' /etc/mise/conf.d/pi.toml
check "copy hook installed" test -f /usr/local/share/pi-agent-copy.sh
check "copy all flag missing" test ! -f /usr/local/share/pi-copyall.flag
check "settings flag missing" test ! -f /usr/local/share/pi-copysettings.flag
check "auth flag missing" test ! -f /usr/local/share/pi-copyauth.flag
check "models flag missing" test ! -f /usr/local/share/pi-copymodels.flag
check "keybindings flag missing" test ! -f /usr/local/share/pi-copykeybindings.flag
check "instructions flag missing" test ! -f /usr/local/share/pi-copyinstructions.flag
check "prompts flag missing" test ! -f /usr/local/share/pi-copyprompts.flag
check "skills flag missing" test ! -f /usr/local/share/pi-copyskills.flag
check "extensions flag missing" test ! -f /usr/local/share/pi-copyextensions.flag
check "themes flag missing" test ! -f /usr/local/share/pi-copythemes.flag

SYSTEM_VERSION=$(pi --version)
adduser -D pi-test
check "pi available without root" su pi-test -s /bin/sh -c 'pi --version'
check "project version installs without Node" su pi-test -s /bin/sh -c '
    set -e
    cd "$HOME"
    mkdir project
    cd project
    printf "[tools]\npi = \"1.7.0\"\n" > mise.toml
    mise trust
    mise install pi
    [ "$(pi --version)" = "1.7.0" ]
    case "$(mise which pi)" in "$HOME"/*) ;; *) exit 1 ;; esac
    ! command -v node
'
check "system default unchanged" test "$(pi --version)" = "${SYSTEM_VERSION}"

reportResults
