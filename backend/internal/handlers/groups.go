package handlers

import (
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/chat"
	"github.com/fprianas/minepro/backend/internal/middleware"
	"github.com/fprianas/minepro/backend/internal/models"
	"github.com/fprianas/minepro/backend/internal/push"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

// GroupHandler handles hierarchical monitoring groups, tree memberships, and recurring job desks.
type GroupHandler struct {
	db  *pgxpool.Pool
	fcm *push.FCMClient
	hub *chat.Hub
}

// NewGroupHandler constructs a GroupHandler.
func NewGroupHandler(db *pgxpool.Pool, fcm *push.FCMClient, hub *chat.Hub) *GroupHandler {
	return &GroupHandler{db: db, fcm: fcm, hub: hub}
}

type createGroupRequest struct {
	Name         string `json:"name"`
	Description  string `json:"description"`
	SiteLocation string `json:"site_location"`
	MaxLevels    int    `json:"max_levels"`
	RoleTitle    string `json:"role_title"`
}

type taskInput struct {
	Title                  string `json:"title"`
	Description            string `json:"description"`
	Priority               string `json:"priority"`
	DeadlineType           string `json:"deadline_type"`
	DeadlineDays           int    `json:"deadline_days"`
	DueAt                  string `json:"due_at"`
	Recurrence             string `json:"recurrence"`
	RecurrenceIntervalDays int    `json:"recurrence_interval_days"`
}

type addGroupMemberRequest struct {
	UserID      string     `json:"user_id"`
	Username    string     `json:"username"`
	UserCode    string     `json:"user_code"`
	RoleTitle   string     `json:"role_title"`
	InitialTask *taskInput `json:"initial_task"`
}

type createGroupTaskRequest struct {
	AssigneeID string `json:"assignee_id"`
	taskInput
}

type updateTaskStatusRequest struct {
	Status      string `json:"status"`
	Note        string `json:"note"`
	EvidenceURL string `json:"evidence_url"`
}

type addTaskCommentRequest struct {
	Note        string `json:"note"`
	EvidenceURL string `json:"evidence_url"`
}

// CreateGroup creates a hierarchical group with the creator automatically placed at Level 1.
func (h *GroupHandler) CreateGroup(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	var req createGroupRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "format data grup tidak valid")
		return
	}

	name := strings.TrimSpace(req.Name)
	if name == "" {
		respondError(c, http.StatusBadRequest, "nama grup wajib diisi")
		return
	}
	if req.MaxLevels < 1 || req.MaxLevels > 10 {
		respondError(c, http.StatusBadRequest, "jumlah level harus antara 1 sampai 10")
		return
	}
	roleTitle := strings.TrimSpace(req.RoleTitle)
	if roleTitle == "" {
		roleTitle = "Pimpinan Grup"
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var g models.MonitoringGroup
	err = tx.QueryRow(c.Request.Context(), `
		INSERT INTO monitoring_groups (name, description, site_location, max_levels, creator_id)
		VALUES ($1, $2, $3, $4, $5)
		RETURNING id, name, description, site_location, max_levels, creator_id, created_at, updated_at
	`, name, strings.TrimSpace(req.Description), strings.TrimSpace(req.SiteLocation), req.MaxLevels, uid).Scan(
		&g.ID, &g.Name, &g.Description, &g.SiteLocation, &g.MaxLevels, &g.CreatorID, &g.CreatedAt, &g.UpdatedAt,
	)
	if err != nil {
		serverError(c, err)
		return
	}

	if _, err := tx.Exec(c.Request.Context(), `
		INSERT INTO group_members (group_id, user_id, parent_user_id, level, role_title, added_by)
		VALUES ($1, $2, NULL, 1, $3, $2)
	`, g.ID, uid, roleTitle); err != nil {
		serverError(c, err)
		return
	}

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	g.MyLevel = 1
	g.MembersCount = 1
	c.JSON(http.StatusCreated, gin.H{"group": g})
}

