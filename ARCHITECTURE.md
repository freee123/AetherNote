# 笔记项目架构

## 需求
- 记录笔记（CRUD），支持 Markdown，可插入图片
- PC 端编辑，Android 手机端查看
- 部署到公网（樱花映射/Tailscale），需要登录鉴权
- 前端用 Flutter（一套代码出 PC + Android）

## 技术栈

| 层 | 技术 | 原因 |
|---|---|---|
| 后端语言 | Go | 编译单 exe，部署简单，高性能 |
| 路由 | Go 标准库 net/http（1.22+） | 支持路径参数，零依赖 |
| 后端数据库 | SQLite | 单文件，零部署，主存储 |
| 客户端缓存 | SQLite (sqflite) | Flutter 本地离线缓存 |
| 鉴权 | JWT (Access + Refresh Token) | 无状态，适合移动端 HTTP 调用 |
| 密码存储 | bcrypt | 安全哈希 |
| 图片存储 | 服务器本地 `./uploads/` 目录 | 一个人用不需要对象存储 |
| 图片上传 | multipart/form-data | 标准 HTTP 上传 |
| 前端框架 | Flutter | 一套代码编译 PC + Android |
| HTTP 客户端 | dio (Flutter) | 功能全面 |

## 数据库表（SQLite）

```sql
users (id, username, password, created_at)
notebooks (id, user_id, name, sort_order)
notes (id, user_id, notebook_id, title, content, is_pinned, created_at, updated_at)
images (id, user_id, note_id, filename, file_path, file_size, created_at)
```

## API 设计

所有需要鉴权的接口需携带 Header：`Authorization: Bearer <access_token>`

### 认证

| 接口 | 说明 | 鉴权 |
|---|---|---|
| `POST /api/v1/auth/login` | 登录，返回 access_token + refresh_token | 否 |
| `POST /api/v1/auth/refresh` | 用 refresh_token 换新的 access_token | 否 |

**登录请求：**
```json
{"username": "admin", "password": "admin123"}
```

**登录响应：**
```json
{
  "access_token": "eyJ...",
  "refresh_token": "eyJ...",
  "user": {"id": 1, "username": "admin"}
}
```

**刷新令牌请求：**
```json
{"refresh_token": "eyJ..."}
```

---

### 笔记

| 接口 | 说明 | 鉴权 |
|---|---|---|
| `GET /api/v1/notes` | 笔记列表，支持分页/搜索/筛选 | 是 |
| `POST /api/v1/notes` | 创建笔记 | 是 |
| `GET /api/v1/notes/{id}` | 查看笔记详情 | 是 |
| `PUT /api/v1/notes/{id}` | 更新笔记（标题/内容/置顶/笔记本） | 是 |
| `DELETE /api/v1/notes/{id}` | 删除笔记 | 是 |

**`GET /api/v1/notes` 查询参数：**

| 参数 | 类型 | 说明 | 默认值 |
|---|---|---|---|
| `page` | int | 页码 | 1 |
| `page_size` | int | 每页条数（最大 100） | 20 |
| `search` | string | 搜索关键词（匹配标题和内容） | 空 |
| `notebook_id` | int | 按笔记本筛选 | 空（全部） |

**创建笔记请求：**
```json
{"title": "标题", "content": "Markdown 内容", "notebook_id": 1}
```

**创建笔记响应：**
```json
{
  "note": {
    "id": 1,
    "user_id": 1,
    "notebook_id": 1,
    "title": "标题",
    "content": "Markdown 内容",
    "is_pinned": false,
    "created_at": "2026-05-21T05:22:31Z",
    "updated_at": "2026-05-21T05:22:31Z"
  }
}
```

**更新笔记请求（只传要改的字段）：**
```json
{"title": "新标题", "is_pinned": true}
```

---

### 笔记本

| 接口 | 说明 | 鉴权 |
|---|---|---|
| `GET /api/v1/notebooks` | 笔记本列表 | 是 |
| `POST /api/v1/notebooks` | 创建笔记本 | 是 |
| `PUT /api/v1/notebooks/{id}` | 更新笔记本 | 是 |
| `DELETE /api/v1/notebooks/{id}` | 删除笔记本 | 是 |

