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

- **+ Add…** adds an account, a password, a device or anything else: choose
  what it is and type its name. It can be changed later on the card of its
  block.
- **+** at the end of a line adds a block to that way. **+ way to sign in**
  and **+ way to recover** add a line. The picker offers what the graph has,
  and creates a new thing once you say what it is. A new thing that is not
  an account is held at the start.
- **×** on a block takes it out of that way; **×** at the end of a line
  takes the way out. The **on/off** switch next to it keeps the way on the card
  but leaves it out of the analysis, for a way you are thinking about or
  have given up. Another click counts it again.
- **Clicking a block** opens its card. There you can rename it (everywhere),
  set its kind and whether you hold it, describe it, and say where it comes
  from, such as a password kept in a password manager. The card also shows what it is
  used for and which attackers get it, and it can delete the thing
  everywhere. **Replace in this way…** puts another thing, existing or new,
  in its place in that one way; the note and the rest of the way stay. On an
  attacker's card, **Replace for this attacker…** does the same with what
  the attacker gets, from the things the graph has.
- **Devices** have cards below the accounts, with the ways to get what comes
  from them: the unlocked phone, its SIM card. **+ what you get from it** adds the rest. Anything else that no other
  card leads to has a card there too.
- **Attackers** have cards of their own: what they get, and what that gets
  them into.
- **Notes and descriptions:** click a note at the end of a line to change
  it, or **✎ note**, which shows when you point at a line, to add one.
  Enter saves, and so does clicking elsewhere; Escape does not. An empty
  note goes. The graph, each account, attacker and thing has a description:
  click it to edit it, or click the name and then **✎ description** to add
  one; there, Ctrl+Enter saves.
- **Undo** and **Redo**, or Ctrl+Z and Ctrl+Shift+Z.
- **Sizes:** drag the handle between the cards and the drawing to change
  their widths, and the one below them to change their height. The arrow keys
  move a handle too, and a double click resets it.

A thing that nothing uses any more, and that is no account or device, goes
(what was just added stays until something has used it). An
attacker left with nothing stays, but counts only once they get something.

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
        {"with": ["pwd_bank", "phone"], "note": "app on the phone"},
        {"with": ["mail"], "recovery": true},
        {"with": ["passport"], "recovery": true, "off": true}
      ]
    },
    {"name": "pwd_bank", "kind": "password", "held": true},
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

The new account or device comes after the others. Things the graph has already get
the new ways and keep their kind. Undo takes the whole addition back.
**New** starts with an empty graph.

Unlike the Java front end, the templates describe kinds of services, not
real ones. Real services change how they sign people in, and a template that
is out of date would give a wrong analysis.

## Styles and themes

The page is styled with Tailwind CSS, which `bundle.mjs` compiles into the
page: nothing is loaded from the network. The classes are in `src/index.html`
and, for what the scripts make, in `src/ui.js`. `src/style.css` holds the
colours, each with its light and its dark value (`light-dark()`, so the page
needs a browser from 2024 or later), and the styles of plain elements.

The page follows the system's light or dark theme; **Theme** at the top
chooses another. The choice is not kept, since the page stores nothing. In
the dark theme, `src/style.css` also changes the colours of the drawing, which
come from `../haskell/src/AccountGraphDot.hs`: a new colour there needs a line
here. **Save SVG** always saves the light colours.

## Building

Needs node, npm and Docker or Podman. The analysis is compiled in a
container (`Dockerfile`) with GHC's WebAssembly backend. The first build
downloads the compiler, which takes some minutes and about 2 GB; after that, a
build takes seconds. `CONTAINER=podman ./build.sh` chooses Podman when both
are there.

The GitHub workflow builds the page the same way, and keeps the image in the
cache of GitHub Actions.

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
| `src/layout.js`  | turns the drawing from left-to-right to bottom-to-top      |
| `src/app.js`     | the page; stops an analysis after 10 seconds              |
| `src/templates.js` | the templates of the Add form, and what they add (no DOM, tested in `test.mjs`) |
| `src/form.js`    | the Add form                                              |
| `src/ui.js`      | the Tailwind classes of what the scripts make             |
| `src/style.css`  | the colours of both themes, and plain elements            |
| `src/dom.js`     | a helper that makes DOM elements                          |
| `src/doc.js`     | the file, with its undo history                           |
| `src/graph.js`   | the graph: the JSON format, and the changes the blocks make (no DOM) |
| `src/blocks.js`  | the blocks: account and attacker cards                    |
| `src/resize.js`  | the handles that change the sizes of the panels           |
| `compile.sh`     | compiles the analysis; `build.sh` runs it in the container |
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
