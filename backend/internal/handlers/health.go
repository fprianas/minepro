package handlers

import (
	"context"
	"net/http"
	"time"

	"github.com/fprianas/minepro/backend/internal/storage"
	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/redis/go-redis/v9"
)

// HealthHandler reports service and dependency health.
type HealthHandler struct {
	db      *pgxpool.Pool
	redis   *redis.Client
	storage storage.ObjectStorage
}

// NewHealthHandler constructs a HealthHandler.
func NewHealthHandler(db *pgxpool.Pool, rdb *redis.Client, st storage.ObjectStorage) *HealthHandler {
	return &HealthHandler{db: db, redis: rdb, storage: st}
}

// Check verifies connectivity to Postgres, Redis, and MinIO.
func (h *HealthHandler) Check(c *gin.Context) {
	ctx, cancel := context.WithTimeout(c.Request.Context(), 3*time.Second)
	defer cancel()

	status := "ok"
	code := http.StatusOK
	deps := gin.H{
		"postgres": "ok",
		"redis":    "ok",
		"storage":  "ok",
	}

	if err := h.db.Ping(ctx); err != nil {
		deps["postgres"] = err.Error()
		status = "degraded"
		code = http.StatusServiceUnavailable
	}
	if h.redis != nil {
		if err := h.redis.Ping(ctx).Err(); err != nil {
			deps["redis"] = err.Error()
			status = "degraded"
			code = http.StatusServiceUnavailable
		}
	}
	if h.storage != nil {
		if err := h.storage.HealthCheck(ctx); err != nil {
			deps["storage"] = err.Error()
			status = "degraded"
			code = http.StatusServiceUnavailable
		}
	}

	c.JSON(code, gin.H{
		"status":       status,
		"service":      "minepro-api",
		"dependencies": deps,
	})
}
