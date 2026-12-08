# RoundTab 🍺

**The tab that settles itself.** One shared bill for a table, a flat, a trip or a project — written down on chain, split exactly, and settled with the fewest possible transfers.

RoundTab is a Gno realm: it keeps a shared ledger for a group, works out what each person's net position is, and prints the shortest reasonable list of "who pays whom". It never holds anyone's money — it is the receipt book, not the wallet.

- **Live on the Gno.land testnet (Onyx, `onyx-1`)**: <https://onyx.testnets.gno.land/r/g1ee9w3lnl2z5lqgg2tmyr95x5a4q6dhq8dd96hs/roundtab/v3>
- **A real tab with four members**: <https://onyx.testnets.gno.land/r/g1ee9w3lnl2z5lqgg2tmyr95x5a4q6dhq8dd96hs/roundtab/v3:tab/1>
- **Receipt audit of that tab**: <https://onyx.testnets.gno.land/r/g1ee9w3lnl2z5lqgg2tmyr95x5a4q6dhq8dd96hs/roundtab/v3:tab/1/ledger>
- **Demo video (1m 28s)**: <https://youtu.be/4pKKD5gTWRg>

![Home](screenshots/01-home.png)

## What it does

A group of people who keep paying for each other — dinner, taxi, snacks, a bottle — end up with a pile of little bills and no idea who owes what. RoundTab turns that pile into one line per person:

1. **Open a tab.** Anyone creates it with a name and a currency label; the creator becomes the owner and the first member. Others join with a display name.
2. **Write down every bill.** `AddExpense(payer, participants, amount, note)` splits the amount evenly across the participants, with the rounding leftovers distributed one unit at a time so the shares always add up to the bill exactly. Any member can record a bill for any payer — the person holding the receipt usually types it in.
3. **Read the plan.** The realm computes each member's net position (`paid − share − settled out + settled in`, which always sums to zero) and prints the transfers that bring everyone to zero. It pairs the largest debtor with the largest creditor each round, so a table of *n* people never needs more than *n−1* transfers, instead of up to *n(n−1)/2* if every debtor paid every creditor.
4. **Settle for real.** The payer records `ProposeSettlement(receiver, amount)`; the receiver's `ConfirmSettlement(id)` is the only call that moves the ledger. Nobody can clear their own debt by claiming to have paid, and nobody can mark a payment received that they did not receive.
5. **Close it.** When every net is zero and nothing is pending, the owner calls `CloseTab` and the tab is archived with its receipts.

Every state change also appends a line to a **SHA-256 hash chain**. The ledger page re-computes the whole chain on chain and shows whether the history is intact: a single edited number changes every hash after it.

![Tab](screenshots/02-tab.png)

## Why this belongs on chain

The interesting part of splitting a bill is not the arithmetic — a spreadsheet does that. It is that **nobody is the trusted bookkeeper**. The person who paid the biggest bill ends up holding the spreadsheet, and the others have to take their word for what was written down and what was already paid back.

RoundTab moves the book to a place no member controls:

- **The bill is a public line, written once.** Anyone at the table can check what was recorded, by whom, and when.
- **Payments are two-sided.** A settlement needs the payer's claim and the receiver's confirmation, which is the on-chain version of handing over cash and getting a nod.
- **The history is tamper-evident.** The hash chain makes rewriting the past detectable by anyone, at any time, without trusting the realm's author.
- **The plan is deterministic.** Same state, same "who pays whom" — so two people looking at the tab never argue about what the app suggested.

## How it is built

```
types.gno    state: Tab, Member, Expense, Settlement, Entry, keeper stats + small helpers
tab.gno      CreateTab, JoinTab, AddExpense, CloseTab, participant parsing
settle.gno   ProposeSettlement, ConfirmSettlement, CancelSettlement, SettlePlan (greedy netting)
ledger.gno   appendEntry, hashEntry, VerifyLedger, HeadHash
render.gno   Render(): the gnoweb pages (home / tab / receipt audit)
*_test.gno   26 tests, all passing
```

