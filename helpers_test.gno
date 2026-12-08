package roundtab

import "crypto/bech32"

// testAddrNew derives a stable, valid test address from a short name, so the
// tests do not depend on any package outside the standard library.
func testAddr(name string) address {
	addr := []byte("____________________")
	copy(addr[:], name)
	converted, err := bech32.ConvertBits(addr, 8, 5, true)
	if err != nil {
		panic(err)
	}
	enc, err := bech32.Encode("g", converted)
	if err != nil {
		panic(err)
	}
	return address(enc)
}
