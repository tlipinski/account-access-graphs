# GHC's WebAssembly backend, for build.sh. The image holds only the
# compiler: it reads the sources as a tar file on stdin and writes the
# compiled analysis to stdout.
FROM ubuntu:24.04

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl file gcc jq libc6-dev libgmp10 libnuma1 libtinfo6 make unzip xz-utils zstd \
 && rm -rf /var/lib/apt/lists/*

# The version: a commit of https://github.com/haskell-wasm/ghc-wasm-meta and
# one of its flavours. After changing it, check licences/ (see README.md).
ARG GHC_WASM_META=f82e579926cf0933eeaa094787b6a7a6cfc3c369
ARG FLAVOUR=9.14

# What compiling this program does not need goes in the same step, so that
# it takes no room in the image: documentation, libraries for profiling and
# dynamic linking, node, wasmtime and cabal.
RUN set -eu; \
    mkdir /tmp/meta; cd /tmp/meta; \
    curl -fsSL --retry 5 -o meta.tar.gz "https://github.com/haskell-wasm/ghc-wasm-meta/archive/$GHC_WASM_META.tar.gz"; \
    tar xzf meta.tar.gz --strip-components=1; \
    PREFIX=/opt/ghc-wasm FLAVOUR="$FLAVOUR" ./setup.sh; \
    cd /opt/ghc-wasm; \
    rm -rf nodejs wasmtime cabal .cabal wasm32-wasi-ghc/doc /tmp/meta /root/.npm; \
    find wasm32-wasi-ghc \( -name '*.p_hi' -o -name '*.p_dyn_hi' -o -name '*.dyn_hi' -o -name '*_p.a' -o -name '*.so' \) -delete

ENV LANG=C.UTF-8
WORKDIR /src
CMD ["sh", "-euc", ". /opt/ghc-wasm/env; tar xf - --no-same-owner; web-app/compile.sh >&2; cat web-app/build/aag-web.wasm"]
