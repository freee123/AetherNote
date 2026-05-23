package handler

import (
	"encoding/json"
	"net/http"
	"strconv"

	"notebook/backend/internal/middleware"
	"notebook/backend/internal/model"
	"notebook/backend/internal/store"
)

// NoteHandler 笔记相关 handler
type NoteHandler struct {
	Store *store.Store
}

// ---- 笔记 ----

// List GET /api/v1/notes
func (h *NoteHandler) List(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	q := r.URL.Query()

	page, _ := strconv.Atoi(q.Get("page"))
	if page < 1 {
		page = 1
	}
	pageSize, _ := strconv.Atoi(q.Get("page_size"))
	if pageSize < 1 || pageSize > 100 {
		pageSize = 20
	}

	search := q.Get("search")

	var notebookID *int64
	if nbStr := q.Get("notebook_id"); nbStr != "" {
		if nb, err := strconv.ParseInt(nbStr, 10, 64); err == nil {
			notebookID = &nb
		}
	}

	notes, total, err := h.Store.ListNotes(userID, notebookID, search, page, pageSize)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "查询笔记失败")
		return
	}

	middleware.WriteJSON(w, http.StatusOK, model.NoteSummaryListResponse{
		Notes:    notes,
		Total:    total,
		Page:     page,
		PageSize: pageSize,
	})
}

// Get GET /api/v1/notes/{id}
func (h *NoteHandler) Get(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "无效的笔记ID")
		return
	}

	note, err := h.Store.GetNote(id, userID)
	if err != nil {
		middleware.WriteError(w, http.StatusNotFound, "笔记不存在")
		return
	}

	middleware.WriteJSON(w, http.StatusOK, map[string]interface{}{"note": note})
}

// Create POST /api/v1/notes
func (h *NoteHandler) Create(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)

	var req model.CreateNoteRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "请求格式错误")
		return
	}

	note := &model.Note{
		UserID:     userID,
		NotebookID: req.NotebookID,
		Title:      req.Title,
		Content:    req.Content,
	}
	if err := h.Store.CreateNote(note); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "创建笔记失败")
		return
	}

	// 重新读取以获取数据库生成的时间戳
	note, _ = h.Store.GetNote(note.ID, userID)
	middleware.WriteJSON(w, http.StatusCreated, map[string]interface{}{"note": note})
}

// Update PUT /api/v1/notes/{id}
func (h *NoteHandler) Update(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "无效的笔记ID")
		return
	}

	// 获取现有笔记
	note, err := h.Store.GetNote(id, userID)
	if err != nil {
		middleware.WriteError(w, http.StatusNotFound, "笔记不存在")
		return
	}

	var req model.UpdateNoteRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "请求格式错误")
		return
	}

	if req.Title != "" {
		note.Title = req.Title
	}
	if req.Content != "" {
		note.Content = req.Content
	}
	note.NotebookID = req.NotebookID
	if req.IsPinned != nil {
		note.IsPinned = *req.IsPinned
	}

	if err := h.Store.UpdateNote(note); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "更新笔记失败")
		return
	}

	// 重新读取以获取数据库更新的时间戳
	note, _ = h.Store.GetNote(note.ID, userID)
	middleware.WriteJSON(w, http.StatusOK, map[string]interface{}{"note": note})
}

// Delete DELETE /api/v1/notes/{id}
func (h *NoteHandler) Delete(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "无效的笔记ID")
		return
	}

	if err := h.Store.DeleteNote(id, userID); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "删除笔记失败")
		return
	}

	w.WriteHeader(http.StatusNoContent)
}

// ---- 笔记本 ----

// ListNotebooks GET /api/v1/notebooks
func (h *NoteHandler) ListNotebooks(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	notebooks, err := h.Store.ListNotebooks(userID)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "查询笔记本失败")
		return
	}
	middleware.WriteJSON(w, http.StatusOK, map[string]interface{}{"notebooks": notebooks})
}

// CreateNotebook POST /api/v1/notebooks
func (h *NoteHandler) CreateNotebook(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)

	var req model.CreateNotebookRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "请求格式错误")
		return
	}
	if req.Name == "" {
		middleware.WriteError(w, http.StatusBadRequest, "笔记本名称不能为空")
		return
	}

	nb := &model.Notebook{UserID: userID, Name: req.Name}
	if err := h.Store.CreateNotebook(nb); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "创建笔记本失败")
		return
	}

	middleware.WriteJSON(w, http.StatusCreated, map[string]interface{}{"notebook": nb})
}

// UpdateNotebook PUT /api/v1/notebooks/{id}
func (h *NoteHandler) UpdateNotebook(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "无效的笔记本ID")
		return
	}

	var req model.UpdateNotebookRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "请求格式错误")
		return
	}

	nb := &model.Notebook{ID: id, UserID: userID, Name: req.Name}
	if req.SortOrder != nil {
		nb.SortOrder = *req.SortOrder
	}
	if err := h.Store.UpdateNotebook(nb); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "更新笔记本失败")
		return
	}

	middleware.WriteJSON(w, http.StatusOK, map[string]interface{}{"notebook": nb})
}

// DeleteNotebook DELETE /api/v1/notebooks/{id}
func (h *NoteHandler) DeleteNotebook(w http.ResponseWriter, r *http.Request) {
	userID := middleware.GetUserID(r)
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "无效的笔记本ID")
		return
	}

	if err := h.Store.DeleteNotebook(id, userID); err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "删除笔记本失败")
		return
	}

	w.WriteHeader(http.StatusNoContent)
}
