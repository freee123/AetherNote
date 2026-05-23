package main

import (
	"fmt"
	"log"
	"net/http"
	"os"
	"path/filepath"

	"notebook/backend/internal/handler"
	"notebook/backend/internal/middleware"
	"notebook/backend/internal/store"

	"gopkg.in/yaml.v3"
)

// Config 应用配置
type Config struct {
	Server struct {
		Port int    `yaml:"port"`
		Host string `yaml:"host"`
	} `yaml:"server"`
	Database struct {
		Path string `yaml:"path"`
	} `yaml:"database"`
	Upload struct {
		Path      string `yaml:"path"`
		MaxSizeMB int    `yaml:"max_size_mb"`
	} `yaml:"upload"`
	JWT struct {
		AccessSecret    string `yaml:"access_secret"`
		RefreshSecret   string `yaml:"refresh_secret"`
		AccessTTLHours  int    `yaml:"access_ttl_hours"`
		RefreshTTLHours int    `yaml:"refresh_ttl_hours"`
	} `yaml:"jwt"`
	DefaultUser struct {
		Username string `yaml:"username"`
		Password string `yaml:"password"`
	} `yaml:"default_user"`
}

func main() {
	// 加载配置
	cfg, err := loadConfig("config.yaml")
	if err != nil {
		log.Fatalf("加载配置失败: %v", err)
	}

	// 确保上传目录存在
	if err := os.MkdirAll(cfg.Upload.Path, 0755); err != nil {
		log.Fatalf("创建上传目录失败: %v", err)
	}

	// 初始化数据库
	dbStore, err := store.New(cfg.Database.Path, cfg.DefaultUser.Username, cfg.DefaultUser.Password)
	if err != nil {
		log.Fatalf("初始化数据库失败: %v", err)
	}
	defer dbStore.Close()
	log.Println("数据库初始化完成")

	// JWT 配置
	jwtCfg := &middleware.JWTConfig{
		AccessSecret:    cfg.JWT.AccessSecret,
		RefreshSecret:   cfg.JWT.RefreshSecret,
		AccessTTLHours:  cfg.JWT.AccessTTLHours,
		RefreshTTLHours: cfg.JWT.RefreshTTLHours,
	}

	// Handler 初始化
	authH := &handler.AuthHandler{Store: dbStore, JWT: jwtCfg}
	noteH := &handler.NoteHandler{Store: dbStore}
	imageH := &handler.ImageHandler{
		Store:      dbStore,
		UploadPath: cfg.Upload.Path,
		MaxSizeMB:  cfg.Upload.MaxSizeMB,
	}

	// 创建路由器
	mux := http.NewServeMux()

	// 公开路由（不需要鉴权）
	mux.HandleFunc("POST /api/v1/auth/login", authH.Login)
	mux.HandleFunc("POST /api/v1/auth/refresh", authH.Refresh)

	// 静态文件服务：提供上传的图片
	uploadFS := http.FileServer(http.Dir(cfg.Upload.Path))
	mux.Handle("GET /uploads/", http.StripPrefix("/uploads/", uploadFS))

	// 需要鉴权的路由
	auth := middleware.Auth(jwtCfg)

	// 笔记
	mux.Handle("GET /api/v1/notes", auth(http.HandlerFunc(noteH.List)))
	mux.Handle("POST /api/v1/notes", auth(http.HandlerFunc(noteH.Create)))
	mux.Handle("GET /api/v1/notes/{id}", auth(http.HandlerFunc(noteH.Get)))
	mux.Handle("PUT /api/v1/notes/{id}", auth(http.HandlerFunc(noteH.Update)))
	mux.Handle("DELETE /api/v1/notes/{id}", auth(http.HandlerFunc(noteH.Delete)))

	// 笔记本
	mux.Handle("GET /api/v1/notebooks", auth(http.HandlerFunc(noteH.ListNotebooks)))
	mux.Handle("POST /api/v1/notebooks", auth(http.HandlerFunc(noteH.CreateNotebook)))
	mux.Handle("PUT /api/v1/notebooks/{id}", auth(http.HandlerFunc(noteH.UpdateNotebook)))
	mux.Handle("DELETE /api/v1/notebooks/{id}", auth(http.HandlerFunc(noteH.DeleteNotebook)))

	// 图片
	mux.Handle("POST /api/v1/images/upload", auth(http.HandlerFunc(imageH.Upload)))
	mux.Handle("DELETE /api/v1/images/{id}", auth(http.HandlerFunc(imageH.Delete)))

	// 健康检查
	mux.HandleFunc("GET /api/health", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Write([]byte(`{"status":"ok"}`))
	})

	// 静态文件 & 页面
	staticFS := http.FileServer(http.Dir("./static"))
	mux.Handle("GET /static/", http.StripPrefix("/static/", staticFS))

	// 页面路由
	mux.HandleFunc("GET /login", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFile(w, r, "./static/login.html")
	})
	mux.HandleFunc("GET /editor", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFile(w, r, "./static/editor.html")
	})
	mux.HandleFunc("GET /", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		http.ServeFile(w, r, "./static/index.html")
	})

	// 启动服务
	addr := fmt.Sprintf("%s:%d", cfg.Server.Host, cfg.Server.Port)
	log.Printf("笔记后端服务启动于 http://%s", addr)
	if err := http.ListenAndServe(addr, mux); err != nil {
		log.Fatalf("服务启动失败: %v", err)
	}
}

func loadConfig(path string) (*Config, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("读取配置文件 %s 失败: %w", path, err)
	}
	var cfg Config
	if err := yaml.Unmarshal(data, &cfg); err != nil {
		return nil, fmt.Errorf("解析配置文件失败: %w", err)
	}

	// 默认值
	if cfg.Server.Port == 0 {
		cfg.Server.Port = 8080
	}
	if cfg.Server.Host == "" {
		cfg.Server.Host = "0.0.0.0"
	}
	if cfg.Upload.Path == "" {
		cfg.Upload.Path = "./uploads"
	}
	if cfg.Upload.MaxSizeMB == 0 {
		cfg.Upload.MaxSizeMB = 10
	}
	if cfg.Database.Path == "" {
		cfg.Database.Path = "./data.db"
	}

	// 转为绝对路径
	cfg.Upload.Path, _ = filepath.Abs(cfg.Upload.Path)
	cfg.Database.Path, _ = filepath.Abs(cfg.Database.Path)

	return &cfg, nil
}
