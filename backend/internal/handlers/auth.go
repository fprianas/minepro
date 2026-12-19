package handlers

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"fmt"
	"log"
	"math/big"
	"net/http"
	"regexp"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/auth"
	"github.com/fprianas/minepro/backend/internal/config"
	"github.com/fprianas/minepro/backend/internal/mailer"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const (
	maxEmailResends     = 3
	emailResendCooldown = 60 * time.Second
)

var usernamePattern = regexp.MustCompile(`^[a-z0-9_]{3,32}$`)

// AuthHandler handles registration, email OTP verification, login, and current user retrieval.
type AuthHandler struct {
	db     *pgxpool.Pool
	cfg    *config.Config
	mailer *mailer.BrevoMailer
}

// NewAuthHandler constructs an AuthHandler.
func NewAuthHandler(db *pgxpool.Pool, cfg *config.Config, ml *mailer.BrevoMailer) *AuthHandler {
	return &AuthHandler{db: db, cfg: cfg, mailer: ml}
}

type registerRequest struct {
	Username       string   `json:"username"`
	Email          string   `json:"email"`
	Password       string   `json:"password"`
	FullName       string   `json:"full_name"`
	JobTitle       string   `json:"job_title"`
	CompanyName    string   `json:"company_name"`
	SiteLocation   string   `json:"site_location"`
	Certifications []string `json:"certifications"`
}

type loginRequest struct {
	Identifier string `json:"identifier"` // email or username
	Password   string `json:"password"`
}

type verifyEmailRequest struct {
	Email string `json:"email"`
	Code  string `json:"code"`
}

type resendVerificationRequest struct {
	Email string `json:"email"`
}

type forgotPasswordRequest struct {
	Email string `json:"email"`
}

type resetPasswordRequest struct {
	Email       string `json:"email"`
	Code        string `json:"code"`
	NewPassword string `json:"new_password"`
}

