package handlers

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

var validPostCategories = map[string]bool{
	"general":         true,
	"safety_k3":       true,
	"heavy_equipment": true,
	"mining_ops":      true,
	"career":          true,
}

var validVisibilities = map[string]bool{
	"friends": true,
	"public":  true,
}

// PostHandler handles feed, posts, likes, bookmarks, and comments.
type PostHandler struct {
	db  *pgxpool.Pool
	fcm *push.FCMClient
	hub *chat.Hub
}

// NewPostHandler constructs a PostHandler.
func NewPostHandler(db *pgxpool.Pool, fcm *push.FCMClient, hub *chat.Hub) *PostHandler {
	return &PostHandler{db: db, fcm: fcm, hub: hub}
}

type createPostRequest struct {
	Category    string   `json:"category"`
	Visibility  string   `json:"visibility"`
	Content     string   `json:"content"`
	MediaURLs   []string `json:"media_urls"`
	LocationTag string   `json:"location_tag"`
}

type updatePostRequest struct {
	Category    *string   `json:"category"`
	Visibility  *string   `json:"visibility"`
	Content     *string   `json:"content"`
	MediaURLs   *[]string `json:"media_urls"`
	LocationTag *string   `json:"location_tag"`
}

type createCommentRequest struct {
	Content string `json:"content"`
}

const areFriendsSQL = `
	EXISTS (
		SELECT 1 FROM friendships fr
		WHERE fr.status = 'accepted'
		  AND LEAST(fr.requester_id, fr.addressee_id) = LEAST($1::uuid, p.author_id)
		  AND GREATEST(fr.requester_id, fr.addressee_id) = GREATEST($1::uuid, p.author_id)
	)
`

// ListFeed returns paginated posts visible to the viewer.
// feed=friends (default when authenticated) shows own + accepted friends' posts.
// feed=all shows public posts plus own/friends' posts.
func (h *PostHandler) ListFeed(c *gin.Context) {
	feed := strings.ToLower(strings.TrimSpace(c.DefaultQuery("feed", "friends")))
	category := strings.ToLower(strings.TrimSpace(c.Query("category")))
	author := strings.ToLower(strings.TrimSpace(c.Query("author")))
	q := strings.TrimSpace(c.Query("q"))
	limit, offset := parsePagination(c, 20, 50)

	viewerID, hasViewer := middleware.CurrentUserID(c)
	if (feed == "friends" || feed == "following") && !hasViewer {
		feed = "all"
	}
	if category != "" && !validPostCategories[category] {
		respondError(c, http.StatusBadRequest, "invalid category")
		return
	}

	var viewerArg any
	if hasViewer {
		viewerArg = viewerID
	}

	pattern := "%" + q + "%"
	rows, err := h.db.Query(c.Request.Context(), `
		SELECT p.id, p.category, p.visibility, p.content, p.media_urls, p.location_tag,
		       p.likes_count, p.comments_count, p.created_at, p.updated_at,
		       u.id, u.username, u.user_code, u.full_name, u.avatar_url, u.job_title, u.company_name, u.site_location, u.is_verified,
		       COALESCE((SELECT TRUE FROM post_likes WHERE post_id = p.id AND user_id = $1), FALSE) AS is_liked,
		       COALESCE((SELECT TRUE FROM post_bookmarks WHERE post_id = p.id AND user_id = $1), FALSE) AS is_bookmarked
		FROM posts p
		JOIN users u ON u.id = p.author_id
		WHERE (
		        (p.visibility = 'public' AND $2 = 'all')
		     OR ($1::uuid IS NOT NULL AND (
		            p.author_id = $1::uuid
		         OR `+areFriendsSQL+`
		        ))
		      )
		  AND ($3 = '' OR p.category = $3)
		  AND ($4 = '' OR u.username = $4)
		  AND ($5 = '%%' OR p.content ILIKE $5 OR p.location_tag ILIKE $5 OR u.full_name ILIKE $5 OR u.user_code ILIKE $5)
		ORDER BY p.created_at DESC
		LIMIT $6 OFFSET $7
	`, viewerArg, feed, category, author, pattern, limit, offset)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	posts, err := scanPosts(rows)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"posts": posts, "limit": limit, "offset": offset})
}

