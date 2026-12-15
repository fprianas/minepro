-- Two-way friendships (request + approval) and post visibility

CREATE TABLE IF NOT EXISTS friendships (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    requester_id  UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    addressee_id  UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status        VARCHAR(16) NOT NULL DEFAULT 'pending',
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT friendships_no_self CHECK (requester_id <> addressee_id),
    CONSTRAINT friendships_status_valid CHECK (status IN ('pending', 'accepted', 'declined'))
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_friendships_pair_unique
    ON friendships (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id));

CREATE INDEX IF NOT EXISTS idx_friendships_addressee_status
    ON friendships(addressee_id, status);

CREATE INDEX IF NOT EXISTS idx_friendships_requester_status
    ON friendships(requester_id, status);

ALTER TABLE posts
    ADD COLUMN IF NOT EXISTS visibility VARCHAR(16) NOT NULL DEFAULT 'friends';

ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_visibility_valid;
ALTER TABLE posts
    ADD CONSTRAINT posts_visibility_valid CHECK (visibility IN ('friends', 'public'));
