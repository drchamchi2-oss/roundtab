package roundtab

import (
	"testing"
)

func TestLedgerChain(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	bob := testAddr("bob")

	testing.SetRealm(testing.NewUserRealm(bob))
	sid, err := ProposeSettlement(cross(cur), id, alice.String(), 30, "")
	if err != nil {
		t.Fatalf("propose: %v", err)
	}
	testing.SetRealm(testing.NewUserRealm(alice))
	if err := ConfirmSettlement(cross(cur), sid); err != nil {
		t.Fatalf("confirm: %v", err)
	}

	tab := tabByID(id)
	if len(tab.Entries) != 2 {
		t.Fatalf("entries = %d, want 2", len(tab.Entries))
	}
	first := tab.Entries[0]
	if first.PrevHash != genesisHash {
		t.Fatalf("first prev = %q, want %q", first.PrevHash, genesisHash)
	}
	if len(first.Hash) != 64 {
		t.Fatalf("hash length = %d, want 64 hex chars", len(first.Hash))
	}
	if tab.Entries[1].PrevHash != first.Hash {
		t.Fatal("second entry does not link to the first")
	}
	if tab.Entries[0].Hash == tab.Entries[1].Hash {
		t.Fatal("different entries must hash differently")
	}
	ok, n, bad := VerifyLedger(tab)
	if !ok || n != 2 || bad != 0 {
		t.Fatalf("verify = %v/%d/%d", ok, n, bad)
	}
	if HeadHash(tab) != tab.Entries[1].Hash {
		t.Fatal("head hash should be the newest entry")
	}
}

func TestLedgerDetectsTampering(cur realm, t *testing.T) {
	reset()
	id := spend(cur, t)
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))
	AddExpense(cross(cur), id, alice.String(), "all", 12345, "second bill")

	tab := tabByID(id)
	if ok, _, _ := VerifyLedger(tab); !ok {
		t.Fatal("clean ledger should verify")
	}

	// Rewriting one amount breaks its own hash.
	tab.Entries[0].Amount = 1
	if ok, _, bad := VerifyLedger(tab); ok || bad != 1 {
		t.Fatalf("tampered amount verify = %v/%d, want false/1", ok, bad)
	}
	tab.Entries[0].Amount = 90
	if ok, _, _ := VerifyLedger(tab); !ok {
		t.Fatal("restored ledger should verify again")
	}

	// Editing an older line breaks the link of every line after it.
	tab.Entries[1].Note = "changed"
	ok, _, bad := VerifyLedger(tab)
	if ok {
		t.Fatal("edited note should break the chain")
	}
	if bad != 2 {
		t.Fatalf("broken line = %d, want 2", bad)
	}
}

func TestLedgerEmptyTab(cur realm, t *testing.T) {
	reset()
	alice := testAddr("alice")
	testing.SetRealm(testing.NewUserRealm(alice))
	id, err := CreateTab(cross(cur), "Empty", "KRW", "Alice")
	if err != nil {
		t.Fatalf("CreateTab: %v", err)
	}
	tab := tabByID(id)
	ok, n, _ := VerifyLedger(tab)
	if !ok || n != 0 {
		t.Fatalf("empty verify = %v/%d", ok, n)
	}
	if HeadHash(tab) != genesisHash {
		t.Fatal("empty tab head should be genesis")
	}
}