// CreatePost creates a new social media post (defaults to friend-only visibility).
func (h *PostHandler) CreatePost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req createPostRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	category := strings.ToLower(strings.TrimSpace(req.Category))
	if category == "" {
		category = "general"
	}
	if !validPostCategories[category] {
		respondError(c, http.StatusBadRequest, "category must be one of: general, safety_k3, heavy_equipment, mining_ops, career")
		return
	}

	visibility := strings.ToLower(strings.TrimSpace(req.Visibility))
	if visibility == "" {
		visibility = "friends"
	}
	if !validVisibilities[visibility] {
		respondError(c, http.StatusBadRequest, "visibility must be 'friends' or 'public'")
		return
	}

	req.Content = strings.TrimSpace(req.Content)
	req.LocationTag = strings.TrimSpace(req.LocationTag)
	req.MediaURLs = nonNilSlice(req.MediaURLs)
	if req.Content == "" && len(req.MediaURLs) == 0 {
		respondError(c, http.StatusBadRequest, "content or media_urls is required")
		return
	}

	var postID uuid.UUID
	err := h.db.QueryRow(c.Request.Context(), `
		INSERT INTO posts (author_id, category, visibility, content, media_urls, location_tag)
		VALUES ($1, $2, $3, $4, $5, $6)
		RETURNING id
	`, uid, category, visibility, req.Content, req.MediaURLs, req.LocationTag).Scan(&postID)
	if err != nil {
		serverError(c, err)
		return
	}

	post, err := h.fetchPostByID(c.Request.Context(), postID, &uid)
	if err != nil {
		serverError(c, err)
		return
	}

	h.broadcastPostEvent(uid, post.Visibility, gin.H{
		"type": "post_created",
		"post": post,
	})

	c.JSON(http.StatusCreated, gin.H{"post": post})
}

// GetPost fetches a single post by ID if the viewer is permitted to see it.
func (h *PostHandler) GetPost(c *gin.Context) {
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	var viewerPtr *uuid.UUID
	if uid, ok := middleware.CurrentUserID(c); ok {
		viewerPtr = &uid
	}

	allowed, exists, err := h.canViewPost(c.Request.Context(), postID, viewerPtr)
	if err != nil {
		serverError(c, err)
		return
	}
	if !exists {
		respondError(c, http.StatusNotFound, "post not found")
		return
	}
	if !allowed {
		respondError(c, http.StatusForbidden, "only approved friends can view this post")
		return
	}

	post, err := h.fetchPostByID(c.Request.Context(), postID, viewerPtr)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"post": post})
}

// UpdatePost edits a post owned by the authenticated user.
func (h *PostHandler) UpdatePost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	var req updatePostRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}

	var authorID uuid.UUID
	var category, visibility, content, locationTag string
	var mediaURLs []string
	err = h.db.QueryRow(c.Request.Context(), `
		SELECT author_id, category, visibility, content, media_urls, location_tag
		FROM posts
		WHERE id = $1
	`, postID).Scan(&authorID, &category, &visibility, &content, &mediaURLs, &locationTag)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "post not found")
			return
		}
		serverError(c, err)
		return
	}
	if authorID != uid {
		respondError(c, http.StatusForbidden, "you can only edit your own post")
		return
	}

	if req.Category != nil {
		cat := strings.ToLower(strings.TrimSpace(*req.Category))
		if !validPostCategories[cat] {
			respondError(c, http.StatusBadRequest, "category must be one of: general, safety_k3, heavy_equipment, mining_ops, career")
			return
		}
		category = cat
	}
	if req.Visibility != nil {
		vis := strings.ToLower(strings.TrimSpace(*req.Visibility))
		if !validVisibilities[vis] {
			respondError(c, http.StatusBadRequest, "visibility must be 'friends' or 'public'")
			return
		}
		visibility = vis
	}
	if req.Content != nil {
		content = strings.TrimSpace(*req.Content)
	}
	if req.LocationTag != nil {
		locationTag = strings.TrimSpace(*req.LocationTag)
	}
	if req.MediaURLs != nil {
		mediaURLs = nonNilSlice(*req.MediaURLs)
	} else {
		mediaURLs = nonNilSlice(mediaURLs)
	}

	if content == "" && len(mediaURLs) == 0 {
		respondError(c, http.StatusBadRequest, "content or media_urls is required")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(), `
		UPDATE posts
		SET category = $2,
		    visibility = $3,
		    content = $4,
		    media_urls = $5,
		    location_tag = $6,
		    updated_at = NOW()
		WHERE id = $1
	`, postID, category, visibility, content, mediaURLs, locationTag); err != nil {
		serverError(c, err)
		return
	}

	post, err := h.fetchPostByID(c.Request.Context(), postID, &uid)
	if err != nil {
		serverError(c, err)
		return
	}

	h.broadcastPostEvent(uid, post.Visibility, gin.H{
		"type": "post_updated",
		"post": post,
	})

	c.JSON(http.StatusOK, gin.H{"post": post})
}

