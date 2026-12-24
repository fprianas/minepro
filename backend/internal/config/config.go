package config

import (
	"fmt"
	"os"
	"strconv"
	"strings"
)

// Config holds runtime configuration loaded from environment variables.
type Config struct {
	Port            string
	Env             string
	DatabaseURL     string
	RedisAddr       string
	RedisPassword   string
	JWTSecret       string
	JWTExpiryHours  int
	MinIOEndpoint   string
	MinIOAccessKey  string
	MinIOSecretKey  string
	MinIOBucket     string
	MinIOUseSSL     bool
	MinIOPublicURL  string
	CORSAllowOrigin         string
	MaxUploadMB             int64
	MaxVoiceUploadMB        int64
	VoiceRetentionDays      int
	ChatImageRetentionDays  int
	BrevoAPIKey             string
	EmailFromAddress        string
	EmailFromName           string
	FirebaseCredentialsFile string
	FirebaseCredentialsJSON string
}

// Load reads environment variables and applies development defaults where safe.
func Load() (*Config, error) {
	cfg := &Config{
		Port:            getEnv("PORT", "8080"),
		Env:             getEnv("ENV", "development"),
		DatabaseURL:     getEnv("DATABASE_URL", "postgres://minepro:minepro_secret@localhost:5432/minepro?sslmode=disable"),
		RedisAddr:       getEnv("REDIS_ADDR", "localhost:6379"),
		RedisPassword:   getEnv("REDIS_PASSWORD", ""),
		JWTSecret:       getEnv("JWT_SECRET", "dev-only-change-me-in-production"),
		JWTExpiryHours:  getEnvInt("JWT_EXPIRY_HOURS", 168),
		MinIOEndpoint:   getEnv("MINIO_ENDPOINT", "localhost:9000"),
		MinIOAccessKey:  getEnv("MINIO_ACCESS_KEY", "minioadmin"),
		MinIOSecretKey:  getEnv("MINIO_SECRET_KEY", "minioadmin"),
		MinIOBucket:     getEnv("MINIO_BUCKET", "minepro-media"),
		MinIOUseSSL:     getEnvBool("MINIO_USE_SSL", false),
		MinIOPublicURL:  strings.TrimRight(getEnv("MINIO_PUBLIC_URL", "http://localhost:9000"), "/"),
		CORSAllowOrigin:         getEnv("CORS_ALLOW_ORIGINS", "*"),
		MaxUploadMB:             int64(getEnvInt("MAX_UPLOAD_MB", 10)),
		MaxVoiceUploadMB:        int64(getEnvInt("MAX_VOICE_UPLOAD_MB", 2)),
		VoiceRetentionDays:      getEnvInt("VOICE_RETENTION_DAYS", 30),
		ChatImageRetentionDays:  getEnvInt("CHAT_IMAGE_RETENTION_DAYS", 30),
		BrevoAPIKey:             getEnv("BREVO_API_KEY", ""),
		EmailFromAddress:        getEnv("EMAIL_FROM_ADDRESS", "noreply@minepro.cloud"),
		EmailFromName:           getEnv("EMAIL_FROM_NAME", "Mine Pro"),
		FirebaseCredentialsFile: getEnv("FIREBASE_CREDENTIALS_FILE", ""),
		FirebaseCredentialsJSON: getEnv("FIREBASE_CREDENTIALS_JSON", ""),
	}

	if cfg.Env == "production" && cfg.JWTSecret == "dev-only-change-me-in-production" {
		return nil, fmt.Errorf("JWT_SECRET must be set in production")
	}

	return cfg, nil
}

func getEnv(key, fallback string) string {
	if val := strings.TrimSpace(os.Getenv(key)); val != "" {
		return val
	}
	return fallback
}

func getEnvInt(key string, fallback int) int {
	raw := strings.TrimSpace(os.Getenv(key))
	if raw == "" {
		return fallback
	}
	v, err := strconv.Atoi(raw)
	if err != nil {
		return fallback
	}
	return v
}

func getEnvBool(key string, fallback bool) bool {
	raw := strings.TrimSpace(os.Getenv(key))
	if raw == "" {
		return fallback
	}
	v, err := strconv.ParseBool(raw)
	if err != nil {
		return fallback
	}
	return v
}
