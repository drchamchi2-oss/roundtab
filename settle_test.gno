package roundtab

import (
	"testing"
)

// spend opens a tab as alice, adds bob and carol, and has alice pay 90 for all
// three (30 each). Nets: alice +60, bob -30, carol -30.
func spend(cur realm, t *testing.T) int {
	id := threeWay(cur, t)
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))
	if err := AddExpense(cross(cur), id, alice.String(), "all", 90, "dinner"); err != nil {
		t.Fatalf("AddExpense: %v", err)
	}
	return id
}

func TestProposeRequiresDebt(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")

	// Alice is owed money; she cannot "pay" anyone.
	testing.SetRealm(testing.NewUserRealm(alice))
	if _, err := ProposeSettlement(cross(cur), id, bob.String(), 10, ""); err == nil {
		t.Fatal("a creditor should not be able to propose a payment")
	}
	// Bob pays himself.
	testing.SetRealm(testing.NewUserRealm(bob))
	if _, err := ProposeSettlement(cross(cur), id, bob.String(), 10, ""); err == nil {
		t.Fatal("self payment should be rejected")
	}
	// Bob tries to pay an outsider.
	testing.SetRealm(testing.NewUserRealm(bob))
	if _, err := ProposeSettlement(cross(cur), id, testAddr("dave").String(), 10, ""); err == nil {
		t.Fatal("payment to a non member should be rejected")
	}
}

func TestProposeAndConfirm(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")

	testing.SetRealm(testing.NewUserRealm(bob))
	sid, err := ProposeSettlement(cross(cur), id, alice.String(), 30, "bank transfer")
	if err != nil {
		t.Fatalf("ProposeSettlement: %v", err)
	}
	tab := tabByID(id)
	if tab.Members[1].Net != -30 {
		t.Fatalf("a pending settlement must not move the ledger, bob net = %d", tab.Members[1].Net)
	}
	if tab.Settlements[0].Status != StatusPending {
		t.Fatalf("status = %q, want pending", tab.Settlements[0].Status)
	}

	// The payer cannot confirm their own payment.
	testing.SetRealm(testing.NewUserRealm(bob))
	if err := ConfirmSettlement(cross(cur), sid); err != errNotPayee {
		t.Fatalf("payer confirm err = %v, want %v", err, errNotPayee)
	}
	// Nor can a third member.
	testing.SetRealm(testing.NewUserRealm(carol))
	if err := ConfirmSettlement(cross(cur), sid); err != errNotPayee {
		t.Fatalf("third party confirm err = %v, want %v", err, errNotPayee)
	}

	// The receiver confirms: now the ledger moves.
	testing.SetRealm(testing.NewUserRealm(alice))
	if err := ConfirmSettlement(cross(cur), sid); err != nil {
		t.Fatalf("ConfirmSettlement: %v", err)
	}
	tab = tabByID(id)
	if tab.Members[0].Net != 30 {
		t.Fatalf("alice net = %d, want 30", tab.Members[0].Net)
	}
	if tab.Members[1].Net != 0 {
		t.Fatalf("bob net = %d, want 0", tab.Members[1].Net)
	}
	if tab.Settlements[0].Status != StatusConfirmed {
		t.Fatal("settlement should be confirmed")
	}
	// Confirming twice is rejected.
	if err := ConfirmSettlement(cross(cur), sid); err != errNotPending {
		t.Fatalf("double confirm err = %v, want %v", err, errNotPending)
	}
	if keeperOf(alice).Confirmed != 1 {
		t.Fatal("receiver stats not counted")
	}
	if keeperOf(bob).VolumeSettled != 30 {
		t.Fatal("payer volume not counted")
	}
	// The tab recorded a second receipt line for the payment.
	if len(tab.Entries) != 2 || tab.Entries[1].Kind != KindSettlement {
		t.Fatalf("ledger entries = %d", len(tab.Entries))
	}
	ok, n, _ := VerifyLedger(tab)
	if !ok || n != 2 {
		t.Fatalf("ledger verify = %v/%d", ok, n)
	}
}

func TestPayOnlyACreditor(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	bob := testAddr("bob")
	carol := testAddr("carol")

	// Bob and Carol both owe money; neither may receive a payment.
	testing.SetRealm(testing.NewUserRealm(bob))
	if _, err := ProposeSettlement(cross(cur), id, carol.String(), 10, ""); err == nil {
		t.Fatal("paying a member who is not owed anything should be rejected")
	}
	tab := tabByID(id)
	if len(tab.Settlements) != 0 {
		t.Fatal("rejected proposal must not be stored")
	}
}

func TestOverpayRejected(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")

	testing.SetRealm(testing.NewUserRealm(bob))
	if _, err := ProposeSettlement(cross(cur), id, alice.String(), 31, ""); err != errOverpay {
		t.Fatalf("overpay err = %v, want %v", err, errOverpay)
	}
	if _, err := ProposeSettlement(cross(cur), id, alice.String(), 0, ""); err != errBadAmount {
		t.Fatalf("zero err = %v, want %v", err, errBadAmount)
	}
	// A second pending payment to the same person is refused.
	if _, err := ProposeSettlement(cross(cur), id, alice.String(), 20, ""); err != nil {
		t.Fatalf("first proposal: %v", err)
	}
	if _, err := ProposeSettlement(cross(cur), id, alice.String(), 10, ""); err == nil {
		t.Fatal("duplicate pending settlement should be rejected")
	}
}

