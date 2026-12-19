package server

import (
	"net/http"
	"strings"

	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/config"
	"github.com/fprianas/minepro/backend/internal/handlers"
	"github.com/fprianas/minepro/backend/internal/mailer"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/fprianas/minepro/backend/internal/storage"
	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/redis/go-redis/v9"
)

// NewRouter builds the Gin engine with all MinePro MVP routes and middleware.
func NewRouter(cfg *config.Config, db *pgxpool.Pool, rdb *redis.Client, st storage.ObjectStorage, ml *mailer.BrevoMailer, chatHub *chat.Hub, fcm *push.FCMClient) *gin.Engine {
	if cfg.Env == "production" {
		gin.SetMode(gin.ReleaseMode)
	}

	r := gin.New()
	r.Use(gin.Logger(), gin.Recovery(), corsMiddleware(cfg.CORSAllowOrigin))

	healthHandler := handlers.NewHealthHandler(db, rdb, st)
	authHandler := handlers.NewAuthHandler(db, cfg, ml)
	userHandler := handlers.NewUserHandler(db)
	friendHandler := handlers.NewFriendHandler(db, fcm, chatHub)
	postHandler := handlers.NewPostHandler(db, fcm, chatHub)
	mediaHandler := handlers.NewMediaHandler(st, cfg)
	chatHandler := handlers.NewChatHandler(db, cfg, chatHub, fcm)
	notifHandler := handlers.NewNotificationHandler(db)
	groupHandler := handlers.NewGroupHandler(db, fcm, chatHub)

	r.GET("/health", healthHandler.Check)

	v1 := r.Group("/api/v1")
	{
		authGroup := v1.Group("/auth")
		{
			authGroup.POST("/register", authHandler.Register)
			authGroup.POST("/verify-email", authHandler.VerifyEmail)
			authGroup.POST("/resend-verification", authHandler.ResendVerification)
			authGroup.POST("/forgot-password", authHandler.ForgotPassword)
			authGroup.POST("/reset-password", authHandler.ResetPassword)
			authGroup.POST("/login", authHandler.Login)
			authGroup.GET("/me", middleware.RequireAuth(cfg.JWTSecret), authHandler.Me)
		}

		users := v1.Group("/users")
		{
			users.GET("/search", middleware.OptionalAuth(cfg.JWTSecret), userHandler.SearchUsers)
			users.PATCH("/me", middleware.RequireAuth(cfg.JWTSecret), userHandler.UpdateMe)
			users.GET("/code/:code", middleware.OptionalAuth(cfg.JWTSecret), userHandler.GetByCode)
			users.GET("/:username", middleware.OptionalAuth(cfg.JWTSecret), userHandler.GetByUsername)
			users.POST("/:id/follow", middleware.RequireAuth(cfg.JWTSecret), userHandler.Follow)
			users.DELETE("/:id/follow", middleware.RequireAuth(cfg.JWTSecret), userHandler.Unfollow)
		}

		posts := v1.Group("/posts")
		{
			posts.GET("", middleware.OptionalAuth(cfg.JWTSecret), postHandler.ListFeed)
			posts.POST("", middleware.RequireAuth(cfg.JWTSecret), postHandler.CreatePost)
			posts.GET("/:id", middleware.OptionalAuth(cfg.JWTSecret), postHandler.GetPost)
			posts.PATCH("/:id", middleware.RequireAuth(cfg.JWTSecret), postHandler.UpdatePost)
			posts.DELETE("/:id", middleware.RequireAuth(cfg.JWTSecret), postHandler.DeletePost)
			posts.POST("/:id/like", middleware.RequireAuth(cfg.JWTSecret), postHandler.LikePost)
			posts.DELETE("/:id/like", middleware.RequireAuth(cfg.JWTSecret), postHandler.UnlikePost)
			posts.POST("/:id/bookmark", middleware.RequireAuth(cfg.JWTSecret), postHandler.BookmarkPost)
			posts.DELETE("/:id/bookmark", middleware.RequireAuth(cfg.JWTSecret), postHandler.UnbookmarkPost)
			posts.GET("/:id/comments", middleware.OptionalAuth(cfg.JWTSecret), postHandler.ListComments)
			posts.POST("/:id/comments", middleware.RequireAuth(cfg.JWTSecret), postHandler.CreateComment)
		}

		friends := v1.Group("/friends", middleware.RequireAuth(cfg.JWTSecret))
		{
			friends.GET("", friendHandler.ListFriends)
			friends.GET("/suggestions", friendHandler.Suggestions)
			friends.GET("/requests", friendHandler.ListRequests)
			friends.POST("/request/:userId", friendHandler.SendRequest)
			friends.POST("/requests/:userId/accept", friendHandler.AcceptRequest)
			friends.POST("/requests/:userId/decline", friendHandler.DeclineRequest)
			friends.DELETE("/:userId", friendHandler.RemoveFriend)
		}

		v1.GET("/bookmarks", middleware.RequireAuth(cfg.JWTSecret), postHandler.ListBookmarks)
		v1.POST("/media/upload", middleware.RequireAuth(cfg.JWTSecret), mediaHandler.Upload)

		v1.GET("/ws", chatHandler.ServeWS)
		chats := v1.Group("/chats", middleware.RequireAuth(cfg.JWTSecret))
		{
			chats.GET("", chatHandler.ListThreads)
			chats.GET("/:friendId/messages", chatHandler.ListMessages)
			chats.POST("/:friendId/messages", chatHandler.SendMessage)
			chats.POST("/:friendId/read", chatHandler.MarkRead)
		}

		notifs := v1.Group("/notifications", middleware.RequireAuth(cfg.JWTSecret))
		{
			notifs.POST("/tokens", notifHandler.RegisterToken)
			notifs.DELETE("/tokens", notifHandler.UnregisterToken)
		}

		groups := v1.Group("/groups", middleware.RequireAuth(cfg.JWTSecret))
		{
			groups.GET("", groupHandler.ListGroups)
			groups.POST("", groupHandler.CreateGroup)
			groups.GET("/:id", groupHandler.GetGroupDetail)
			groups.DELETE("/:id", groupHandler.DeleteGroup)
			groups.POST("/:id/members", groupHandler.AddMember)
			groups.DELETE("/:id/members/:userId", groupHandler.RemoveMember)
			groups.POST("/:id/tasks", groupHandler.CreateTask)
			groups.PATCH("/:id/tasks/:taskId/status", groupHandler.UpdateTaskStatus)
			groups.GET("/:id/tasks/:taskId/logs", groupHandler.ListTaskLogs)
			groups.POST("/:id/tasks/:taskId/comments", groupHandler.AddTaskComment)
			groups.POST("/:id/notifications/read", groupHandler.MarkNotificationsRead)
		}
	}

	return r
}

func corsMiddleware(allowedOrigins string) gin.HandlerFunc {
	return func(c *gin.Context) {
		origin := strings.TrimSpace(c.GetHeader("Origin"))
		if allowedOrigins == "*" {
			c.Header("Access-Control-Allow-Origin", "*")
		} else if origin != "" {
			for _, candidate := range strings.Split(allowedOrigins, ",") {
				if strings.TrimSpace(candidate) == origin {
					c.Header("Access-Control-Allow-Origin", origin)
					c.Header("Vary", "Origin")
					break
				}
			}
		}

		c.Header("Access-Control-Allow-Methods", "GET, POST, PATCH, PUT, DELETE, OPTIONS")
		c.Header("Access-Control-Allow-Headers", "Authorization, Content-Type, Accept")

		if c.Request.Method == http.MethodOptions {
			c.AbortWithStatus(http.StatusNoContent)
			return
		}
		c.Next()
	}
}
