-- 1-on-1 friend-only WhatsApp-style chat messages

CREATE TABLE IF NOT EXISTS chat_messages (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sender_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    body         TEXT NOT NULL DEFAULT '',
    media_url    TEXT NOT NULL DEFAULT '',
    read_at      TIMESTAMPTZ,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chat_no_self CHECK (sender_id <> recipient_id),
    CONSTRAINT chat_non_empty CHECK (body <> '' OR media_url <> '')
);

CREATE INDEX IF NOT EXISTS idx_chat_pair_created
    ON chat_messages (LEAST(sender_id, recipient_id), GREATEST(sender_id, recipient_id), created_at DESC);

CREATE INDEX IF NOT EXISTS idx_chat_recipient_unread
    ON chat_messages (recipient_id, read_at)
    WHERE read_at IS NULL;
