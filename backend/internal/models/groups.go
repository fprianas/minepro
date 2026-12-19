package models

import (
	"time"

	"github.com/google/uuid"
)

// MonitoringGroup represents a tree-structured mining monitoring group.
type MonitoringGroup struct {
	ID            uuid.UUID `json:"id"`
	Name          string    `json:"name"`
	Description   string    `json:"description"`
	SiteLocation  string    `json:"site_location"`
	MaxLevels     int       `json:"max_levels"`
	CreatorID     uuid.UUID `json:"creator_id"`
	MyLevel       int       `json:"my_level"`
	MembersCount  int       `json:"members_count"`
	OpenTasks     int       `json:"open_tasks"`
	OverdueTasks  int       `json:"overdue_tasks"`
	CompletedTasks int      `json:"completed_tasks"`
	FailedTasks   int       `json:"failed_tasks"`
	UnreadAlerts  int       `json:"unread_alerts"`
	CreatedAt     time.Time `json:"created_at"`
	UpdatedAt     time.Time `json:"updated_at"`
}

// GroupMember represents one user's node inside the hierarchical group tree.
type GroupMember struct {
	ID            uuid.UUID  `json:"id"`
	GroupID       uuid.UUID  `json:"group_id"`
	User          User       `json:"user"`
	ParentUserID  *uuid.UUID `json:"parent_user_id,omitempty"`
	Level         int        `json:"level"`
	RoleTitle     string     `json:"role_title"`
	AddedBy       *uuid.UUID `json:"added_by,omitempty"`
	OpenTasks     int        `json:"open_tasks"`
	CompletedTasks int       `json:"completed_tasks"`
	OverdueTasks  int        `json:"overdue_tasks"`
	CreatedAt     time.Time  `json:"created_at"`
}

// GroupTask represents an assigned job desk with deadline and optional recurrence.
type GroupTask struct {
	ID                     uuid.UUID  `json:"id"`
	GroupID                uuid.UUID  `json:"group_id"`
	AssigneeID             uuid.UUID  `json:"assignee_id"`
	AssignerID             uuid.UUID  `json:"assigner_id"`
	Assignee               PostAuthor `json:"assignee"`
	Assigner               PostAuthor `json:"assigner"`
	AssigneeLevel          int        `json:"assignee_level"`
	Title                  string     `json:"title"`
	Description            string     `json:"description"`
	Priority               string     `json:"priority"`
	DeadlineType           string     `json:"deadline_type"`
	DeadlineDays           int        `json:"deadline_days"`
	DueAt                  *time.Time `json:"due_at,omitempty"`
	Recurrence             string     `json:"recurrence"`
	RecurrenceIntervalDays int        `json:"recurrence_interval_days"`
	Status                 string     `json:"status"`
	CompletionNote         string     `json:"completion_note"`
	EvidenceURL            string     `json:"evidence_url"`
	CompletedAt            *time.Time `json:"completed_at,omitempty"`
	CycleNumber            int        `json:"cycle_number"`
	CreatedAt              time.Time  `json:"created_at"`
	UpdatedAt              time.Time  `json:"updated_at"`
}

// GroupTaskLog tracks task history, comments, recurring cycle completions, and overdue alerts.
type GroupTaskLog struct {
	ID          uuid.UUID  `json:"id"`
	TaskID      uuid.UUID  `json:"task_id"`
	GroupID     uuid.UUID  `json:"group_id"`
	Actor       PostAuthor `json:"actor"`
	EventType   string     `json:"event_type"`
	Note        string     `json:"note"`
	EvidenceURL string     `json:"evidence_url"`
	CycleNumber int        `json:"cycle_number"`
	CreatedAt   time.Time  `json:"created_at"`
}

// GroupNotification represents an in-app notification delivered to supervisors or members.
type GroupNotification struct {
	ID        uuid.UUID  `json:"id"`
	GroupID   uuid.UUID  `json:"group_id"`
	TaskID    *uuid.UUID `json:"task_id,omitempty"`
	ActorID   *uuid.UUID `json:"actor_id,omitempty"`
	ActorName string     `json:"actor_name"`
	EventType string     `json:"event_type"`
	Title     string     `json:"title"`
	Body      string     `json:"body"`
	IsRead    bool       `json:"is_read"`
	CreatedAt time.Time  `json:"created_at"`
}
