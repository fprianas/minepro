package handlers

import (
	"bytes"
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

var allowedAudioExts = map[string]string{
	".m4a":  "audio/mp4",
	".mp4":  "audio/mp4",
	".aac":  "audio/aac",
	".ogg":  "audio/ogg",
	".opus": "audio/ogg",
}

// MediaHandler handles uploading images and voice messages to MinIO/S3 object storage.
type MediaHandler struct {
	storage storage.ObjectStorage
	cfg     *config.Config
}

// NewMediaHandler constructs a MediaHandler.
func NewMediaHandler(st storage.ObjectStorage, cfg *config.Config) *MediaHandler {
	return &MediaHandler{storage: st, cfg: cfg}
}

// Upload validates and stores an image or voice audio file, returning its public URL and metadata.
func (h *MediaHandler) Upload(c *gin.Context) {
	maxImageBytes := h.cfg.MaxUploadMB * 1024 * 1024
	maxVoiceBytes := h.cfg.MaxVoiceUploadMB * 1024 * 1024
	if maxVoiceBytes <= 0 {
		maxVoiceBytes = 2 * 1024 * 1024
	}
	bodyLimit := maxImageBytes
	if maxVoiceBytes > bodyLimit {
		bodyLimit = maxVoiceBytes
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, bodyLimit+1024*1024)

	fileHeader, err := c.FormFile("file")
	if err != nil {
		respondError(c, http.StatusBadRequest, "file field is required")
		return
	}

	ext := strings.ToLower(filepath.Ext(fileHeader.Filename))
	scope := strings.ToLower(strings.TrimSpace(c.DefaultPostForm("scope", c.Query("scope"))))
	mediaType := "image"
	prefix := "uploads"
	if scope == "chat" {
		prefix = "chat_images"
	}
	contentType, ok := allowedImageExts[ext]
	maxBytes := maxImageBytes
	maxMB := h.cfg.MaxUploadMB

	if !ok {
		contentType, ok = allowedAudioExts[ext]
		if !ok {
			respondError(c, http.StatusBadRequest, "hanya gambar (jpg, jpeg, png, webp) atau audio (m4a, aac, ogg, opus) yang diizinkan")
			return
		}
		mediaType = "audio"
		prefix = "voice"
		maxBytes = maxVoiceBytes
		maxMB = h.cfg.MaxVoiceUploadMB
		if maxMB <= 0 {
			maxMB = 2
		}
	}

	if fileHeader.Size <= 0 || fileHeader.Size > maxBytes {
		respondError(c, http.StatusBadRequest, fmt.Sprintf("ukuran file harus antara 1 byte dan %d MB", maxMB))
		return
	}

	file, err := fileHeader.Open()
	if err != nil {
		serverError(c, err)
		return
	}
	defer file.Close()

	// Verify actual file header bytes match the declared media type.
	sniff := make([]byte, 512)
	n, err := file.Read(sniff)
	if err != nil && n == 0 {
		respondError(c, http.StatusBadRequest, "unable to read uploaded file")
		return
	}
	header := sniff[:n]

	if mediaType == "image" {
		detected := http.DetectContentType(header)
		if !strings.HasPrefix(detected, "image/") {
			respondError(c, http.StatusBadRequest, "uploaded file is not a valid image")
			return
		}
	} else {
		if !isValidAudioHeader(ext, header) {
			respondError(c, http.StatusBadRequest, "file audio tidak valid")
			return
		}
	}

	if _, err := file.Seek(0, 0); err != nil {
		serverError(c, err)
		return
	}

	objectKey := fmt.Sprintf("%s/%s/%s%s", prefix, time.Now().UTC().Format("2006/01"), uuid.NewString(), ext)
	url, err := h.storage.Upload(c.Request.Context(), objectKey, contentType, file, fileHeader.Size)
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"url":          url,
		"object_key":   objectKey,
		"media_type":   mediaType,
		"content_type": contentType,
		"size":         fileHeader.Size,
	})
}

func isValidAudioHeader(ext string, header []byte) bool {
	if len(header) < 4 {
		return false
	}
	switch ext {
	case ".m4a", ".mp4":
		return len(header) >= 8 && bytes.Equal(header[4:8], []byte("ftyp"))
	case ".aac":
		// ADTS sync word: 12 bits set (0xFF, top nibble 0xF) or ID3 tag prefix.
		return (header[0] == 0xFF && (header[1]&0xF0) == 0xF0) || bytes.HasPrefix(header, []byte("ID3"))
	case ".ogg", ".opus":
		return bytes.HasPrefix(header, []byte("OggS"))
	default:
		return false
	}
}
