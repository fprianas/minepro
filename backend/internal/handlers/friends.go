package handlers

import (
	"net/http"

	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// FriendHandler manages friend suggestions, friend requests, and accepted friendships.
type FriendHandler struct {
	db  *pgxpool.Pool
	fcm *push.FCMClient
	hub *chat.Hub
}

// NewFriendHandler constructs a FriendHandler.
func NewFriendHandler(db *pgxpool.Pool, fcm *push.FCMClient, hub *chat.Hub) *FriendHandler {
	return &FriendHandler{db: db, fcm: fcm, hub: hub}
}

// Suggestions returns mining workers who are not yet friends or pending with the current user.
func (h *FriendHandler) Suggestions(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	limit, offset := parsePagination(c, 15, 50)

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier,
		       u.is_verified, u.created_at
		FROM users u
		CROSS JOIN (SELECT company_name, site_location FROM users WHERE id = $1) me
		WHERE u.id <> $1
		  AND NOT EXISTS (
		      SELECT 1 FROM friendships f
		      WHERE ((f.requester_id = $1 AND f.addressee_id = u.id)
		          OR (f.addressee_id = $1 AND f.requester_id = u.id))
		        AND f.status IN ('pending', 'accepted')
		  )
		ORDER BY
		  (u.site_location <> '' AND u.site_location = me.site_location) DESC,
		  (u.company_name <> '' AND u.company_name = me.company_name) DESC,
		  u.created_at DESC
		LIMIT $2 OFFSET $3
	`, uid, limit, offset)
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
			&u.AccountTier, &u.IsVerified, &u.CreatedAt,
		); err != nil {
			serverError(c, err)
			return
		}
		u.Certifications = nonNilSlice(u.Certifications)
		u.FriendshipStatus = "none"
		users = append(users, u)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"suggestions": users, "limit": limit, "offset": offset})
}

// ListFriends returns all accepted friends of the current user.
func (h *FriendHandler) ListFriends(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	limit, offset := parsePagination(c, 50, 100)

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier,
		       u.is_verified, u.created_at
		FROM friendships f
		JOIN users u ON u.id = CASE
			WHEN f.requester_id = $1 THEN f.addressee_id
			ELSE f.requester_id
		END
		WHERE (f.requester_id = $1 OR f.addressee_id = $1)
		  AND f.status = 'accepted'
		ORDER BY f.updated_at DESC
		LIMIT $2 OFFSET $3
	`, uid, limit, offset)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	friends := make([]models.User, 0)
	for rows.Next() {
		var u models.User
		if err := rows.Scan(
			&u.ID, &u.Username, &u.UserCode, &u.FullName, &u.Bio, &u.AvatarURL,
			&u.JobTitle, &u.CompanyName, &u.SiteLocation, &u.Certifications,
			&u.AccountTier, &u.IsVerified, &u.CreatedAt,
		); err != nil {
			serverError(c, err)
			return
		}
		u.Certifications = nonNilSlice(u.Certifications)
		u.FriendshipStatus = "accepted"
		friends = append(friends, u)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"friends": friends, "limit": limit, "offset": offset})
}

