package handlers

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/auth"
	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/config"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/gorilla/websocket"
	"github.com/jackc/pgx/v5/pgxpool"
)

var wsUpgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 1024,
	CheckOrigin:     func(_ *http.Request) bool { return true },
}

// ChatHandler handles friend-only WhatsApp-style 1-on-1 messaging and WebSocket delivery.
type ChatHandler struct {
	db  *pgxpool.Pool
	cfg *config.Config
	hub *chat.Hub
	fcm *push.FCMClient
}

// NewChatHandler constructs a ChatHandler and wires online presence & typing events on the Hub.
func NewChatHandler(db *pgxpool.Pool, cfg *config.Config, hub *chat.Hub, fcm *push.FCMClient) *ChatHandler {
	h := &ChatHandler{db: db, cfg: cfg, hub: hub, fcm: fcm}
	if hub != nil {
		hub.SetCallbacks(h.handlePresenceChange, h.handleClientEvent)
	}
	return h
}

type wsClientEvent struct {
	Type     string `json:"type"`
	FriendID string `json:"friend_id"`
	IsTyping bool   `json:"is_typing"`
}

func (h *ChatHandler) handlePresenceChange(userID uuid.UUID, online bool) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	friendIDs, err := h.acceptedFriendIDs(ctx, userID)
	if err != nil || len(friendIDs) == 0 {
		return
	}
	h.hub.SendToUsers(friendIDs, gin.H{
		"type":      "presence",
		"user_id":   userID,
		"is_online": online,
	})
}

