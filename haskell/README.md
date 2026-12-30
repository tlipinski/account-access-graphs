# account-access-graphs

The Haskell module `AccountAccessGraphs` (`src/AccountAccessGraphs.hs`) analyses
account access graphs: access and lockout sets and bases, scoring schemes
(Sections 4–5 of the paper) and predicates (Section 6).

The module is kept byte-for-byte as it was shipped with the original Java
front end, which the web page has replaced (see `../MIGRATION.md`).
Do not edit it here; the tests document its behaviour as it is. Its
`lockoutBase` is wrong on graphs with cycles, so the report and the drawing
use `AccountGraphLockout` instead (see Lockout on cyclic graphs).

Graphs can be written in Haskell code or in JSON files (`AccountGraphFile`),
the files that the web page in `../web-app` saves.

## Graph files

```json
{
  "format": 1,
  "description": "An e-mail account and a bank account.",
  "things": [
    {"name": "mail", "kind": "account", "ways": [{"with": ["pwd_mail"]}]},
    {"name": "pwd_mail", "held": true},
    {
      "name": "bank",
      "kind": "account",
      "ways": [
        {"with": ["pwd_bank", "phone"], "note": "app on the phone"},
        {"with": ["mail"], "recovery": true},
        {"with": ["passport"], "recovery": true}
      ]
    },
    {"name": "pwd_bank", "held": true},
    {"name": "phone", "held": true},
    {"name": "passport", "held": true}
  ],
  "attackers": [{"name": "phisher", "holds": ["pwd_mail", "pwd_bank"]}]
}
```

(`examples/bank.json`, shortened.)

- `things` are the vertices, in this order. A name is any text without
  control characters; two things cannot share one.
- `ways` are the ways into a thing. A way gives access with **all** the
  things in `with` together, and the ways of a thing are alternatives. In
  the example, the bank is opened by pwd_bank **and** phone, **or** by mail,
  **or** by the passport.
- A way with `"recovery": true` is a recovery path: its edges are recovery
  edges (E_rec).
- Colours are not written in the file: each way is its own colour. The n-th
  way into a thing gets colour `"n"`.
- A way with `"off": true` stays in the file but not in the graph, for a way
  you are thinking about or have given up. It counts for no colour.
- `held`: V_init, the things you (or an attacker) start from.
- `kind` is `account` or what the thing is: `credential`, `password`, `sms`,
  `secret` (a weak secret such as security questions) or `device`. A thing
  without a kind but with ways in is an account. See Kinds.
- `attackers` get hold of what they list: credentials, or accounts they have
  taken over. The tools show what each attacker gets into, and where only
  recovery lets them in (see Attackers and backdoors).
- `description` and `note` are text for people.
- Fields that are empty or false may be left out. Any other field is an
  error, which catches typos.
- Errors name the file, and the line where the text is not JSON:
  `bank.json:7: expected ',' or ']' after a value in a list`. What is wrong
  in the graph comes with where it is, every mistake on a line of its own:
  `bank.json: things[2] (bank): ways[0]: with: expected a list`,
  `bank.json: bank: a way with "pwd_bnak", which is not a thing`.

Nobody has to write these files by hand: the web page builds them with
clicks. Vertices and colours are strings, so a file gives a
`Graph String String`.

### From Haskell

```haskell
import AccountAccessGraphs
import AccountGraphFile
import AccountGraphLockout

main = do
  ag <- loadAccountGraph "examples/bank.json"   -- throws on a parse error
  let g = agGraph ag
  print (accessBase g (V "bank") (initOrRoots ag))
  print (coldLockoutBase g (V "bank") (initOrRoots ag))
  print (coldRedundantRecovery g (initOrRoots ag) (agRecovery ag) (V "bank"))
```

- `readAccountGraphFile` returns `Either String AccountGraph` instead of
  throwing.
- `parseAccountGraph` parses a string.
- `buildAccountGraph` makes one from things and attackers in Haskell, with
  the checks of a file.