// ListRequests returns incoming and outgoing pending friend requests.
func (h *FriendHandler) ListRequests(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT f.id,
		       CASE WHEN f.addressee_id = $1 THEN 'incoming' ELSE 'outgoing' END AS direction,
		       f.created_at,
		       u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier,
		       u.is_verified, u.created_at
		FROM friendships f
		JOIN users u ON u.id = CASE
			WHEN f.addressee_id = $1 THEN f.requester_id
			ELSE f.addressee_id
		END
		WHERE (f.addressee_id = $1 OR f.requester_id = $1)
		  AND f.status = 'pending'
		ORDER BY f.created_at DESC
	`, uid)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	incoming := make([]models.FriendRequestItem, 0)
	outgoing := make([]models.FriendRequestItem, 0)
	for rows.Next() {
		var item models.FriendRequestItem
		if err := rows.Scan(
			&item.ID, &item.Direction, &item.CreatedAt,
			&item.User.ID, &item.User.Username, &item.User.UserCode, &item.User.FullName, &item.User.Bio,
			&item.User.AvatarURL, &item.User.JobTitle, &item.User.CompanyName,
			&item.User.SiteLocation, &item.User.Certifications, &item.User.AccountTier,
			&item.User.IsVerified, &item.User.CreatedAt,
		); err != nil {
			serverError(c, err)
			return
		}
		item.User.Certifications = nonNilSlice(item.User.Certifications)
		if item.Direction == "incoming" {
			item.User.FriendshipStatus = "pending_received"
			incoming = append(incoming, item)
		} else {
			item.User.FriendshipStatus = "pending_sent"
			outgoing = append(outgoing, item)
		}
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"incoming": incoming,
		"outgoing": outgoing,
	})
}

// SendRequest sends a friend request to target user ID (or auto-accepts if target already requested).
func (h *FriendHandler) SendRequest(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	targetID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}
	if targetID == uid {
		respondError(c, http.StatusBadRequest, "cannot add yourself as friend")
		return
	}

	var existingID uuid.UUID
	var existingReq uuid.UUID
	var existingStatus string
	err = h.db.QueryRow(c.Request.Context(), `
		SELECT id, requester_id, status
		FROM friendships
		WHERE LEAST(requester_id, addressee_id) = LEAST($1::uuid, $2::uuid)
		  AND GREATEST(requester_id, addressee_id) = GREATEST($1::uuid, $2::uuid)
	`, uid, targetID).Scan(&existingID, &existingReq, &existingStatus)

	if err != nil && err != pgx.ErrNoRows {
		serverError(c, err)
		return
	}

	if err == pgx.ErrNoRows {
		_, insErr := h.db.Exec(c.Request.Context(), `
			INSERT INTO friendships (requester_id, addressee_id, status)
			VALUES ($1, $2, 'pending')
		`, uid, targetID)
		if insErr != nil {
			if isForeignKeyViolation(insErr) {
				respondError(c, http.StatusNotFound, "target user not found")
				return
			}
			serverError(c, insErr)
			return
		}
		if h.hub != nil {
			h.hub.SendToUser(targetID, gin.H{"type": "friend_request", "user_id": uid})
		}
		if h.fcm != nil && h.fcm.Enabled() {
			var senderName, senderUsername string
			if err := h.db.QueryRow(c.Request.Context(),
				`SELECT full_name, username FROM users WHERE id = $1`, uid,
			).Scan(&senderName, &senderUsername); err == nil {
				h.fcm.SendAsync(h.db, targetID, "Permintaan Pertemanan Baru",
					senderName+" ingin berteman dengan Anda di Mine Pro",
					map[string]string{"type": "friend_request", "user_id": uid.String(), "username": senderUsername},
				)
			}
		}
		c.JSON(http.StatusCreated, gin.H{"friendship_status": "pending_sent"})
		return
	}

	switch existingStatus {
	case "accepted":
		c.JSON(http.StatusOK, gin.H{"friendship_status": "accepted"})
	case "pending":
		if existingReq == targetID {
			// Target already sent us a request; auto-accept for a smooth UX.
			if _, upErr := h.db.Exec(c.Request.Context(), `
				UPDATE friendships SET status = 'accepted', updated_at = NOW() WHERE id = $1
			`, existingID); upErr != nil {
				serverError(c, upErr)
				return
			}
			if h.hub != nil {
				h.hub.SendToUser(targetID, gin.H{"type": "friend_accepted", "user_id": uid})
			}
			c.JSON(http.StatusOK, gin.H{"friendship_status": "accepted"})
			return
		}
		c.JSON(http.StatusOK, gin.H{"friendship_status": "pending_sent"})
	default:
		// Re-open previously declined friendship as a new request from uid.
		if _, upErr := h.db.Exec(c.Request.Context(), `
			UPDATE friendships
			SET requester_id = $2, addressee_id = $3, status = 'pending', updated_at = NOW()
			WHERE id = $1
		`, existingID, uid, targetID); upErr != nil {
			serverError(c, upErr)
			return
		}
		c.JSON(http.StatusOK, gin.H{"friendship_status": "pending_sent"})
	}
}

// AcceptRequest accepts an incoming pending friend request from userId.
func (h *FriendHandler) AcceptRequest(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	requesterID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}

	tag, err := h.db.Exec(c.Request.Context(), `
		UPDATE friendships
		SET status = 'accepted', updated_at = NOW()
		WHERE requester_id = $1 AND addressee_id = $2 AND status = 'pending'
	`, requesterID, uid)
	if err != nil {
		serverError(c, err)
		return
	}
	if tag.RowsAffected() == 0 {
		respondError(c, http.StatusNotFound, "pending friend request not found")
		return
	}

	if h.hub != nil {
		h.hub.SendToUser(requesterID, gin.H{"type": "friend_accepted", "user_id": uid})
	}
	if h.fcm != nil && h.fcm.Enabled() {
		var accepterName, accepterUsername string
		if err := h.db.QueryRow(c.Request.Context(),
			`SELECT full_name, username FROM users WHERE id = $1`, uid,
		).Scan(&accepterName, &accepterUsername); err == nil {
			h.fcm.SendAsync(h.db, requesterID, "Pertemanan Disetujui",
				accepterName+" menerima permintaan teman Anda. Sekarang kalian bisa saling chat & lihat feed!",
				map[string]string{"type": "friend_accepted", "user_id": uid.String(), "username": accepterUsername},
			)
		}
	}

	c.JSON(http.StatusOK, gin.H{"friendship_status": "accepted"})
}

// DeclineRequest declines an incoming pending friend request from userId.
func (h *FriendHandler) DeclineRequest(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	requesterID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}

	tag, err := h.db.Exec(c.Request.Context(), `
		UPDATE friendships
		SET status = 'declined', updated_at = NOW()
		WHERE requester_id = $1 AND addressee_id = $2 AND status = 'pending'
	`, requesterID, uid)
	if err != nil {
		serverError(c, err)
		return
	}
	if tag.RowsAffected() == 0 {
		respondError(c, http.StatusNotFound, "pending friend request not found")
		return
	}

	c.JSON(http.StatusOK, gin.H{"friendship_status": "none"})
}

// RemoveFriend removes an existing friendship or cancels a pending request.
func (h *FriendHandler) RemoveFriend(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	targetID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(), `
		DELETE FROM friendships
		WHERE LEAST(requester_id, addressee_id) = LEAST($1::uuid, $2::uuid)
		  AND GREATEST(requester_id, addressee_id) = GREATEST($1::uuid, $2::uuid)
	`, uid, targetID); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"friendship_status": "none"})
}
