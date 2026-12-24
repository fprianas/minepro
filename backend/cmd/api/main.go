package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"net/http"
	"os/signal"
	"syscall"
	"time"

	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/config"
	"github.com/fprianas/minepro/backend/internal/database"
	"github.com/fprianas/minepro/backend/internal/handlers"
	"github.com/fprianas/minepro/backend/internal/mailer"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/fprianas/minepro/backend/internal/server"
	"github.com/fprianas/minepro/backend/internal/storage"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/redis/go-redis/v9"
)

func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("load config: %v", err)
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	var dbPool *pgxpool.Pool
	if err := retry(ctx, 15, 2*time.Second, func() error {
		var connErr error
		dbPool, connErr = database.Connect(ctx, cfg.DatabaseURL)
		return connErr
	}); err != nil {
		log.Fatalf("connect database: %v", err)
	}
	defer dbPool.Close()

	rdb := redis.NewClient(&redis.Options{
		Addr:     cfg.RedisAddr,
		Password: cfg.RedisPassword,
	})
	defer rdb.Close()
	if err := retry(ctx, 10, 2*time.Second, func() error {
		return rdb.Ping(ctx).Err()
	}); err != nil {
		log.Fatalf("connect redis: %v", err)
	}

	minioStore, err := storage.NewMinIOStorage(
		cfg.MinIOEndpoint,
		cfg.MinIOAccessKey,
		cfg.MinIOSecretKey,
		cfg.MinIOBucket,
		cfg.MinIOPublicURL,
		cfg.MinIOUseSSL,
	)
	if err != nil {
		log.Fatalf("init minio storage: %v", err)
	}
	if err := retry(ctx, 15, 2*time.Second, func() error {
		return minioStore.EnsureBucket(ctx)
	}); err != nil {
		log.Fatalf("ensure minio bucket: %v", err)
	}

	brevoMailer := mailer.NewBrevoMailer(cfg.BrevoAPIKey, cfg.EmailFromAddress, cfg.EmailFromName)
	if brevoMailer.Enabled() {
		log.Printf("Brevo email verification enabled (from: %s)", cfg.EmailFromAddress)
	} else {
		log.Println("Brevo email verification disabled (BREVO_API_KEY not set)")
	}

	fcmClient, err := push.NewFCMClient(ctx, cfg.FirebaseCredentialsJSON, cfg.FirebaseCredentialsFile)
	if err != nil {
		log.Fatalf("init fcm client: %v", err)
	}
	if fcmClient.Enabled() {
		log.Printf("FCM push notifications enabled (project: %s)", fcmClient.ProjectID())
	} else {
		log.Println("FCM push notifications disabled (Firebase credentials not configured)")
	}

	chatHub := chat.NewHub()
	go handlers.StartGroupTaskMonitor(ctx, dbPool, fcmClient, chatHub)
	go handlers.StartChatMediaRetentionWorker(ctx, dbPool, minioStore, cfg.VoiceRetentionDays, cfg.ChatImageRetentionDays)

	router := server.NewRouter(cfg, dbPool, rdb, minioStore, brevoMailer, chatHub, fcmClient)
	srv := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           router,
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		log.Printf("MinePro API listening on :%s (%s)", cfg.Port, cfg.Env)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("listen: %v", err)
		}
	}()

	<-ctx.Done()
	log.Println("shutting down MinePro API...")

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Printf("graceful shutdown error: %v", err)
	}
}

func retry(ctx context.Context, attempts int, delay time.Duration, fn func() error) error {
	var lastErr error
	for i := 1; i <= attempts; i++ {
		if err := fn(); err == nil {
			return nil
		} else {
			lastErr = err
		}
		if i == attempts {
			break
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(delay):
		}
	}
	return fmt.Errorf("after %d attempts: %w", attempts, lastErr)
}
