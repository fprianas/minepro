package handlers

import (
	"context"
	"errors"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func (h *GroupHandler) insertTaskTx(
	ctx context.Context,
	tx pgx.Tx,
	groupID, assignerID, assigneeID uuid.UUID,
	input taskInput,
) (uuid.UUID, string, error) {
	title := strings.TrimSpace(input.Title)
	if title == "" {
		return uuid.Nil, "", errors.New("judul job desk wajib diisi")
	}

	priority := strings.ToLower(strings.TrimSpace(input.Priority))
	if priority == "" {
		priority = "normal"
	}
	if !validTaskPriorities[priority] {
		return uuid.Nil, "", errors.New("prioritas harus low, normal, high, atau critical")
	}

	recurrence := strings.ToLower(strings.TrimSpace(input.Recurrence))
	if recurrence == "" {
		recurrence = "none"
	}
	if !validTaskRecurrences[recurrence] {
		return uuid.Nil, "", errors.New("opsi pengulangan tidak valid")
	}

	dlType, dlDays, dueAt, err := ComputeDeadline(time.Now().UTC(), input.DeadlineType, input.DeadlineDays, input.DueAt)
	if err != nil {
		return uuid.Nil, "", err
	}

	intervalDays := input.RecurrenceIntervalDays
	if recurrence == "custom_days" && intervalDays <= 0 {
		if dlDays > 0 {
			intervalDays = dlDays
		} else {
			intervalDays = 1
		}
	}
	// If recurring has no explicit deadline yet, automatically compute first cycle deadline.
	if recurrence != "none" && dueAt == nil {
		dueAt = ComputeNextDueDate(time.Now().UTC(), nil, recurrence, intervalDays, dlDays)
		dlType = "relative"
		if recurrence == "daily" {
			dlDays = 1
		} else if recurrence == "weekly" {
			dlDays = 7
		} else if recurrence == "monthly" {
			dlDays = 30
		} else {
			dlDays = intervalDays
		}
	}

	var taskID uuid.UUID
	err = tx.QueryRow(ctx, `
		INSERT INTO group_tasks (
			group_id, assignee_id, assigner_id, title, description, priority,
			deadline_type, deadline_days, due_at, recurrence, recurrence_interval_days
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
		RETURNING id
	`, groupID, assigneeID, assignerID, title, strings.TrimSpace(input.Description),
		priority, dlType, dlDays, dueAt, recurrence, intervalDays).Scan(&taskID)
	if err != nil {
		return uuid.Nil, "", err
	}

	if _, err := tx.Exec(ctx, `
		INSERT INTO group_task_logs (task_id, group_id, actor_id, event_type, note, cycle_number)
		VALUES ($1, $2, $3, 'assigned', $4, 1)
	`, taskID, groupID, assignerID, strings.TrimSpace(input.Description)); err != nil {
		return uuid.Nil, "", err
	}

	return taskID, title, nil
}

func (h *GroupHandler) resolveTargetUser(ctx context.Context, req addGroupMemberRequest) (uuid.UUID, string, error) {
	if rawID := strings.TrimSpace(req.UserID); rawID != "" {
		uid, err := uuid.Parse(rawID)
		if err != nil {
			return uuid.Nil, "", errors.New("user_id tidak valid")
		}
		var name string
		if err := h.db.QueryRow(ctx, `SELECT full_name FROM users WHERE id = $1`, uid).Scan(&name); err != nil {
			return uuid.Nil, "", err
		}
		return uid, name, nil
	}

	if code := NormalizeUserCode(req.UserCode); code != "" {
		var uid uuid.UUID
		var name string
		if err := h.db.QueryRow(ctx,
			`SELECT id, full_name FROM users WHERE user_code = $1`, code,
		).Scan(&uid, &name); err != nil {
			return uuid.Nil, "", err
		}
		return uid, name, nil
	}

	if username := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(req.Username), "@")); username != "" {
		var uid uuid.UUID
		var name string
		if err := h.db.QueryRow(ctx,
			`SELECT id, full_name FROM users WHERE username = $1`, username,
		).Scan(&uid, &name); err != nil {
			return uuid.Nil, "", err
		}
		return uid, name, nil
	}

	return uuid.Nil, "", errors.New("pilih kontak atau masukkan kode 5 digit / username")
}

func (h *GroupHandler) fetchGroupForUser(ctx context.Context, groupID, userID uuid.UUID) (models.MonitoringGroup, int, error) {
	var g models.MonitoringGroup
	var myLevel int
	err := h.db.QueryRow(ctx, `
		SELECT g.id, g.name, g.description, g.site_location, g.max_levels, g.creator_id,
		       gm.level, g.created_at, g.updated_at
		FROM monitoring_groups g
		JOIN group_members gm ON gm.group_id = g.id AND gm.user_id = $2
		WHERE g.id = $1
	`, groupID, userID).Scan(
		&g.ID, &g.Name, &g.Description, &g.SiteLocation, &g.MaxLevels, &g.CreatorID,
		&myLevel, &g.CreatedAt, &g.UpdatedAt,
	)
	return g, myLevel, err
}

