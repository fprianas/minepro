package chat

import (
	"encoding/json"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/gorilla/websocket"
)

const (
	writeWait  = 10 * time.Second
	pongWait   = 60 * time.Second
	pingPeriod = 25 * time.Second
)

// Client represents a single authenticated WebSocket connection.
type Client struct {
	hub    *Hub
	userID uuid.UUID
	conn   *websocket.Conn
	send   chan []byte
}

// Hub maintains active WebSocket clients grouped by user ID.
type Hub struct {
	mu      sync.RWMutex
	clients map[uuid.UUID]map[*Client]struct{}
}

// NewHub constructs an empty WebSocket Hub.
func NewHub() *Hub {
	return &Hub{
		clients: make(map[uuid.UUID]map[*Client]struct{}),
	}
}

// Register attaches a WebSocket connection for userID and starts its read/write loops.
func (h *Hub) Register(userID uuid.UUID, conn *websocket.Conn) {
	client := &Client{
		hub:    h,
		userID: userID,
		conn:   conn,
		send:   make(chan []byte, 64),
	}

	h.mu.Lock()
	if h.clients[userID] == nil {
		h.clients[userID] = make(map[*Client]struct{})
	}
	h.clients[userID][client] = struct{}{}
	h.mu.Unlock()

	go client.writePump()
	go client.readPump()
}

func (h *Hub) unregister(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	conns, ok := h.clients[client.userID]
	if !ok {
		return
	}
	if _, exists := conns[client]; exists {
		delete(conns, client)
		close(client.send)
	}
	if len(conns) == 0 {
		delete(h.clients, client.userID)
	}
}

// SendToUser pushes a JSON-serializable event to all active connections of userID.
func (h *Hub) SendToUser(userID uuid.UUID, payload any) {
	raw, err := json.Marshal(payload)
	if err != nil {
		return
	}

	h.mu.RLock()
	conns := make([]*Client, 0, len(h.clients[userID]))
	for cl := range h.clients[userID] {
		conns = append(conns, cl)
	}
	h.mu.RUnlock()

	h.dispatchRaw(conns, raw)
}

// SendToUsers pushes a JSON-serializable event to all active connections of the given userIDs.
func (h *Hub) SendToUsers(userIDs []uuid.UUID, payload any) {
	if len(userIDs) == 0 {
		return
	}
	raw, err := json.Marshal(payload)
	if err != nil {
		return
	}

	seen := make(map[uuid.UUID]struct{}, len(userIDs))
	h.mu.RLock()
	var conns []*Client
	for _, uid := range userIDs {
		if _, dup := seen[uid]; dup {
			continue
		}
		seen[uid] = struct{}{}
		for cl := range h.clients[uid] {
			conns = append(conns, cl)
		}
	}
	h.mu.RUnlock()

	h.dispatchRaw(conns, raw)
}

// BroadcastAll pushes a JSON-serializable event to all currently connected WebSocket clients.
func (h *Hub) BroadcastAll(payload any) {
	raw, err := json.Marshal(payload)
	if err != nil {
		return
	}

	h.mu.RLock()
	var conns []*Client
	for _, userConns := range h.clients {
		for cl := range userConns {
			conns = append(conns, cl)
		}
	}
	h.mu.RUnlock()

	h.dispatchRaw(conns, raw)
}

func (h *Hub) dispatchRaw(conns []*Client, raw []byte) {
	for _, cl := range conns {
		select {
		case cl.send <- raw:
		default:
			// Drop slow client cleanly instead of blocking the sender.
			go h.unregister(cl)
		}
	}
}

func (c *Client) readPump() {
	defer func() {
		c.hub.unregister(c)
		_ = c.conn.Close()
	}()

	c.conn.SetReadLimit(8192)
	_ = c.conn.SetReadDeadline(time.Now().Add(pongWait))
	c.conn.SetPongHandler(func(string) error {
		return c.conn.SetReadDeadline(time.Now().Add(pongWait))
	})

	for {
		if _, _, err := c.conn.ReadMessage(); err != nil {
			break
		}
	}
}

func (c *Client) writePump() {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		_ = c.conn.Close()
	}()

	for {
		select {
		case msg, ok := <-c.send:
			_ = c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				_ = c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				return
			}
		case <-ticker.C:
			_ = c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}
