# Account access graphs

A tool to see how your accounts depend on each other: what opens each
account, what an attacker gets into, and what locks you out.

**Open it: <https://tlipinski.github.io/account-access-graphs/>**

You build a graph of your accounts, passwords and devices from blocks on a
web page, which draws and analyses it as you go. It answers questions such
as:

- If someone steals my phone or takes over my number, what do they get into?
- If I lose my phone, can I still get into my mail?
- Which account has a recovery option that is weaker than its login?
- Does my second factor add anything, or does it come from the same place
  as the password?

[![The graph of the walkthrough below: a phone, a mail account, a bank and a shop](docs/my-accounts.svg)](docs/my-accounts.svg?raw=true)

## Privacy

A graph of your accounts shows their weak points, so the page sends and
stores nothing: everything runs in your browser tab, and the page's Content
Security Policy allows no connections. This also means that **your graph is
gone when you close the tab, unless you save it**.

- Never enter real passwords, PINs or codes. The graph needs only names,
  such as `pwd_bank`.
- The saved file is not encrypted. Keep it somewhere safe.
- The page is a single file, which also works from disk without a network:
  save it from the browser as "HTML only".

## The idea

| Term | Meaning |
|---|---|
| **Thing** | Anything that matters for getting in: an account, a password, a phone, a SIM card, a fingerprint |
| **Way** | One way into a thing. It needs **all** of its blocks together, such as password `&` SMS code. Several ways into one thing are alternatives: any **one** is enough |
| **Recovery** | A way for when you cannot sign in, such as a reset link. An attacker can use it too |
| **Held** | What you have at the start, marked with a hand: what is in your head, your pocket or your drawer. Everything else has to be reached from there |
| **Attacker** | Someone who gets hold of certain things. The analysis shows what those lead to |

## Walkthrough: your first graph

This takes four templates and builds the graph in the picture above. The
pictures show each step, with rings around what to click. Click a picture to
see it larger.

### 1. Start with an empty graph

The page opens with an example, `personal`. Click **New** (1) to replace it
with an empty graph, then **+ From a template…** (2).

[![The top of the page: 1 marks New, 2 marks From a template](docs/walkthrough/1-new.webp)](docs/walkthrough/1-new.webp?raw=true)

### 2. Add your phone

Start with your devices, since the accounts refer to them. Choose **Phone**
(1) and keep the answers: it unlocks with a PIN or a fingerprint, has your SIM
card, and shows SMS previews on the lock screen. Click **Add to the graph**
(2).

<a href="docs/walkthrough/2-phone-form.webp?raw=true"><img src="docs/walkthrough/2-phone-form.webp" width="400" alt="The form with Phone chosen: PIN, Fingerprint, SIM card and SMS previews are ticked; 1 marks the list, 2 marks Add to the graph"></a>

The blocks are on the left and the drawing is on the right. Arrows that meet
in an `&` are needed together: the phone unlocks with the phone and the PIN,
or with the phone and a finger. The SMS previews make the arrow from `phone` to
`sim`. The card of `phone` has the same ways as lines of blocks: change them
there.

[![The page after this step: the card of phone on the left, with the ways to get phone_unlocked and sim; on the right a drawing of phone, finger, pin_phone, sim and phone_unlocked](docs/walkthrough/2-phone.webp)](docs/walkthrough/2-phone.webp?raw=true)

### 3. Add your e-mail account

Click **+ From a template…** again and choose **E-mail**. By default it opens
with a password and a code from an authenticator app on the phone, and
recovers with an SMS code or with backup codes on paper.

<table>
<tr><th>The form</th><th>The new card</th></tr>
<tr>
<td valign="top"><a href="docs/walkthrough/3-mail-form.webp?raw=true"><img src="docs/walkthrough/3-mail-form.webp" width="400" alt="The form with E-mail chosen: password and authenticator app, recovery by SMS and with backup codes"></a></td>
<td valign="top"><a href="docs/walkthrough/3-mail-card.webp?raw=true"><img src="docs/walkthrough/3-mail-card.webp" width="420" alt="The card of mail: sign in with pwd_mail and totp_mail; recovery with sim or with codes_mail"></a></td>
</tr>
</table>

