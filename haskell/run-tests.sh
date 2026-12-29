#!/usr/bin/env sh
# Run the test suite: with cabal if it is installed, otherwise with plain GHC
# (the suite needs only the base and containers packages that ship with GHC).
set -eu
cd "$(dirname "$0")"

if command -v cabal >/dev/null 2>&1; then
    exec cabal test --test-show-details=direct
fi

mkdir -p dist-ghc
ghc -O -isrc -itest -outputdir dist-ghc -o dist-ghc/spec test/Main.hs
exec dist-ghc/spec