// Register creates a new worker profile. If Brevo is configured, sends a 6-digit OTP email first.
func (h *AuthHandler) Register(c *gin.Context) {
	var req registerRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	req.Username = strings.ToLower(strings.TrimSpace(req.Username))
	req.Email = strings.ToLower(strings.TrimSpace(req.Email))
	req.FullName = strings.TrimSpace(req.FullName)
	req.JobTitle = strings.TrimSpace(req.JobTitle)
	req.CompanyName = strings.TrimSpace(req.CompanyName)
	req.SiteLocation = strings.TrimSpace(req.SiteLocation)

	if !usernamePattern.MatchString(req.Username) {
		respondError(c, http.StatusBadRequest, "username harus 3-32 karakter huruf kecil, angka, atau underscore (_)")
		return
	}
	if !strings.Contains(req.Email, "@") || len(req.Email) < 5 {
		respondError(c, http.StatusBadRequest, "format email tidak valid")
		return
	}
	if len(req.Password) < 8 {
		respondError(c, http.StatusBadRequest, "password minimal 8 karakter")
		return
	}
	if req.FullName == "" {
		respondError(c, http.StatusBadRequest, "nama lengkap wajib diisi")
		return
	}

	hash, err := auth.HashPassword(req.Password)
	if err != nil {
		serverError(c, err)
		return
	}

	requireEmailVerify := h.mailer != nil && h.mailer.Enabled()

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var existingEmailVerified bool
	err = tx.QueryRow(c.Request.Context(),
		`SELECT is_email_verified FROM users WHERE email = $1`, req.Email,
	).Scan(&existingEmailVerified)
	if err == nil {
		if existingEmailVerified {
			respondError(c, http.StatusConflict, "email sudah terdaftar, silakan masuk atau gunakan Lupa Password")
		} else {
			respondError(c, http.StatusConflict, "email sudah terdaftar dan menunggu verifikasi OTP, silakan masuk untuk memasukkan atau mengirim ulang kode")
		}
		return
	}
	if !isNotFound(err) {
		serverError(c, err)
		return
	}

	var usernameExists bool
	if err := tx.QueryRow(c.Request.Context(),
		`SELECT EXISTS(SELECT 1 FROM users WHERE username = $1)`, req.Username,
	).Scan(&usernameExists); err != nil {
		serverError(c, err)
		return
	}
	if usernameExists {
		respondError(c, http.StatusConflict, "username sudah digunakan, silakan pilih username lain")
		return
	}

	userCode, err := generateUniqueUserCode(c.Request.Context(), tx)
	if err != nil {
		serverError(c, err)
		return
	}

	var u models.User
	err = tx.QueryRow(c.Request.Context(), `
		INSERT INTO users (
			username, user_code, email, password_hash, full_name, job_title, company_name,
			site_location, certifications, is_email_verified
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
		RETURNING id, username, user_code, email, full_name, bio, avatar_url, job_title, company_name,
		          site_location, certifications, account_tier, is_verified, created_at
	`, req.Username, userCode, req.Email, hash, req.FullName, req.JobTitle, req.CompanyName,
		req.SiteLocation, nonNilSlice(req.Certifications), !requireEmailVerify,
	).Scan(
		&u.ID, &u.Username, &u.UserCode, &u.Email, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified, &u.CreatedAt,
	)
	if err != nil {
		if isUniqueViolation(err) {
			respondError(c, http.StatusConflict, "email atau username sudah terdaftar")
			return
		}
		serverError(c, err)
		return
	}
	u.Certifications = nonNilSlice(u.Certifications)

	if requireEmailVerify {
		code, err := generateOTPCode()
		if err != nil {
			serverError(c, err)
			return
		}
		expiresAt := time.Now().UTC().Add(15 * time.Minute)
		if _, err := tx.Exec(c.Request.Context(), `
			INSERT INTO email_verifications (user_id, code_hash, expires_at)
			VALUES ($1, $2, $3)
		`, u.ID, hashOTPCode(u.ID, code), expiresAt); err != nil {
			serverError(c, err)
			return
		}

		if err := h.mailer.SendVerificationOTP(c.Request.Context(), u.Email, u.FullName, code); err != nil {
			log.Printf("brevo send otp failed for %s: %v", u.Email, err)
			respondError(c, http.StatusBadGateway, "gagal mengirim email verifikasi, silakan coba lagi")
			return
		}

		if err := tx.Commit(c.Request.Context()); err != nil {
			serverError(c, err)
			return
		}

		c.JSON(http.StatusCreated, gin.H{
			"requires_verification": true,
			"email":                 u.Email,
			"message":               "Kode verifikasi telah dikirim ke email Anda",
			"max_resends":           maxEmailResends,
			"resends_remaining":     maxEmailResends,
			"cooldown_seconds":      int(emailResendCooldown.Seconds()),
		})
		return
	}

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	token, expiresAt, err := auth.GenerateToken(h.cfg.JWTSecret, h.cfg.JWTExpiryHours, u.ID, u.Username, u.AccountTier)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"requires_verification": false,
		"access_token":          token,
		"expires_at":            expiresAt,
		"user":                  u,
	})
}

