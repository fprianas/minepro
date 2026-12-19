package handlers

import (
	"testing"
	"time"

	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/google/uuid"
)

func TestComputeDeadlineRelativeAndDate(t *testing.T) {
	now := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)

	dt, days, due, err := ComputeDeadline(now, "relative", 3, "")
	if err != nil {
		t.Fatalf("unexpected relative deadline error: %v", err)
	}
	if dt != "relative" || days != 3 || due == nil {
		t.Fatalf("unexpected result: dt=%s days=%d due=%v", dt, days, due)
	}
	if !due.Equal(now.Add(72 * time.Hour)) {
		t.Fatalf("expected +72h, got %v", due)
	}

	dt, _, due, err = ComputeDeadline(now, "date", 0, "2026-12-25")
	if err != nil {
		t.Fatalf("unexpected date deadline error: %v", err)
	}
	if dt != "date" || due == nil || due.Day() != 25 {
		t.Fatalf("unexpected date result: dt=%s due=%v", dt, due)
	}
}

func TestComputeNextDueDate(t *testing.T) {
	now := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)
	nextDaily := ComputeNextDueDate(now, nil, "daily", 0, 0)
	if nextDaily == nil || !nextDaily.Equal(now.Add(24*time.Hour)) {
		t.Fatalf("expected +24h, got %v", nextDaily)
	}

	nextCustom := ComputeNextDueDate(now, nil, "custom_days", 5, 0)
	if nextCustom == nil || !nextCustom.Equal(now.Add(5*24*time.Hour)) {
		t.Fatalf("expected +5d, got %v", nextCustom)
	}
}

func TestTreeHierarchyChecks(t *testing.T) {
	lvl1 := uuid.New()
	lvl2a := uuid.New()
	lvl2b := uuid.New()
	lvl3a := uuid.New()

	parentMap := map[uuid.UUID]*uuid.UUID{
		lvl1:  nil,
		lvl2a: &lvl1,
		lvl2b: &lvl1,
		lvl3a: &lvl2a,
	}

	if !IsSupervisorInTree(lvl1, lvl3a, parentMap) {
		t.Fatal("level 1 should supervise level 3")
	}
	if !IsSupervisorInTree(lvl2a, lvl3a, parentMap) {
		t.Fatal("level 2a should supervise its own child level 3a")
	}
	if IsSupervisorInTree(lvl2b, lvl3a, parentMap) {
		t.Fatal("sibling level 2b must NOT supervise level 3a")
	}

	ancestors := CollectAncestorIDs(lvl3a, parentMap)
	if len(ancestors) != 2 || ancestors[0] != lvl2a || ancestors[1] != lvl1 {
		t.Fatalf("unexpected ancestors order: %v", ancestors)
	}

	members := []models.GroupMember{
		{User: models.User{ID: lvl1}, Level: 1},
		{User: models.User{ID: lvl2a}, ParentUserID: &lvl1, Level: 2},
		{User: models.User{ID: lvl2b}, ParentUserID: &lvl1, Level: 2},
		{User: models.User{ID: lvl3a}, ParentUserID: &lvl2a, Level: 3},
	}
	sub := CollectSubtreeUserIDs(lvl2a, members)
	if !sub[lvl2a] || !sub[lvl3a] || sub[lvl2b] || sub[lvl1] {
		t.Fatalf("unexpected subtree for lvl2a: %v", sub)
	}
}

func TestSummarizeGroupTasksCountsRecurringCompletedCycles(t *testing.T) {
	assignee := uuid.New()
	recurringTaskID := uuid.New()
	oneShotCompletedID := uuid.New()

	tasks := []models.GroupTask{
		{
			// Cycle #1 was completed earlier and task rolled over to Cycle #2 (pending)
			ID:          recurringTaskID,
			AssigneeID:  assignee,
			Status:      "pending",
			Recurrence:  "daily",
			CycleNumber: 2,
		},
		{
			// Currently completed task whose current cycle #1 is also logged
			ID:          oneShotCompletedID,
			AssigneeID:  assignee,
			Status:      "completed",
			Recurrence:  "none",
			CycleNumber: 1,
		},
	}

	completedCycles := map[uuid.UUID]map[int]bool{
		recurringTaskID:    {1: true},
		oneShotCompletedID: {1: true},
	}

	open, completed, failed, overdue, memberStats := SummarizeGroupTasks(tasks, completedCycles)
	if open != 1 || completed != 2 || failed != 0 || overdue != 0 {
		t.Fatalf("unexpected summary: open=%d completed=%d failed=%d overdue=%d", open, completed, failed, overdue)
	}
	st := memberStats[assignee]
	if st[0] != 1 || st[1] != 2 || st[2] != 0 {
		t.Fatalf("unexpected memberStats: %+v", st)
	}
}
