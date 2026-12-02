INSERT INTO roles (role_name)
VALUES ('user'), ('agronomist'), ('admin')
ON CONFLICT (role_name) DO NOTHING;

UPDATE users
SET role_id = (SELECT role_id FROM roles WHERE role_name = 'user')
WHERE role_id IN (SELECT role_id FROM roles WHERE role_name = 'farmer');

UPDATE users
SET role_id = (SELECT role_id FROM roles WHERE role_name = 'admin')
WHERE role_id IN (SELECT role_id FROM roles WHERE role_name = 'mao_admin');

DELETE FROM roles WHERE role_name IN ('farmer', 'mao_admin');

ALTER TABLE analysis_logs
    ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES users(user_id);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'analysis_logs_user_id_required'
    ) THEN
        ALTER TABLE analysis_logs
            ADD CONSTRAINT analysis_logs_user_id_required
            CHECK (user_id IS NOT NULL) NOT VALID;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS analysis_logs_user_scanned_at_idx
    ON analysis_logs (user_id, scanned_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS users_email_lower_idx
    ON users (lower(email));