Each line on the card is one way in, and a hand marks what you hold. The card
already warns that the recovery is a backdoor. In the drawing, dashed arrows
are recovery:

[![The drawing with mail added: a dashed arrow leads from sim straight to mail, past the login](docs/walkthrough/3-mail-drawing.webp)](docs/walkthrough/3-mail-drawing.webp?raw=true)

### 4. Add your bank

Choose **Bank**: password and SMS code, and recovery with an identity document.

<table>
<tr><th>The form</th><th>The new card</th></tr>
<tr>
<td valign="top"><a href="docs/walkthrough/4-bank-form.webp?raw=true"><img src="docs/walkthrough/4-bank-form.webp" width="400" alt="The form with Bank chosen: password and SMS code, recovery with an identity document"></a></td>
<td valign="top"><a href="docs/walkthrough/4-bank-card.webp?raw=true"><img src="docs/walkthrough/4-bank-card.webp" width="420" alt="The card of bank: sign in with pwd_bank and sim; recovery with id"></a></td>
</tr>
</table>

[![The drawing with bank added, which uses the same sim as mail](docs/walkthrough/4-bank-drawing.webp)](docs/walkthrough/4-bank-drawing.webp?raw=true)

### 5. Add a shop

Choose **Other account**, which is called `shop`: password, and recovery with
a link sent to `mail`.

<table>
<tr><th>The form</th><th>The new card</th></tr>
<tr>
<td valign="top"><a href="docs/walkthrough/5-other-form.webp?raw=true"><img src="docs/walkthrough/5-other-form.webp" width="400" alt="The form with Other account chosen: password, recovery with a reset link to mail"></a></td>
<td valign="top"><a href="docs/walkthrough/5-other-card.webp?raw=true"><img src="docs/walkthrough/5-other-card.webp" width="420" alt="The card of shop: sign in with pwd_shop; recovery with mail"></a></td>
</tr>
</table>

The graph is complete:

[![The finished drawing: phone, mail, bank and shop](docs/my-accounts.svg)](docs/my-accounts.svg?raw=true)

### 6. Read the result

Below the drawing, the **Attackers** table shows who gets into what:

[![The Attackers table: simswap and thief-phone get into mail and shop, only through recovery](docs/walkthrough/6-attackers.webp)](docs/walkthrough/6-attackers.webp?raw=true)

`thief-phone` gets into `mail` and `shop`, both only through recovery. The
thief needs neither your PIN nor your password: the locked phone shows the SMS
code that resets the mail, and the mail resets the shop. `simswap`, who takes
over your number, gets into the same two. The mail's two-factor login does not
help, because its recovery goes around it.

### 7. Try a fix

Each line has an **on/off** switch at its right end. On the `mail` card, click
the one on the recovery line with `sim`:

<a href="docs/walkthrough/7-switch-off.webp?raw=true"><img src="docs/walkthrough/7-switch-off.webp" width="520" alt="The card of mail with a ring around the switch on the line with sim"></a>

The line stays on the card, but no longer counts:

<a href="docs/walkthrough/7-switched-off.webp?raw=true"><img src="docs/walkthrough/7-switched-off.webp" width="520" alt="The card of mail with the line with sim greyed out and its switch off"></a>

`thief-phone` and `simswap` now get into nothing:

[![The Attackers table after the fix: thief-phone and simswap get into nothing](docs/walkthrough/8-attackers-after.webp)](docs/walkthrough/8-attackers-after.webp?raw=true)

Then check the price in the **Accounts** table: `mail` is now locked out after
losing `codes_mail + phone`, where before you would also have had to lose the
SIM. Whether that is a good trade is up to you; the switch or **Undo**
takes it back.

### 8. Save it

Click **Save** at the top. It downloads the graph as a JSON file, which
**Open…** reads the next time.

