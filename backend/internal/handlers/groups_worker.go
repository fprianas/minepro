package handlers

import (
	"context"
	"fmt"
	"log"
	"time"

	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

// StartGroupTaskMonitor polls every minute for tasks that passed their due date and
// dispatches overdue alerts to both the assignee and superior hierarchy.
func StartGroupTaskMonitor(ctx context.Context, db *pgxpool.Pool, fcm *push.FCMClient, hub *chat.Hub) {
	ticker := time.NewTicker(1 * time.Minute)
	defer ticker.Stop()

	// Run one sweep shortly after startup, then every minute.
	processOverdueTasks(ctx, db, fcm, hub)
	rolloverRecurringTasks(ctx, db, fcm, hub)

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			processOverdueTasks(ctx, db, fcm, hub)
			rolloverRecurringTasks(ctx, db, fcm, hub)
		}
	}
}

func rolloverRecurringTasks(ctx context.Context, db *pgxpool.Pool, fcm *push.FCMClient, hub *chat.Hub) {
	rows, err := db.Query(ctx, `
		SELECT id, group_id, assignee_id, title, recurrence, recurrence_interval_days, deadline_days, cycle_number, next_cycle_at
		FROM group_tasks
		WHERE status = 'completed'
		  AND recurrence <> 'none'
		  AND next_cycle_at IS NOT NULL
		  AND next_cycle_at <= NOW()
	`)
	if err != nil {
		if ctx.Err() == nil {
			log.Printf("group recurring rollover query error: %v", err)
		}
		return
	}
	defer rows.Close()

	type rolloverItem struct {
		ID           uuid.UUID
		GroupID      uuid.UUID
		AssigneeID   uuid.UUID
		Title        string
		Recurrence   string
		IntervalDays int
		DeadlineDays int
		CycleNumber  int
		NextCycleAt  time.Time
	}
	var items []rolloverItem
	for rows.Next() {
		var it rolloverItem
		if err := rows.Scan(&it.ID, &it.GroupID, &it.AssigneeID, &it.Title, &it.Recurrence, &it.IntervalDays, &it.DeadlineDays, &it.CycleNumber, &it.NextCycleAt); err == nil {
			items = append(items, it)
		}
	}

	now := time.Now().UTC()
	for _, it := range items {
		nextDue := ComputeNextDueDate(now, &it.NextCycleAt, it.Recurrence, it.IntervalDays, it.DeadlineDays)
		_, err := db.Exec(ctx, `
			UPDATE group_tasks
			SET status = 'pending',
			    cycle_number = cycle_number + 1,
			    due_at = $2,
			    next_cycle_at = NULL,
			    overdue_notified_at = NULL,
			    updated_at = NOW()
			WHERE id = $1 AND status = 'completed'
		`, it.ID, nextDue)
		if err != nil {
			continue
		}

		_, _ = db.Exec(ctx, `
			INSERT INTO group_task_logs (task_id, group_id, actor_id, event_type, note, cycle_number)
			VALUES ($1, $2, $3, 'cycle_renewed', 'Siklus berulang baru dimulai otomatis', $4)
		`, it.ID, it.GroupID, it.AssigneeID, it.CycleNumber+1)

		var groupName string
		_ = db.QueryRow(ctx, `SELECT name FROM monitoring_groups WHERE id = $1`, it.GroupID).Scan(&groupName)
		notifyGroupUser(
			ctx, db, fcm, hub, it.GroupID, &it.ID, it.AssigneeID, nil, "",
			"task_assigned",
			fmt.Sprintf("Siklus Baru · %s", groupName),
			fmt.Sprintf("Tugas berulang \"%s\" masuk Siklus #%d.", it.Title, it.CycleNumber+1),
		)
	}
}