// DeletePost removes a post owned by the authenticated user.
func (h *PostHandler) DeletePost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	var authorID uuid.UUID
	var visibility string
	err = h.db.QueryRow(c.Request.Context(),
		`SELECT author_id, visibility FROM posts WHERE id = $1`, postID,
	).Scan(&authorID, &visibility)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "post not found")
			return
		}
		serverError(c, err)
		return
	}
	if authorID != uid {
		respondError(c, http.StatusForbidden, "you can only delete your own post")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(), `DELETE FROM posts WHERE id = $1`, postID); err != nil {
		serverError(c, err)
		return
	}

	h.broadcastPostEvent(authorID, visibility, gin.H{
		"type":    "post_deleted",
		"post_id": postID,
	})

	c.JSON(http.StatusOK, gin.H{"deleted": true})
}

// LikePost records a like and atomically increments likes_count.
func (h *PostHandler) LikePost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	allowed, exists, err := h.canViewPost(c.Request.Context(), postID, &uid)
	if err != nil {
		serverError(c, err)
		return
	}
	if !exists {
		respondError(c, http.StatusNotFound, "post not found")
		return
	}
	if !allowed {
		respondError(c, http.StatusForbidden, "only approved friends can interact with this post")
		return
	}

	var likesCount int
	err = h.db.QueryRow(c.Request.Context(), `
		WITH inserted AS (
			INSERT INTO post_likes (post_id, user_id)
			VALUES ($1, $2)
			ON CONFLICT DO NOTHING
			RETURNING post_id
		)
		UPDATE posts
		SET likes_count = likes_count + (SELECT COUNT(*) FROM inserted)
		WHERE id = $1
		RETURNING likes_count
	`, postID, uid).Scan(&likesCount)
	if err != nil {
		if isForeignKeyViolation(err) || isNotFound(err) {
			respondError(c, http.StatusNotFound, "post not found")
			return
		}
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"liked": true, "likes_count": likesCount})
	h.broadcastLikeEvent(postID, uid, true, likesCount)
}

// UnlikePost removes a like and atomically decrements likes_count.
func (h *PostHandler) UnlikePost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	var likesCount int
	err = h.db.QueryRow(c.Request.Context(), `
		WITH deleted AS (
			DELETE FROM post_likes
			WHERE post_id = $1 AND user_id = $2
			RETURNING post_id
		)
		UPDATE posts
		SET likes_count = GREATEST(0, likes_count - (SELECT COUNT(*) FROM deleted))
		WHERE id = $1
		RETURNING likes_count
	`, postID, uid).Scan(&likesCount)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "post not found")
			return
		}
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"liked": false, "likes_count": likesCount})
	h.broadcastLikeEvent(postID, uid, false, likesCount)
}