func (h *ChatHandler) handleClientEvent(userID uuid.UUID, raw []byte) {
	var evt wsClientEvent
	if err := json.Unmarshal(raw, &evt); err != nil {
		return
	}
	if evt.Type != "typing" {
		return
	}
	friendID, err := uuid.Parse(strings.TrimSpace(evt.FriendID))
	if err != nil || friendID == userID {
		return
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()

	accepted, err := h.areAcceptedFriends(ctx, userID, friendID)
	if err != nil || !accepted {
		return
	}

	h.hub.SendToUser(friendID, gin.H{
		"type":      "typing",
		"user_id":   userID,
		"friend_id": friendID,
		"is_typing": evt.IsTyping,
	})
}

func (h *ChatHandler) acceptedFriendIDs(ctx context.Context, userID uuid.UUID) ([]uuid.UUID, error) {
	rows, err := h.db.Query(ctx, `
		SELECT CASE
			WHEN requester_id = $1 THEN addressee_id
			ELSE requester_id
		END AS friend_id
		FROM friendships
		WHERE status = 'accepted'
		  AND (requester_id = $1 OR addressee_id = $1)
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var ids []uuid.UUID
	for rows.Next() {
		var id uuid.UUID
		if err := rows.Scan(&id); err == nil {
			ids = append(ids, id)
		}
	}
	return ids, rows.Err()
}

const maxVoiceDurationMs = 125000 // 2 min + small encoder tolerance

type sendMessageRequest struct {
	Body            string `json:"body"`
	MediaURL        string `json:"media_url"`
	MediaType       string `json:"media_type"`
	MediaObjectKey  string `json:"media_object_key"`
	MediaDurationMs int    `json:"media_duration_ms"`
}

// ServeWS upgrades an authenticated connection to a live WebSocket stream.
func (h *ChatHandler) ServeWS(c *gin.Context) {
	token := strings.TrimSpace(c.Query("token"))
	if token == "" {
		header := strings.TrimSpace(c.GetHeader("Authorization"))
		if parts := strings.SplitN(header, " ", 2); len(parts) == 2 && strings.EqualFold(parts[0], "Bearer") {
			token = strings.TrimSpace(parts[1])
		}
	}
	if token == "" {
		respondError(c, http.StatusUnauthorized, "missing token")
		return
	}

	claims, err := auth.ParseToken(h.cfg.JWTSecret, token)
	if err != nil {
		respondError(c, http.StatusUnauthorized, "invalid token")
		return
	}
	uid, err := uuid.Parse(claims.UserID)
	if err != nil {
		respondError(c, http.StatusUnauthorized, "invalid user id")
		return
	}

	conn, err := wsUpgrader.Upgrade(c.Writer, c.Request, nil)
	if err != nil {
		return
	}
	h.hub.Register(uid, conn)
}

// ListThreads returns all accepted friends ordered by latest chat activity, with unread counts.
func (h *ChatHandler) ListThreads(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier, u.is_verified, u.created_at,
		       (SELECT COUNT(*) FROM chat_messages m2
		        WHERE m2.sender_id = u.id AND m2.recipient_id = $1 AND m2.read_at IS NULL) AS unread_count,
		       lm.id, lm.sender_id, lm.recipient_id, lm.body, lm.media_url,
		       lm.media_type, lm.media_duration_ms, lm.media_expired_at, lm.read_at, lm.created_at
		FROM friendships f
		JOIN users u ON u.id = CASE
			WHEN f.requester_id = $1 THEN f.addressee_id
			ELSE f.requester_id
		END
		LEFT JOIN LATERAL (
			SELECT m.id, m.sender_id, m.recipient_id, m.body, m.media_url,
			       m.media_type, m.media_duration_ms, m.media_expired_at, m.read_at, m.created_at
			FROM chat_messages m
			WHERE LEAST(m.sender_id, m.recipient_id) = LEAST($1::uuid, u.id)
			  AND GREATEST(m.sender_id, m.recipient_id) = GREATEST($1::uuid, u.id)
			ORDER BY m.created_at DESC
			LIMIT 1
		) lm ON TRUE
		WHERE (f.requester_id = $1 OR f.addressee_id = $1)
		  AND f.status = 'accepted'
		ORDER BY COALESCE(lm.created_at, f.updated_at) DESC
	`, uid)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	threads := make([]models.ChatThread, 0)
	totalUnread := 0
	for rows.Next() {
		var t models.ChatThread
		var lmID, lmSender, lmRecipient *uuid.UUID
		var lmBody, lmMedia, lmMediaType *string
		var lmMediaDuration *int
		var lmMediaExpiredAt, lmReadAt, lmCreatedAt *time.Time

		if err := rows.Scan(
			&t.Friend.ID, &t.Friend.Username, &t.Friend.UserCode, &t.Friend.FullName, &t.Friend.Bio,
			&t.Friend.AvatarURL, &t.Friend.JobTitle, &t.Friend.CompanyName,
			&t.Friend.SiteLocation, &t.Friend.Certifications, &t.Friend.AccountTier,
			&t.Friend.IsVerified, &t.Friend.CreatedAt,
			&t.UnreadCount,
			&lmID, &lmSender, &lmRecipient, &lmBody, &lmMedia,
			&lmMediaType, &lmMediaDuration, &lmMediaExpiredAt, &lmReadAt, &lmCreatedAt,
		); err != nil {
			serverError(c, err)
			return
		}
		t.Friend.Certifications = nonNilSlice(t.Friend.Certifications)
		t.Friend.FriendshipStatus = "accepted"
		t.Friend.IsOnline = h.hub != nil && h.hub.IsOnline(t.Friend.ID)
		totalUnread += t.UnreadCount

		if lmID != nil && lmSender != nil && lmRecipient != nil && lmCreatedAt != nil {
			bodyVal := ""
			if lmBody != nil {
				bodyVal = *lmBody
			}
			mediaVal := ""
			if lmMedia != nil {
				mediaVal = *lmMedia
			}
			mediaTypeVal := ""
			if lmMediaType != nil {
				mediaTypeVal = *lmMediaType
			}
			mediaDurVal := 0
			if lmMediaDuration != nil {
				mediaDurVal = *lmMediaDuration
			}
			t.LastMessage = &models.ChatMessage{
				ID:              *lmID,
				SenderID:        *lmSender,
				RecipientID:     *lmRecipient,
				Body:            bodyVal,
				MediaURL:        mediaVal,
				MediaType:       mediaTypeVal,
				MediaDurationMs: mediaDurVal,
				MediaExpiredAt:  lmMediaExpiredAt,
				ReadAt:          lmReadAt,
				CreatedAt:       *lmCreatedAt,
			}
		}
		threads = append(threads, t)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"threads":      threads,
		"total_unread": totalUnread,
	})
}