func processOverdueTasks(ctx context.Context, db *pgxpool.Pool, fcm *push.FCMClient, hub *chat.Hub) {
	rows, err := db.Query(ctx, `
		UPDATE group_tasks t
		SET status = 'overdue',
		    overdue_notified_at = NOW(),
		    updated_at = NOW()
		WHERE t.status IN ('pending', 'in_progress')
		  AND t.due_at IS NOT NULL
		  AND t.due_at <= NOW()
		  AND t.overdue_notified_at IS NULL
		RETURNING t.id, t.group_id, t.assignee_id, t.title, t.cycle_number
	`)
	if err != nil {
		if ctx.Err() == nil {
			log.Printf("group overdue sweep error: %v", err)
		}
		return
	}
	defer rows.Close()

	type overdueItem struct {
		TaskID      uuid.UUID
		GroupID     uuid.UUID
		AssigneeID  uuid.UUID
		Title       string
		CycleNumber int
	}
	var items []overdueItem
	for rows.Next() {
		var it overdueItem
		if err := rows.Scan(&it.TaskID, &it.GroupID, &it.AssigneeID, &it.Title, &it.CycleNumber); err == nil {
			items = append(items, it)
		}
	}

	for _, it := range items {
		var groupName, assigneeName string
		_ = db.QueryRow(ctx, `
			SELECT g.name, u.full_name
			FROM monitoring_groups g
			JOIN users u ON u.id = $2
			WHERE g.id = $1
		`, it.GroupID, it.AssigneeID).Scan(&groupName, &assigneeName)

		_, _ = db.Exec(ctx, `
			INSERT INTO group_task_logs (task_id, group_id, actor_id, event_type, note, cycle_number)
			VALUES ($1, $2, $3, 'overdue', 'Batas waktu tugas terlewat otomatis oleh sistem', $4)
		`, it.TaskID, it.GroupID, it.AssigneeID, it.CycleNumber)

		// Collect superiors: direct parent first, then Level 1 creator.
		parentMap, _ := loadGroupParentMap(ctx, db, it.GroupID)
		ancestors := CollectAncestorIDs(it.AssigneeID, parentMap)
		supervisors := uniqueNotifyTargets(ancestors)

		title := fmt.Sprintf("Tugas Terlambat · %s", groupName)
		supBody := fmt.Sprintf("%s belum menyelesaikan \"%s\" hingga batas waktu.", assigneeName, it.Title)
		selfBody := fmt.Sprintf("Batas waktu tugas \"%s\" sudah terlewat. Segera selesaikan atau laporkan kendala.", it.Title)

		for _, supID := range supervisors {
			notifyGroupUser(ctx, db, fcm, hub, it.GroupID, &it.TaskID, supID, &it.AssigneeID, assigneeName, "task_overdue", title, supBody)
		}
		notifyGroupUser(ctx, db, fcm, hub, it.GroupID, &it.TaskID, it.AssigneeID, &it.AssigneeID, assigneeName, "task_overdue", title, selfBody)
	}
}

func uniqueNotifyTargets(ancestors []uuid.UUID) []uuid.UUID {
	if len(ancestors) == 0 {
		return nil
	}
	seen := map[uuid.UUID]bool{}
	out := make([]uuid.UUID, 0, 2)
	// Always notify direct parent (index 0) and top root leader (last index).
	for _, idx := range []int{0, len(ancestors) - 1} {
		id := ancestors[idx]
		if !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	return out
}

func notifyGroupUser(
	ctx context.Context,
	db *pgxpool.Pool,
	fcm *push.FCMClient,
	hub *chat.Hub,
	groupID uuid.UUID,
	taskID *uuid.UUID,
	recipientID uuid.UUID,
	actorID *uuid.UUID,
	actorName string,
	eventType string,
	title string,
	body string,
) {
	var notifID uuid.UUID
	var createdAt time.Time
	err := db.QueryRow(ctx, `
		INSERT INTO group_notifications (group_id, task_id, recipient_id, actor_id, event_type, title, body)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
		RETURNING id, created_at
	`, groupID, taskID, recipientID, actorID, eventType, title, body).Scan(&notifID, &createdAt)
	if err != nil {
		log.Printf("insert group notification error: %v", err)
	}

	if hub != nil {
		payload := gin.H{
			"type":       "group_notification",
			"event_type": eventType,
			"group_id":   groupID.String(),
			"title":      title,
			"body":       body,
			"actor_name": actorName,
			"created_at": createdAt,
		}
		if taskID != nil {
			payload["task_id"] = taskID.String()
		}
		hub.SendToUser(recipientID, payload)
	}

	if fcm != nil && fcm.Enabled() {
		data := map[string]string{
			"type":       eventType,
			"group_id":   groupID.String(),
			"event_type": eventType,
		}
		if taskID != nil {
			data["task_id"] = taskID.String()
		}
		fcm.SendAsync(db, recipientID, title, body, data)
	}
}