// BookmarkPost saves a post for the authenticated user.
func (h *PostHandler) BookmarkPost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	allowed, exists, err := h.canViewPost(c.Request.Context(), postID, &uid)
	if err != nil {
		serverError(c, err)
		return
	}
	if !exists {
		respondError(c, http.StatusNotFound, "post not found")
		return
	}
	if !allowed {
		respondError(c, http.StatusForbidden, "only approved friends can bookmark this post")
		return
	}

	_, err = h.db.Exec(c.Request.Context(), `
		INSERT INTO post_bookmarks (post_id, user_id)
		VALUES ($1, $2)
		ON CONFLICT DO NOTHING
	`, postID, uid)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"bookmarked": true})
}

// UnbookmarkPost removes a saved post.
func (h *PostHandler) UnbookmarkPost(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(),
		`DELETE FROM post_bookmarks WHERE post_id = $1 AND user_id = $2`, postID, uid,
	); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"bookmarked": false})
}

// ListBookmarks returns posts bookmarked by the authenticated user.
func (h *PostHandler) ListBookmarks(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	limit, offset := parsePagination(c, 20, 50)

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT p.id, p.category, p.visibility, p.content, p.media_urls, p.location_tag,
		       p.likes_count, p.comments_count, p.created_at, p.updated_at,
		       u.id, u.username, u.user_code, u.full_name, u.avatar_url, u.job_title, u.company_name, u.site_location, u.is_verified,
		       COALESCE((SELECT TRUE FROM post_likes WHERE post_id = p.id AND user_id = $1), FALSE) AS is_liked,
		       TRUE AS is_bookmarked
		FROM post_bookmarks b
		JOIN posts p ON p.id = b.post_id
		JOIN users u ON u.id = p.author_id
		WHERE b.user_id = $1
		  AND (p.visibility = 'public' OR p.author_id = $1 OR `+areFriendsSQL+`)
		ORDER BY b.created_at DESC
		LIMIT $2 OFFSET $3
	`, uid, limit, offset)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	posts, err := scanPosts(rows)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"posts": posts, "limit": limit, "offset": offset})
}

// ListComments returns paginated comments for a post visible to the viewer.
func (h *PostHandler) ListComments(c *gin.Context) {
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}
	limit, offset := parsePagination(c, 30, 100)

	var viewerPtr *uuid.UUID
	if uid, ok := middleware.CurrentUserID(c); ok {
		viewerPtr = &uid
	}

	allowed, exists, err := h.canViewPost(c.Request.Context(), postID, viewerPtr)
	if err != nil {
		serverError(c, err)
		return
	}
	if !exists {
		respondError(c, http.StatusNotFound, "post not found")
		return
	}
	if !allowed {
		respondError(c, http.StatusForbidden, "only approved friends can view comments on this post")
		return
	}

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT cm.id, cm.post_id, cm.content, cm.created_at,
		       u.id, u.username, u.user_code, u.full_name, u.avatar_url, u.job_title, u.company_name, u.site_location, u.is_verified
		FROM comments cm
		JOIN users u ON u.id = cm.author_id
		WHERE cm.post_id = $1
		ORDER BY cm.created_at ASC
		LIMIT $2 OFFSET $3
	`, postID, limit, offset)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	comments := make([]models.Comment, 0)
	for rows.Next() {
		var cm models.Comment
		if err := rows.Scan(
			&cm.ID, &cm.PostID, &cm.Content, &cm.CreatedAt,
			&cm.Author.ID, &cm.Author.Username, &cm.Author.UserCode, &cm.Author.FullName, &cm.Author.AvatarURL,
			&cm.Author.JobTitle, &cm.Author.CompanyName, &cm.Author.SiteLocation, &cm.Author.IsVerified,
		); err != nil {
			serverError(c, err)
			return
		}
		comments = append(comments, cm)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"comments": comments, "limit": limit, "offset": offset})
}

