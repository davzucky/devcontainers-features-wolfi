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
check "sans-serif font resolves via fontconfig" bash -c '
    FONT_PATH=$(fc-match --format="%{file}" sans-serif)
    test -n "${FONT_PATH}" && test -f "${FONT_PATH}"
'
check "browser runtime libraries installed" bash -c '
    for lib in \
        libasound.so.2 \
        libatk-1.0.so.0 \
        libatk-bridge-2.0.so.0 \
        libatspi.so.0 \
        libdbus-1.so.3 \
        libexpat.so.1 \
        libgbm.so.1 \
        libglib-2.0.so.0 \
        libnspr4.so \
        libnss3.so \
        libudev.so.1 \
        libX11.so.6 \
        libxcb.so.1 \
        libXcomposite.so.1 \
        libXdamage.so.1 \
        libXext.so.6 \
        libXfixes.so.3 \
        libxkbcommon.so.0 \
        libXrandr.so.2
    do
        test -e "/usr/lib/${lib}" || { echo "Missing ${lib}"; exit 1; }
    done
'
check "startup hook installed" test -x /usr/local/share/t3code-devpod-start.sh
check "startup hook is disabled by default" /usr/local/share/t3code-devpod-start.sh

SYSTEM_VERSION=$(t3 --version)
adduser -D t3-test
check "t3 available without root" su t3-test -s /bin/sh -c 't3 --version'
check "t3 browser setup reports no missing libraries or fonts" su t3-test -s /bin/sh -c '
    set -e
    OUTPUT=$(t3 browser setup --base-dir "$HOME/.t3-browser-check" 2>&1)
    echo "${OUTPUT}"
    ! printf "%s\n" "${OUTPUT}" | grep -Eq "T3'\''s browser is missing|T3'\''s browser needs fontconfig"
'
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
