# aag-web

A prototype of the analysis as a web page: build the graph from blocks on
the left, see the annotated drawing and the report as you go. The result is one file,
`dist/aag.html`. It needs no server and also works when opened from disk.

The page runs the Haskell modules in `../haskell/src` unchanged, compiled to
WebAssembly, and draws with Graphviz, also as WebAssembly. Nothing is
reimplemented in JavaScript.

A graph of somebody's accounts shows their weak points, so the page sends and
stores nothing. The browser enforces the first part: the page's Content
Security Policy allows no connections.

## Accounts

The left panel shows a card for each account. Each line on a card is a way
in, made of blocks joined by `&`: all of them are needed together, as at
the `&` junctions of the drawing. Below
these come the ways to recover. Each block is a thing such as a password,
a phone or another account. Its colour shows its kind, and a hand shows that
you hold it at the start. You work with clicks:

- **+** at the end of a line adds a block to that way. **+ way to sign in**
  and **+ way to recover** add a line. The picker offers what the graph has,
  and creates a new thing once you say what it is. A new thing that is not
  an account is held at the start.
- **×** on a block takes it out of that way; **×** at the end of a line
  takes the way out. **switch off**, next to it, keeps the way on the card
  but leaves it out of the analysis, for a way you are thinking about or
  have given up; **switch on** counts it again.
- **Clicking a block** opens its card. There you can rename it (everywhere),
  set its kind and whether you hold it, describe it, and say where it comes
  from, such as a password kept in a password manager. The card also shows what it is
  used for and which attackers get it, and it can delete the thing
  everywhere. **Replace in this way…** puts another thing, existing or new,
  in its place in that one way; the note and the rest of the way stay. On an
  attacker's card, **Replace for this attacker…** does the same with what
  the attacker gets, from the things the graph has.
- **Attackers** have cards of their own: what they get, and what that gets
  them into.
- **Notes and descriptions:** click a note at the end of a line to change
  it, or **✎ note**, which shows when you point at a line, to add one.
  Enter saves, and so does clicking elsewhere; Escape does not. An empty
  note goes. The graph, each account, attacker and thing has a description:
  click it, or **✎ description**, to edit it; there, Ctrl+Enter saves.
- **Undo** and **Redo**, or Ctrl+Z and Ctrl+Shift+Z.

A thing that nothing uses any more, and that is no account, goes, and an
attacker left with nothing goes too.

## The file

**Save** writes the graph as JSON (`src/graph.js` describes the format):

```json
{
  "format": 1,
  "description": "My accounts.",
  "things": [
    {
      "name": "bank",
      "kind": "account",
      "ways": [
        {"with": ["pwdBank", "phone"], "note": "app on the phone"},
        {"with": ["mail"], "recovery": true},
        {"with": ["passport"], "recovery": true, "off": true}
      ]
    },
    {"name": "pwdBank", "kind": "password", "held": true},
    {"name": "phone", "kind": "device", "held": true}
  ],
  "attackers": [{"name": "thief", "holds": ["phone"]}]
}
```

Nobody has to write it: the blocks are the editor, and the page has no
text editor. The analysis reads the same file (see `../haskell/README.md`
for the format). **Open** reads such a file; the examples are the ones in
`../haskell/examples`.

## Adding accounts and devices from a form

**+ From a template…** opens a form, which plays the part of the Java front
end's forms. It offers templates for a phone, a computer, an e-mail account,
a password manager, a bank and other accounts. Each template asks for the
ways in, the recovery and a few more things. The questions are the ones the
Java front end asked: where the password is kept, whether it is the same as
another one, whether an app stays signed in, and what transfers need. The
lists offer what the graph already has: its accounts, devices, phone numbers
and passwords. It builds the ways with the patterns of
`../haskell/README.md`.

The new account comes after the others. Things the graph has already get
the new ways and keep their kind. Undo takes the whole addition back.
**New** starts with an empty graph.

Unlike the Java front end, the templates describe kinds of services, not
real ones. Real services change how they sign people in, and a template that
is out of date would give a wrong analysis.

## Building

Needs node, npm and Docker or Podman. The analysis is compiled in a
container (`Dockerfile`) with GHC's WebAssembly backend. The first build
downloads the compiler, which takes some minutes and about 2 GB; after that, a
build takes seconds. `CONTAINER=podman ./build.sh` chooses Podman when both
are there.

Without a container: install the backend with
[ghc-wasm-meta](https://gitlab.haskell.org/haskell-wasm/ghc-wasm-meta)
into `~/.ghc-wasm` (or into `$PREFIX`; then set `GHC_WASM` to it).
`build.sh` uses it if it is there.

```sh
./build.sh        # writes dist/aag.html
node test.mjs     # tests the built analysis and the page's own code
```

## Files

| File             | Contents                                                  |
|------------------|-----------------------------------------------------------|
| `hs/Main.hs`     | WASI command: graph file on stdin, analysis as JSON on stdout |
| `src/analyse.js` | runs that command in the browser or in node               |
| `src/worker.js`  | analysis and drawing, in a Web Worker                     |
| `src/app.js`     | the page; stops an analysis after 10 seconds              |
| `src/templates.js` | the templates of the Add form, and what they add (no DOM, tested in `test.mjs`) |
| `src/form.js`    | the Add form                                              |
| `src/dom.js`     | a helper that makes DOM elements                          |
| `src/doc.js`     | the file, with its undo history                           |
| `src/graph.js`   | the graph: the JSON format, and the changes the blocks make (no DOM) |
| `src/blocks.js`  | the blocks: account and attacker cards                    |
| `compile.sh`     | compiles the analysis; run by `build.sh`, here or in the container |
| `Dockerfile`     | the container with the compiler                          |
| `bundle.mjs`     | packs everything into one HTML file                       |
| `licences/`      | the licences of the third-party code in the page          |

## Licences

`dist/aag.html` contains third-party code, and **Licences** on the page shows
its licences. `licences/index.json` lists them; the bundler puts the texts
into the page. Update it when a dependency or the version of GHC changes. To
see which libraries the analysis links, add `-optl-Wl,-Map=FILE` to the
`wasm32-wasi-ghc` line in `compile.sh`. GHC's runtime includes GMP, which is
under the LGPL: the sources of the page have to stay available with it.

## Publishing

`../.github/workflows/pages.yml` tests and builds the page on every push and
publishes the default branch on GitHub Pages, with `aag.html` as the front
page. In the repository's settings, **Pages > Source** must be **GitHub
Actions**. The first run installs GHC's WebAssembly backend, later ones take
it from the cache.
