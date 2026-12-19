-- Hierarchical monitoring groups, tree memberships, job desks with deadlines/recurrence, logs, and supervisor notifications

CREATE TABLE IF NOT EXISTS monitoring_groups (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            VARCHAR(100) NOT NULL,
    description     TEXT NOT NULL DEFAULT '',
    site_location   VARCHAR(120) NOT NULL DEFAULT '',
    max_levels      INT NOT NULL DEFAULT 3 CHECK (max_levels >= 1 AND max_levels <= 10),
    creator_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_monitoring_groups_creator ON monitoring_groups(creator_id);

CREATE TABLE IF NOT EXISTS group_members (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id        UUID NOT NULL REFERENCES monitoring_groups(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    parent_user_id  UUID REFERENCES users(id) ON DELETE SET NULL,
    level           INT NOT NULL CHECK (level >= 1 AND level <= 10),
    role_title      VARCHAR(80) NOT NULL DEFAULT '',
    added_by        UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (group_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_group_members_group ON group_members(group_id, level);
CREATE INDEX IF NOT EXISTS idx_group_members_user ON group_members(user_id);
CREATE INDEX IF NOT EXISTS idx_group_members_parent ON group_members(group_id, parent_user_id);

CREATE TABLE IF NOT EXISTS group_tasks (
    id                       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id                 UUID NOT NULL REFERENCES monitoring_groups(id) ON DELETE CASCADE,
    assignee_id              UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    assigner_id              UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title                    VARCHAR(140) NOT NULL,
    description              TEXT NOT NULL DEFAULT '',
    priority                 VARCHAR(16) NOT NULL DEFAULT 'normal'
                                 CHECK (priority IN ('low', 'normal', 'high', 'critical')),
    deadline_type            VARCHAR(16) NOT NULL DEFAULT 'relative'
                                 CHECK (deadline_type IN ('relative', 'date', 'none')),
    deadline_days            INT NOT NULL DEFAULT 0,
    due_at                   TIMESTAMPTZ,
    recurrence               VARCHAR(16) NOT NULL DEFAULT 'none'
                                 CHECK (recurrence IN ('none', 'daily', 'weekly', 'monthly', 'custom_days')),
    recurrence_interval_days INT NOT NULL DEFAULT 0,
    status                   VARCHAR(20) NOT NULL DEFAULT 'pending'
                                 CHECK (status IN ('pending', 'in_progress', 'completed', 'not_completed', 'overdue')),
    completion_note          TEXT NOT NULL DEFAULT '',
    evidence_url             TEXT NOT NULL DEFAULT '',
    completed_at             TIMESTAMPTZ,
    cycle_number             INT NOT NULL DEFAULT 1,
    overdue_notified_at      TIMESTAMPTZ,
    created_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_group_tasks_group ON group_tasks(group_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_group_tasks_assignee ON group_tasks(assignee_id, status);
CREATE INDEX IF NOT EXISTS idx_group_tasks_overdue ON group_tasks(due_at)
    WHERE due_at IS NOT NULL AND status IN ('pending', 'in_progress') AND overdue_notified_at IS NULL;

CREATE TABLE IF NOT EXISTS group_task_logs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    task_id         UUID NOT NULL REFERENCES group_tasks(id) ON DELETE CASCADE,
    group_id        UUID NOT NULL REFERENCES monitoring_groups(id) ON DELETE CASCADE,
    actor_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    event_type      VARCHAR(32) NOT NULL,
    note            TEXT NOT NULL DEFAULT '',
    evidence_url    TEXT NOT NULL DEFAULT '',
    cycle_number    INT NOT NULL DEFAULT 1,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_group_task_logs_task ON group_task_logs(task_id, created_at DESC);

CREATE TABLE IF NOT EXISTS group_notifications (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id        UUID NOT NULL REFERENCES monitoring_groups(id) ON DELETE CASCADE,
    task_id         UUID REFERENCES group_tasks(id) ON DELETE CASCADE,
    recipient_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_id        UUID REFERENCES users(id) ON DELETE SET NULL,
    event_type      VARCHAR(32) NOT NULL,
    title           VARCHAR(160) NOT NULL,
    body            TEXT NOT NULL,
    is_read         BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_group_notifications_recipient
    ON group_notifications(group_id, recipient_id, is_read, created_at DESC);