// ListGroups returns all monitoring groups that the authenticated user belongs to.
func (h *GroupHandler) ListGroups(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT g.id, g.name, g.description, g.site_location, g.max_levels, g.creator_id,
		       me.level, g.created_at, g.updated_at,
		       (SELECT COUNT(*) FROM group_members gm WHERE gm.group_id = g.id) AS members_count,
		       (SELECT COUNT(*) FROM group_notifications gn
		        WHERE gn.group_id = g.id AND gn.recipient_id = $1 AND gn.is_read = FALSE) AS unread_alerts
		FROM group_members me
		JOIN monitoring_groups g ON g.id = me.group_id
		WHERE me.user_id = $1
		ORDER BY g.updated_at DESC
	`, uid)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	groups := make([]models.MonitoringGroup, 0)
	for rows.Next() {
		var g models.MonitoringGroup
		if err := rows.Scan(
			&g.ID, &g.Name, &g.Description, &g.SiteLocation, &g.MaxLevels, &g.CreatorID,
			&g.MyLevel, &g.CreatedAt, &g.UpdatedAt, &g.MembersCount, &g.UnreadAlerts,
		); err != nil {
			serverError(c, err)
			return
		}
		groups = append(groups, g)
	}
	if err := rows.Err(); err != nil {
		serverError(c, err)
		return
	}

	// Populate subtree-scoped task counts cleanly per group.
	for i := range groups {
		members, err := h.fetchGroupMembers(c.Request.Context(), groups[i].ID)
		if err != nil {
			continue
		}
		visible := CollectSubtreeUserIDs(uid, members)
		tasks, err := h.fetchVisibleTasks(c.Request.Context(), groups[i].ID, visible)
		if err != nil {
			continue
		}
		completedCycles, _ := h.fetchCompletedCyclesByTask(c.Request.Context(), groups[i].ID, tasks)
		open, completed, failed, overdue, _ := SummarizeGroupTasks(tasks, completedCycles)
		groups[i].OpenTasks = open
		groups[i].CompletedTasks = completed
		groups[i].FailedTasks = failed
		groups[i].OverdueTasks = overdue
	}

	c.JSON(http.StatusOK, gin.H{"groups": groups})
}

// GetGroupDetail returns group metadata, full hierarchy tree, visible subtree tasks, and alerts.
func (h *GroupHandler) GetGroupDetail(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}

	group, myLevel, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "grup tidak ditemukan atau Anda bukan anggota")
			return
		}
		serverError(c, err)
		return
	}

	members, err := h.fetchGroupMembers(c.Request.Context(), groupID)
	if err != nil {
		serverError(c, err)
		return
	}

	visibleUsers := CollectSubtreeUserIDs(uid, members)
	tasks, err := h.fetchVisibleTasks(c.Request.Context(), groupID, visibleUsers)
	if err != nil {
		serverError(c, err)
		return
	}

	completedCycles, err := h.fetchCompletedCyclesByTask(c.Request.Context(), groupID, tasks)
	if err != nil {
		serverError(c, err)
		return
	}

	// Attach per-member task counters (only populated for users visible in caller's subtree).
	open, completed, failed, overdue, memberStats := SummarizeGroupTasks(tasks, completedCycles)
	group.OpenTasks = open
	group.CompletedTasks = completed
	group.FailedTasks = failed
	group.OverdueTasks = overdue
	for i := range members {
		if st, exists := memberStats[members[i].User.ID]; exists {
			members[i].OpenTasks = st[0]
			members[i].CompletedTasks = st[1]
			members[i].OverdueTasks = st[2]
		}
	}
	group.MyLevel = myLevel
	group.MembersCount = len(members)

	notifs, unreadCount, err := h.fetchNotifications(c.Request.Context(), groupID, uid)
	if err != nil {
		serverError(c, err)
		return
	}
	group.UnreadAlerts = unreadCount

	c.JSON(http.StatusOK, gin.H{
		"group":         group,
		"members":       members,
		"tasks":         tasks,
		"notifications": notifs,
	})
}

// AddMember allows a group member at level L < max_levels to add a subordinate at level L+1
// with an optional initial job desk.
func (h *GroupHandler) AddMember(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}

	var req addGroupMemberRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "format data anggota tidak valid")
		return
	}

	group, myLevel, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusForbidden, "Anda bukan anggota grup ini")
			return
		}
		serverError(c, err)
		return
	}
	if myLevel >= group.MaxLevels {
		respondError(c, http.StatusForbidden, fmt.Sprintf("Level %d adalah level terbawah di grup ini dan tidak dapat menambah bawahan lagi", myLevel))
		return
	}

	targetID, targetName, err := h.resolveTargetUser(c.Request.Context(), req)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "pengguna tidak ditemukan (periksa kode 5 digit / username)")
			return
		}
		respondError(c, http.StatusBadRequest, err.Error())
		return
	}
	if targetID == uid {
		respondError(c, http.StatusBadRequest, "tidak dapat menambahkan diri sendiri")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var alreadyMember bool
	if err := tx.QueryRow(c.Request.Context(),
		`SELECT EXISTS(SELECT 1 FROM group_members WHERE group_id = $1 AND user_id = $2)`, groupID, targetID,
	).Scan(&alreadyMember); err != nil {
		serverError(c, err)
		return
	}
	if alreadyMember {
		respondError(c, http.StatusConflict, "pengguna sudah terdaftar di dalam struktur grup ini")
		return
	}

	nextLevel := myLevel + 1
	roleTitle := strings.TrimSpace(req.RoleTitle)
	if roleTitle == "" {
		roleTitle = fmt.Sprintf("Anggota Level %d", nextLevel)
	}

	if _, err := tx.Exec(c.Request.Context(), `
		INSERT INTO group_members (group_id, user_id, parent_user_id, level, role_title, added_by)
		VALUES ($1, $2, $3, $4, $5, $3)
	`, groupID, targetID, uid, nextLevel, roleTitle); err != nil {
		serverError(c, err)
		return
	}

	var createdTaskID *uuid.UUID
	var taskTitle string
	if req.InitialTask != nil && strings.TrimSpace(req.InitialTask.Title) != "" {
		tid, normalizedTitle, taskErr := h.insertTaskTx(c.Request.Context(), tx, groupID, uid, targetID, *req.InitialTask)
		if taskErr != nil {
			respondError(c, http.StatusBadRequest, taskErr.Error())
			return
		}
		createdTaskID = &tid
		taskTitle = normalizedTitle
	}

	_, _ = tx.Exec(c.Request.Context(),
		`UPDATE monitoring_groups SET updated_at = NOW() WHERE id = $1`, groupID,
	)

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	var adderName string
	_ = h.db.QueryRow(c.Request.Context(), `SELECT full_name FROM users WHERE id = $1`, uid).Scan(&adderName)

	title := fmt.Sprintf("Ditambahkan ke Grup %s", group.Name)
	body := fmt.Sprintf("%s menambahkan Anda di Level %d (%s).", adderName, nextLevel, roleTitle)
	if taskTitle != "" {
		body = fmt.Sprintf("%s menambahkan Anda di Level %d dengan job desk: \"%s\".", adderName, nextLevel, taskTitle)
	}
	notifyGroupUser(c.Request.Context(), h.db, h.fcm, h.hub, groupID, createdTaskID, targetID, &uid, adderName, "member_added", title, body)

	c.JSON(http.StatusCreated, gin.H{
		"added":      true,
		"user_id":    targetID,
		"full_name":  targetName,
		"level":      nextLevel,
		"task_id":    createdTaskID,
	})
}

// RemoveMember removes a subordinate from the group hierarchy.
func (h *GroupHandler) RemoveMember(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}
	targetID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid user id")
		return
	}
	if targetID == uid {
		respondError(c, http.StatusBadRequest, "tidak dapat menghapus diri sendiri dari grup")
		return
	}

	_, myLevel, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		respondError(c, http.StatusForbidden, "akses ditolak")
		return
	}
	members, err := h.fetchGroupMembers(c.Request.Context(), groupID)
	if err != nil {
		serverError(c, err)
		return
	}

	parentMap := buildParentMap(members)
	if myLevel != 1 && !IsSupervisorInTree(uid, targetID, parentMap) {
		respondError(c, http.StatusForbidden, "hanya atasan cabang ini atau Level 1 yang dapat menghapus anggota")
		return
	}

	subtree := CollectSubtreeUserIDs(targetID, members)
	cascade := c.Query("cascade") == "true"
	if len(subtree) > 1 && !cascade {
		respondError(c, http.StatusConflict, fmt.Sprintf("anggota ini masih membawahi %d anggota di bawahnya; konfirmasi hapus cabang untuk melanjutkan", len(subtree)-1))
		return
	}

	ids := make([]uuid.UUID, 0, len(subtree))
	for id := range subtree {
		ids = append(ids, id)
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	_, _ = tx.Exec(c.Request.Context(),
		`DELETE FROM group_tasks WHERE group_id = $1 AND assignee_id = ANY($2)`, groupID, ids,
	)
	if _, err := tx.Exec(c.Request.Context(),
		`DELETE FROM group_members WHERE group_id = $1 AND user_id = ANY($2)`, groupID, ids,
	); err != nil {
		serverError(c, err)
		return
	}
	_, _ = tx.Exec(c.Request.Context(), `UPDATE monitoring_groups SET updated_at = NOW() WHERE id = $1`, groupID)

	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"removed": true, "count": len(ids)})
}

// CreateTask creates a new job desk for a subordinate anywhere below the caller in the tree.
func (h *GroupHandler) CreateTask(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}

	var req createGroupTaskRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "format job desk tidak valid")
		return
	}
	assigneeID, err := uuid.Parse(strings.TrimSpace(req.AssigneeID))
	if err != nil {
		respondError(c, http.StatusBadRequest, "assignee_id tidak valid")
		return
	}

	group, _, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		respondError(c, http.StatusForbidden, "Anda bukan anggota grup ini")
		return
	}
	members, err := h.fetchGroupMembers(c.Request.Context(), groupID)
	if err != nil {
		serverError(c, err)
		return
	}
	parentMap := buildParentMap(members)
	if !IsSupervisorInTree(uid, assigneeID, parentMap) {
		respondError(c, http.StatusForbidden, "Anda hanya dapat memberi job desk ke bawahan di bawah struktur Anda")
		return
	}

	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	taskID, title, taskErr := h.insertTaskTx(c.Request.Context(), tx, groupID, uid, assigneeID, req.taskInput)
	if taskErr != nil {
		respondError(c, http.StatusBadRequest, taskErr.Error())
		return
	}
	_, _ = tx.Exec(c.Request.Context(), `UPDATE monitoring_groups SET updated_at = NOW() WHERE id = $1`, groupID)
	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	var assignerName string
	_ = h.db.QueryRow(c.Request.Context(), `SELECT full_name FROM users WHERE id = $1`, uid).Scan(&assignerName)
	notifyGroupUser(
		c.Request.Context(), h.db, h.fcm, h.hub, groupID, &taskID,
		assigneeID, &uid, assignerName, "task_assigned",
		fmt.Sprintf("Job Desk Baru · %s", group.Name),
		fmt.Sprintf("%s menugaskan: \"%s\"", assignerName, title),
	)

	task, err := h.fetchTaskByID(c.Request.Context(), taskID)
	if err != nil {
		serverError(c, err)
		return
	}
	c.JSON(http.StatusCreated, gin.H{"task": task})
}

// UpdateTaskStatus updates a job desk status (in_progress, completed, not_completed, or advance_cycle)
// and notifies direct + top supervisors whether completed or not completed.
func (h *GroupHandler) UpdateTaskStatus(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}
	taskID, err := uuid.Parse(c.Param("taskId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid task id")
		return
	}

	var req updateTaskStatusRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "format update tugas tidak valid")
		return
	}
	nextStatus := strings.ToLower(strings.TrimSpace(req.Status))
	switch nextStatus {
	case "in_progress", "completed", "not_completed", "advance_cycle":
	default:
		respondError(c, http.StatusBadRequest, "status harus in_progress, completed, not_completed, atau advance_cycle")
		return
	}

	group, _, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		respondError(c, http.StatusForbidden, "akses ditolak")
		return
	}
	task, err := h.fetchTaskByID(c.Request.Context(), taskID)
	if err != nil || task.GroupID != groupID {
		respondError(c, http.StatusNotFound, "tugas tidak ditemukan")
		return
	}

	members, err := h.fetchGroupMembers(c.Request.Context(), groupID)
	if err != nil {
		serverError(c, err)
		return
	}
	parentMap := buildParentMap(members)
	isSupervisor := IsSupervisorInTree(uid, task.AssigneeID, parentMap)
	if nextStatus == "advance_cycle" {
		if task.AssigneeID != uid && !isSupervisor {
			respondError(c, http.StatusForbidden, "Anda tidak berhak membuka siklus baru tugas ini")
			return
		}
	} else if task.AssigneeID != uid {
		respondError(c, http.StatusForbidden, "hanya pelaksana tugas yang dapat mengubah status pengerjaan tugas ini")
		return
	}

	if task.Status == "completed" && nextStatus != "advance_cycle" {
		respondError(c, http.StatusConflict, "tugas sudah selesai dikerjakan")
		return
	}

	note := strings.TrimSpace(req.Note)
	evidence := strings.TrimSpace(req.EvidenceURL)
	if nextStatus == "not_completed" && note == "" {
		note = "Tidak selesai sesuai target (tanpa catatan tambahan)"
	}

	now := time.Now().UTC()
	tx, err := h.db.Begin(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}
	defer tx.Rollback(c.Request.Context())

	var logEvent string
	var notifEvent, notifTitle, notifBody string
	var notifySupervisors bool
	var notifyAssignee bool

	switch nextStatus {
	case "in_progress":
		if _, err := tx.Exec(c.Request.Context(), `
			UPDATE group_tasks
			SET status = 'in_progress', updated_at = NOW()
			WHERE id = $1
		`, taskID); err != nil {
			serverError(c, err)
			return
		}
		logEvent = "started"

	case "completed":
		logEvent = "completed"
		notifySupervisors = true
		notifEvent = "task_completed"
		notifTitle = fmt.Sprintf("Tugas Selesai · %s", group.Name)

		var nextCycleAt *time.Time
		if task.Recurrence != "none" {
			if task.DueAt != nil && task.DueAt.After(now) {
				d := task.DueAt.UTC()
				nextCycleAt = &d
			} else {
				nextCycleAt = ComputeNextDueDate(now, nil, task.Recurrence, task.RecurrenceIntervalDays, task.DeadlineDays)
			}
			notifBody = fmt.Sprintf("%s menyelesaikan \"%s\" (Siklus #%d).", task.Assignee.FullName, task.Title, task.CycleNumber)
		} else {
			notifBody = fmt.Sprintf("%s menyelesaikan tugas \"%s\".", task.Assignee.FullName, task.Title)
		}
		if _, err := tx.Exec(c.Request.Context(), `
			UPDATE group_tasks
			SET status = 'completed',
			    completed_at = NOW(),
			    completion_note = $2,
			    evidence_url = $3,
			    next_cycle_at = $4,
			    updated_at = NOW()
			WHERE id = $1
		`, taskID, note, evidence, nextCycleAt); err != nil {
			serverError(c, err)
			return
		}
		if note != "" {
			notifBody += " Catatan: " + note
		}

	case "not_completed":
		logEvent = "not_completed"
		notifySupervisors = true
		notifEvent = "task_not_completed"
		notifTitle = fmt.Sprintf("Kendala / Tidak Selesai · %s", group.Name)
		notifBody = fmt.Sprintf("%s melaporkan \"%s\" tidak selesai. Alasan: %s", task.Assignee.FullName, task.Title, note)

		if _, err := tx.Exec(c.Request.Context(), `
			UPDATE group_tasks
			SET status = 'not_completed',
			    completion_note = $2,
			    evidence_url = $3,
			    updated_at = NOW()
			WHERE id = $1
		`, taskID, note, evidence); err != nil {
			serverError(c, err)
			return
		}

	case "advance_cycle":
		if task.Recurrence == "none" {
			respondError(c, http.StatusBadRequest, "hanya tugas berulang yang bisa dilanjutkan ke siklus baru")
			return
		}
		logEvent = "cycle_renewed"
		nextDue := ComputeNextDueDate(now, task.DueAt, task.Recurrence, task.RecurrenceIntervalDays, task.DeadlineDays)
		if _, err := tx.Exec(c.Request.Context(), `
			UPDATE group_tasks
			SET status = 'pending',
			    cycle_number = cycle_number + 1,
			    due_at = $2,
			    overdue_notified_at = NULL,
			    updated_at = NOW()
			WHERE id = $1
		`, taskID, nextDue); err != nil {
			serverError(c, err)
			return
		}
		notifyAssignee = true
		notifEvent = "task_assigned"
		notifTitle = fmt.Sprintf("Siklus Baru · %s", group.Name)
		notifBody = fmt.Sprintf("Tugas berulang \"%s\" dilanjutkan ke Siklus #%d.", task.Title, task.CycleNumber+1)
	}

	if _, err := tx.Exec(c.Request.Context(), `
		INSERT INTO group_task_logs (task_id, group_id, actor_id, event_type, note, evidence_url, cycle_number)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
	`, taskID, groupID, uid, logEvent, note, evidence, task.CycleNumber); err != nil {
		serverError(c, err)
		return
	}

	_, _ = tx.Exec(c.Request.Context(), `UPDATE monitoring_groups SET updated_at = NOW() WHERE id = $1`, groupID)
	if err := tx.Commit(c.Request.Context()); err != nil {
		serverError(c, err)
		return
	}

	var actorName string
	_ = h.db.QueryRow(c.Request.Context(), `SELECT full_name FROM users WHERE id = $1`, uid).Scan(&actorName)

	if notifySupervisors {
		ancestors := CollectAncestorIDs(task.AssigneeID, parentMap)
		for _, supID := range uniqueNotifyTargets(ancestors) {
			notifyGroupUser(c.Request.Context(), h.db, h.fcm, h.hub, groupID, &taskID, supID, &uid, actorName, notifEvent, notifTitle, notifBody)
		}
	}
	if notifyAssignee && task.AssigneeID != uid {
		notifyGroupUser(c.Request.Context(), h.db, h.fcm, h.hub, groupID, &taskID, task.AssigneeID, &uid, actorName, notifEvent, notifTitle, notifBody)
	}

	updated, err := h.fetchTaskByID(c.Request.Context(), taskID)
	if err != nil {
		serverError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"task": updated})
}

// ListTaskLogs returns chronological audit logs and progress comments for a task.
func (h *GroupHandler) ListTaskLogs(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}
	taskID, err := uuid.Parse(c.Param("taskId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid task id")
		return
	}

	task, err := h.fetchTaskByID(c.Request.Context(), taskID)
	if err != nil || task.GroupID != groupID {
		respondError(c, http.StatusNotFound, "tugas tidak ditemukan")
		return
	}
	members, err := h.fetchGroupMembers(c.Request.Context(), groupID)
	if err != nil {
		serverError(c, err)
		return
	}
	visible := CollectSubtreeUserIDs(uid, members)
	if !visible[task.AssigneeID] {
		respondError(c, http.StatusForbidden, "akses ditolak")
		return
	}

	rows, err := h.db.Query(c.Request.Context(), `
		SELECT l.id, l.task_id, l.group_id, l.event_type, l.note, l.evidence_url, l.cycle_number, l.created_at,
		       u.id, u.username, u.user_code, u.full_name, u.avatar_url, u.job_title, u.company_name, u.site_location, u.is_verified
		FROM group_task_logs l
		JOIN users u ON u.id = l.actor_id
		WHERE l.task_id = $1
		ORDER BY l.created_at DESC
		LIMIT 100
	`, taskID)
	if err != nil {
		serverError(c, err)
		return
	}
	defer rows.Close()

	logs := make([]models.GroupTaskLog, 0)
	for rows.Next() {
		var item models.GroupTaskLog
		if err := rows.Scan(
			&item.ID, &item.TaskID, &item.GroupID, &item.EventType, &item.Note, &item.EvidenceURL, &item.CycleNumber, &item.CreatedAt,
			&item.Actor.ID, &item.Actor.Username, &item.Actor.UserCode, &item.Actor.FullName, &item.Actor.AvatarURL,
			&item.Actor.JobTitle, &item.Actor.CompanyName, &item.Actor.SiteLocation, &item.Actor.IsVerified,
		); err != nil {
			serverError(c, err)
			return
		}
		logs = append(logs, item)
	}

	c.JSON(http.StatusOK, gin.H{"logs": logs})
}

// AddTaskComment appends a progress comment or photo note on a job desk and alerts the other party.
func (h *GroupHandler) AddTaskComment(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}
	taskID, err := uuid.Parse(c.Param("taskId"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid task id")
		return
	}

	var req addTaskCommentRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		respondError(c, http.StatusBadRequest, "komentar tidak valid")
		return
	}
	note := strings.TrimSpace(req.Note)
	evidence := strings.TrimSpace(req.EvidenceURL)
	if note == "" && evidence == "" {
		respondError(c, http.StatusBadRequest, "isi komentar atau lampiran foto")
		return
	}

	group, _, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		respondError(c, http.StatusForbidden, "akses ditolak")
		return
	}
	task, err := h.fetchTaskByID(c.Request.Context(), taskID)
	if err != nil || task.GroupID != groupID {
		respondError(c, http.StatusNotFound, "tugas tidak ditemukan")
		return
	}
	members, err := h.fetchGroupMembers(c.Request.Context(), groupID)
	if err != nil {
		serverError(c, err)
		return
	}
	parentMap := buildParentMap(members)
	if task.AssigneeID != uid && !IsSupervisorInTree(uid, task.AssigneeID, parentMap) {
		respondError(c, http.StatusForbidden, "akses ditolak")
		return
	}
	if task.Status == "completed" {
		respondError(c, http.StatusConflict, "tugas sudah selesai dikerjakan dan tidak menerima balasan lagi")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(), `
		INSERT INTO group_task_logs (task_id, group_id, actor_id, event_type, note, evidence_url, cycle_number)
		VALUES ($1, $2, $3, 'comment', $4, $5, $6)
	`, taskID, groupID, uid, note, evidence, task.CycleNumber); err != nil {
		serverError(c, err)
		return
	}

	var actorName string
	_ = h.db.QueryRow(c.Request.Context(), `SELECT full_name FROM users WHERE id = $1`, uid).Scan(&actorName)
	preview := note
	if preview == "" {
		preview = "Melampirkan foto progres"
	}
	title := fmt.Sprintf("Catatan Tugas · %s", group.Name)
	body := fmt.Sprintf("%s pada \"%s\": %s", actorName, task.Title, preview)

	if uid == task.AssigneeID {
		for _, supID := range uniqueNotifyTargets(CollectAncestorIDs(task.AssigneeID, parentMap)) {
			notifyGroupUser(c.Request.Context(), h.db, h.fcm, h.hub, groupID, &taskID, supID, &uid, actorName, "task_comment", title, body)
		}
	} else {
		notifyGroupUser(c.Request.Context(), h.db, h.fcm, h.hub, groupID, &taskID, task.AssigneeID, &uid, actorName, "task_comment", title, body)
	}

	c.JSON(http.StatusCreated, gin.H{"added": true})
}

// MarkNotificationsRead marks all unread alerts in this group for the caller as read.
func (h *GroupHandler) MarkNotificationsRead(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(), `
		UPDATE group_notifications
		SET is_read = TRUE
		WHERE group_id = $1 AND recipient_id = $2 AND is_read = FALSE
	`, groupID, uid); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"marked": true})
}

// DeleteGroup deletes an entire monitoring group (creator / Level 1 only).
func (h *GroupHandler) DeleteGroup(c *gin.Context) {
	uid, ok := middleware.CurrentUserID(c)
	if !ok {
		respondError(c, http.StatusUnauthorized, "unauthorized")
		return
	}
	groupID, err := uuid.Parse(c.Param("id"))
	if err != nil {
		respondError(c, http.StatusBadRequest, "invalid group id")
		return
	}

	group, _, err := h.fetchGroupForUser(c.Request.Context(), groupID, uid)
	if err != nil {
		if isNotFound(err) {
			respondError(c, http.StatusNotFound, "grup tidak ditemukan atau Anda bukan anggota")
			return
		}
		serverError(c, err)
		return
	}
	if group.CreatorID != uid {
		respondError(c, http.StatusForbidden, "hanya pembuat grup (Level 1) yang dapat menghapus grup")
		return
	}

	if _, err := h.db.Exec(c.Request.Context(), `DELETE FROM monitoring_groups WHERE id = $1`, groupID); err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, gin.H{"deleted": true})
}