## Building the graph

### From a template

**+ From a template…** offers a phone, a computer, an e-mail account, a
password manager, a bank and other accounts. The lists in the form contain
what the graph already has, so a good order is:

1. devices,
2. the password manager and e-mail accounts,
3. everything else.

Besides the ways in and the recovery, the form asks where the password is
kept, whether it is the same as another one, whether the app stays signed in
on a device, and, for a bank, what transfers need. The templates describe
kinds of services, not real ones: check in your account's security settings
which ways in and which recovery options it really has.

### With blocks

Each account has a card, with its ways to sign in and its ways to recover. A
device has one too, with the ways to get what comes from it, such as the
unlocked phone and the SIM card.

| To | Do this |
|---|---|
| Add an account, a password, a device or anything else | **+ Add…**, choose what it is and type its name. |
| Say what unlocks a device | **+ what unlocks it** on its card |
| Add what a device gives, such as its SIM card | **+ what you get from it** on its card |
| Add a way in | **+ way to sign in** or **+ way to recover** on its card |
| Require one more thing in a way | **+** at the end of the line |
| Use something new | Type its name in the picker, then click what it is. It counts as held, unless it is an account |
| Take a thing out of a way | **×** on the block |
| Use another thing in its place, in this way only | Click its block, **Replace in this way…** |
| Remove a way | **×** at the end of the line |
| Leave a way out of the analysis, but keep it | The **on/off** switch at the end of the line |
| Rename a thing everywhere | Click its block, type the name, press Enter |
| Change what it is, or whether you hold it | Click its block |
| Say where it comes from | Click its block, **+ where it comes from**; on a device's card, **+ way to get …** |
| Delete it everywhere | Click its block, **Delete … everywhere** |
| Write a note on a way | **✎ note** (point at the line) |
| Describe an account, a thing or an attacker | Click its name, **✎ description** |
| Undo, redo | The buttons, or Ctrl+Z and Ctrl+Shift+Z |

A thing that nothing uses any more disappears, unless it is an account or a
device. What you have just added stays until something has used it.

### What kind of thing is it?

The kind sets the colour of a block and decides which attackers get it. These
attackers are there without you adding them:

| Kind | Use it for | Who gets it |
|---|---|---|
| password | Passwords | `phisher`: every password |
| SMS | A SIM card or phone number that receives codes | `simswap`: every number |
| secret | Something that can be guessed: a PIN, security questions | `guesser`: every secret |
| device | A phone, a computer, a security key, a card | `thief-NAME`: that one device |
| other credential | Backup codes, authenticator codes, a fingerprint | nobody |

`remote` gets all passwords, numbers and secrets together. It appears when
the graph has at least two of these kinds.

For any other case, such as someone who watches you type the PIN and then
takes the phone, click **+ Attacker** and choose what they get. Click the
attacker's name to rename it.

### Common situations

| Situation | How to model it |
|---|---|
| A password kept in a password manager | The password comes from the manager's account, and is **not** held |
| The same password for two accounts | Use the same block in both |
| "Sign in with …" another account | A way in with that account's block |
| An authenticator app on the phone | The code comes from the unlocked phone |
| An app that stays signed in | A way in with the unlocked phone alone |
| SMS previews on the lock screen | The SIM also comes from the locked phone (`phone`). Without previews: from `phone_unlocked` |
| Transfers that need more than the login | An account of its own, such as `bank_transfer`, with a way that needs `bank` and the extra step |

The most common mistake is to mark something as held that you only get from
somewhere else. If a password is only in your password manager, untick **You
hold it at the start**; otherwise the analysis assumes that you still know it
when you have lost the manager.

## Reading the results

### The drawing

- **Shaded, rounded boxes** are things you hold; plain boxes are reached from
  them.
- **Separate arrows** into a box are alternatives, each with its own colour.
  Lines that meet in an **&** are needed together.
- **Dashed lines** are recovery.
- **Thick lines** lie on a cycle: accounts that lead back to each other, such
  as two mail accounts that recover each other.