func (h *GroupHandler) fetchGroupMembers(ctx context.Context, groupID uuid.UUID) ([]models.GroupMember, error) {
	rows, err := h.db.Query(ctx, `
		SELECT gm.id, gm.group_id, gm.parent_user_id, gm.level, gm.role_title, gm.added_by, gm.created_at,
		       u.id, u.username, u.user_code, u.full_name, u.bio, u.avatar_url, u.job_title,
		       u.company_name, u.site_location, u.certifications, u.account_tier, u.is_verified, u.created_at
		FROM group_members gm
		JOIN users u ON u.id = gm.user_id
		WHERE gm.group_id = $1
		ORDER BY gm.level ASC, gm.created_at ASC
	`, groupID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	members := make([]models.GroupMember, 0)
	for rows.Next() {
		var m models.GroupMember
		if err := rows.Scan(
			&m.ID, &m.GroupID, &m.ParentUserID, &m.Level, &m.RoleTitle, &m.AddedBy, &m.CreatedAt,
			&m.User.ID, &m.User.Username, &m.User.UserCode, &m.User.FullName, &m.User.Bio, &m.User.AvatarURL,
			&m.User.JobTitle, &m.User.CompanyName, &m.User.SiteLocation, &m.User.Certifications,
			&m.User.AccountTier, &m.User.IsVerified, &m.User.CreatedAt,
		); err != nil {
			return nil, err
		}
		m.User.Certifications = nonNilSlice(m.User.Certifications)
		members = append(members, m)
	}
	return members, rows.Err()
}

func (h *GroupHandler) fetchVisibleTasks(ctx context.Context, groupID uuid.UUID, visible map[uuid.UUID]bool) ([]models.GroupTask, error) {
	ids := make([]uuid.UUID, 0, len(visible))
	for id := range visible {
		ids = append(ids, id)
	}
	rows, err := h.db.Query(ctx, `
		SELECT t.id, t.group_id, t.assignee_id, t.assigner_id, t.title, t.description, t.priority,
		       t.deadline_type, t.deadline_days, t.due_at, t.recurrence, t.recurrence_interval_days,
		       t.status, t.completion_note, t.evidence_url, t.completed_at, t.cycle_number,
		       t.created_at, t.updated_at,
		       COALESCE(gm.level, 1) AS assignee_level,
		       ua.id, ua.username, ua.user_code, ua.full_name, ua.avatar_url, ua.job_title, ua.company_name, ua.site_location, ua.is_verified,
		       ub.id, ub.username, ub.user_code, ub.full_name, ub.avatar_url, ub.job_title, ub.company_name, ub.site_location, ub.is_verified
		FROM group_tasks t
		JOIN users ua ON ua.id = t.assignee_id
		JOIN users ub ON ub.id = t.assigner_id
		LEFT JOIN group_members gm ON gm.group_id = t.group_id AND gm.user_id = t.assignee_id
		WHERE t.group_id = $1 AND t.assignee_id = ANY($2)
		ORDER BY
			CASE t.status
				WHEN 'overdue' THEN 0
				WHEN 'not_completed' THEN 1
				WHEN 'in_progress' THEN 2
				WHEN 'pending' THEN 3
				ELSE 4
			END,
			t.due_at ASC NULLS LAST,
			t.created_at DESC
	`, groupID, ids)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	tasks := make([]models.GroupTask, 0)
	for rows.Next() {
		t, err := scanGroupTask(rows)
		if err != nil {
			return nil, err
		}
		tasks = append(tasks, t)
	}
	return tasks, rows.Err()
}

func (h *GroupHandler) fetchCompletedCyclesByTask(ctx context.Context, groupID uuid.UUID, tasks []models.GroupTask) (map[uuid.UUID]map[int]bool, error) {
	result := make(map[uuid.UUID]map[int]bool, len(tasks))
	if len(tasks) == 0 {
		return result, nil
	}
	taskIDs := make([]uuid.UUID, 0, len(tasks))
	for _, t := range tasks {
		taskIDs = append(taskIDs, t.ID)
	}
	rows, err := h.db.Query(ctx, `
		SELECT task_id, cycle_number
		FROM group_task_logs
		WHERE group_id = $1
		  AND task_id = ANY($2)
		  AND event_type = 'completed'
		GROUP BY task_id, cycle_number
	`, groupID, taskIDs)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var tid uuid.UUID
		var cycle int
		if err := rows.Scan(&tid, &cycle); err != nil {
			return nil, err
		}
		if result[tid] == nil {
			result[tid] = make(map[int]bool)
		}
		result[tid][cycle] = true
	}
	return result, rows.Err()
}

