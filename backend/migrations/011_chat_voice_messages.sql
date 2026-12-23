-- Voice message metadata and 30-day server media retention support for chat_messages

ALTER TABLE chat_messages
    ADD COLUMN IF NOT EXISTS media_type TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS media_object_key TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS media_duration_ms INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS media_expired_at TIMESTAMPTZ;

UPDATE chat_messages
SET media_type = 'image'
WHERE media_url <> '' AND media_type = '';

ALTER TABLE chat_messages DROP CONSTRAINT IF EXISTS chat_non_empty;
ALTER TABLE chat_messages
    ADD CONSTRAINT chat_non_empty
    CHECK (body <> '' OR media_url <> '' OR media_expired_at IS NOT NULL);

CREATE INDEX IF NOT EXISTS idx_chat_audio_retention
    ON chat_messages (created_at)
    WHERE media_type = 'audio' AND media_expired_at IS NULL AND media_object_key <> '';
