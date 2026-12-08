package roundtab

import (
	"testing"
)

// reset clears realm state so every test starts from an empty chain.
func reset() {
	tabs = nil
	nextTabID = 1
	nextSettlementID = 1
	keepers = nil
}

// threeWay opens a tab as alice and adds bob and carol to it.
func threeWay(cur realm, t *testing.T) int {
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")

	testing.SetRealm(testing.NewUserRealm(alice))
	id, err := CreateTab(cross(cur), "Friday round", "KRW", "Alice")
	if err != nil {
		t.Fatalf("CreateTab: %v", err)
	}
	testing.SetRealm(testing.NewUserRealm(bob))
	if err := JoinTab(cross(cur), id, "Bob"); err != nil {
		t.Fatalf("JoinTab bob: %v", err)
	}
	testing.SetRealm(testing.NewUserRealm(carol))
	if err := JoinTab(cross(cur), id, "Carol"); err != nil {
		t.Fatalf("JoinTab carol: %v", err)
	}
	return id
}

func TestCreateTab(cur realm, t *testing.T) {
	reset()
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))

	id, err := CreateTab(cross(cur), "Friday round", "KRW", "Alice")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if id != 1 {
		t.Fatalf("first tab id = %d, want 1", id)
	}
	tab := tabByID(id)
	if tab == nil {
		t.Fatal("tab was not stored")
	}
	if tab.Owner != alice {
		t.Fatalf("owner = %s, want %s", tab.Owner, alice)
	}
	if len(tab.Members) != 1 || tab.Members[0].Addr != alice {
		t.Fatal("creator should be the only member")
	}
	if tab.Members[0].Name != "Alice" {
		t.Fatalf("display name = %q", tab.Members[0].Name)
	}
	if tab.Currency != "KRW" {
		t.Fatalf("currency = %q", tab.Currency)
	}
	if keeperOf(alice).TabsCreated != 1 {
		t.Fatal("creator stats not counted")
	}
}

func TestCreateTabValidation(cur realm, t *testing.T) {
	reset()
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))

	if _, err := CreateTab(cross(cur), "   ", "KRW", "Alice"); err != errEmptyName {
		t.Fatalf("empty name err = %v, want %v", err, errEmptyName)
	}
	long := "0123456789012345678901234567890123456789012345678901234567890123456789"
	if _, err := CreateTab(cross(cur), long, "KRW", "Alice"); err != errNameTooLong {
		t.Fatalf("long name err = %v, want %v", err, errNameTooLong)
	}
	// A blank display name falls back to a short address.
	id, err := CreateTab(cross(cur), "No alias", "", "")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if tabByID(id).Members[0].Name == "" {
		t.Fatal("display name should fall back to an address")
	}
	if tabByID(id).Currency != "KRW" {
		t.Fatal("empty currency should default to KRW")
	}
}

func TestJoinTab(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	tab := tabByID(id)
	if len(tab.Members) != 3 {
		t.Fatalf("member count = %d, want 3", len(tab.Members))
	}
	// Joining twice is rejected.
	bob := testAddr("bob")
	testing.SetRealm(testing.NewUserRealm(bob))
	if err := JoinTab(cross(cur), id, "Bob again"); err != errSelfJoin {
		t.Fatalf("double join err = %v, want %v", err, errSelfJoin)
	}
	// An unknown tab is rejected.
	testing.SetRealm(testing.NewUserRealm(testAddr("dave")))
	if err := JoinTab(cross(cur), 99, "Dave"); err != errNoTab {
		t.Fatalf("bad tab err = %v, want %v", err, errNoTab)
	}
}

func TestAddExpenseSplitsEvenly(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")

	testing.SetRealm(testing.NewUserRealm(alice))
	if err := AddExpense(cross(cur), id, alice.String(), "all", 100, "round of beers"); err != nil {
		t.Fatalf("AddExpense: %v", err)
	}
	tab := tabByID(id)
	// 100 over 3 = 34 / 33 / 33; the payer carries the extra unit.
	if tab.Members[0].Net != 66 {
		t.Fatalf("alice net = %d, want 66", tab.Members[0].Net)
	}
	if tab.Members[1].Net != -33 || tab.Members[2].Net != -33 {
		t.Fatalf("bob/carol net = %d/%d, want -33/-33", tab.Members[1].Net, tab.Members[2].Net)
	}
	if tab.Members[0].Paid != 100 {
		t.Fatalf("alice paid = %d, want 100", tab.Members[0].Paid)
	}
	if totalSpent(tab) != 100 {
		t.Fatalf("total = %d, want 100", totalSpent(tab))
	}
	if sum := tab.Members[0].Net + tab.Members[1].Net + tab.Members[2].Net; sum != 0 {
		t.Fatalf("nets sum to %d, want 0", sum)
	}
	_ = bob
	_ = carol
}

func TestAddExpenseSubset(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")

	// Alice pays 30 for bob and carol only (she did not drink).
	testing.SetRealm(testing.NewUserRealm(alice))
	parts := bob.String() + "," + carol.String()
	if err := AddExpense(cross(cur), id, alice.String(), parts, 30, "their round"); err != nil {
		t.Fatalf("AddExpense: %v", err)
	}
	tab := tabByID(id)
	if tab.Members[0].Net != 30 {
		t.Fatalf("alice net = %d, want 30", tab.Members[0].Net)
	}
	if tab.Members[1].Net != -15 || tab.Members[2].Net != -15 {
		t.Fatalf("bob/carol net = %d/%d, want -15/-15", tab.Members[1].Net, tab.Members[2].Net)
	}
	// Duplicate participants are counted once.
	if err := AddExpense(cross(cur), id, alice.String(), parts+","+bob.String(), 30, "dedup"); err != nil {
		t.Fatalf("AddExpense dedup: %v", err)
	}
	tab = tabByID(id)
	if tab.Expenses[1].Participants == nil || len(tab.Expenses[1].Participants) != 2 {
		t.Fatalf("participants = %d, want 2", len(tab.Expenses[1].Participants))
	}
}

