package handlers

import (
	"fmt"
	"net/http"
	"path/filepath"
	"strings"
	"time"

	"github.com/fprianas/minepro/backend/internal/config"
	"github.com/fprianas/minepro/backend/internal/storage"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

var allowedImageExts = map[string]string{
	".jpg":  "image/jpeg",
	".jpeg": "image/jpeg",
	".png":  "image/png",
	".webp": "image/webp",
}

// MediaHandler handles uploading images to MinIO/S3 object storage.
type MediaHandler struct {
	storage storage.ObjectStorage
	cfg     *config.Config
}

// NewMediaHandler constructs a MediaHandler.
func NewMediaHandler(st storage.ObjectStorage, cfg *config.Config) *MediaHandler {
	return &MediaHandler{storage: st, cfg: cfg}
}

// Upload validates and stores an image file, returning its public URL.
func (h *MediaHandler) Upload(c *gin.Context) {
	maxBytes := h.cfg.MaxUploadMB * 1024 * 1024
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxBytes+1024*1024)

	fileHeader, err := c.FormFile("file")
	if err != nil {
		respondError(c, http.StatusBadRequest, "file field is required")
		return
	}
	if fileHeader.Size <= 0 || fileHeader.Size > maxBytes {
		respondError(c, http.StatusBadRequest, fmt.Sprintf("file size must be between 1 byte and %d MB", h.cfg.MaxUploadMB))
		return
	}

	ext := strings.ToLower(filepath.Ext(fileHeader.Filename))
	contentType, ok := allowedImageExts[ext]
	if !ok {
		respondError(c, http.StatusBadRequest, "only jpg, jpeg, png, and webp images are allowed")
		return
	}

	file, err := fileHeader.Open()
	if err != nil {
		serverError(c, err)
		return
	}
	defer file.Close()

	// Verify actual file header bytes match an allowed image format.
	sniff := make([]byte, 512)
	n, err := file.Read(sniff)
	if err != nil && n == 0 {
		respondError(c, http.StatusBadRequest, "unable to read uploaded file")
		return
	}
	detected := http.DetectContentType(sniff[:n])
	if !strings.HasPrefix(detected, "image/") {
		respondError(c, http.StatusBadRequest, "uploaded file is not a valid image")
		return
	}
	if _, err := file.Seek(0, 0); err != nil {
		serverError(c, err)
		return
	}

	objectKey := fmt.Sprintf("uploads/%s/%s%s", time.Now().UTC().Format("2006/01"), uuid.NewString(), ext)
	url, err := h.storage.Upload(c.Request.Context(), objectKey, contentType, file, fileHeader.Size)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"url":          url,
		"object_key":   objectKey,
		"content_type": contentType,
		"size":         fileHeader.Size,
	})
}
