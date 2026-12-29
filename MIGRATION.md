# From the Java front end to the web page

This document records what happened to each feature of the original Java front
end when the tool moved to a single web page (`web-app/`): what was carried
over, what was left out, and why.

The Java code is not in this repository. The `*Id` functions in
`AccountAccessGraphs.hs` are left from it: only the Java front end used them.

## Summary

- The analysis runs on the original Haskell module, unchanged. New modules
  around it add a file format, reports, the drawing and a corrected lockout
  analysis.
- The questions the Java forms asked, the predicates and the attacker models
  have counterparts on the page, some in a different form.
- Left out on purpose: the editor for account types and scores, numeric
  scores, models saved on a server, and the import of Java model files.

## Why move

| | Java front end | Web page |
|---|---|---|
| Running it | NetBeans, JDK 1.8 and a Glassfish 5 server, plus GHC at run time | one HTML file, opened from disk |
| Analysis | generates a Haskell program for each request and compiles it | the Haskell code compiled once, to WebAssembly |
| Data | sent to a server and kept in its session and files | stays in the browser tab; the page's security policy allows no connections |
| Editing | long forms, a separate list for each edge, a full page load each time | blocks for each account, with the drawing and the report updated as you go |

The privacy point matters most: a graph of somebody's accounts is a map of
their weak points.

## What was carried over

### Building the graph

| Java front end | Web page |
|---|---|
| Forms for devices, e-mail, password managers, banks and other accounts | **From a template…** |
| Where a password is kept, shared passwords, single sign-on, an open session, SMS previews on a locked phone | questions in the templates |
| Extra credentials for a "full" account (`X_full`), such as for transfers | the transfers question for banks; for other accounts, an account of its own for the step |
| Custom edges and credentials, deleting nodes and edges | adding and removing blocks and ways |
| Edge colours picked by hand | gone: each way in is one line of blocks |
| Save, load and export a model | **Save** and **Open** with JSON files |

The page also has undo, notes, descriptions, renaming, and ways that can be
switched off without deleting them.

### Analysis

| Java front end | Web page |
|---|---|
| Access base, lockout base | "Ways in" and "Locked out after losing" for each account |
| Backdoor | "Only through recovery (a backdoor)", with the recovery ways used |
| Redundant recovery | a note on the account |
| Redundant full access credentials | "X alone is enough", for any account, not only `_full` ones |
| Initial vertices: only leaves, or all credentials | you mark what you hold on the blocks |
| Initial vertices: all vertices | "If someone takes over an account" |
| `pwdAttacker` | `phisher`: every password |
| `simPortAttacker` | `simswap`: every SMS number |
| `weakSecretsAttacker` | `guesser`: every weak secret |
| `deviceStealAttacker` | `thief-NAME`: one thief for each device |
| `attackerHierarchy`, levels 0 and 1 | `remote`: every password, SMS number and weak secret together |
| Running all scoring schemes at once | always: every attacker is in the report |

Three of these behave differently, on purpose:

- **Lockout.** The original algorithm gives wrong results on graphs with
  cycles, such as two mail accounts that recover each other. The page uses a
  corrected one. On graphs without cycles, with the vertices without incoming
  edges as the initial ones, the tests check that both agree.
- **Stolen devices.** Java's attacker took all devices at once. One thief for
  each device shows what each loss costs.
- **Your own attackers.** You name one and pick what they hold. In Java you
  could only change the scores behind the built-in ones.

Two of the counterparts need a word of explanation:

- `remote` finds what no single attacker does. If an account opens with a
  password and a security key, but recovers with the password and an SMS code,
  neither the phisher nor the SIM swap gets in alone. Together they do.
- The takeover report answers "what if this account falls, no matter how?",
  which covers causes the graph cannot show, such as a breach at the service.

## What was not carried over

| Java feature | Why not | Instead |
|---|---|---|
| Editor for account types, credential types and their scores | Too much for the people the page is meant for. It asked for scores and for a bracket syntax for credentials. | Fixed templates; everything else is built from blocks |
| Numeric scores (0 to 3) for each account | A list of who gets in, and how, says more than a number. | The attackers table. Levels 2 (a device) and 3 (in person) have no direct counterpart. |
| Models stored on the server | There is no server, and the page stores nothing. | JSON files |
| Import of models exported from Java | The format is different, and no such files are known to exist. | Rebuild the graph from templates |
| Ready-made account entries (`M_`, `Bank1_`, …) with long lists of credential combinations | Few of the combinations apply to any one account. | Templates with the common choices |
| Graph as a JPEG | Blurs when enlarged. | **Save SVG** |

The scoring schemes that Java defined but never offered (`sumThenMin`,
`setsOfMultisets`, `attributeTuples`) are not on the page either. They are
still in the Haskell module.

### Possible with blocks, but not in the templates

These need a few extra clicks. They were left out to keep the form short, and
can be added if they turn out to be common:

- an open session on more than one device
- recovery that needs two things together, such as e-mail and SMS
- a disk encryption password on a computer
- a thief who takes all devices at once (add an attacker who holds them)

## How it was checked

- The Haskell tests compare the algorithms with their definitions on every
  small graph of a given size. They include known failures that document the
  original lockout bug.
- The web tests run the compiled WebAssembly analysis and every kind of edit
  on the example graphs.
- The WebAssembly analysis gave the same results as a native GHC build on all
  the examples.
- The comparison with Java was made by reading its source. The Java front end
  was not run side by side with the page.
