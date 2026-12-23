package models

import (
	"time"

	"github.com/google/uuid"
)

// User represents a MinePro worker profile returned by the API.
type User struct {
	ID               uuid.UUID `json:"id"`
	Username         string    `json:"username"`
	UserCode         string    `json:"user_code"`
	Email            string    `json:"email,omitempty"`
	FullName         string    `json:"full_name"`
	Bio              string    `json:"bio"`
	AvatarURL        string    `json:"avatar_url"`
	JobTitle         string    `json:"job_title"`
	CompanyName      string    `json:"company_name"`
	SiteLocation     string    `json:"site_location"`
	Certifications   []string  `json:"certifications"`
	AccountTier      string    `json:"account_tier"`
	IsVerified       bool      `json:"is_verified"`
	FollowersCount   int       `json:"followers_count,omitempty"`
	FollowingCount   int       `json:"following_count,omitempty"`
	FriendsCount     int       `json:"friends_count,omitempty"`
	PostsCount       int       `json:"posts_count,omitempty"`
	IsFollowing      bool      `json:"is_following,omitempty"`
	IsOnline         bool      `json:"is_online,omitempty"`
	FriendshipStatus string    `json:"friendship_status,omitempty"` // none, pending_sent, pending_received, accepted
	CreatedAt        time.Time `json:"created_at"`
}

// FriendRequestItem represents an incoming or outgoing pending friend request.
type FriendRequestItem struct {
	ID        uuid.UUID `json:"id"`
	Direction string    `json:"direction"` // incoming, outgoing
	User      User      `json:"user"`
	CreatedAt time.Time `json:"created_at"`
}

// PostAuthor contains compact author metadata embedded in feed items and comments.
type PostAuthor struct {
	ID           uuid.UUID `json:"id"`
	Username     string    `json:"username"`
	UserCode     string    `json:"user_code"`
	FullName     string    `json:"full_name"`
	AvatarURL    string    `json:"avatar_url"`
	JobTitle     string    `json:"job_title"`
	CompanyName  string    `json:"company_name"`
	SiteLocation string    `json:"site_location"`
	IsVerified   bool      `json:"is_verified"`
}

// Post represents a social media feed item.
type Post struct {
	ID            uuid.UUID  `json:"id"`
	Author        PostAuthor `json:"author"`
	Category      string     `json:"category"`
	Visibility    string     `json:"visibility"`
	Content       string     `json:"content"`
	MediaURLs     []string   `json:"media_urls"`
	LocationTag   string     `json:"location_tag"`
	LikesCount    int        `json:"likes_count"`
	CommentsCount int        `json:"comments_count"`
	IsLiked       bool       `json:"is_liked"`
	IsBookmarked  bool       `json:"is_bookmarked"`
	CreatedAt     time.Time  `json:"created_at"`
	UpdatedAt     time.Time  `json:"updated_at"`
}

// Comment represents a reply on a post.
type Comment struct {
	ID        uuid.UUID  `json:"id"`
	PostID    uuid.UUID  `json:"post_id"`
	Author    PostAuthor `json:"author"`
	Content   string     `json:"content"`
	CreatedAt time.Time  `json:"created_at"`
}

// ChatMessage represents a 1-on-1 message between accepted friends.
type ChatMessage struct {
	ID              uuid.UUID  `json:"id"`
	SenderID        uuid.UUID  `json:"sender_id"`
	RecipientID     uuid.UUID  `json:"recipient_id"`
	Body            string     `json:"body"`
	MediaURL        string     `json:"media_url"`
	MediaType       string     `json:"media_type"`
	MediaDurationMs int        `json:"media_duration_ms"`
	MediaExpiredAt  *time.Time `json:"media_expired_at,omitempty"`
	ReadAt          *time.Time `json:"read_at,omitempty"`
	CreatedAt       time.Time  `json:"created_at"`
}

// ChatThread represents a friend conversation entry in the WhatsApp-style chat list.
type ChatThread struct {
	Friend      User         `json:"friend"`
	LastMessage *ChatMessage `json:"last_message,omitempty"`
	UnreadCount int          `json:"unread_count"`
}