- `renderAccountGraph` writes an `AccountGraph` as a file, so a graph
  defined in code can be saved and opened in the web page. Colour names are
  not kept: each (target, colour) pair becomes one way.

An `AccountGraph` has three fields:

| Field        | Contents                                                |
|--------------|---------------------------------------------------------|
| `agGraph`    | the graph                                               |
| `agInit`     | `Just` the things held; `Nothing` (only in code): the vertices without incoming edges |
| `agRecovery` | the edges of recovery ways                              |
| `agAttackers`| the attackers: name and what they hold                  |
| `agKinds`    | every vertex with a kind other than account             |

## The report

The web page in `../web-app` runs these modules and shows the result.
`AccountGraphAnalysis` makes the report (`analyseAccounts`,
`analyseCredentials`, `analyseAttackers`). For every account, meaning every
vertex with incoming edges and without a kind (see Kinds), it gives:

- the access base, and which of its sets get in only through a recovery edge
  (of any account);
- the lockout base. It comes from `AccountGraphLockout`, so it is correct on
  graphs with cycles too;
- for accounts with recovery edges of their own, whether their recovery is
  redundant, meaning that removing it leaves the lockout base unchanged: it
  protects against no loss and only adds ways in;
- the attackers for whom recovery is a backdoor into the account;
- the other accounts that somebody who takes over this one gets into with
  nothing else, and which of them only through recovery. This does not ask
  how they took it over, so it also covers what the graph cannot show, such
  as a breach at the service (the Java front end's V_init = all vertices).

## The drawing

`renderAnalysedDot` (in `AccountGraphDot`) gives the graph with the analysis
as a Graphviz document, and `renderDot` the graph alone. The drawing shows:

- **V_init** as shaded, rounded boxes and all other vertices as plain boxes.
- **Alternatives:** each colour gets its own line colour, so the first,
  second, ... way into a thing are drawn in different colours.
- **"All of":** the sources of one way meet in a small **&**
  junction, which then has one arrow into the target. Separate arrows into a
  vertex are alternatives.
- **Recovery edges** as dashed lines.
- **Cycles:** edges that lie on a cycle are thick, so you can see where
  accounts depend on each other. An edge into an **&** junction is thick if
  its source is on a cycle with the target; the edge out of the junction is
  thick if any of its sources is. A thick dashed line is a recovery edge on a
  cycle.

With `renderAnalysedDot` the boxes also hold the analysis:

- **Accounts:** `access:` the access base without the sets that need
  recovery, which follow in red as `via recovery:`. Then `lockout:` the
  lockout base, and `recovery redundant` if it is. Accounts that cannot be
  reached from V_init say `no access from V_init` and show no lockout.
  `backdoor for:` names the attackers who get in only through recovery, and
  `X alone is enough` what the account asks for in vain (see below).
- **Credentials (V_init):** `opens alone:` the accounts this credential gets
  into by itself, and `loss locks out:` the accounts you lose if you lose
  only this credential.
- **Title:** the graph's name, and `thick lines: on a cycle` if the graph has
  cycles.

## Attackers and backdoors

An attacker of the file lists what they get hold of, for example
`{"name": "simswap", "holds": ["sim"]}` for someone who moves your number to
their SIM. For
every attacker, `analyseAttackers` (in `AccountGraphAnalysis`) reports:

- **gets into:** the accounts reachable from what they hold
  (`accessFrom`), without the ones they already hold;
- **only through recovery (backdoor):** those of them that they would not get
  into without the recovery edges of the graph (of any account);
- the recovery ways into those accounts that they can use without getting
  into the account first. These are the ways to look at. On a cycle where
  mail recovers by sim and mail2 by mail, which lets them into both
  accounts, the recovery of mail by mail2 is not listed, because they need
  mail to reach mail2.

`isBackdoorFor g erec held v` is the predicate. It is `hasBackdoor` from
Section 6 of the paper with a two-level attacker model in the style of
`pwdAttacker` (score 0 for what the attacker holds, 1 for the rest, combined
with `maxThenMin`). The tests check on every 3-vertex graph that both agree
when the attacker holds only vertices of V_init. Unlike `hasBackdoor` with
`maxThenMin`, it also accepts vertices outside V_init, and it does not throw
on accounts without access.

## Steps that add nothing

Some accounts ask for more than another account: transfers need the bank
login and a card, the bank needs its password and the mail. Make the step
an account of its own:

```json
{"name": "transfer", "kind": "account", "ways": [{"with": ["bank", "card"]}]}
```

If whoever gets into the bank also gets the card (say, its number is shown
in the bank), the card adds nothing. The report on transfer then says that
bank alone is enough.

`enoughAlone g vInit v` (in `AccountGraphAnalysis`) finds these. For every
vertex `u` that every way into `v` asks for, recovery ways included, it
compares the access bases of `u` and `v`. If they are equal, there is no way
into `u` that does not lead on into `v`, so the rest of those ways adds
nothing. This is the comparison of access bases from the paper, which the
Java front end ran on its `X_full` vertices (an account plus the extra
credentials for, say, transfers).

It also finds a second factor kept next to the password: when both
`pwd_shop` and `totp_shop` come from `vault`, the report on shop says that
`totp_shop` alone is enough. In `examples/manager.json` transfers need
the bank and an SMS code, but the SMS reset of the mail already leads into
the bank, so the SIM alone is enough.

## Kinds

Without kinds, every thing with ways in counts as an account. That includes
things that are only steps on the way in, such as a password stored in a
password manager or the codes of an authenticator app. A kind says what
such a thing is, and the reports leave it out of the accounts:

```json
{"name": "mail", "kind": "account", "ways": [{"with": ["pwd_mail", "totp_mail"]}]},
{"name": "totp_mail", "kind": "credential", "ways": [{"with": ["phone"]}], "description": "the authenticator app on the phone"},
{"name": "pwd_bank", "kind": "password", "ways": [{"with": ["vault"]}], "description": "stored in the password manager"}
```

Kinds also bring attackers, so a file needs no attackers of its own to be
checked against the attacker models of the paper:

| Kind         | Attacker      | Gets hold of        | In the paper          |
|--------------|---------------|---------------------|-----------------------|
| `password`   | `phisher`     | every password      | `pwdAttacker`         |
| `sms`        | `simswap`     | every `sms` vertex  | `simPortAttacker`     |
| `secret`     | `guesser`     | every secret        | `weakSecretsAttacker` |
| `device`     | `thief-NAME`  | the device NAME     | `deviceStealAttacker` |
| `credential` | (none)        |                     |                       |
| `password`, `sms`, `secret` | `remote` | all of these together | `attackerHierarchy`, score 0 or 1 |

`remote` is someone who needs nothing physical. They find what no single
attacker does: if mail opens with a password and a security key, but
recovers with the password and an SMS code, neither the phisher nor the SIM
swap gets in alone, and `remote` gets in through recovery. A graph with only
one of the three kinds has no `remote`, who would repeat its attacker. The
higher scores of `attackerHierarchy` (2: a device, 3: in person) have no
attacker of their own.

`deviceStealAttacker` steals every device at once; here every device has a
thief of its own, which shows what each loss costs. A device opens what its
edges say: give `totp_mail` a way with `phone` for an app on the phone. An
attacker of the file with the same name as one of these replaces it. `allAttackers` in
`AccountGraphAnalysis` lists them all.

`examples/manager.json` uses kinds: its accounts are vault, mail, bank and
transfer, and the SIM swap gets into all but the vault through recovery.

## Patterns

The Java front end asked questions in its forms and built the graph from the
answers. The web page has templates for the same questions; these are the
things and ways they make. `examples/phone.json` uses most of them.

| Situation | Things and ways |
|---|---|
| A password kept in a password manager | `pwd_bank` with a way from `vault` |
| The same password for two accounts | the same thing in both: `pwd_mail` in a way into mail and into shop |
| "Sign in with …" another account | a way into shop with `provider`, that account |
| Unlocking a device | `phone_unlocked` with the ways phone & pin and phone & finger; `phone` is the device you hold, of kind device |
| An app on the device | a way from the unlocked device: `totp` from `phone_unlocked` |
| SMS previews on the lock screen | `sim` with a way from `phone`: the locked phone shows the codes. Without previews: from `phone_unlocked` |
| An app that stays signed in (an open session) | a way into the account with `phone_unlocked` |
| An open session that gives only part of the account | a thing for that part, such as `mail` (reading the mail) with the ways `provider` and `phone_unlocked`; recovery by mail then needs only `mail` |
| A step beyond the login, such as transfers | `transfer` with the way bank & card (see "Steps that add nothing") |
| Two phones | a thing for each and for each number: `phone1`, `sim1`, `phone2`, `sim2` |
| Recovery codes on paper | a held thing, as a recovery way: `codes` |
| Security questions | a thing of kind secret, so that the guesser gets it |

Two things to keep in mind:

- An open session counts as a way in, for the lockout base too: with a way
  into mail with `phone_unlocked`, losing the provider password does not lock
  you out of the mail while the phone works. Switch the way off to see the
  lockout without the session.
- A thief who steals a device gets what its ways give from the locked
  device (`phone`), not from the unlocked one. Give `phone_unlocked` the
  kind device instead to add a thief who grabs the phone while it is
  unlocked.

In `examples/phone.json` the lock screen shows SMS previews. Whoever steals
the locked phone reads the codes, resets the provider account by SMS, and gets into the
mail, the bank and the shop. With the SIM from `phone_unlocked` instead, the
thief gets into nothing.

## Lockout on cyclic graphs

`AccountGraphLockout` computes lockout bases that are correct on graphs with
cycles. It asks whether an account can be rebuilt from a cold start, without
open sessions:

> Losing L (a subset of V_init) locks out v if v cannot be reached from
> V_init without L.

You get in exactly when you still hold every credential of some set of the
access base. So L locks out v exactly when it shares a credential with every
set of the access base. The lockout base is therefore the minimal sets that
do that (the minimal transversals of the access base). `accessBase` is
correct on cyclic graphs, so this lockout base is too.

| Function                | Contents                                           |
|-------------------------|----------------------------------------------------|
| `coldLockoutBase g v vInit` | the lockout base; `[[]]` if v has no access from V_init |
| `coldRedundantRecovery g vInit erec v` | like `redundantRecovery`, with this lockout base |
| `locksOut g vInit v l`  | does losing `l` lock out `v`?                      |
| `minimalTransversals`   | the minimal sets that meet every given set         |

How it compares with `lockoutBase` from the paper:

- On acyclic graphs with V_init = the vertices without incoming edges, both
  give the same result. The tests check this on every small graph.
- On cycles, `lockoutFrom` takes the least fixpoint, which never forces the
  accounts of a cycle out: they keep each other alive. Example: vault opens
  with master & totp_vault and recovers with master & codes, totp_vault comes
  from authenticator, and authenticator from vault. Losing
  `codes` leaves no way into the cycle, so `coldLockoutBase` lists `{codes}`
  next to `{master}`. `lockoutBase` lists only `{master}`.
- A vertex without incoming edges that is not in V_init counts as not held.
  `lockoutFrom` treats it as held.
- An account in V_init is lost only if it is in L itself, so `minLockout`
  (V_init = all vertices) has no counterpart.

## Running the tests

```sh
./run-tests.sh
```

This uses `cabal test` if cabal is installed. Otherwise it compiles the suite
with plain `ghc`, because the suite only needs `base` and `containers`, both
of which ship with GHC. A run takes about 20 seconds.

## What the tests cover

`test/Main.hs` contains:

- **Unit tests** for every exported function, on a small bank/e-mail example
  (`test/Fixtures.hs`) and hand-made graphs.
- **Exhaustive checks** that compare the base algorithms with the definitions
  they implement, on every graph of a given small size:
  - `accessBase` / `minAccessTo` against minimal sets of `accessTo` restricted
    to `V_init` (all 3-vertex 2-colour graphs, all acyclic 4-vertex 2-colour
    graphs, all 4-vertex 1-colour graphs)
  - `lockoutBase` against minimal sets of `lockout` (acyclic graphs)
  - the `*Id` variants, which the Java front end used, against the vertex versions
  - fixpoint laws for `accessFrom` and `lockoutFrom`
- **Lockout on cyclic graphs** (`test/LockoutTests.hs`): `coldLockoutBase`
  against the minimal subsets of V_init that `locksOut` accepts, for every
  V_init (all 3-vertex 2-colour graphs, all 4-vertex 1-colour graphs, all
  acyclic 4-vertex 2-colour graphs); agreement with `lockoutBase` on acyclic
  graphs; `minimalTransversals` against its definition; and a cycle that only
  recovery codes break.
- **Graphviz output tests** (`test/GraphDotTests.hs`): the exact output for
  a small graph, junctions, styles, escaping, and node and arrow counts for
  every 3-vertex graph; the analysis reports on the bank example, and the
  annotations of the annotated drawing.
- **Kinds** (`test/GraphFileTests.hs`, `test/GraphDotTests.hs`): kinds in
  files, accounts without the vertices with a kind, and the attackers that
  kinds bring.
- **Attackers** (`test/LockoutTests.hs`, `test/GraphDotTests.hs`):
  `isBackdoorFor` against `hasBackdoor` with a 0/1 attacker model for every
  attacker within every V_init (all 3-vertex 2-colour graphs, recovery = one
  colour); the attacker reports on the bank example and on cycles.
- **Steps that add nothing** (`test/GraphDotTests.hs`): `enoughAlone` on
  small cases (a step beyond the login, recovery, a cycle) and, for every
  vertex of every 3-vertex graph, against its meaning: it reports `u`
  exactly when every subset of V_init that gets `u` gets `v` too.
- **Graph file tests** (`test/GraphFileTests.hs`): the JSON parser and its
  errors, graphs from files (colours, recovery, ways that are off, kinds,
  attackers), an error message for each kind of mistake,
  `examples/bank.json` against the Haskell fixture, and a round trip
  through `renderAccountGraph` and back for every 3-vertex graph. The other
  tests write their graphs in Haskell (`test/Build.hs`).
- **Known issues**: tests marked `knownFailure`. They pass while the issue is
  present, and they turn into a failure (`XPASS`) if the behaviour changes.

`test/Harness.hs` is a minimal test runner written for this suite, so that it
has no dependencies beyond GHC.

## Known issues in the module

- **`lockoutBase` / `minLockout` / `lockoutBaseId` are wrong on cyclic graphs.**
  The results disagree with the module's own `lockout` / `lockoutFrom`
  definition, in both directions. Example 1: a→b (r), b→a (g), c→a (r). Here
  `minLockout g b` contains `{c}`, but losing c alone does not lock out b,
  because a can still be regained through b. Example 2: a→b (r), b→a (r),
  c→a (r). Here `{c}` does lock out b, but `minLockout` does not list it. When
  the algorithm computes lockout for v, it removes every edge into v's
  successor that has the same colour as v's outgoing edge. That is correct for
  access, where all vertices of a colour are needed, but not for lockout,
  where one is enough. On acyclic graphs the results are correct. The
  report and the drawing use `coldLockoutBase` instead (see Lockout on
  cyclic graphs).
- `accessBase` and `lockoutBase` can list the same set twice in a different
  order (for example `[a,b]` and `[b,a]`). Compare results as sets of sets;
  `assertSetOfSets` in the harness does this.
- Schemes whose `combine` is `minimum`, such as `sumThenMin` and `maxThenMin`,
  throw an exception when the base is empty, for example for a vertex that
  cannot be reached from `V_init`.
