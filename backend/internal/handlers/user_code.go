package handlers

import (
	"context"
	"crypto/rand"
	"errors"
	"strings"

	"github.com/jackc/pgx/v5"
)

// UserCodeAlphabet excludes ambiguous glyphs (0, O, 1, I) for reliable visual sharing.
const (
	UserCodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	UserCodeLength   = 5
)

// GenerateUserCode creates a cryptographically random 5-character alphanumeric MinePro ID.
func GenerateUserCode() (string, error) {
	buf := make([]byte, UserCodeLength)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	out := make([]byte, UserCodeLength)
	for i := 0; i < UserCodeLength; i++ {
		// Alphabet length is 32, so masking lower 5 bits introduces zero modulo bias.
		out[i] = UserCodeAlphabet[buf[i]&0x1F]
	}
	return string(out), nil
}

// NormalizeUserCode trims whitespace and optional prefixes, converting to uppercase.
func NormalizeUserCode(raw string) string {
	cleaned := strings.TrimSpace(raw)
	cleaned = strings.TrimPrefix(cleaned, "#")
	cleaned = strings.TrimSpace(cleaned)
	return strings.ToUpper(cleaned)
}

func generateUniqueUserCode(ctx context.Context, tx pgx.Tx) (string, error) {
	for attempt := 0; attempt < 15; attempt++ {
		candidate, err := GenerateUserCode()
		if err != nil {
			return "", err
		}
		var exists bool
		if err := tx.QueryRow(ctx,
			`SELECT EXISTS(SELECT 1 FROM users WHERE user_code = $1)`, candidate,
		).Scan(&exists); err != nil {
			return "", err
		}
		if !exists {
			return candidate, nil
		}
	}
	return "", errors.New("failed to allocate unique user code")
}