// VerifyEmail checks the 6-digit OTP and activates the worker's account with a JWT.
func (h *AuthHandler) VerifyEmail(c *gin.Context) {
	var req verifyEmailRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	code := strings.TrimSpace(req.Code)
	if email == "" || len(code) != 6 {
		respondError(c, http.StatusBadRequest, "email dan kode verifikasi 6 digit wajib diisi")
		return
	}

	var u models.User
	var isEmailVerified bool
	err := h.db.QueryRow(c.Request.Context(), `
		SELECT id, username, user_code, email, full_name, bio, avatar_url, job_title,
		       company_name, site_location, certifications, account_tier, is_verified,
		       is_email_verified, created_at
		FROM users
		WHERE email = $1
	`, email).Scan(
		&u.ID, &u.Username, &u.UserCode, &u.Email, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified, &isEmailVerified, &u.CreatedAt,
	)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusBadRequest, "email tidak ditemukan")
			return
		}
		serverError(c, err)
		return
	}
	u.Certifications = nonNilSlice(u.Certifications)

	if isEmailVerified {
		respondError(c, http.StatusBadRequest, "email sudah terverifikasi, silakan masuk")
		return
	}

	var verID uuid.UUID
	var codeHash string
	var attempts int
	var expiresAt time.Time
	err = h.db.QueryRow(c.Request.Context(), `
		SELECT id, code_hash, attempts, expires_at
		FROM email_verifications
		WHERE user_id = $1 AND used_at IS NULL
		ORDER BY created_at DESC
		LIMIT 1
	`, u.ID).Scan(&verID, &codeHash, &attempts, &expiresAt)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusBadRequest, "kode verifikasi tidak ditemukan, silakan kirim ulang")
			return
		}
		serverError(c, err)
		return
	}

	if attempts >= 5 {
		respondError(c, http.StatusTooManyRequests, "terlalu banyak percobaan salah, silakan minta kode baru")
		return
	}
	if time.Now().UTC().After(expiresAt) {
		respondError(c, http.StatusBadRequest, "kode verifikasi kedaluwarsa, silakan kirim ulang kode")
		return
	}

	expectedHash := hashOTPCode(u.ID, code)
	if subtle.ConstantTimeCompare([]byte(expectedHash), []byte(codeHash)) != 1 {
		_, _ = h.db.Exec(c.Request.Context(),
			`UPDATE email_verifications SET attempts = attempts + 1 WHERE id = $1`, verID,
		)
		respondError(c, http.StatusBadRequest, "kode verifikasi salah")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	if _, err := tx.Exec(c.Request.Context(),
		`UPDATE email_verifications SET used_at = NOW() WHERE id = $1`, verID,
	); err != nil {
		serverError(c, err)
		return
	}
	if _, err := tx.Exec(c.Request.Context(),
		`UPDATE users SET is_email_verified = TRUE, updated_at = NOW() WHERE id = $1`, u.ID,
	); err != nil {
		serverError(c, err)
		return
	}
	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	token, tokenExp, err := auth.GenerateToken(h.cfg.JWTSecret, h.cfg.JWTExpiryHours, u.ID, u.Username, u.AccountTier)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token": token,
		"expires_at":   tokenExp,
		"user":         u,
	})
}

