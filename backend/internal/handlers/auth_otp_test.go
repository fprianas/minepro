package handlers

import (
	"testing"

	"github.com/google/uuid"
)

func TestGenerateAndHashOTP(t *testing.T) {
	code, err := generateOTPCode()
	if err != nil {
		t.Fatalf("generateOTPCode failed: %v", err)
	}
	if len(code) != 6 {
		t.Fatalf("expected 6-digit OTP, got %q", code)
	}

	uid := uuid.New()
	h1 := hashOTPCode(uid, code)
	h2 := hashOTPCode(uid, code)
	if h1 == "" || h1 != h2 {
		t.Fatal("hashOTPCode should be deterministic and non-empty")
	}
	if h1 == hashOTPCode(uuid.New(), code) {
		t.Fatal("hashOTPCode should vary across different users")
	}
}