// CreateComment adds a comment to a post and increments comments_count atomically.
func (h *PostHandler) CreateComment(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	postID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid post id")
		return
	}

	allowed, exists, err := h.canViewPost(c.Request.Context(), postID, &uid)
	if err != nil {
		serverError(c, err)
		return
	}
	if !exists {
		respondError(c, http.StatusNotFound, "post not found")
		return
	}
	if !allowed {
		respondError(c, http.StatusForbidden, "only approved friends can comment on this post")
		return
	}

	var req createCommentRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "invalid request body")
		return
	}
	req.Content = strings.TrimSpace(req.Content)
	if req.Content == "" {
		respondError(c, http.StatusBadRequest, "content is required")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var commentID uuid.UUID
	err = tx.QueryRow(c.Request.Context(), `
		INSERT INTO comments (post_id, author_id, content)
		VALUES ($1, $2, $3)
		RETURNING id
	`, postID, uid, req.Content).Scan(&commentID)
	if err != nil {
		serverError(c, err)
		return
	}

	if _, err := tx.Exec(c.Request.Context(), `
		UPDATE posts SET comments_count = comments_count + 1 WHERE id = $1
	`, postID); err != nil {
		serverError(c, err)
		return
	}

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	var cm models.Comment
	err = h.db.QueryRow(c.Request.Context(), `
		SELECT cm.id, cm.post_id, cm.content, cm.created_at,
		       u.id, u.username, u.user_code, u.full_name, u.avatar_url, u.job_title, u.company_name, u.site_location, u.is_verified
		FROM comments cm
		JOIN users u ON u.id = cm.author_id
		WHERE cm.id = $1
	`, commentID).Scan(
		&cm.ID, &cm.PostID, &cm.Content, &cm.CreatedAt,
		&cm.Author.ID, &cm.Author.Username, &cm.Author.UserCode, &cm.Author.FullName, &cm.Author.AvatarURL,
		&cm.Author.JobTitle, &cm.Author.CompanyName, &cm.Author.SiteLocation, &cm.Author.IsVerified,
	)
	if err != nil {
		serverError(c, err)
		return
	}

	var postAuthorID uuid.UUID
	var postVisibility string
	var commentsCount int
	if metaErr := h.db.QueryRow(c.Request.Context(),
		`SELECT author_id, visibility, comments_count FROM posts WHERE id = $1`, postID,
	).Scan(&postAuthorID, &postVisibility, &commentsCount); metaErr == nil {
		h.broadcastPostEvent(postAuthorID, postVisibility, gin.H{
			"type":           "comment_created",
			"post_id":        postID,
			"comments_count": commentsCount,
			"comment":        cm,
		})
		if h.fcm != nil && h.fcm.Enabled() && postAuthorID != uid {
			h.fcm.SendAsync(h.db, postAuthorID, "Komentar baru dari "+cm.Author.FullName, cm.Content, map[string]string{
				"type":    "post_comment",
				"post_id": postID.String(),
			})
		}
	}

	c.JSON(http.StatusCreated, gin.H{"comment": cm})
}

func (h *PostHandler) canViewPost(ctx context.Context, postID uuid.UUID, viewerID *uuid.UUID) (allowed bool, exists bool, err error) {
	var viewerArg any
	if viewerID != nil {
		viewerArg = *viewerID
	}

	err = h.db.QueryRow(ctx, `
		SELECT (
			p.visibility = 'public'
			OR ($2::uuid IS NOT NULL AND (p.author_id = $2::uuid OR EXISTS (
				SELECT 1 FROM friendships fr
				WHERE fr.status = 'accepted'
				  AND LEAST(fr.requester_id, fr.addressee_id) = LEAST($2::uuid, p.author_id)
				  AND GREATEST(fr.requester_id, fr.addressee_id) = GREATEST($2::uuid, p.author_id)
			)))
		)
		FROM posts p
		WHERE p.id = $1
	`, postID, viewerArg).Scan(&allowed)
	if err != nil {
		if isNotFound(err) {
			return false, false, nil
		}
		return false, false, err
	}
	return allowed, true, nil
}

