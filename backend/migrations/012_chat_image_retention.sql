-- Partial index for hourly chat media retention cleanup (voice messages + chat images)

CREATE INDEX IF NOT EXISTS idx_chat_media_retention
    ON chat_messages (created_at)
    WHERE media_type IN ('audio', 'image')
      AND media_expired_at IS NULL
      AND media_object_key <> '';
