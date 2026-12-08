#!/bin/sh
# Replays the demo tab from scratch on the Onyx testnet.
#
#   sh scripts/demo_testnet.sh
#
# Needs: gnokey with keys named chamchi/alice/bob/carol, a keyhome with the
# passphrase in .pw, and test GNOT for each key (see README).
set -e
cd "$(dirname "$0")/.."

GNOKEY=${GNOKEY:-gnokey}
HOME_DIR=${GNOKEY_HOME:-./keyhome}
RPC=https://rpc.onyx.testnets.gno.land:443
CHAIN=onyx-1
PKG=${PKG:-gno.land/r/g1ee9w3lnl2z5lqgg2tmyr95x5a4q6dhq8dd96hs/roundtab/v3}
PW=$(cat "$HOME_DIR/.pw")

CHAMCHI=g1ee9w3lnl2z5lqgg2tmyr95x5a4q6dhq8dd96hs
ALICE=g1xyxx0a4kyzaz53vpz8dksgshllt4fk6qynlnxy
BOB=g1acc2s0juf2xnktw8j8nrl63ehrqtdhx26w7un2
CAROL=g1m3d0qpws352u9uhguy0aylae6kelammn8w5hnt

call() { # key function args...
  key=$1; fn=$2; shift 2
  set -- "$@"
  args=""
  for v in "$@"; do args="$args -args $v"; done
  printf '%s\n' "$PW" | $GNOKEY maketx call \
    -home "$HOME_DIR" -insecure-password-stdin \
    -pkgpath "$PKG" -func "$fn" $args \
    -gas-fee 150000ugnot -gas-wanted 20000000 \
    -chainid "$CHAIN" -remote "$RPC" -simulate skip -broadcast "$key"
}

echo "== Chamchi opens the tab"
call chamchi CreateTab "Tavern night" "KRW" "Chamchi"
echo "== Alice, Bob and Carol join"
call alice JoinTab 1 "Alice"
call bob   JoinTab 1 "Bob"
call carol JoinTab 1 "Carol"
echo "== bills"
call alice AddExpense 1 "$ALICE" all 40000 "dinner"
call bob   AddExpense 1 "$BOB"   "$BOB,$CAROL" 20000 "taxi"
call carol AddExpense 1 "$CAROL" all 6000 "snacks"
call bob   AddExpense 1 "$BOB"   "$ALICE,$CAROL" 25000 "bottle of soju"
echo "== Carol says she paid Alice 4,500 (Alice still has to confirm)"
call carol ProposeSettlement 1 "$ALICE" 4500 "cash"
