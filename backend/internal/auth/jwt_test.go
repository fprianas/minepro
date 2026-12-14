package auth

import (
	"testing"

	"github.com/google/uuid"
)

func TestPasswordHashAndVerify(t *testing.T) {
	hash, err := HashPassword("MinePro#2026")
	if err != nil {
		t.Fatalf("HashPassword failed: %v", err)
	}
	if !VerifyPassword("MinePro#2026", hash) {
		t.Fatal("VerifyPassword returned false for matching password")
	}
	if VerifyPassword("wrong-pass", hash) {
		t.Fatal("VerifyPassword returned true for wrong password")
	}
}

func TestGenerateAndParseToken(t *testing.T) {
	uid := uuid.New()
	secret := "test-jwt-secret"

	token, _, err := GenerateToken(secret, 24, uid, "budi_tambang", "free")
	if err != nil {
		t.Fatalf("GenerateToken failed: %v", err)
	}

	claims, err := ParseToken(secret, token)
	if err != nil {
		t.Fatalf("ParseToken failed: %v", err)
	}
	if claims.UserID != uid.String() || claims.Username != "budi_tambang" || claims.AccountTier != "free" {
		t.Fatalf("unexpected claims: %+v", claims)
	}
}
