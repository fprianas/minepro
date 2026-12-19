package handlers

import (
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/google/uuid"
)

var (
	validTaskPriorities = map[string]bool{
		"low":      true,
		"normal":   true,
		"high":     true,
		"critical": true,
	}
	validTaskRecurrences = map[string]bool{
		"none":        true,
		"daily":       true,
		"weekly":      true,
		"monthly":     true,
		"custom_days": true,
	}
)

// ComputeDeadline resolves a deadline specification ("relative", "date", or "none") into
// normalized fields and an optional UTC timestamp.
func ComputeDeadline(now time.Time, deadlineType string, deadlineDays int, dueDateRaw string) (string, int, *time.Time, error) {
	dt := strings.ToLower(strings.TrimSpace(deadlineType))
	if dt == "" {
		if strings.TrimSpace(dueDateRaw) != "" {
			dt = "date"
		} else if deadlineDays > 0 {
			dt = "relative"
		} else {
			dt = "none"
		}
	}

	switch dt {
	case "none":
		return "none", 0, nil, nil
	case "relative":
		if deadlineDays <= 0 || deadlineDays > 3650 {
			return "", 0, nil, errors.New("jumlah hari batas waktu harus antara 1 sampai 3650 hari")
		}
		due := now.UTC().Add(time.Duration(deadlineDays) * 24 * time.Hour)
		return "relative", deadlineDays, &due, nil
	case "date":
		raw := strings.TrimSpace(dueDateRaw)
		if raw == "" {
			return "", 0, nil, errors.New("tanggal batas waktu wajib diisi")
		}
		var parsed time.Time
		var err error
		if parsed, err = time.Parse(time.RFC3339, raw); err != nil {
			if d, dateErr := time.Parse("2006-01-02", raw); dateErr == nil {
				// Date-only selection defaults to end of workday (17:00 WIB / 10:00 UTC or 23:59 UTC).
				parsed = time.Date(d.Year(), d.Month(), d.Day(), 23, 59, 0, 0, time.UTC)
			} else {
				return "", 0, nil, fmt.Errorf("format tanggal tidak valid: %s", raw)
			}
		}
		parsed = parsed.UTC()
		return "date", 0, &parsed, nil
	default:
		return "", 0, nil, errors.New("deadline_type harus berupa relative, date, atau none")
	}
}

// ComputeNextDueDate calculates the next cycle's due timestamp for recurring tasks.
func ComputeNextDueDate(now time.Time, currentDue *time.Time, recurrence string, intervalDays int, fallbackDays int) *time.Time {
	base := now.UTC()
	if currentDue != nil && currentDue.After(base) {
		base = currentDue.UTC()
	}

	var next time.Time
	switch recurrence {
	case "daily":
		next = base.Add(24 * time.Hour)
	case "weekly":
		next = base.Add(7 * 24 * time.Hour)
	case "monthly":
		next = base.AddDate(0, 1, 0)
	case "custom_days":
		days := intervalDays
		if days <= 0 {
			days = fallbackDays
		}
		if days <= 0 {
			days = 1
		}
		next = base.Add(time.Duration(days) * 24 * time.Hour)
	default:
		return nil
	}
	return &next
}

// IsSupervisorInTree returns true if callerID is an ancestor (direct or indirect superior)
// of targetID in the group tree.
func IsSupervisorInTree(callerID, targetID uuid.UUID, parentMap map[uuid.UUID]*uuid.UUID) bool {
	if callerID == targetID {
		return false
	}
	cur := targetID
	visited := make(map[uuid.UUID]bool, len(parentMap))
	for !visited[cur] {
		visited[cur] = true
		parent, ok := parentMap[cur]
		if !ok || parent == nil {
			return false
		}
		if *parent == callerID {
			return true
		}
		cur = *parent
	}
	return false
}

// CollectSubtreeUserIDs returns a set containing rootID and all descendants below rootID.
func CollectSubtreeUserIDs(rootID uuid.UUID, members []models.GroupMember) map[uuid.UUID]bool {
	children := make(map[uuid.UUID][]uuid.UUID)
	for _, m := range members {
		if m.ParentUserID != nil {
			children[*m.ParentUserID] = append(children[*m.ParentUserID], m.User.ID)
		}
	}

	result := map[uuid.UUID]bool{rootID: true}
	queue := []uuid.UUID{rootID}
	for len(queue) > 0 {
		cur := queue[0]
		queue = queue[1:]
		for _, ch := range children[cur] {
			if !result[ch] {
				result[ch] = true
				queue = append(queue, ch)
			}
		}
	}
	return result
}

// CollectAncestorIDs returns ordered ancestor user IDs from direct parent up to Level 1 creator.
func CollectAncestorIDs(userID uuid.UUID, parentMap map[uuid.UUID]*uuid.UUID) []uuid.UUID {
	var ancestors []uuid.UUID
	cur := userID
	visited := make(map[uuid.UUID]bool)
	for !visited[cur] {
		visited[cur] = true
		parent, ok := parentMap[cur]
		if !ok || parent == nil {
			break
		}
		ancestors = append(ancestors, *parent)
		cur = *parent
	}
	return ancestors
}

// SummarizeGroupTasks aggregates subtree task counters and per-assignee stats,
// counting completed cycles recorded in group_task_logs so recurring tasks retain
// completed cycle credit after advancing to the next cycle.
func SummarizeGroupTasks(
	tasks []models.GroupTask,
	completedCycles map[uuid.UUID]map[int]bool,
) (open, completed, failed, overdue int, memberStats map[uuid.UUID][3]int) {
	memberStats = make(map[uuid.UUID][3]int)
	for _, t := range tasks {
		st := memberStats[t.AssigneeID]
		switch t.Status {
		case "pending", "in_progress":
			st[0]++
			open++
		case "overdue":
			st[2]++
			overdue++
		case "not_completed":
			st[2]++
			failed++
		}

		cycles := completedCycles[t.ID]
		completedForTask := len(cycles)
		if t.Status == "completed" && !cycles[t.CycleNumber] {
			completedForTask++
		}
		if completedForTask > 0 {
			st[1] += completedForTask
			completed += completedForTask
		}
		memberStats[t.AssigneeID] = st
	}
	return open, completed, failed, overdue, memberStats
}