func TestCancelSettlement(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")

	testing.SetRealm(testing.NewUserRealm(bob))
	sid, err := ProposeSettlement(cross(cur), id, alice.String(), 30, "cash")
	if err != nil {
		t.Fatalf("propose: %v", err)
	}
	// A third member cannot cancel.
	testing.SetRealm(testing.NewUserRealm(carol))
	if err := CancelSettlement(cross(cur), sid); err == nil {
		t.Fatal("third party should not cancel")
	}
	// The receiver can.
	testing.SetRealm(testing.NewUserRealm(alice))
	if err := CancelSettlement(cross(cur), sid); err != nil {
		t.Fatalf("cancel: %v", err)
	}
	tab := tabByID(id)
	if tab.Settlements[0].Status != StatusCanceled {
		t.Fatal("settlement should be canceled")
	}
	if tab.Members[1].Net != -30 {
		t.Fatalf("cancel must not move the ledger, bob net = %d", tab.Members[1].Net)
	}
	if err := CancelSettlement(cross(cur), sid); err != errNotPending {
		t.Fatalf("double cancel err = %v, want %v", err, errNotPending)
	}
}

func TestSettlePlan(cur realm, t *testing.T) {
	reset()
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")
	dave := testAddr("dave")
	erin := testAddr("erin")

	testing.SetRealm(testing.NewUserRealm(alice))
	id, err := CreateTab(cross(cur), "Trip", "KRW", "Alice")
	if err != nil {
		t.Fatalf("CreateTab: %v", err)
	}
	for _, u := range []struct {
		addr address
		name string
	}{{bob, "Bob"}, {carol, "Carol"}, {dave, "Dave"}, {erin, "Erin"}} {
		testing.SetRealm(testing.NewUserRealm(u.addr))
		if err := JoinTab(cross(cur), id, u.name); err != nil {
			t.Fatalf("join %s: %v", u.name, err)
		}
	}
	testing.SetRealm(testing.NewUserRealm(alice))
	AddExpense(cross(cur), id, alice.String(), "all", 100000, "hotel")
	testing.SetRealm(testing.NewUserRealm(bob))
	AddExpense(cross(cur), id, bob.String(), "all", 45000, "car")
	testing.SetRealm(testing.NewUserRealm(carol))
	AddExpense(cross(cur), id, carol.String(), "all", 22000, "food")
	testing.SetRealm(testing.NewUserRealm(dave))
	AddExpense(cross(cur), id, dave.String(), alice.String()+","+dave.String(), 8000, "taxi")

	tab := tabByID(id)
	plan := SettlePlan(tab)
	if len(plan) == 0 {
		t.Fatal("expected a plan for an unsettled tab")
	}
	if len(plan) > len(tab.Members)-1 {
		t.Fatalf("plan has %d transfers, want at most %d", len(plan), len(tab.Members)-1)
	}
	// Apply the plan: every net must reach zero, and no transfer moves more
	// than the debtor owes.
	remaining := make(map[address]int64)
	for _, m := range tab.Members {
		remaining[m.Addr] = m.Net
	}
	for _, tr := range plan {
		if tr.Amount <= 0 {
			t.Fatalf("transfer with amount %d", tr.Amount)
		}
		if remaining[tr.From] > -tr.Amount {
			t.Fatalf("transfer of %d from %s exceeds their debt %d", tr.Amount, tr.From, remaining[tr.From])
		}
		remaining[tr.From] += tr.Amount
		remaining[tr.To] -= tr.Amount
	}
	for addr, v := range remaining {
		if v != 0 {
			t.Fatalf("%s still at %d after the plan", addr, v)
		}
	}
	// A settled tab has an empty plan.
	settleAll(cur, t, id, tab)
	if len(SettlePlan(tabByID(id))) != 0 {
		t.Fatal("settled tab should have an empty plan")
	}
}

// settleAll has every debtor pay every creditor they owe, in plan order.
func settleAll(cur realm, t *testing.T, id int, tab *Tab) {
	for {
		plan := SettlePlan(tab)
		if len(plan) == 0 {
			return
		}
		tr := plan[0]
		testing.SetRealm(testing.NewUserRealm(tr.From))
		sid, err := ProposeSettlement(cross(cur), id, tr.To.String(), tr.Amount, "test")
		if err != nil {
			t.Fatalf("propose: %v", err)
		}
		testing.SetRealm(testing.NewUserRealm(tr.To))
		if err := ConfirmSettlement(cross(cur), sid); err != nil {
			t.Fatalf("confirm: %v", err)
		}
	}
}

func TestFullFlowClosesTab(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	tab := tabByID(id)
	if isSettled(tab) {
		t.Fatal("tab should not start settled")
	}
	settleAll(cur, t, id, tab)
	tab = tabByID(id)
	if !isSettled(tab) {
		t.Fatal("tab should be settled after the plan")
	}
	if pendingCount(tab) != 0 {
		t.Fatal("no pending settlements should remain")
	}
	testing.SetRealm(testing.NewUserRealm(alice))
	if err := CloseTab(cross(cur), id); err != nil {
		t.Fatalf("CloseTab: %v", err)
	}
	if !tabByID(id).Closed {
		t.Fatal("tab should be closed")
	}
	// A closed tab takes no more expenses or settlements.
	if err := AddExpense(cross(cur), id, alice.String(), "all", 10, ""); err != errTabClosed {
		t.Fatalf("expense on closed tab err = %v, want %v", err, errTabClosed)
	}
}