**State model.** A `Tab` holds its members, expenses, settlements and receipt entries in slices; amounts are `int64` in the currency's smallest unit. Each `Member` carries `Net`, the single number that decides who pays whom. The invariant the whole realm rests on:

> the sum of every member's `Net` on a tab is always exactly zero.

Every mutation maintains it: a bill adds `amount` to the payer and subtracts each participant's share; a confirmed settlement adds to the payer and subtracts from the receiver. The tests check it after mixed bills with different participant sets.

**Netting.** `SettlePlan` is the classic greedy maximum-flow-to-zero: repeatedly take the largest debtor and the largest creditor, transfer the smaller of the two amounts, and repeat. It is not the theoretical minimum transfer count (that problem is NP-hard), and the code says so — what it guarantees is a plan with at most *n−1* transfers, no negative transfers, and every net at zero. The rendering compares the plan against the naive debtor×creditor list and only mentions the saving when there is one.

**Two-step settlement.** `Settlement.Status` is `pending → confirmed` (or `canceled`). Only `pending` settlements can be confirmed or canceled; confirming moves the ledger and appends a receipt line. The rules:
- Only the payer can propose, only the receiver can confirm, either side can cancel.
- A payer cannot propose more than they currently owe (`Net`), and cannot pay someone who is not owed anything — otherwise a payment would silently turn the receiver into a debtor.
- A second pending payment to the same person is refused, so a tab cannot collect a queue of ghost payments.

**Hash-chained receipts.** `Entry.Hash = SHA-256("roundtab/v1|tabID|seq|kind|refID|actor|from|amount|detail|note|time|prevHash")`. `VerifyLedger` walks the entries, checks sequence numbers, links and hashes, and returns the first broken line. The audit page shows the full chain with previous hashes.

**Rendering.** `Render(path)` serves `""`, `tab/<id>` and `tab/<id>/ledger` as markdown, which gnoweb turns into pages. Every tab page includes the copy-paste `gnokey` command for the next thing a member can do, with addresses filled in. User-supplied text is escaped before it enters a table cell.

## Run the tests

```sh
gno test . -v
```

All 26 tests pass:

```
--- PASS: TestCreateTab                --- PASS: TestProposeAndConfirm
--- PASS: TestCreateTabValidation      --- PASS: TestPayOnlyACreditor
--- PASS: TestJoinTab                  --- PASS: TestOverpayRejected
--- PASS: TestAddExpenseSplitsEvenly    --- PASS: TestCancelSettlement
--- PASS: TestAddExpenseSubset         --- PASS: TestSettlePlan
--- PASS: TestAddExpenseRules          --- PASS: TestFullFlowClosesTab
--- PASS: TestNetsAlwaysSumToZero      --- PASS: TestLedgerChain
--- PASS: TestCloseTabRequiresSquare    --- PASS: TestLedgerDetectsTampering
--- PASS: TestSplitEvenAndFormat       --- PASS: TestLedgerEmptyTab
--- PASS: TestParseAddr                --- PASS: TestRenderHome
--- PASS: TestRenderTab                --- PASS: TestRenderPendingSettlement
--- PASS: TestRenderLedgerPage         --- PASS: TestRenderUnknown
--- PASS: TestRenderEscapesTableCells
ok      .       2.3s
```