Untick **Analysis in the drawing** to see the graph alone. The two icons next
to it lay the drawing out from bottom to top or from left to right. Ctrl +
wheel zooms, dragging moves the drawing, **Fit** shows all of it, and **Save
SVG** saves it as a picture.

In the boxes, each `{…}` is one set of things that is needed together:

| Text | Meaning |
|---|---|
| `access:` | The smallest sets of held things that open the account |
| `via recovery:` | The sets that work only by using recovery somewhere on the way |
| `lockout:` | Lose everything in one of these sets, and you cannot get in |
| `opens alone:` | What somebody with only this thing gets into |
| `loss locks out:` | What you lose if you lose only this thing |
| `backdoor for:` | Attackers who get in only because of recovery |
| `X alone is enough` | Whoever gets X also gets the rest, so the other steps add nothing |
| `recovery redundant` | The recovery adds ways in, but protects you from no loss |
| `no access from V_init` | Nothing that you hold leads into this account. A way is missing, or something is not marked as held |

Only the smallest sets are listed. In the walkthrough, `mail` says `access:
only via recovery`, although it has a login: that login needs the phone,
and the phone alone is already enough through recovery.

### The tables

- **Attackers:** what each one gets into, what of it only through recovery,
  and which recovery ways they use. Start here.
- **What each thing you hold does alone:** the single things that open
  accounts by themselves, and those whose loss locks you out.
- **If someone takes over an account:** where they can go from there, for
  example after a breach at the service.
- **Accounts:** all ways in and all lockouts for each account.

### What to do about it

| You see | Consider |
|---|---|
| An attacker gets in only through recovery | Turn that recovery option off, or replace it with a stronger one such as backup codes on paper |
| Losing one thing locks you out | Add a second, independent way: backup codes, a second security key |
| One thing alone opens many accounts | Protect it best, or separate the accounts from it |
| `X alone is enough` | Move the second factor somewhere that X does not lead to |
| `recovery redundant` | Remove that recovery: it only helps attackers |

Fixing one often costs the other, since every further way in is also a way
for an attacker. Switch ways off and on to compare before you change anything
in the real accounts.

## Limits

- The result is as good as the graph. The page knows nothing about real
  services, and a recovery option you forgot is a hole it cannot show.
- It says what is possible, not how likely it is.
- The number of combinations can grow very fast. The page stops an analysis
  after 10 seconds; switching some ways off helps.

## Examples

Choose one under **Example** at the top of the page:

| Example | Shows |
|---|---|
| `personal` | Two mail accounts that recover each other, and what depends on them |
| `manager` | A password manager, an authenticator app, and transfers whose second step adds nothing |
| `phone` | The lock screen, open sessions, signing in with another account, a reused password |
| `bank` | The smallest one: a mail account and a bank |

## In this repository

- [`web-app/`](web-app/README.md): the page, and how to build it
- [`haskell/`](haskell/README.md): the analysis in detail, the file format
  and the example graphs
- [`MIGRATION.md`](MIGRATION.md): how the page replaced the original Java
  front end

To build and test the page you need node, npm and Docker or Podman
(see [`web-app/README.md`](web-app/README.md)):

```sh
web-app/build.sh        # writes web-app/dist/aag.html
node web-app/test.mjs
haskell/run-tests.sh    # tests the analysis; needs only GHC
```

After a change to the page, `node docs/walkthrough.mjs` makes the pictures of
the walkthrough again and checks what it says about the result. It needs
Chromium.

## Origin and licence

The method comes from the paper
["User Account Access Graphs"](https://doi.org/10.1145/3319535.3354193) by
Sven Hammann, Saša Radomirović, Ralf Sasse and David Basin (ACM CCS 2019).
The analysis is built on
[their Haskell code](https://infsec.ethz.ch/research/software/account_access_graphs.html),
which they published together with a Java front end that the web page here
replaces.

Licensed under the Apache License 2.0, see [`LICENSE`](LICENSE).