// ResendVerification generates and sends a fresh 6-digit OTP code via Brevo.
func (h *AuthHandler) ResendVerification(c *gin.Context) {
	if h.mailer == nil || !h.mailer.Enabled() {
		respondError(c, http.StatusBadRequest, "verifikasi email belum diaktifkan")
		return
	}

	var req resendVerificationRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if email == "" {
		respondError(c, http.StatusBadRequest, "email wajib diisi")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var userID uuid.UUID
	var fullName string
	var isEmailVerified bool
	err = tx.QueryRow(c.Request.Context(), `
		SELECT id, full_name, is_email_verified
		FROM users
		WHERE email = $1
		FOR UPDATE
	`, email).Scan(&userID, &fullName, &isEmailVerified)
	if err != nil {
		if isNotFound(err) {
			c.JSON(http.StatusOK, gin.H{"sent": true})
			return
		}
		serverError(c, err)
		return
	}
	if isEmailVerified {
		respondError(c, http.StatusBadRequest, "email sudah terverifikasi, silakan masuk")
		return
	}

	resendCount, lastCreated, err := fetchResendStats(c.Request.Context(), tx, userID)
	if err != nil {
		serverError(c, err)
		return
	}
	if resendCount >= maxEmailResends {
		c.JSON(http.StatusTooManyRequests, gin.H{
			"error":             fmt.Sprintf("batas kirim ulang kode OTP maksimal %d kali per akun telah tercapai", maxEmailResends),
			"resends_used":      resendCount,
			"resends_remaining": 0,
			"max_resends":       maxEmailResends,
		})
		return
	}
	if lastCreated != nil {
		if waitSec := resendCooldownRemaining(*lastCreated, time.Now().UTC()); waitSec > 0 {
			c.JSON(http.StatusTooManyRequests, gin.H{
				"error":               fmt.Sprintf("tunggu %d detik sebelum mengirim ulang kode", waitSec),
				"retry_after_seconds": waitSec,
				"resends_used":        resendCount,
				"resends_remaining":   remainingResends(resendCount),
				"max_resends":         maxEmailResends,
			})
			return
		}
	}

	code, err := generateOTPCode()
	if err != nil {
		serverError(c, err)
		return
	}

	if _, err := tx.Exec(c.Request.Context(), `
		UPDATE email_verifications SET used_at = NOW()
		WHERE user_id = $1 AND used_at IS NULL
	`, userID); err != nil {
		serverError(c, err)
		return
	}

	expiresAt := time.Now().UTC().Add(15 * time.Minute)
	if _, err := tx.Exec(c.Request.Context(), `
		INSERT INTO email_verifications (user_id, code_hash, expires_at, is_resend)
		VALUES ($1, $2, $3, TRUE)
	`, userID, hashOTPCode(userID, code), expiresAt); err != nil {
		serverError(c, err)
		return
	}

	if err := h.mailer.SendVerificationOTP(c.Request.Context(), email, fullName, code); err != nil {
		log.Printf("brevo resend otp failed for %s: %v", email, err)
		respondError(c, http.StatusBadGateway, "gagal mengirim ulang email verifikasi")
		return
	}

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	newUsed := resendCount + 1
	c.JSON(http.StatusOK, gin.H{
		"sent":              true,
		"resends_used":      newUsed,
		"resends_remaining": remainingResends(newUsed),
		"max_resends":       maxEmailResends,
		"cooldown_seconds":  int(emailResendCooldown.Seconds()),
	})
}

// ForgotPassword sends a 6-digit OTP to the worker's registered email for password reset.
func (h *AuthHandler) ForgotPassword(c *gin.Context) {
	if h.mailer == nil || !h.mailer.Enabled() {
		respondError(c, http.StatusBadRequest, "layanan email verifikasi belum diaktifkan")
		return
	}

	var req forgotPasswordRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if !strings.Contains(email, "@") || len(email) < 5 {
		respondError(c, http.StatusBadRequest, "masukkan alamat email yang valid")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var userID uuid.UUID
	var fullName string
	err = tx.QueryRow(c.Request.Context(), `
		SELECT id, full_name
		FROM users
		WHERE email = $1
		FOR UPDATE
	`, email).Scan(&userID, &fullName)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "email belum terdaftar di Mine Pro")
			return
		}
		serverError(c, err)
		return
	}

	var recentCount int
	var lastCreated *time.Time
	err = tx.QueryRow(c.Request.Context(), `
		SELECT COUNT(*) FILTER (WHERE created_at > NOW() - INTERVAL '1 hour'), MAX(created_at)
		FROM password_resets
		WHERE user_id = $1
	`, userID).Scan(&recentCount, &lastCreated)
	if err != nil {
		serverError(c, err)
		return
	}
	if recentCount >= maxEmailResends {
		c.JSON(http.StatusTooManyRequests, gin.H{
			"error":             fmt.Sprintf("batas permintaan reset password maksimal %d kali per jam telah tercapai", maxEmailResends),
			"resends_remaining": 0,
			"max_resends":       maxEmailResends,
		})
		return
	}
	if lastCreated != nil {
		if waitSec := resendCooldownRemaining(*lastCreated, time.Now().UTC()); waitSec > 0 {
			c.JSON(http.StatusTooManyRequests, gin.H{
				"error":               fmt.Sprintf("tunggu %d detik sebelum mengirim ulang kode reset", waitSec),
				"retry_after_seconds": waitSec,
				"resends_remaining":   remainingResends(recentCount),
				"max_resends":         maxEmailResends,
			})
			return
		}
	}

	code, err := generateOTPCode()
	if err != nil {
		serverError(c, err)
		return
	}

	if _, err := tx.Exec(c.Request.Context(), `
		UPDATE password_resets SET used_at = NOW()
		WHERE user_id = $1 AND used_at IS NULL
	`, userID); err != nil {
		serverError(c, err)
		return
	}

	expiresAt := time.Now().UTC().Add(15 * time.Minute)
	if _, err := tx.Exec(c.Request.Context(), `
		INSERT INTO password_resets (user_id, code_hash, expires_at)
		VALUES ($1, $2, $3)
	`, userID, hashOTPCode(userID, code), expiresAt); err != nil {
		serverError(c, err)
		return
	}

	if err := h.mailer.SendPasswordResetOTP(c.Request.Context(), email, fullName, code); err != nil {
		log.Printf("brevo send reset otp failed for %s: %v", email, err)
		respondError(c, http.StatusBadGateway, "gagal mengirim email reset password, silakan coba lagi")
		return
	}

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	newUsed := recentCount + 1
	c.JSON(http.StatusOK, gin.H{
		"sent":              true,
		"email":             email,
		"resends_remaining": remainingResends(newUsed),
		"max_resends":       maxEmailResends,
		"cooldown_seconds":  int(emailResendCooldown.Seconds()),
	})
}

