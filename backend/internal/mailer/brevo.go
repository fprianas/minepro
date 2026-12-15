package mailer

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"html"
	"io"
	"net/http"
	"strings"
	"time"
)

const brevoEndpoint = "https://api.brevo.com/v3/smtp/email"

// BrevoMailer sends transactional emails through Brevo API v3.
type BrevoMailer struct {
	apiKey     string
	fromEmail  string
	fromName   string
	httpClient *http.Client
}

// NewBrevoMailer creates a BrevoMailer instance. If apiKey is empty, Enabled() returns false.
func NewBrevoMailer(apiKey, fromEmail, fromName string) *BrevoMailer {
	return &BrevoMailer{
		apiKey:     strings.TrimSpace(apiKey),
		fromEmail:  strings.TrimSpace(fromEmail),
		fromName:   strings.TrimSpace(fromName),
		httpClient: &http.Client{Timeout: 10 * time.Second},
	}
}

// Enabled reports whether Brevo transactional email sending is configured.
func (m *BrevoMailer) Enabled() bool {
	return m != nil && m.apiKey != "" && m.fromEmail != ""
}

type brevoPerson struct {
	Name  string `json:"name,omitempty"`
	Email string `json:"email"`
}

type brevoEmailRequest struct {
	Sender      brevoPerson   `json:"sender"`
	To          []brevoPerson `json:"to"`
	Subject     string        `json:"subject"`
	HTMLContent string        `json:"htmlContent"`
	TextContent string        `json:"textContent"`
}

// SendVerificationOTP sends a 6-digit email verification code via Brevo.
func (m *BrevoMailer) SendVerificationOTP(ctx context.Context, toEmail, toName, code string) error {
	return m.sendOTPEmail(
		ctx,
		toEmail,
		toName,
		code,
		fmt.Sprintf("%s - Kode Verifikasi Mine Pro", code),
		"Gunakan kode verifikasi berikut untuk mengaktifkan akun Mine Pro Anda (berlaku 15 menit):",
		"Jika Anda tidak merasa mendaftar di Mine Pro, abaikan email ini.",
	)
}

// SendPasswordResetOTP sends a 6-digit password reset code via Brevo.
func (m *BrevoMailer) SendPasswordResetOTP(ctx context.Context, toEmail, toName, code string) error {
	return m.sendOTPEmail(
		ctx,
		toEmail,
		toName,
		code,
		fmt.Sprintf("%s - Kode Reset Password Mine Pro", code),
		"Gunakan kode verifikasi berikut untuk mengatur ulang password akun Mine Pro Anda (berlaku 15 menit):",
		"Jika Anda tidak meminta reset password Mine Pro, abaikan email ini. Password akun Anda tidak akan berubah.",
	)
}

func (m *BrevoMailer) sendOTPEmail(
	ctx context.Context,
	toEmail, toName, code, subject, introLine, footerNote string,
) error {
	if !m.Enabled() {
		return fmt.Errorf("brevo mailer is not configured")
	}

	safeName := html.EscapeString(strings.TrimSpace(toName))
	if safeName == "" {
		safeName = "Rekan Tambang"
	}

	htmlBody := fmt.Sprintf(`<!doctype html>
<html>
<body style="font-family:Arial,sans-serif;background:#0B141A;color:#E9EDEF;padding:24px;">
  <div style="max-width:480px;margin:0 auto;background:#111B21;border:1px solid #2A3942;border-radius:12px;padding:24px;">
    <h2 style="color:#F5A600;margin-top:0;">Mine Pro</h2>
    <p>Halo <strong>%s</strong>,</p>
    <p>%s</p>
    <div style="background:#1F2C34;border:1px solid #F5A600;border-radius:8px;padding:16px;text-align:center;font-size:28px;font-weight:bold;letter-spacing:6px;color:#F5A600;margin:20px 0;">
      %s
    </div>
    <p style="color:#8696A0;font-size:12px;">%s</p>
  </div>
</body>
</html>`, safeName, html.EscapeString(introLine), code, html.EscapeString(footerNote))

	textBody := fmt.Sprintf(
		"Halo %s,\n\n%s\nKode OTP: %s\n\n%s\n",
		safeName, introLine, code, footerNote,
	)

	payload := brevoEmailRequest{
		Sender:      brevoPerson{Name: m.fromName, Email: m.fromEmail},
		To:          []brevoPerson{{Name: toName, Email: toEmail}},
		Subject:     subject,
		HTMLContent: htmlBody,
		TextContent: textBody,
	}

	raw, err := json.Marshal(payload)
	if err != nil {
		return fmt.Errorf("marshal brevo payload: %w", err)
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, brevoEndpoint, bytes.NewReader(raw))
	if err != nil {
		return fmt.Errorf("create brevo request: %w", err)
	}
	req.Header.Set("accept", "application/json")
	req.Header.Set("content-type", "application/json")
	req.Header.Set("api-key", m.apiKey)

	resp, err := m.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("send brevo request: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		bodyBytes, _ := io.ReadAll(io.LimitReader(resp.Body, 1024))
		return fmt.Errorf("brevo returned %d: %s", resp.StatusCode, strings.TrimSpace(string(bodyBytes)))
	}
	return nil
}
