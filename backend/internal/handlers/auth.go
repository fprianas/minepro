package handlers

import (
	"net/http"
	"regexp"
	"strings"

	"github.com/fprianas/minepro/backend/internal/auth"
	"github.com/fprianas/minepro/backend/internal/config"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"
)

var usernamePattern = regexp.MustCompile(`^[a-z0-9_]{3,32}$`)

// AuthHandler handles registration, login, and current user retrieval.
type AuthHandler struct {
	db  *pgxpool.Pool
	cfg *config.Config
}

// NewAuthHandler constructs an AuthHandler.
func NewAuthHandler(db *pgxpool.Pool, cfg *config.Config) *AuthHandler {
	return &AuthHandler{db: db, cfg: cfg}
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

// Register creates a new worker profile and returns an access token.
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
		respondError(c, http.StatusBadRequest, "username must be 3-32 lowercase letters, numbers, or underscores")
		return
	}
	if !strings.Contains(req.Email, "@") || len(req.Email) < 5 {
		respondError(c, http.StatusBadRequest, "valid email is required")
		return
	}
	if len(req.Password) < 8 {
		respondError(c, http.StatusBadRequest, "password must be at least 8 characters")
		return
	}
	if req.FullName == "" {
		respondError(c, http.StatusBadRequest, "full_name is required")
		return
	}

	hash, err := auth.HashPassword(req.Password)
	if err != nil {
		serverError(c, err)
		return
	}

	var u models.User
	err = h.db.QueryRow(c.Request.Context(), `
		INSERT INTO users (
			username, email, password_hash, full_name, job_title, company_name, site_location, certifications
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		RETURNING id, username, email, full_name, bio, avatar_url, job_title, company_name,
		          site_location, certifications, account_tier, is_verified, created_at
	`, req.Username, req.Email, hash, req.FullName, req.JobTitle, req.CompanyName,
		req.SiteLocation, nonNilSlice(req.Certifications),
	).Scan(
		&u.ID, &u.Username, &u.Email, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified, &u.CreatedAt,
	)
	if err != nil {
		if isUniqueViolation(err) {
			respondError(c, http.StatusConflict, "username or email already exists")
			return
		}
		serverError(c, err)
		return
	}
	u.Certifications = nonNilSlice(u.Certifications)

	token, expiresAt, err := auth.GenerateToken(h.cfg.JWTSecret, h.cfg.JWTExpiryHours, u.ID, u.Username, u.AccountTier)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"access_token": token,
		"expires_at":   expiresAt,
		"user":         u,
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
	err := h.db.QueryRow(c.Request.Context(), `
		SELECT id, username, email, password_hash, full_name, bio, avatar_url, job_title,
		       company_name, site_location, certifications, account_tier, is_verified, created_at
		FROM users
		WHERE email = $1 OR username = $1
	`, identifier).Scan(
		&u.ID, &u.Username, &u.Email, &passwordHash, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified, &u.CreatedAt,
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
		SELECT u.id, u.username, u.email, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier, u.is_verified,
		       (SELECT COUNT(*) FROM follows WHERE following_id = u.id) AS followers_count,
		       (SELECT COUNT(*) FROM follows WHERE follower_id = u.id) AS following_count,
		       (SELECT COUNT(*) FROM friendships WHERE (requester_id = u.id OR addressee_id = u.id) AND status = 'accepted') AS friends_count,
		       (SELECT COUNT(*) FROM posts WHERE author_id = u.id) AS posts_count,
		       u.created_at
		FROM users u
		WHERE u.id = $1
	`, uid).Scan(
		&u.ID, &u.Username, &u.Email, &u.FullName, &u.Bio, &u.AvatarURL,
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
