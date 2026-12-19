-- Add unambiguous 5-character alphanumeric MinePro ID code per user

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS user_code VARCHAR(5);

DO $$
DECLARE
    alphabet CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    rec RECORD;
    candidate TEXT;
    bytes BYTEA;
    i INT;
    idx INT;
    exists_flag BOOLEAN;
BEGIN
    FOR rec IN
        SELECT id
        FROM users
        WHERE user_code IS NULL OR user_code = ''
    LOOP
        LOOP
            bytes := gen_random_bytes(5);
            candidate := '';
            FOR i IN 0..4 LOOP
                idx := (get_byte(bytes, i) % 32) + 1;
                candidate := candidate || substr(alphabet, idx, 1);
            END LOOP;

            SELECT EXISTS(SELECT 1 FROM users WHERE user_code = candidate) INTO exists_flag;
            IF NOT exists_flag THEN
                UPDATE users SET user_code = candidate WHERE id = rec.id;
                EXIT;
            END IF;
        END LOOP;
    END LOOP;
END $$;

ALTER TABLE users
    ALTER COLUMN user_code SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_user_code_unique ON users (user_code);

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_user_code_format;
ALTER TABLE users ADD CONSTRAINT users_user_code_format
    CHECK (user_code ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{5}$');
