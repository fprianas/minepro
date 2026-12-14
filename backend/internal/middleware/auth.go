package middleware

import (
	"net/http"
	"strings"

	"github.com/fprianas/minepro/backend/internal/auth"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

const ContextUserIDKey = "userID"

// RequireAuth ensures the request includes a valid Bearer JWT.
func RequireAuth(jwtSecret string) gin.HandlerFunc {
	return func(c *gin.Context) {
		userID, ok := extractUserID(c, jwtSecret)
		if !ok {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "unauthorized"})
			return
		}
		c.Set(ContextUserIDKey, userID)
		c.Next()
	}
}

// OptionalAuth extracts the authenticated user ID if a valid Bearer JWT is present.
func OptionalAuth(jwtSecret string) gin.HandlerFunc {
	return func(c *gin.Context) {
		if userID, ok := extractUserID(c, jwtSecret); ok {
			c.Set(ContextUserIDKey, userID)
		}
		c.Next()
	}
}

// CurrentUserID retrieves the authenticated user's UUID from the Gin context.
func CurrentUserID(c *gin.Context) (uuid.UUID, bool) {
	val, exists := c.Get(ContextUserIDKey)
	if !exists {
		return uuid.Nil, false
	}
	uid, ok := val.(uuid.UUID)
	return uid, ok && uid != uuid.Nil
}

func extractUserID(c *gin.Context, jwtSecret string) (uuid.UUID, bool) {
	header := strings.TrimSpace(c.GetHeader("Authorization"))
	if header == "" {
		return uuid.Nil, false
	}
	parts := strings.SplitN(header, " ", 2)
	if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") {
		return uuid.Nil, false
	}
	claims, err := auth.ParseToken(jwtSecret, strings.TrimSpace(parts[1]))
	if err != nil {
		return uuid.Nil, false
	}
	uid, err := uuid.Parse(claims.UserID)
	if err != nil {
		return uuid.Nil, false
	}
	return uid, true
}
