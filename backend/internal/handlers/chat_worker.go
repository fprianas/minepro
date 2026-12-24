package handlers

import (
	"context"
	"log"
	"time"

	"github.com/fprianas/minepro/backend/internal/storage"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

// StartChatMediaRetentionWorker periodically removes expired voice messages and chat images
// from S3/RustFS while keeping chat_messages rows intact so clients know media expired on the
// server (already-downloaded local copies on user devices remain viewable/playable).
// Feed posts, avatars, and group attachments live under uploads/ and are never touched.
func StartChatMediaRetentionWorker(
	ctx context.Context,
	db *pgxpool.Pool,
	store storage.ObjectStorage,
	voiceRetentionDays int,
	imageRetentionDays int,
) {
	if voiceRetentionDays <= 0 && imageRetentionDays <= 0 {
		log.Println("chat media retention worker disabled (VOICE_RETENTION_DAYS and CHAT_IMAGE_RETENTION_DAYS <= 0)")
		return
	}

	log.Printf("chat media retention worker enabled (voice: %d days, chat images: %d days)", voiceRetentionDays, imageRetentionDays)
	if voiceRetentionDays > 0 {
		cleanupExpiredChatMedia(ctx, db, store, "audio", "voice/", voiceRetentionDays)
	}
	if imageRetentionDays > 0 {
		cleanupExpiredChatMedia(ctx, db, store, "image", "chat_images/", imageRetentionDays)
	}

	ticker := time.NewTicker(1 * time.Hour)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if voiceRetentionDays > 0 {
				cleanupExpiredChatMedia(ctx, db, store, "audio", "voice/", voiceRetentionDays)
			}
			if imageRetentionDays > 0 {
				cleanupExpiredChatMedia(ctx, db, store, "image", "chat_images/", imageRetentionDays)
			}
		}
	}
}

func cleanupExpiredChatMedia(
	ctx context.Context,
	db *pgxpool.Pool,
	store storage.ObjectStorage,
	mediaType string,
	allowedPrefix string,
	retentionDays int,
) {
	cutoff := time.Now().UTC().Add(-time.Duration(retentionDays) * 24 * time.Hour)

	type expiredItem struct {
		ID        uuid.UUID
		ObjectKey string
	}

	for {
		rows, err := db.Query(ctx, `
			SELECT id, media_object_key
			FROM chat_messages
			WHERE media_type = $1
			  AND media_expired_at IS NULL
			  AND media_object_key LIKE $2
			  AND created_at < $3
			ORDER BY created_at ASC
			LIMIT 100
		`, mediaType, allowedPrefix+"%", cutoff)
		if err != nil {
			if ctx.Err() == nil {
				log.Printf("chat media retention (%s) query error: %v", mediaType, err)
			}
			return
		}

		items := make([]expiredItem, 0)
		for rows.Next() {
			var it expiredItem
			if err := rows.Scan(&it.ID, &it.ObjectKey); err == nil {
				items = append(items, it)
			}
		}
		rows.Close()

		if len(items) == 0 {
			return
		}

		deleted := 0
		for _, it := range items {
			if ctx.Err() != nil {
				return
			}
			if err := store.Delete(ctx, it.ObjectKey); err != nil {
				log.Printf("chat media retention delete %s failed: %v", it.ObjectKey, err)
				continue
			}
			if _, err := db.Exec(ctx, `
				UPDATE chat_messages
				SET media_url = '',
				    media_object_key = '',
				    media_expired_at = NOW()
				WHERE id = $1
			`, it.ID); err != nil {
				log.Printf("chat media retention update row %s failed: %v", it.ID, err)
				continue
			}
			deleted++
		}

		if deleted > 0 {
			log.Printf("chat media retention cleaned up %d expired %s file(s)", deleted, mediaType)
		}
		if len(items) < 100 || deleted == 0 {
			return
		}
	}
}
