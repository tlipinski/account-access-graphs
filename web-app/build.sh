#!/usr/bin/env sh
# Usage: build.sh
#
# Builds dist/aag.html, a single page that needs no server and no network.
# Needs node, npm and GHC's WebAssembly backend (see README.md). If
# wasm32-wasi-ghc is not on the PATH, it is taken from $GHC_WASM (default:
# ~/.ghc-wasm, where ghc-wasm-meta installs it), and if it is not there
# either, from a container: with $CONTAINER, or else docker or podman.
set -eu
cd "$(dirname "$0")"

compile_in_container() {
    engine=${CONTAINER:-}
    if [ -z "$engine" ]; then
        for e in docker podman; do
            if command -v "$e" >/dev/null 2>&1; then engine=$e; break; fi
        done
    fi
    if [ -z "$engine" ]; then
        echo "build.sh: found neither wasm32-wasi-ghc nor docker or podman, see README.md" >&2
        exit 1
    fi
    echo "Compiling with $engine (the first time, it downloads the compiler: some minutes)" >&2
    # built each time: without changes in Dockerfile this takes no time
    "$engine" build -t aag-ghc-wasm - < Dockerfile >&2
    mkdir -p build
    # through pipes and not a mounted folder, so that no file here ends up
    # owned by root
    tar -cf build/sources.tar -C .. haskell/src web-app/hs web-app/compile.sh
    "$engine" run --rm -i --network none aag-ghc-wasm < build/sources.tar > build/container.wasm
    mv build/container.wasm build/aag-web.wasm
    rm build/sources.tar
}

env=${GHC_WASM:-$HOME/.ghc-wasm}/env
if command -v wasm32-wasi-ghc >/dev/null 2>&1; then
    ./compile.sh
elif [ -f "$env" ]; then
    . "$env"
    ./compile.sh
else
    compile_in_container
fi

[ -d node_modules ] || npm ci --no-fund --no-audit
node bundle.mjs
