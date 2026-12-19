-- Track next cycle activation timestamp so completed recurring tasks remain visibly
-- completed (and locked from replies) until the next cycle window opens.

ALTER TABLE group_tasks
    ADD COLUMN IF NOT EXISTS next_cycle_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_group_tasks_next_cycle
    ON group_tasks(next_cycle_at)
    WHERE status = 'completed' AND recurrence <> 'none' AND next_cycle_at IS NOT NULL;