// ResetPassword verifies the 6-digit reset OTP and updates the user's password.
func (h *AuthHandler) ResetPassword(c *gin.Context) {
	var req resetPasswordRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	code := strings.TrimSpace(req.Code)
	if !strings.Contains(email, "@") || len(code) != 6 {
		respondError(c, http.StatusBadRequest, "email dan kode OTP 6 digit wajib diisi")
		return
	}
	if len(req.NewPassword) < 8 {
		respondError(c, http.StatusBadRequest, "password baru minimal 8 karakter")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var userID uuid.UUID
	err = tx.QueryRow(c.Request.Context(),
		`SELECT id FROM users WHERE email = $1 FOR UPDATE`, email,
	).Scan(&userID)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "email tidak ditemukan")
			return
		}
		serverError(c, err)
		return
	}

	var resetID uuid.UUID
	var codeHash string
	var attempts int
	var expiresAt time.Time
	err = tx.QueryRow(c.Request.Context(), `
		SELECT id, code_hash, attempts, expires_at
		FROM password_resets
		WHERE user_id = $1 AND used_at IS NULL
		ORDER BY created_at DESC
		LIMIT 1
	`, userID).Scan(&resetID, &codeHash, &attempts, &expiresAt)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusBadRequest, "kode reset tidak ditemukan, silakan minta kode baru")
			return
		}
		serverError(c, err)
		return
	}

	if attempts >= 5 {
		respondError(c, http.StatusTooManyRequests, "terlalu banyak percobaan salah, silakan minta kode reset baru")
		return
	}
	if time.Now().UTC().After(expiresAt) {
		respondError(c, http.StatusBadRequest, "kode reset kedaluwarsa, silakan kirim ulang kode")
		return
	}

	expectedHash := hashOTPCode(userID, code)
	if subtle.ConstantTimeCompare([]byte(expectedHash), []byte(codeHash)) != 1 {
		_, _ = h.db.Exec(c.Request.Context(),
			`UPDATE password_resets SET attempts = attempts + 1 WHERE id = $1`, resetID,
		)
		respondError(c, http.StatusBadRequest, "kode OTP reset salah")
		return
	}

	passwordHash, err := auth.HashPassword(req.NewPassword)
	if err != nil {
		serverError(c, err)
		return
	}

	if _, err := tx.Exec(c.Request.Context(), `
		UPDATE users
		SET password_hash = $2, is_email_verified = TRUE, updated_at = NOW()
		WHERE id = $1
	`, userID, passwordHash); err != nil {
		serverError(c, err)
		return
	}
	if _, err := tx.Exec(c.Request.Context(),
		`UPDATE password_resets SET used_at = NOW() WHERE id = $1`, resetID,
	); err != nil {
		serverError(c, err)
		return
	}
	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"reset":   true,
		"message": "Password berhasil diubah. Silakan masuk dengan password baru.",
	})
}

