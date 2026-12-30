#!/usr/bin/env sh
# Usage: compile.sh
#
# Compiles the analysis to build/aag-web.wasm. Runs in the
# container that build.sh starts (see Dockerfile).
set -eu
cd "$(dirname "$0")"

mkdir -p build/obj
wasm32-wasi-ghc -O -v0 -Wno-x-partial -i../haskell/src -ihs -outputdir build/obj -o build/aag-web.raw.wasm hs/Main.hs
wasm-opt -Oz --strip-debug build/aag-web.raw.wasm -o build/aag-web.wasm