func TestAddExpenseRules(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	alice := testAddr("alice")
	dave := testAddr("dave")

	// Outsiders cannot write on the tab.
	testing.SetRealm(testing.NewUserRealm(dave))
	if err := AddExpense(cross(cur), id, dave.String(), "all", 10, ""); err != errNotMember {
		t.Fatalf("outsider err = %v, want %v", err, errNotMember)
	}

	testing.SetRealm(testing.NewUserRealm(alice))
	if err := AddExpense(cross(cur), id, alice.String(), "all", 0, ""); err != errBadAmount {
		t.Fatalf("zero amount err = %v, want %v", err, errBadAmount)
	}
	if err := AddExpense(cross(cur), id, alice.String(), "all", -5, ""); err != errBadAmount {
		t.Fatalf("negative amount err = %v, want %v", err, errBadAmount)
	}
	if err := AddExpense(cross(cur), id, "not-an-address", "all", 10, ""); err != errInvalidAddress {
		t.Fatalf("bad payer err = %v, want %v", err, errInvalidAddress)
	}
	if err := AddExpense(cross(cur), id, dave.String(), "all", 10, ""); err == nil {
		t.Fatal("non-member payer should be rejected")
	}
	if err := AddExpense(cross(cur), id, alice.String(), dave.String(), 10, ""); err == nil {
		t.Fatal("non-member participant should be rejected")
	}
	if err := AddExpense(cross(cur), id, alice.String(), "", 10, ""); err != errNoParticipants {
		t.Fatalf("empty participants err = %v, want %v", err, errNoParticipants)
	}
	if err := AddExpense(cross(cur), id, alice.String(), "all", 10, string(make([]byte, 121))); err != errBadNote {
		t.Fatalf("long note err = %v, want %v", err, errBadNote)
	}
	// Nothing above should have changed the ledger.
	if len(tabByID(id).Expenses) != 0 {
		t.Fatalf("rejected calls wrote %d expenses", len(tabByID(id).Expenses))
	}
}

func TestNetsAlwaysSumToZero(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")
	carol := testAddr("carol")

	testing.SetRealm(testing.NewUserRealm(alice))
	AddExpense(cross(cur), id, alice.String(), "all", 48000, "dinner")
	testing.SetRealm(testing.NewUserRealm(bob))
	AddExpense(cross(cur), id, bob.String(), "all", 12000, "taxi")
	testing.SetRealm(testing.NewUserRealm(carol))
	AddExpense(cross(cur), id, carol.String(), "all", 7777, "snacks")
	AddExpense(cross(cur), id, carol.String(), alice.String()+","+carol.String(), 3333, "two of us")

	tab := tabByID(id)
	var sum int64
	for _, m := range tab.Members {
		sum += m.Net
	}
	if sum != 0 {
		t.Fatalf("nets sum to %d, want 0", sum)
	}
	if totalSpent(tab) != 48000+12000+7777+3333 {
		t.Fatalf("total spent = %d", totalSpent(tab))
	}
	if isSettled(tab) {
		t.Fatal("tab with expenses cannot be settled")
	}
}

func TestCloseTabRequiresSquare(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))
	AddExpense(cross(cur), id, alice.String(), "all", 30, "beers")

	if err := CloseTab(cross(cur), id); err != errNotSettled {
		t.Fatalf("close with debt err = %v, want %v", err, errNotSettled)
	}
	bob := testAddr("bob")
	testing.SetRealm(testing.NewUserRealm(bob))
	if err := CloseTab(cross(cur), id); err != errNotOwner {
		t.Fatalf("close by non-owner err = %v, want %v", err, errNotOwner)
	}
}

func TestSplitEvenAndFormat(t *testing.T) {
	reset()
	shares := splitEven(100, 3)
	if shares[0] != 34 || shares[1] != 33 || shares[2] != 33 {
		t.Fatalf("splitEven(100,3) = %v", shares)
	}
	if got := splitEven(1, 3); got[0] != 1 || got[1] != 0 || got[2] != 0 {
		t.Fatalf("splitEven(1,3) = %v", got)
	}
	if got := splitEven(0, 0); len(got) != 0 {
		t.Fatalf("splitEven(0,0) = %v", got)
	}
	cases := []struct {
		in   int64
		want string
	}{
		{0, "0"}, {999, "999"}, {1000, "1,000"}, {1234567, "1,234,567"}, {-42000, "-42,000"},
	}
	for _, c := range cases {
		if got := formatAmount(c.in); got != c.want {
			t.Fatalf("formatAmount(%d) = %q, want %q", c.in, got, c.want)
		}
	}
}

func TestParseAddr(t *testing.T) {
	reset()
	good := testAddr("alice").String()
	if _, err := parseAddr(good); err != nil {
		t.Fatalf("valid address rejected: %v", err)
	}
	if _, err := parseAddr("g1short"); err != errInvalidAddress {
		t.Fatalf("short address err = %v", err)
	}
	if _, err := parseAddr("x" + good[1:]); err != errInvalidAddress {
		t.Fatal("address without g1 prefix should be rejected")
	}
}
