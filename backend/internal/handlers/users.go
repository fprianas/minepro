package handlers

import (
	"net/http"
	"strings"

	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

// UserHandler handles worker profiles, search, and follow relationships.
type UserHandler struct {
	db *pgxpool.Pool
}

// NewUserHandler constructs a UserHandler.
func NewUserHandler(db *pgxpool.Pool) *UserHandler {
	return &UserHandler{db: db}
}

type updateProfileRequest struct {
	FullName       *string   `json:"full_name"`
	Bio            *string   `json:"bio"`
	AvatarURL      *string   `json:"avatar_url"`
	JobTitle       *string   `json:"job_title"`
	CompanyName    *string   `json:"company_name"`
	SiteLocation   *string   `json:"site_location"`
	Certifications *[]string `json:"certifications"`
}

const friendshipStatusExpr = `
	COALESCE((
		SELECT CASE
			WHEN f.status = 'accepted' THEN 'accepted'
			WHEN f.status = 'pending' AND f.requester_id = $2 THEN 'pending_sent'
			WHEN f.status = 'pending' AND f.addressee_id = $2 THEN 'pending_received'
			ELSE 'none'
		END
		FROM friendships f
		WHERE $2 IS NOT NULL
		  AND LEAST(f.requester_id, f.addressee_id) = LEAST($2::uuid, u.id)
		  AND GREATEST(f.requester_id, f.addressee_id) = GREATEST($2::uuid, u.id)
	), 'none')
`

// GetByUsername returns a worker's public profile.
func (h *UserHandler) GetByUsername(c *gin.Context) {
	username := strings.ToLower(strings.TrimSpace(c.Param("username")))
	h.getProfileByWhere(c, "u.username = $1", username)
}

// GetByCode returns a worker's public profile by their 5-character MinePro ID code.
func (h *UserHandler) GetByCode(c *gin.Context) {
	code := NormalizeUserCode(c.Param("code"))
	if len(code) != UserCodeLength {
		respondError(c, http.StatusBadRequest, "kode user harus 5 karakter huruf/angka")
		return
	}
	h.getProfileByWhere(c, "u.user_code = $1", code)
}

func (h *UserHandler) getProfileByWhere(c *gin.Context, whereClause string, value string) {
	viewerID, hasViewer := middleware.CurrentUserID(c)

	var viewerArg any
	if hasViewer {
		viewerArg = viewerID
	}

	var u models.User
	err := h.db.QueryRow(c.Request.Context(), `
		SELECT u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier, u.is_verified,
		       (SELECT COUNT(*) FROM follows WHERE following_id = u.id) AS followers_count,
		       (SELECT COUNT(*) FROM follows WHERE follower_id = u.id) AS following_count,
		       (SELECT COUNT(*) FROM friendships WHERE (requester_id = u.id OR addressee_id = u.id) AND status = 'accepted') AS friends_count,
		       (SELECT COUNT(*) FROM posts WHERE author_id = u.id) AS posts_count,
		       COALESCE((SELECT TRUE FROM follows WHERE follower_id = $2 AND following_id = u.id), FALSE) AS is_following,
		       `+friendshipStatusExpr+` AS friendship_status,
		       u.created_at
		FROM users u
		WHERE `+whereClause+`
	`, value, viewerArg).Scan(
		&u.ID, &u.Username, &u.UserCode, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified,
		&u.FollowersCount, &u.FollowingCount, &u.FriendsCount, &u.PostsCount,
		&u.IsFollowing, &u.FriendshipStatus, &u.CreatedAt,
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

// UpdateMe updates the authenticated worker's profile fields.
func (h *UserHandler) UpdateMe(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req updateProfileRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	var certsArg any
	if req.Certifications != nil {
		certsArg = nonNilSlice(*req.Certifications)
	}

	if req.FullName != nil && strings.TrimSpace(*req.FullName) == "" {
		respondError(c, http.StatusBadRequest, "full_name cannot be empty")
		return
	}

	var u models.User
	err := h.db.QueryRow(c.Request.Context(), `
		UPDATE users
		SET full_name      = COALESCE(NULLIF(BTRIM($2), ''), full_name),
		    bio            = COALESCE($3, bio),
		    avatar_url     = COALESCE($4, avatar_url),
		    job_title      = COALESCE($5, job_title),
		    company_name   = COALESCE($6, company_name),
		    site_location  = COALESCE($7, site_location),
		    certifications = COALESCE($8, certifications),
		    updated_at     = NOW()
		WHERE id = $1
		RETURNING id, username, user_code, email, full_name, bio, avatar_url, job_title,
		          company_name, site_location, certifications, account_tier, is_verified, created_at
	`, uid, req.FullName, req.Bio, req.AvatarURL, req.JobTitle, req.CompanyName, req.SiteLocation, certsArg).Scan(
		&u.ID, &u.Username, &u.UserCode, &u.Email, &u.FullName, &u.Bio, &u.AvatarURL,
		&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
		&u.AccountTier, &u.IsVerified, &u.CreatedAt,
	)
	if err != nil {
		serverError(c, err)
		return
	}
	u.Certifications = nonNilSlice(u.Certifications)

	c.JSON(http.StatusOK, gin.H{"user": u})
}

// SearchUsers searches mining workers by name, username, job title, company, or site.
func (h *UserHandler) SearchUsers(c *gin.Context) {
	q := strings.TrimSpace(c.Query("q"))
	limit, offset := parsePagination(c, 20, 50)
	viewerID, hasViewer := middleware.CurrentUserID(c)

	var viewerArg any
	if hasViewer {
		viewerArg = viewerID
	}

	pattern := "%" + q + "%"
	normalizedCode := NormalizeUserCode(q)
	codePattern := "%" + normalizedCode + "%"
	rows, err := h.db.Query(c.Request.Context(), `
		SELECT u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier, u.is_verified,
		       COALESCE((SELECT TRUE FROM follows WHERE follower_id = $4 AND following_id = u.id), FALSE) AS is_following,
		       COALESCE((
		           SELECT CASE
		               WHEN f.status = 'accepted' THEN 'accepted'
		               WHEN f.status = 'pending' AND f.requester_id = $4 THEN 'pending_sent'
		               WHEN f.status = 'pending' AND f.addressee_id = $4 THEN 'pending_received'
		               ELSE 'none'
		           END
		           FROM friendships f
		           WHERE $4 IS NOT NULL
		             AND LEAST(f.requester_id, f.addressee_id) = LEAST($4::uuid, u.id)
		             AND GREATEST(f.requester_id, f.addressee_id) = GREATEST($4::uuid, u.id)
		       ), 'none') AS friendship_status,
		       u.created_at
		FROM users u
		WHERE ($1 = '%%' OR
		       u.username ILIKE $1 OR
		       u.user_code ILIKE $5 OR
		       u.full_name ILIKE $1 OR
		       u.job_title ILIKE $1 OR
		       u.company_name ILIKE $1 OR
		       u.site_location ILIKE $1)
		  AND ($4::uuid IS NULL OR u.id <> $4::uuid)
		ORDER BY (u.user_code = $6) DESC, u.created_at DESC
		LIMIT $2 OFFSET $3
	`, pattern, limit, offset, viewerArg, codePattern, normalizedCode)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	users := make([]models.User, 0)
	for rows.Next() {
		var u models.User
		if err := rows.Scan(
			&u.ID, &u.Username, &u.UserCode, &u.FullName, &u.Bio, &u.AvatarURL,
			&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
			&u.AccountTier, &u.IsVerified, &u.IsFollowing, &u.FriendshipStatus, &u.CreatedAt,
		); err != nil {
			serverError(c, err)
			return
		}
		u.Certifications = nonNilSlice(u.Certifications)
		users = append(users, u)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"users": users, "limit": limit, "offset": offset})
}

// Follow makes the current user follow target user ID.
func (h *UserHandler) Follow(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	targetID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}
	if targetID == uid {
		respondError(c, http.StatusBadRequest, "cannot follow yourself")
		return
	}

	_, err = h.db.Exec(c.Request.Context(), `
		INSERT INTO follows (follower_id, following_id)
		VALUES ($1, $2)
		ON CONFLICT DO NOTHING
	`, uid, targetID)
	if err != nil {
		if isForeignKeyViolation(err) {
			respondError(c, http.StatusNotFound, "target user not found")
			return
		}
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"following": true})
}

// Unfollow removes the follow relationship.
func (h *UserHandler) Unfollow(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	targetID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}

	_, err = h.db.Exec(c.Request.Context(), `
		DELETE FROM follows WHERE follower_id = $1 AND following_id = $2
	`, uid, targetID)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"following": false})
}
