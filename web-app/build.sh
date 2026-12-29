#!/usr/bin/env sh
# Usage: build.sh
#
# Builds dist/aag.html, a single page that needs no server and no network.
# Needs node, npm and GHC's WebAssembly backend (see README.md). If
# wasm32-wasi-ghc is not on the PATH, it is taken from $GHC_WASM (default:
# ~/.ghc-wasm, where ghc-wasm-meta installs it).
set -eu
cd "$(dirname "$0")"

if ! command -v wasm32-wasi-ghc >/dev/null 2>&1; then
    env=${GHC_WASM:-$HOME/.ghc-wasm}/env
    if [ ! -f "$env" ]; then
        echo "build.sh: wasm32-wasi-ghc not found, see README.md" >&2
        exit 1
    fi
    . "$env"
fi

mkdir -p build/obj
wasm32-wasi-ghc -O -v0 -Wno-x-partial -i../haskell/src -ihs -outputdir build/obj -o build/aag-web.raw.wasm hs/Main.hs
wasm-opt -Oz --strip-debug build/aag-web.raw.wasm -o build/aag-web.wasm

[ -d node_modules ] || npm ci --no-fund --no-audit
node bundle.mjs