func (h *PostHandler) fetchPostByID(ctx context.Context, postID uuid.UUID, viewerID *uuid.UUID) (models.Post, error) {
	var viewerArg any
	if viewerID != nil {
		viewerArg = *viewerID
	}

	var p models.Post
	err := h.db.QueryRow(ctx, `
		SELECT p.id, p.category, p.visibility, p.content, p.media_urls, p.location_tag,
		       p.likes_count, p.comments_count, p.created_at, p.updated_at,
		       u.id, u.username, u.user_code, u.full_name, u.avatar_url, u.job_title, u.company_name, u.site_location, u.is_verified,
		       COALESCE((SELECT TRUE FROM post_likes WHERE post_id = p.id AND user_id = $2), FALSE) AS is_liked,
		       COALESCE((SELECT TRUE FROM post_bookmarks WHERE post_id = p.id AND user_id = $2), FALSE) AS is_bookmarked
		FROM posts p
		JOIN users u ON u.id = p.author_id
		WHERE p.id = $1
	`, postID, viewerArg).Scan(
		&p.ID, &p.Category, &p.Visibility, &p.Content, &p.MediaURLs, &p.LocationTag,
		&p.LikesCount, &p.CommentsCount, &p.CreatedAt, &p.UpdatedAt,
		&p.Author.ID, &p.Author.Username, &p.Author.UserCode, &p.Author.FullName, &p.Author.AvatarURL,
		&p.Author.JobTitle, &p.Author.CompanyName, &p.Author.SiteLocation, &p.Author.IsVerified,
		&p.IsLiked, &p.IsBookmarked,
	)
	p.MediaURLs = nonNilSlice(p.MediaURLs)
	return p, err
}

func scanPosts(rows pgx.Rows) ([]models.Post, error) {
	posts := make([]models.Post, 0)
	for rows.Next() {
		var p models.Post
		if err := rows.Scan(
			&p.ID, &p.Category, &p.Visibility, &p.Content, &p.MediaURLs, &p.LocationTag,
			&p.LikesCount, &p.CommentsCount, &p.CreatedAt, &p.UpdatedAt,
			&p.Author.ID, &p.Author.Username, &p.Author.UserCode, &p.Author.FullName, &p.Author.AvatarURL,
			&p.Author.JobTitle, &p.Author.CompanyName, &p.Author.SiteLocation, &p.Author.IsVerified,
			&p.IsLiked, &p.IsBookmarked,
		); err != nil {
			return nil, err
		}
		p.MediaURLs = nonNilSlice(p.MediaURLs)
		posts = append(posts, p)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return posts, nil
}

func (h *PostHandler) broadcastLikeEvent(postID, actorID uuid.UUID, liked bool, likesCount int) {
	if h.hub == nil {
		return
	}
	var authorID uuid.UUID
	var visibility string
	if err := h.db.QueryRow(context.Background(),
		`SELECT author_id, visibility FROM posts WHERE id = $1`, postID,
	).Scan(&authorID, &visibility); err != nil {
		return
	}
	h.broadcastPostEvent(authorID, visibility, gin.H{
		"type":        "post_liked",
		"post_id":     postID,
		"user_id":     actorID,
		"liked":       liked,
		"likes_count": likesCount,
	})
}

func (h *PostHandler) broadcastPostEvent(authorID uuid.UUID, visibility string, payload any) {
	if h.hub == nil {
		return
	}
	go func() {
		if visibility == "public" {
			h.hub.BroadcastAll(payload)
			return
		}
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()

		rows, err := h.db.Query(ctx, `
			SELECT CASE
				WHEN requester_id = $1 THEN addressee_id
				ELSE requester_id
			END
			FROM friendships
			WHERE status = 'accepted'
			  AND (requester_id = $1 OR addressee_id = $1)
		`, authorID)
		if err != nil {
			h.hub.SendToUser(authorID, payload)
			return
		}
		defer rows.Close()

		recipients := []uuid.UUID{authorID}
		for rows.Next() {
			var fid uuid.UUID
			if scanErr := rows.Scan(&fid); scanErr == nil {
				recipients = append(recipients, fid)
			}
		}
		h.hub.SendToUsers(recipients, payload)
	}()
}