// ListMessages returns paginated messages between the current user and an accepted friend.
func (h *ChatHandler) ListMessages(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	friendID, err := uuid.Parse(c.Param("friendId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid friend id")
		return
	}

	accepted, err := h.areAcceptedFriends(c.Request.Context(), uid, friendID)
	if err != nil {
		serverError(c, err)
		return
	}
	if !accepted {
		respondError(c, http.StatusForbidden, "chat hanya tersedia untuk teman yang sudah disetujui")
		return
	}

	limit, offset := parsePagination(c, 50, 100)
	rows, err := h.db.Query(c.Request.Context(), `
		SELECT id, sender_id, recipient_id, body, media_url, media_type, media_duration_ms, media_expired_at, read_at, created_at
		FROM chat_messages
		WHERE LEAST(sender_id, recipient_id) = LEAST($1::uuid, $2::uuid)
		  AND GREATEST(sender_id, recipient_id) = GREATEST($1::uuid, $2::uuid)
		ORDER BY created_at DESC
		LIMIT $3 OFFSET $4
	`, uid, friendID, limit, offset)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	messages := make([]models.ChatMessage, 0)
	for rows.Next() {
		var m models.ChatMessage
		if err := rows.Scan(
			&m.ID, &m.SenderID, &m.RecipientID, &m.Body, &m.MediaURL,
			&m.MediaType, &m.MediaDurationMs, &m.MediaExpiredAt, &m.ReadAt, &m.CreatedAt,
		); err != nil {
			serverError(c, err)
			return
		}
		messages = append(messages, m)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"messages": messages, "limit": limit, "offset": offset})
}

// SendMessage persists a message to an accepted friend and broadcasts it over WebSocket.
func (h *ChatHandler) SendMessage(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	friendID, err := uuid.Parse(c.Param("friendId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid friend id")
		return
	}

	accepted, err := h.areAcceptedFriends(c.Request.Context(), uid, friendID)
	if err != nil {
		serverError(c, err)
		return
	}
	if !accepted {
		respondError(c, http.StatusForbidden, "chat hanya tersedia untuk teman yang sudah disetujui")
		return
	}

	var req sendMessageRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}
	req.Body = strings.TrimSpace(req.Body)
	req.MediaURL = strings.TrimSpace(req.MediaURL)
	req.MediaType = strings.ToLower(strings.TrimSpace(req.MediaType))
	req.MediaObjectKey = strings.TrimLeft(strings.TrimSpace(req.MediaObjectKey), "/")
	if req.Body == "" && req.MediaURL == "" {
		respondError(c, http.StatusBadRequest, "body or media_url is required")
		return
	}

	mediaObjectKey := ""
	mediaDurationMs := 0
	if req.MediaURL != "" {
		if req.MediaType == "" {
			req.MediaType = "image"
		}
		if req.MediaType != "image" && req.MediaType != "audio" {
			respondError(c, http.StatusBadRequest, "media_type harus 'image' atau 'audio'")
			return
		}
		if req.MediaType == "audio" {
			if req.MediaDurationMs < 0 || req.MediaDurationMs > maxVoiceDurationMs {
				respondError(c, http.StatusBadRequest, "durasi pesan suara maksimal 2 menit")
				return
			}
			mediaDurationMs = req.MediaDurationMs
			if strings.HasPrefix(req.MediaObjectKey, "voice/") && !strings.Contains(req.MediaObjectKey, "..") {
				mediaObjectKey = req.MediaObjectKey
			}
		} else if req.MediaType == "image" {
			if strings.HasPrefix(req.MediaObjectKey, "chat_images/") && !strings.Contains(req.MediaObjectKey, "..") {
				mediaObjectKey = req.MediaObjectKey
			}
		}
	} else {
		req.MediaType = ""
	}

	var msg models.ChatMessage
	err = h.db.QueryRow(c.Request.Context(), `
		INSERT INTO chat_messages (sender_id, recipient_id, body, media_url, media_type, media_object_key, media_duration_ms)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
		RETURNING id, sender_id, recipient_id, body, media_url, media_type, media_duration_ms, media_expired_at, read_at, created_at
	`, uid, friendID, req.Body, req.MediaURL, req.MediaType, mediaObjectKey, mediaDurationMs).Scan(
		&msg.ID, &msg.SenderID, &msg.RecipientID, &msg.Body, &msg.MediaURL,
		&msg.MediaType, &msg.MediaDurationMs, &msg.MediaExpiredAt, &msg.ReadAt, &msg.CreatedAt,
	)
	if err != nil {
		serverError(c, err)
		return
	}

	var sender models.User
	senderErr := h.db.QueryRow(c.Request.Context(), `
		SELECT id, username, user_code, full_name, bio, avatar_url, job_title,
		       company_name, site_location, certifications, account_tier, is_verified, created_at
		FROM users
		WHERE id = $1
	`, uid).Scan(
		&sender.ID, &sender.Username, &sender.UserCode, &sender.FullName, &sender.Bio, &sender.AvatarURL,
		&sender.JobTitle, &sender.CompanyName, &sender.SiteLocation, &sender.Certifications,
		&sender.AccountTier, &sender.IsVerified, &sender.CreatedAt,
	)
	if senderErr == nil {
		sender.Certifications = nonNilSlice(sender.Certifications)
		sender.FriendshipStatus = "accepted"
	}

	event := gin.H{
		"type":    "new_message",
		"message": msg,
	}
	if senderErr == nil {
		event["sender"] = sender
	}
	h.hub.SendToUser(friendID, event)
	h.hub.SendToUser(uid, event)

	if h.fcm != nil && h.fcm.Enabled() && senderErr == nil {
		preview := msg.Body
		if preview == "" {
			if msg.MediaType == "audio" {
				if msg.MediaDurationMs > 0 {
					secs := msg.MediaDurationMs / 1000
					preview = fmt.Sprintf("🎤 Pesan suara (%d:%02d)", secs/60, secs%60)
				} else {
					preview = "🎤 Pesan suara"
				}
			} else {
				preview = "Mengirim foto"
			}
		}
		h.fcm.SendAsync(h.db, friendID, sender.FullName, preview, map[string]string{
			"type":            "new_message",
			"message_id":      msg.ID.String(),
			"friend_id":       uid.String(),
			"sender_username": sender.Username,
		})
	}

	c.JSON(http.StatusCreated, gin.H{"message": msg})
}

