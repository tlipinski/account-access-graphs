#!/usr/bin/env sh
# Usage: build.sh
#
# Builds dist/aag.html, a single page that needs no server and no network.
# Needs node, npm and docker or podman ($CONTAINER chooses one): the analysis
# is compiled in a container (see Dockerfile). With $IMAGE, that image is
# used and none is built; the GitHub workflow does so, to cache it.
set -eu
cd "$(dirname "$0")"

engine=${CONTAINER:-}
if [ -z "$engine" ]; then
    for e in docker podman; do
        if command -v "$e" >/dev/null 2>&1; then engine=$e; break; fi
    done
fi
if [ -z "$engine" ]; then
    echo "build.sh: needs docker or podman, see README.md" >&2
    exit 1
fi

image=${IMAGE:-}
if [ -z "$image" ]; then
    image=aag-ghc-wasm
    echo "Compiling with $engine (the first time, it downloads the compiler: some minutes)" >&2
    # built each time: without changes in Dockerfile this takes no time
    "$engine" build -t "$image" - < Dockerfile >&2
fi

mkdir -p build
# through pipes and not a mounted folder, so that no file here ends up
# owned by root
tar -cf build/sources.tar -C .. haskell/src web-app/hs web-app/compile.sh
"$engine" run --rm -i --network none "$image" < build/sources.tar > build/container.wasm
mv build/container.wasm build/aag-web.wasm
rm build/sources.tar

# again after a change of the dependencies
[ node_modules/.package-lock.json -nt package-lock.json ] || npm ci --no-fund --no-audit
node bundle.mjs
