package handlers

import (
	"net/http"
	"strings"

	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"
)

var validPushPlatforms = map[string]bool{
	"android": true,
	"ios":     true,
	"web":     true,
}

// NotificationHandler manages FCM device push tokens.
type NotificationHandler struct {
	db *pgxpool.Pool
}

// NewNotificationHandler constructs a NotificationHandler.
func NewNotificationHandler(db *pgxpool.Pool) *NotificationHandler {
	return &NotificationHandler{db: db}
}

type registerTokenRequest struct {
	Token    string `json:"token"`
	Platform string `json:"platform"`
}

type unregisterTokenRequest struct {
	Token string `json:"token"`
}

// RegisterToken registers or reassigns an FCM token to the authenticated user.
func (h *NotificationHandler) RegisterToken(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req registerTokenRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}
	req.Token = strings.TrimSpace(req.Token)
	platform := strings.ToLower(strings.TrimSpace(req.Platform))
	if platform == "" {
		platform = "android"
	}
	if req.Token == "" {
		respondError(c, http.StatusBadRequest, "token is required")
		return
	}
	if !validPushPlatforms[platform] {
		respondError(c, http.StatusBadRequest, "platform must be android, ios, or web")
		return
	}

	_, err := h.db.Exec(c.Request.Context(), `
		INSERT INTO push_tokens (user_id, token, platform)
		VALUES ($1, $2, $3)
		ON CONFLICT (token) DO UPDATE
		SET user_id = EXCLUDED.user_id,
		    platform = EXCLUDED.platform,
		    updated_at = NOW()
	`, uid, req.Token, platform)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"registered": true})
}

// UnregisterToken removes an FCM token on logout.
func (h *NotificationHandler) UnregisterToken(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req unregisterTokenRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}
	req.Token = strings.TrimSpace(req.Token)
	if req.Token == "" {
		respondError(c, http.StatusBadRequest, "token is required")
		return
	}

	_, err := h.db.Exec(c.Request.Context(), `
		DELETE FROM push_tokens WHERE user_id = $1 AND token = $2
	`, uid, req.Token)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"unregistered": true})
}