// Login authenticates a worker by email or username and password.
func (h *AuthHandler) Login(c *gin.Context) {
	var req loginRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	identifier := strings.ToLower(strings.TrimSpace(req.Identifier))
	if identifier == "" || req.Password == "" {
		respondError(c, http.StatusBadRequest, "identifier and password are required")
		return
	}

	var u models.User
	var passwordHash string
	var isEmailVerified bool
	err := h.db.QueryRow(c.Request.Context(), `
		SELECT id, username, user_code, email, password_hash, full_name, bio, avatar_url, job_title,
		       company_name, site_location, certifications, account_tier, is_verified,
		       is_email_verified, created_at
		FROM users
		WHERE email = $1 OR username = $1
	`, identifier).Scan(
		&u.ID, &u.Username, &u.UserCode, &u.Email, &passwordHash, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified, &isEmailVerified, &u.CreatedAt,
	)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusUnauthorized, "invalid credentials")
			return
		}
		serverError(c, err)
		return
	}

	if !auth.VerifyPassword(req.Password, passwordHash) {
		respondError(c, http.StatusUnauthorized, "invalid credentials")
		return
	}

	if !isEmailVerified && h.mailer != nil && h.mailer.Enabled() {
		resendCount, lastCreated, statsErr := fetchResendStats(c.Request.Context(), h.db, u.ID)
		waitSec := 0
		if statsErr == nil && lastCreated != nil {
			waitSec = resendCooldownRemaining(*lastCreated, time.Now().UTC())
		}
		c.JSON(http.StatusForbidden, gin.H{
			"error":                 "email belum diverifikasi, masukkan kode OTP dari email Anda",
			"requires_verification": true,
			"email":                 u.Email,
			"resends_used":          resendCount,
			"resends_remaining":     remainingResends(resendCount),
			"max_resends":           maxEmailResends,
			"retry_after_seconds":   waitSec,
		})
		return
	}

	u.Certifications = nonNilSlice(u.Certifications)

	token, expiresAt, err := auth.GenerateToken(h.cfg.JWTSecret, h.cfg.JWTExpiryHours, u.ID, u.Username, u.AccountTier)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token": token,
		"expires_at":   expiresAt,
		"user":         u,
	})
}

// Me returns the currently authenticated user's profile with counts.
func (h *AuthHandler) Me(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	var u models.User
	err := h.db.QueryRow(c.Request.Context(), `
		SELECT u.id, u.username, u.user_code, u.email, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier, u.is_verified,
		       (SELECT COUNT(*) FROM follows WHERE following_id = u.id) AS followers_count,
		       (SELECT COUNT(*) FROM follows WHERE follower_id = u.id) AS following_count,
		       (SELECT COUNT(*) FROM friendships WHERE (requester_id = u.id OR addressee_id = u.id) AND status = 'accepted') AS friends_count,
		       (SELECT COUNT(*) FROM posts WHERE author_id = u.id) AS posts_count,
		       u.created_at
		FROM users u
		WHERE u.id = $1
	`, uid).Scan(
		&u.ID, &u.Username, &u.UserCode, &u.Email, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified,
		&u.FollowersCount, &u.FollowingCount, &u.FriendsCount, &u.PostsCount, &u.CreatedAt,
	)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "user not found")
			return
		}
		serverError(c, err)
		return
	}
	u.Certifications = nonNilSlice(u.Certifications)

	c.JSON(http.StatusOK, gin.H{"user": u})
}

func generateOTPCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1000000))
	if err != nil {
		return "", fmt.Errorf("generate otp: %w", err)
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

func hashOTPCode(userID uuid.UUID, code string) string {
	sum := sha256.Sum256([]byte(userID.String() + ":" + code))
	return hex.EncodeToString(sum[:])
}

type rowQuerier interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

func fetchResendStats(ctx context.Context, q rowQuerier, userID uuid.UUID) (int, *time.Time, error) {
	var resendCount int
	var lastCreated *time.Time
	err := q.QueryRow(ctx, `
		SELECT COUNT(*) FILTER (WHERE is_resend), MAX(created_at)
		FROM email_verifications
		WHERE user_id = $1
	`, userID).Scan(&resendCount, &lastCreated)
	return resendCount, lastCreated, err
}

func remainingResends(used int) int {
	rem := maxEmailResends - used
	if rem < 0 {
		return 0
	}
	return rem
}

func resendCooldownRemaining(lastCreated, now time.Time) int {
	if lastCreated.IsZero() {
		return 0
	}
	elapsed := now.Sub(lastCreated)
	if elapsed >= emailResendCooldown {
		return 0
	}
	rem := int((emailResendCooldown - elapsed + time.Second - 1) / time.Second)
	if rem < 1 {
		return 1
	}
	return rem
}
