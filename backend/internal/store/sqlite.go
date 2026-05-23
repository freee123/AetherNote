package store

import (
	"database/sql"
	"time"

	"notebook/backend/internal/model"

	_ "github.com/mattn/go-sqlite3"
	"golang.org/x/crypto/bcrypt"
)

// Store 数据库操作封装
type Store struct {
	db *sql.DB
}

// New 初始化数据库连接、建表、写入默认用户
func New(dbPath, defaultUsername, defaultPassword string) (*Store, error) {
	db, err := sql.Open("sqlite3", dbPath+"?_journal_mode=WAL&_busy_timeout=5000&_foreign_keys=on")
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1)
	db.SetMaxIdleConns(1)
	db.SetConnMaxLifetime(time.Hour)

	if err := migrate(db); err != nil {
		return nil, err
	}

	s := &Store{db: db}
	if err := s.seedDefaultUser(defaultUsername, defaultPassword); err != nil {
		return nil, err
	}
	return s, nil
}

// Close 关闭数据库
func (s *Store) Close() error {
	return s.db.Close()
}

// ---- 建表 ----

func migrate(db *sql.DB) error {
	schema := `
	CREATE TABLE IF NOT EXISTS users (
		id         INTEGER PRIMARY KEY AUTOINCREMENT,
		username   TEXT    NOT NULL UNIQUE,
		password   TEXT    NOT NULL,
		created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE TABLE IF NOT EXISTS notebooks (
		id         INTEGER PRIMARY KEY AUTOINCREMENT,
		user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
		name       TEXT    NOT NULL,
		sort_order INTEGER NOT NULL DEFAULT 0
	);
	CREATE TABLE IF NOT EXISTS notes (
		id          INTEGER PRIMARY KEY AUTOINCREMENT,
		user_id     INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
		notebook_id INTEGER REFERENCES notebooks(id) ON DELETE SET NULL,
		title       TEXT    NOT NULL DEFAULT '',
		content     TEXT    NOT NULL DEFAULT '',
		is_pinned   INTEGER NOT NULL DEFAULT 0,
		created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
		updated_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE INDEX IF NOT EXISTS idx_notes_user_id ON notes(user_id);
	CREATE INDEX IF NOT EXISTS idx_notes_notebook_id ON notes(notebook_id);
	CREATE INDEX IF NOT EXISTS idx_notes_updated_at ON notes(updated_at DESC);
	CREATE TABLE IF NOT EXISTS images (
		id         INTEGER PRIMARY KEY AUTOINCREMENT,
		user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
		note_id    INTEGER REFERENCES notes(id) ON DELETE SET NULL,
		filename   TEXT    NOT NULL,
		file_path  TEXT    NOT NULL,
		file_size  INTEGER NOT NULL DEFAULT 0,
		created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE INDEX IF NOT EXISTS idx_images_note_id ON images(note_id);
	`
	_, err := db.Exec(schema)
	return err
}

// seedDefaultUser 首次运行时创建默认用户
func (s *Store) seedDefaultUser(username, password string) error {
	var count int
	if err := s.db.QueryRow("SELECT COUNT(*) FROM users").Scan(&count); err != nil {
		return err
	}
	if count > 0 {
		return nil
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		return err
	}
	_, err = s.db.Exec("INSERT INTO users (username, password) VALUES (?, ?)", username, string(hash))
	return err
}

// ---- 用户操作 ----

// GetUserByUsername 按用户名查询用户
func (s *Store) GetUserByUsername(username string) (*model.User, error) {
	u := &model.User{}
	err := s.db.QueryRow("SELECT id, username, password, created_at FROM users WHERE username = ?", username).
		Scan(&u.ID, &u.Username, &u.Password, &u.CreatedAt)
	if err != nil {
		return nil, err
	}
	return u, nil
}

// GetUserByID 按ID查询用户
func (s *Store) GetUserByID(id int64) (*model.User, error) {
	u := &model.User{}
	err := s.db.QueryRow("SELECT id, username, password, created_at FROM users WHERE id = ?", id).
		Scan(&u.ID, &u.Username, &u.Password, &u.CreatedAt)
	if err != nil {
		return nil, err
	}
	return u, nil
}

// ---- 笔记操作 ----

// CreateNote 创建笔记
func (s *Store) CreateNote(n *model.Note) error {
	result, err := s.db.Exec(
		"INSERT INTO notes (user_id, notebook_id, title, content, is_pinned) VALUES (?, ?, ?, ?, ?)",
		n.UserID, n.NotebookID, n.Title, n.Content, boolToInt(n.IsPinned),
	)
	if err != nil {
		return err
	}
	n.ID, _ = result.LastInsertId()
	return nil
}

// GetNote 获取单条笔记
func (s *Store) GetNote(id, userID int64) (*model.Note, error) {
	n := &model.Note{}
	err := s.db.QueryRow(
		"SELECT id, user_id, notebook_id, title, content, is_pinned, created_at, updated_at FROM notes WHERE id = ? AND user_id = ?",
		id, userID,
	).Scan(&n.ID, &n.UserID, &n.NotebookID, &n.Title, &n.Content, &n.IsPinned, &n.CreatedAt, &n.UpdatedAt)
	if err != nil {
		return nil, err
	}
	return n, nil
}

