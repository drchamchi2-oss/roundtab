package roundtab

import (
	"strings"
	"testing"
)

func TestRenderHome(cur realm, t *testing.T) {
	reset()
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))
	if _, err := CreateTab(cross(cur), "Friday round", "KRW", "Alice"); err != nil {
		t.Fatalf("CreateTab: %v", err)
	}

	page := Render("")
	for _, want := range []string{
		"# 🍺 RoundTab",
		"Friday round",
		"## The tabs",
		"## How a tab runs",
		"CreateTab",
		"onyx-1",
	} {
		if !strings.Contains(page, want) {
			t.Fatalf("home page is missing %q", want)
		}
	}
}

func TestRenderTab(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	page := Render("tab/1")

	for _, want := range []string{
		"Friday round",
		"## The table",
		"Alice",
		"Bob",
		"Carol",
		"## Settle up",
		"**Bob** pays **Alice**",
		"## Receipts",
		"lines verified",
		"## Commands for this tab",
		"AddExpense",
	} {
		if !strings.Contains(page, want) {
			t.Fatalf("tab page is missing %q\n---\n%s", want, page)
		}
	}
	if id != 1 {
		t.Fatalf("tab id = %d", id)
	}
}

func TestRenderPendingSettlement(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")
	testing.SetRealm(testing.NewUserRealm(bob))
	if _, err := ProposeSettlement(cross(cur), id, alice.String(), 30, "transfer"); err != nil {
		t.Fatalf("propose: %v", err)
	}
	page := Render("tab/1")
	if !strings.Contains(page, "Waiting for a receipt") {
		t.Fatal("pending settlement should be shown")
	}
	if !strings.Contains(page, "ConfirmSettlement") {
		t.Fatal("page should tell the receiver how to confirm")
	}
}

func TestRenderLedgerPage(cur realm, t *testing.T) {
	reset()
	spend(cur, t)
	page := Render("tab/1/ledger")
	if !strings.Contains(page, "Receipt audit") {
		t.Fatal("ledger page header missing")
	}
	if !strings.Contains(page, "Intact") {
		t.Fatalf("ledger page should report an intact chain:\n%s", page)
	}
	if !strings.Contains(page, "genesis") {
		t.Fatal("ledger page should show the genesis link")
	}
}

func TestRenderUnknown(cur realm, t *testing.T) {
	reset()
	if page := Render("tab/42"); !strings.Contains(page, "no tab #42") {
		t.Fatalf("unknown tab page = %q", page)
	}
	if page := Render("tab/abc"); !strings.Contains(page, "not a tab id") {
		t.Fatalf("bad id page = %q", page)
	}
	if page := Render("nope"); !strings.Contains(page, "Nothing at") {
		t.Fatalf("unknown path page = %q", page)
	}
}

func TestRenderEscapesTableCells(cur realm, t *testing.T) {
	reset()
	id := threeWay(cur, t)
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))
	// A note with a pipe would break a markdown table row.
	if err := AddExpense(cross(cur), id, alice.String(), "all", 300, "beer | snacks"); err != nil {
		t.Fatalf("AddExpense: %v", err)
	}
	page := Render("tab/1")
	if strings.Contains(page, "beer | snacks") {
		t.Fatal("pipes in user text must be escaped")
	}
	if !strings.Contains(page, "beer / snacks") {
		t.Fatal("escaped note should still be readable")
	}
}
