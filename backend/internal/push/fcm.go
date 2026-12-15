package push

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/oauth2"
	"golang.org/x/oauth2/google"
)

const fcmScope = "https://www.googleapis.com/auth/firebase.messaging"

// FCMClient sends push notifications using Firebase Cloud Messaging HTTP v1 API.
type FCMClient struct {
	projectID   string
	tokenSource oauth2.TokenSource
	httpClient  *http.Client
}

type serviceAccountMeta struct {
	ProjectID string `json:"project_id"`
}

// NewFCMClient loads Firebase service account credentials from raw JSON or a file path.
// If neither is provided (or the file does not exist yet), returns a disabled client without error.
func NewFCMClient(ctx context.Context, rawJSON, filePath string) (*FCMClient, error) {
	var credBytes []byte
	rawJSON = strings.TrimSpace(rawJSON)
	filePath = strings.TrimSpace(filePath)

	if rawJSON != "" {
		credBytes = []byte(rawJSON)
	} else if filePath != "" {
		data, err := os.ReadFile(filePath)
		if err != nil {
			if os.IsNotExist(err) {
				return &FCMClient{}, nil
			}
			return nil, fmt.Errorf("read firebase credentials file %s: %w", filePath, err)
		}
		credBytes = data
	} else {
		return &FCMClient{}, nil
	}

	var meta serviceAccountMeta
	if err := json.Unmarshal(credBytes, &meta); err != nil {
		return nil, fmt.Errorf("parse firebase credentials json: %w", err)
	}
	if strings.TrimSpace(meta.ProjectID) == "" {
		return nil, fmt.Errorf("firebase credentials missing project_id")
	}

	creds, err := google.CredentialsFromJSON(ctx, credBytes, fcmScope)
	if err != nil {
		return nil, fmt.Errorf("init google oauth2 credentials: %w", err)
	}

	return &FCMClient{
		projectID:   meta.ProjectID,
		tokenSource: creds.TokenSource,
		httpClient:  &http.Client{Timeout: 10 * time.Second},
	}, nil
}

// Enabled reports whether FCM push notifications are configured.
func (c *FCMClient) Enabled() bool {
	return c != nil && c.projectID != "" && c.tokenSource != nil
}

// ProjectID returns the configured Firebase project ID.
func (c *FCMClient) ProjectID() string {
	if c == nil {
		return ""
	}
	return c.projectID
}

// SendAsync dispatches push notifications to all registered devices of userID in the background.
func (c *FCMClient) SendAsync(db *pgxpool.Pool, userID uuid.UUID, title, body string, data map[string]string) {
	if !c.Enabled() || db == nil {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		c.sendToUser(ctx, db, userID, title, body, data)
	}()
}

func (c *FCMClient) sendToUser(ctx context.Context, db *pgxpool.Pool, userID uuid.UUID, title, body string, data map[string]string) {
	rows, err := db.Query(ctx, `SELECT token FROM push_tokens WHERE user_id = $1`, userID)
	if err != nil {
		log.Printf("fcm query tokens for %s: %v", userID, err)
		return
	}
	defer rows.Close()

	var tokens []string
	for rows.Next() {
		var tok string
		if err := rows.Scan(&tok); err == nil && tok != "" {
			tokens = append(tokens, tok)
		}
	}
	if len(tokens) == 0 {
		return
	}

	oauthToken, err := c.tokenSource.Token()
	if err != nil {
		log.Printf("fcm get access token: %v", err)
		return
	}

	endpoint := fmt.Sprintf("https://fcm.googleapis.com/v1/projects/%s/messages:send", c.projectID)
	for _, devToken := range tokens {
		stale, sendErr := c.sendSingle(ctx, endpoint, oauthToken.AccessToken, devToken, title, body, data)
		if sendErr != nil {
			log.Printf("fcm send error for user %s: %v", userID, sendErr)
		}
		if stale {
			_, _ = db.Exec(ctx, `DELETE FROM push_tokens WHERE token = $1`, devToken)
		}
	}
}

func (c *FCMClient) sendSingle(
	ctx context.Context,
	endpoint, accessToken, deviceToken, title, body string,
	data map[string]string,
) (stale bool, err error) {
	message := map[string]any{
		"notification": map[string]any{
			"title": title,
			"body":  body,
		},
		"data": data,
		"android": map[string]any{
			"priority": "HIGH",
			"notification": map[string]any{
				"channel_id": "minepro_chat_v2",
				"sound":      "minepro_chime",
			},
		},
		"apns": map[string]any{
			"payload": map[string]any{
				"aps": map[string]any{
					"sound": "default",
				},
			},
		},
	}

	// Legacy/Web FCM registration tokens contain ':', while modern FIDs from register()/onRegistered do not.
	if strings.Contains(deviceToken, ":") {
		message["token"] = deviceToken
	} else {
		message["fid"] = deviceToken
	}

	payload := map[string]any{
		"message": message,
	}

	raw, err := json.Marshal(payload)
	if err != nil {
		return false, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(raw))
	if err != nil {
		return false, err
	}
	req.Header.Set("Authorization", "Bearer "+accessToken)
	req.Header.Set("Content-Type", "application/json")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return false, err
	}
	defer resp.Body.Close()

	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return false, nil
	}

	respBytes, _ := io.ReadAll(io.LimitReader(resp.Body, 1024))
	respText := string(respBytes)
	isStale := resp.StatusCode == http.StatusNotFound || strings.Contains(respText, "UNREGISTERED")
	return isStale, fmt.Errorf("fcm status %d: %s", resp.StatusCode, strings.TrimSpace(respText))
}
