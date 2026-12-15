package handlers

import (
	"testing"
	"time"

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

func TestResendLimitsHelpers(t *testing.T) {
	if got := remainingResends(0); got != 3 {
		t.Fatalf("remainingResends(0) = %d, want 3", got)
	}
	if got := remainingResends(3); got != 0 {
		t.Fatalf("remainingResends(3) = %d, want 0", got)
	}
	if got := remainingResends(5); got != 0 {
		t.Fatalf("remainingResends(5) = %d, want 0", got)
	}

	now := time.Date(2026, 12, 15, 12, 0, 0, 0, time.UTC)
	if got := resendCooldownRemaining(now.Add(-15*time.Second), now); got != 45 {
		t.Fatalf("cooldown at 15s elapsed = %d, want 45", got)
	}
	if got := resendCooldownRemaining(now.Add(-60*time.Second), now); got != 0 {
		t.Fatalf("cooldown at 60s elapsed = %d, want 0", got)
	}
}
