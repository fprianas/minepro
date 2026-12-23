package handlers

import (
	"context"
	"log"
	"time"

	"github.com/fprianas/minepro/backend/internal/storage"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

// StartVoiceRetentionWorker periodically removes expired voice message files from S3/RustFS
// while keeping the chat_messages row intact so clients know the audio expired on the server
// (already-downloaded local copies on user devices remain playable).
func StartVoiceRetentionWorker(ctx context.Context, db *pgxpool.Pool, store storage.ObjectStorage, retentionDays int) {
	if retentionDays <= 0 {
		log.Println("voice retention worker disabled (VOICE_RETENTION_DAYS <= 0)")
		return
	}

	log.Printf("voice retention worker enabled (%d days)", retentionDays)
	cleanupExpiredVoiceMessages(ctx, db, store, retentionDays)

	ticker := time.NewTicker(1 * time.Hour)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			cleanupExpiredVoiceMessages(ctx, db, store, retentionDays)
		}
	}
}

func cleanupExpiredVoiceMessages(ctx context.Context, db *pgxpool.Pool, store storage.ObjectStorage, retentionDays int) {
	cutoff := time.Now().UTC().Add(-time.Duration(retentionDays) * 24 * time.Hour)

	type expiredVoice struct {
		ID        uuid.UUID
		ObjectKey string
	}

	for {
		rows, err := db.Query(ctx, `
			SELECT id, media_object_key
			FROM chat_messages
			WHERE media_type = 'audio'
			  AND media_expired_at IS NULL
			  AND media_object_key <> ''
			  AND created_at < $1
			ORDER BY created_at ASC
			LIMIT 100
		`, cutoff)
		if err != nil {
			if ctx.Err() == nil {
				log.Printf("voice retention query error: %v", err)
			}
			return
		}

		items := make([]expiredVoice, 0)
		for rows.Next() {
			var it expiredVoice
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
				log.Printf("voice retention delete %s failed: %v", it.ObjectKey, err)
				continue
			}
			if _, err := db.Exec(ctx, `
				UPDATE chat_messages
				SET media_url = '',
				    media_object_key = '',
				    media_expired_at = NOW()
				WHERE id = $1
			`, it.ID); err != nil {
				log.Printf("voice retention update row %s failed: %v", it.ID, err)
				continue
			}
			deleted++
		}

		if deleted > 0 {
			log.Printf("voice retention cleaned up %d expired voice file(s)", deleted)
		}
		if len(items) < 100 || deleted == 0 {
			return
		}
	}
}
