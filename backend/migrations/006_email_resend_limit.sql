-- Track explicit email verification resends separately from the initial registration OTP

ALTER TABLE email_verifications
    ADD COLUMN IF NOT EXISTS is_resend BOOLEAN NOT NULL DEFAULT FALSE;
