package handlers

import (
	"strings"
	"testing"
)

func TestGenerateUserCodeFormat(t *testing.T) {
	seen := make(map[string]struct{}, 200)
	for i := 0; i < 200; i++ {
		code, err := GenerateUserCode()
		if err != nil {
			t.Fatalf("unexpected error generating user code: %v", err)
		}
		if len(code) != UserCodeLength {
			t.Fatalf("expected length %d, got %d (%q)", UserCodeLength, len(code), code)
		}
		for _, ch := range code {
			if !strings.ContainsRune(UserCodeAlphabet, ch) {
				t.Fatalf("unexpected character %q in generated code %q", ch, code)
			}
			if ch == '0' || ch == 'O' || ch == '1' || ch == 'I' {
				t.Fatalf("ambiguous character %q found in code %q", ch, code)
			}
		}
		seen[code] = struct{}{}
	}
	if len(seen) < 195 {
		t.Fatalf("expected high uniqueness across 200 codes, got %d unique", len(seen))
	}
}

func TestNormalizeUserCode(t *testing.T) {
	cases := map[string]string{
		" k7m4p ": "K7M4P",
		"#k7m4p":  "K7M4P",
		" #a2b3c ": "A2B3C",
	}
	for input, want := range cases {
		if got := NormalizeUserCode(input); got != want {
			t.Fatalf("NormalizeUserCode(%q) = %q, want %q", input, got, want)
		}
	}
}