func (h *GroupHandler) fetchTaskByID(ctx context.Context, taskID uuid.UUID) (models.GroupTask, error) {
	row := h.db.QueryRow(ctx, `
		SELECT t.id, t.group_id, t.assignee_id, t.assigner_id, t.title, t.description, t.priority,
		       t.deadline_type, t.deadline_days, t.due_at, t.recurrence, t.recurrence_interval_days,
		       t.status, t.completion_note, t.evidence_url, t.completed_at, t.cycle_number,
		       t.created_at, t.updated_at,
		       COALESCE(gm.level, 1) AS assignee_level,
		       ua.id, ua.username, ua.user_code, ua.full_name, ua.avatar_url, ua.job_title, ua.company_name, ua.site_location, ua.is_verified,
		       ub.id, ub.username, ub.user_code, ub.full_name, ub.avatar_url, ub.job_title, ub.company_name, ub.site_location, ub.is_verified
		FROM group_tasks t
		JOIN users ua ON ua.id = t.assignee_id
		JOIN users ub ON ub.id = t.assigner_id
		LEFT JOIN group_members gm ON gm.group_id = t.group_id AND gm.user_id = t.assignee_id
		WHERE t.id = $1
	`, taskID)
	return scanGroupTask(row)
}

func scanGroupTask(scanner interface{ Scan(...any) error }) (models.GroupTask, error) {
	var t models.GroupTask
	err := scanner.Scan(
		&t.ID, &t.GroupID, &t.AssigneeID, &t.AssignerID, &t.Title, &t.Description, &t.Priority,
		&t.DeadlineType, &t.DeadlineDays, &t.DueAt, &t.Recurrence, &t.RecurrenceIntervalDays,
		&t.Status, &t.CompletionNote, &t.EvidenceURL, &t.CompletedAt, &t.CycleNumber,
		&t.CreatedAt, &t.UpdatedAt,
		&t.AssigneeLevel,
		&t.Assignee.ID, &t.Assignee.Username, &t.Assignee.UserCode, &t.Assignee.FullName, &t.Assignee.AvatarURL,
		&t.Assignee.JobTitle, &t.Assignee.CompanyName, &t.Assignee.SiteLocation, &t.Assignee.IsVerified,
		&t.Assigner.ID, &t.Assigner.Username, &t.Assigner.UserCode, &t.Assigner.FullName, &t.Assigner.AvatarURL,
		&t.Assigner.JobTitle, &t.Assigner.CompanyName, &t.Assigner.SiteLocation, &t.Assigner.IsVerified,
	)
	return t, err
}

func (h *GroupHandler) fetchNotifications(ctx context.Context, groupID, recipientID uuid.UUID) ([]models.GroupNotification, int, error) {
	rows, err := h.db.Query(ctx, `
		SELECT gn.id, gn.group_id, gn.task_id, gn.actor_id, COALESCE(u.full_name, ''),
		       gn.event_type, gn.title, gn.body, gn.is_read, gn.created_at
		FROM group_notifications gn
		LEFT JOIN users u ON u.id = gn.actor_id
		WHERE gn.group_id = $1 AND gn.recipient_id = $2
		ORDER BY gn.created_at DESC
		LIMIT 40
	`, groupID, recipientID)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()

	list := make([]models.GroupNotification, 0)
	unread := 0
	for rows.Next() {
		var n models.GroupNotification
		if err := rows.Scan(
			&n.ID, &n.GroupID, &n.TaskID, &n.ActorID, &n.ActorName,
			&n.EventType, &n.Title, &n.Body, &n.IsRead, &n.CreatedAt,
		); err != nil {
			return nil, 0, err
		}
		if !n.IsRead {
			unread++
		}
		list = append(list, n)
	}
	return list, unread, rows.Err()
}

func buildParentMap(members []models.GroupMember) map[uuid.UUID]*uuid.UUID {
	parentMap := make(map[uuid.UUID]*uuid.UUID, len(members))
	for _, m := range members {
		parentMap[m.User.ID] = m.ParentUserID
	}
	return parentMap
}

func loadGroupParentMap(ctx context.Context, db *pgxpool.Pool, groupID uuid.UUID) (map[uuid.UUID]*uuid.UUID, error) {
	rows, err := db.Query(ctx,
		`SELECT user_id, parent_user_id FROM group_members WHERE group_id = $1`, groupID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	parentMap := make(map[uuid.UUID]*uuid.UUID)
	for rows.Next() {
		var uid uuid.UUID
		var pid *uuid.UUID
		if err := rows.Scan(&uid, &pid); err == nil {
			parentMap[uid] = pid
		}
	}
	return parentMap, rows.Err()
}
