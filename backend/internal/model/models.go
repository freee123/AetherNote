package model

import "time"

// User 用户
type User struct {
	ID        int64     `json:"id"`
	Username  string    `json:"username"`
	Password  string    `json:"-"` // 密码永远不出现在 JSON 中
	CreatedAt time.Time `json:"created_at"`
}

// Notebook 笔记本（笔记分类）
type Notebook struct {
	ID        int64  `json:"id"`
	UserID    int64  `json:"user_id"`
	Name      string `json:"name"`
	SortOrder int    `json:"sort_order"`
}

// Note 笔记
type Note struct {
	ID         int64     `json:"id"`
	UserID     int64     `json:"user_id"`
	NotebookID *int64    `json:"notebook_id,omitempty"`
	Title      string    `json:"title"`
	Content    string    `json:"content"`
	IsPinned   bool      `json:"is_pinned"`
	CreatedAt  time.Time `json:"created_at"`
	UpdatedAt  time.Time `json:"updated_at"`
}

// Image 图片记录
type Image struct {
	ID        int64     `json:"id"`
	UserID    int64     `json:"user_id"`
	NoteID    *int64    `json:"note_id,omitempty"`
	Filename  string    `json:"filename"`
	FilePath  string    `json:"file_path"`
	FileSize  int64     `json:"file_size"`
	CreatedAt time.Time `json:"created_at"`
}

// ---- 请求/响应结构 ----

// LoginRequest 登录请求
type LoginRequest struct {
	Username string `json:"username"`
	Password string `json:"password"`
}

// AuthResponse 登录/刷新响应
type AuthResponse struct {
	AccessToken  string `json:"access_token"`
	RefreshToken string `json:"refresh_token"`
	User         User   `json:"user"`
}

// RefreshRequest 刷新 token 请求
type RefreshRequest struct {
	RefreshToken string `json:"refresh_token"`
}

// CreateNoteRequest 创建笔记请求
type CreateNoteRequest struct {
	NotebookID *int64 `json:"notebook_id,omitempty"`
	Title      string `json:"title"`
	Content    string `json:"content"`
}

// UpdateNoteRequest 更新笔记请求
type UpdateNoteRequest struct {
	NotebookID *int64 `json:"notebook_id,omitempty"`
	Title      string `json:"title"`
	Content    string `json:"content"`
	IsPinned   *bool  `json:"is_pinned,omitempty"`
}

// NoteSummary 笔记列表项（不含全文，只有摘要）
type NoteSummary struct {
	ID         int64     `json:"id"`
	UserID     int64     `json:"user_id"`
	NotebookID *int64    `json:"notebook_id,omitempty"`
	Title      string    `json:"title"`
	Summary    string    `json:"summary"`
	IsPinned   bool      `json:"is_pinned"`
	CreatedAt  time.Time `json:"created_at"`
	UpdatedAt  time.Time `json:"updated_at"`
}

// NoteSummaryListResponse 笔记列表响应
type NoteSummaryListResponse struct {
	Notes    []NoteSummary `json:"notes"`
	Total    int           `json:"total"`
	Page     int           `json:"page"`
	PageSize int           `json:"page_size"`
}

// CreateNotebookRequest 创建笔记本请求
type CreateNotebookRequest struct {
	Name string `json:"name"`
}

// UpdateNotebookRequest 更新笔记本请求
type UpdateNotebookRequest struct {
	Name      string `json:"name"`
	SortOrder *int   `json:"sort_order,omitempty"`
}