// MarkRead marks all incoming messages from friendId as read and notifies the sender via WebSocket.
func (h *ChatHandler) MarkRead(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	friendID, err := uuid.Parse(c.Param("friendId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid friend id")
		return
	}

	accepted, err := h.areAcceptedFriends(c.Request.Context(), uid, friendID)
	if err != nil {
		serverError(c, err)
		return
	}
	if !accepted {
		respondError(c, http.StatusForbidden, "chat hanya tersedia untuk teman yang sudah disetujui")
		return
	}

	now := time.Now().UTC()
	tag, err := h.db.Exec(c.Request.Context(), `
		UPDATE chat_messages
		SET read_at = $3
		WHERE sender_id = $1 AND recipient_id = $2 AND read_at IS NULL
	`, friendID, uid, now)
	if err != nil {
		serverError(c, err)
		return
	}

	if tag.RowsAffected() > 0 {
		h.hub.SendToUser(friendID, gin.H{
			"type":       "messages_read",
			"by_user_id": uid,
			"friend_id":  friendID,
			"read_at":    now,
		})
	}

	c.JSON(http.StatusOK, gin.H{"marked_count": tag.RowsAffected()})
}

func (h *ChatHandler) areAcceptedFriends(ctx context.Context, a, b uuid.UUID) (bool, error) {
	if a == b {
		return false, nil
	}
	var accepted bool
	err := h.db.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM friendships
			WHERE status = 'accepted'
			  AND LEAST(requester_id, addressee_id) = LEAST($1::uuid, $2::uuid)
			  AND GREATEST(requester_id, addressee_id) = GREATEST($1::uuid, $2::uuid)
		)
	`, a, b).Scan(&accepted)
	return accepted, err
}