**创建笔记本请求：**
```json
{"name": "学习笔记"}
```

**笔记本列表响应：**
```json
{"notebooks": [{"id": 1, "user_id": 1, "name": "学习笔记", "sort_order": 0}]}
```

---

### 图片

| 接口 | 说明 | 鉴权 |
|---|---|---|
| `POST /api/v1/images/upload` | 上传图片（multipart，字段名 `image`） | 是 |
| `GET /uploads/{filename}` | 访问图片（静态文件服务） | 否 |
| `DELETE /api/v1/images/{id}` | 删除图片 | 是 |

**上传（curl）：**
```bash
curl -X POST http://localhost:8080/api/v1/images/upload \
  -H "Authorization: Bearer <token>" \
  -F "image=@/path/to/picture.jpg"
```

**上传响应：**
```json
{"id": 1, "url": "/uploads/uuid.jpg", "filename": "picture.jpg", "size": 123456}
```

---

### 其他

| 接口 | 说明 | 鉴权 |
|---|---|---|
| `GET /api/health` | 健康检查 | 否 |

## 项目目录结构

```
notebook/
├── backend/                   # Go 后端
│   ├── main.go
│   ├── go.mod
│   ├── config.yaml
│   ├── internal/
│   │   ├── handler/           # auth.go, note.go, image.go
│   │   ├── model/             # models.go
│   │   ├── store/             # sqlite.go
│   │   └── middleware/        # jwt.go
│   └── uploads/               # 图片存储（运行时生成）
├── frontend/                  # Flutter 前端
│   └── notebook_app/
└── ARCHITECTURE.md
```

## 为什么这样选

| 技术 | 不用的原因 |
|---|---|
| HTML 模板渲染 | Flutter 替代了客户端，后端不再渲染页面 |
| EasyMDE | 浏览器编辑器，Flutter 用原生 widget 替代 |
| Session/Cookie | 移动端更适合 JWT 无状态 token |
| MongoDB | 笔记数据是天然关系型，缺少 JOIN，无事务保证 |
| PostgreSQL/MySQL | 需要额外安装部署，SQLite 对个人项目够用 |
| MinIO/S3 | 图片存本地文件系统即可，一个人用不需要对象存储 |
| React/Vue/Qt | 两套独立客户端维护成本高，Flutter 一套代码跨平台 |

## 登录方案
- 首次启动时从 config.yaml 读取默认用户名密码，bcrypt 哈希后写入 SQLite
- 登录返回 JWT access_token（短期 24h）+ refresh_token（长期 30 天）
- Flutter 客户端存储 token，每次请求携带 `Authorization: Bearer <token>`

## 构建方式

Go 自带构建系统，**不需要 CMake/Makefile**。

```bash
# 下载依赖
go mod tidy

# 编译
go build -o notebook-server.exe .

# 运行
./notebook-server.exe
```

跨平台编译：
```bash
GOOS=linux GOARCH=amd64 go build -o notebook-server .
GOOS=windows GOARCH=amd64 go build -o notebook-server.exe .
```

## 后端代码统计（1139 行）

| 文件 | 行数 | 职责 |
|---|---|---|
| `main.go` | 156 | 入口，加载配置，组装路由 |
| `internal/model/models.go` | 96 | 数据模型 + 请求/响应结构体 |
| `internal/store/sqlite.go` | 305 | SQLite 建表、迁移、全部 CRUD 方法 |
| `internal/middleware/jwt.go` | 122 | JWT 生成/验证 + 鉴权中间件 + JSON 响应辅助 |
| `internal/handler/auth.go` | 104 | 登录 + 刷新令牌 |
| `internal/handler/note.go` | 239 | 笔记 + 笔记本 CRUD |
| `internal/handler/image.go` | 117 | 图片上传/删除 + 静态文件服务 |
- Go 后端编译成单个 .exe，config.yaml + data.db + uploads/ 放同目录
- Flutter 编译 PC：`flutter build windows`，编译 Android：`flutter build apk`
- 后端通过 frp/Tailscale 暴露端口，客户端直连 HTTP API
