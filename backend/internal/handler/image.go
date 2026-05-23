package handler

import (
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"notebook/backend/internal/middleware"
	"notebook/backend/internal/model"
	"notebook/backend/internal/store"

	"github.com/google/uuid"
)

// ImageHandler 图片相关 handler
type ImageHandler struct {
	Store      *store.Store
	UploadPath string
	MaxSizeMB  int
}

// Upload POST /api/v1/images/upload
func (h *ImageHandler) Upload(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)

	// 限制文件大小
	maxSize := int64(h.MaxSizeMB) * 1024 * 1024
	r.Body = http.MaxBytesReader(w, r.Body, maxSize)

	if err := r.ParseMultipartForm(maxSize); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "文件过大或格式错误")
		return
	}

	file, header, err := r.FormFile("image")
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "缺少图片文件，字段名需为 image")
		return
	}
	defer file.Close()

	// 校验文件类型
	ext := strings.ToLower(filepath.Ext(header.Filename))
	allowedExts := map[string]bool{".jpg": true, ".jpeg": true, ".png": true, ".gif": true, ".webp": true, ".bmp": true}
	if !allowedExts[ext] {
		middleware.WriteError(w, http.StatusBadRequest, "不支持的图片格式，仅支持 jpg/png/gif/webp/bmp")
		return
	}

	// 生成唯一文件名
	newFilename := uuid.New().String() + ext
	savePath := filepath.Join(h.UploadPath, newFilename)

	// 创建目标文件
	dst, err := os.Create(savePath)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "保存图片失败")
		return
	}
	defer dst.Close()

	written, err := io.Copy(dst, file)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "写入图片失败")
		return
	}

	// 写入数据库记录
	img := &model.Image{
		UserID:   userID,
		Filename: header.Filename,
		FilePath: "/uploads/" + newFilename,
		FileSize: written,
	}
	if err := h.Store.CreateImage(img); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "保存图片记录失败")
		return
	}

	middleware.WriteJSON(w, http.StatusCreated, map[string]interface{}{
		"id":       img.ID,
		"url":      img.FilePath,
		"filename": img.Filename,
		"size":     img.FileSize,
	})
}

// Delete DELETE /api/v1/images/{id}
func (h *ImageHandler) Delete(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "无效的图片ID")
		return
	}

	img, err := h.Store.GetImage(id, userID)
	if err != nil {
		middleware.WriteError(w, http.StatusNotFound, "图片不存在")
		return
	}

	// 删除文件
	fullPath := filepath.Join(h.UploadPath, filepath.Base(img.FilePath))
	os.Remove(fullPath)

	// 删除记录
	if err := h.Store.DeleteImage(id, userID); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "删除图片记录失败")
		return
	}

	w.WriteHeader(http.StatusNoContent)
}