The tests cover: even splitting and remainder distribution, participant subsets and duplicates, every rejection path (empty names, bad addresses, non-members, zero/negative/oversized amounts, long notes), the zero-sum invariant under mixed bills, member-only proposal rules, payer/receiver authorization on confirmation, overpayment and duplicate-pending refusals, cancel behavior, plan correctness (applying the plan zeroes every net, no transfer exceeds the debtor's debt, at most *n−1* transfers), closing rules, chain verification, tamper detection at the first and at a later line, and the rendered pages.

## Deploy your own copy

Deploying to a shared network costs gas and a storage deposit, both in `ugnot`. Get test tokens from <https://faucet.gno.land> (Onyx), then:

```sh
gnokey maketx addpkg \
  -pkgpath gno.land/r/<your-address>/roundtab \
  -pkgdir . \
  -gas-fee 100000ugnot -gas-wanted 48000000 \
  -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 \
  -broadcast <your-key>
```

Use `-simulate skip` on `maketx call` if your `gnokey` build's simulation trips on a freshly deployed package (a quirk of simulation, not of the realm).

**Note on Gno 1.8 and later:** a public realm cannot be redeployed once it exists (`package already exists`). Deploy under a versioned path (`.../roundtab/v1`, `.../roundtab/v2`, …) and get the code right before you deploy; on-chain code is immutable by design.

`scripts/demo_testnet.sh` replays the four-person demo tab from scratch against the testnet.

## Interacting with the live realm

```sh
RPC=https://rpc.onyx.testnets.gno.land:443
PKG=gno.land/r/g1ee9w3lnl2z5lqgg2tmyr95x5a4q6dhq8dd96hs/roundtab/v3

# open a tab
gnokey maketx call -pkgpath $PKG -func CreateTab \
  -args "Friday round" -args "KRW" -args "Alice" \
  -gas-fee 150000ugnot -gas-wanted 15000000 \
  -chainid onyx-1 -remote $RPC -broadcast <key>

# join it
gnokey maketx call -pkgpath $PKG -func JoinTab -args 1 -args "Bob" ... 

# record a bill you paid, split across everyone ("all") or a comma separated list
gnokey maketx call -pkgpath $PKG -func AddExpense \
  -args 1 -args <payer> -args all -args 48000 -args "dinner" ...

# say you sent money, and (as the receiver) confirm it
gnokey maketx call -pkgpath $PKG -func ProposeSettlement -args 1 -args <receiver> -args 12000 -args "bank transfer" ...
gnokey maketx call -pkgpath $PKG -func ConfirmSettlement -args 1 ...
```

Read-only views need no key: `gnokey query vm/qrender -data "$PKG:tab/1" -remote $RPC`.

## API

| Function | Who | What |
|---|---|---|
| `CreateTab(name, currency, displayName) int` | anyone | opens a tab, caller becomes owner and first member |
| `JoinTab(tabID, displayName) error` | non-member | joins an open tab |
| `AddExpense(tabID, payer, participants, amount, note) error` | member | records a bill; `participants` is `all` or `a,b,c` |
| `ProposeSettlement(tabID, to, amount, note) int` | debtor | claims a payment to a creditor |
| `ConfirmSettlement(id) error` | receiver | accepts the claim and moves the ledger |
| `CancelSettlement(id) error` | either side | drops a pending claim |
| `CloseTab(tabID) error` | owner | archives a square tab |
| `Render(path) string` | anyone | `""`, `tab/<id>`, `tab/<id>/ledger` |

## Design notes and limits

- **No custody.** The realm never sends or holds coins. Settling happens wherever the members already pay each other; RoundTab records that it happened and who confirmed it.
- **Late joiners.** People who join after bills were recorded are not part of those bills — only expenses recorded while they are members can include them.
- **Gas.** A tab lives in one package's storage, so the tab creator and the people writing bills pay the modest storage cost of the lines they add.
- **Cosmetic note.** On the audit page the `detail` column is the canonical participants (or receiver) string, abbreviated to 12 characters like the hashes beside it.
- **Possible next steps:** GRC20/GRC721 settlement receipts, per-member overview pages, recurring tabs that roll over monthly, and an optional "tip the realm" path to fund maintenance — none of which the hackathon build needs.

## License

The realm source is released under the GNU General Public License v3.0 or later. Code published on Gno.land is also subject to the network's own license terms shown in gnoweb.

---

Built for the **Gnome Tavern Hackathon** (Gno.land, November–December 2026).