// ListNotes 笔记列表（支持分页、搜索、笔记本筛选、置顶排序，只返回摘要不含全文）
func (s *Store) ListNotes(userID int64, notebookID *int64, search string, page, pageSize int) ([]model.NoteSummary, int, error) {
	args := []interface{}{userID}
	whereExtra := ""
	if notebookID != nil {
		whereExtra += " AND notebook_id = ?"
		args = append(args, *notebookID)
	}
	if search != "" {
		whereExtra += " AND (title LIKE ? OR content LIKE ?)"
		kw := "%" + search + "%"
		args = append(args, kw, kw)
	}

	// count
	var total int
	countSQL := "SELECT COUNT(*) FROM notes WHERE user_id = ?" + whereExtra
	if err := s.db.QueryRow(countSQL, args...).Scan(&total); err != nil {
		return nil, 0, err
	}

	// list: 用 substr 截取前 200 字符作为摘要
	offset := (page - 1) * pageSize
	listSQL := "SELECT id, user_id, notebook_id, title, substr(coalesce(content,''),1,200) AS summary, is_pinned, created_at, updated_at FROM notes WHERE user_id = ?" +
		whereExtra + " ORDER BY is_pinned DESC, updated_at DESC LIMIT ? OFFSET ?"
	listArgs := append(args, pageSize, offset)
	rows, err := s.db.Query(listSQL, listArgs...)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()

	var notes []model.NoteSummary
	for rows.Next() {
		var n model.NoteSummary
		if err := rows.Scan(&n.ID, &n.UserID, &n.NotebookID, &n.Title, &n.Summary, &n.IsPinned, &n.CreatedAt, &n.UpdatedAt); err != nil {
			return nil, 0, err
		}
		notes = append(notes, n)
	}
	if notes == nil {
		notes = []model.NoteSummary{}
	}
	return notes, total, nil
}

// UpdateNote 更新笔记，同时更新 updated_at
func (s *Store) UpdateNote(n *model.Note) error {
	_, err := s.db.Exec(
		"UPDATE notes SET notebook_id=?, title=?, content=?, is_pinned=?, updated_at=CURRENT_TIMESTAMP WHERE id=? AND user_id=?",
		n.NotebookID, n.Title, n.Content, boolToInt(n.IsPinned), n.ID, n.UserID,
	)
	return err
}

// DeleteNote 删除笔记
func (s *Store) DeleteNote(id, userID int64) error {
	_, err := s.db.Exec("DELETE FROM notes WHERE id=? AND user_id=?", id, userID)
	return err
}

// ---- 笔记本操作 ----

// CreateNotebook 创建笔记本
func (s *Store) CreateNotebook(nb *model.Notebook) error {
	result, err := s.db.Exec("INSERT INTO notebooks (user_id, name, sort_order) VALUES (?, ?, ?)", nb.UserID, nb.Name, nb.SortOrder)
	if err != nil {
		return err
	}
	nb.ID, _ = result.LastInsertId()
	return nil
}

// ListNotebooks 笔记本列表
func (s *Store) ListNotebooks(userID int64) ([]model.Notebook, error) {
	rows, err := s.db.Query("SELECT id, user_id, name, sort_order FROM notebooks WHERE user_id=? ORDER BY sort_order", userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var list []model.Notebook
	for rows.Next() {
		var nb model.Notebook
		if err := rows.Scan(&nb.ID, &nb.UserID, &nb.Name, &nb.SortOrder); err != nil {
			return nil, err
		}
		list = append(list, nb)
	}
	if list == nil {
		list = []model.Notebook{}
	}
	return list, nil
}

// UpdateNotebook 更新笔记本
func (s *Store) UpdateNotebook(nb *model.Notebook) error {
	_, err := s.db.Exec("UPDATE notebooks SET name=?, sort_order=? WHERE id=? AND user_id=?", nb.Name, nb.SortOrder, nb.ID, nb.UserID)
	return err
}

// DeleteNotebook 删除笔记本（关联笔记的 notebook_id 会被置为 NULL）
func (s *Store) DeleteNotebook(id, userID int64) error {
	_, err := s.db.Exec("DELETE FROM notebooks WHERE id=? AND user_id=?", id, userID)
	return err
}

// ---- 图片操作 ----

// CreateImage 创建图片记录
func (s *Store) CreateImage(img *model.Image) error {
	result, err := s.db.Exec(
		"INSERT INTO images (user_id, note_id, filename, file_path, file_size) VALUES (?,?,?,?,?)",
		img.UserID, img.NoteID, img.Filename, img.FilePath, img.FileSize,
	)
	if err != nil {
		return err
	}
	img.ID, _ = result.LastInsertId()
	return nil
}

// GetImage 获取单条图片记录
func (s *Store) GetImage(id, userID int64) (*model.Image, error) {
	img := &model.Image{}
	err := s.db.QueryRow(
		"SELECT id, user_id, note_id, filename, file_path, file_size, created_at FROM images WHERE id=? AND user_id=?",
		id, userID,
	).Scan(&img.ID, &img.UserID, &img.NoteID, &img.Filename, &img.FilePath, &img.FileSize, &img.CreatedAt)
	if err != nil {
		return nil, err
	}
	return img, nil
}

// DeleteImage 删除图片记录
func (s *Store) DeleteImage(id, userID int64) error {
	_, err := s.db.Exec("DELETE FROM images WHERE id=? AND user_id=?", id, userID)
	return err
}

// ---- 辅助 ----

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}
