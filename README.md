# AetherNote

跨端 Markdown 笔记应用，支持 PC / Android / Web。

- PC 端：浏览器打开即用，CodeMirror 6 编辑器 + highlight.js 语法高亮
- Android 端：浏览器访问或 Flutter 客户端
- Web 端：Go 后端提供完整 Web 界面

## 技术栈

| 层 | 技术 |
|---|---|
| 后端 | Go + SQLite + JWT |
| Web 前端 | 纯 HTML/CSS/JS（CodeMirror + highlight.js） |
| Flutter 客户端 | Flutter（PC + Android） |

## 功能

- Markdown 编辑（CodeMirror 6，深色/浅色主题）
- 预览（编辑 / 分屏 / 全预览 三模式）
- 代码块语法高亮（highlight.js，180+ 语言）
- 图片上传（Ctrl+V 粘贴、工具栏上传）
- 目录（# ## ### 标题自动提取，点击跳转）
- 笔记本分类、搜索、分页
- JWT 登录鉴权

## 快速启动

### 后端 + Web 前端

```bash
cd backend
go build -o notebook-server.exe .
./notebook-server.exe
```

浏览器打开 `http://localhost:8080`

默认账号：`admin` / `admin123`

### Flutter 客户端（开发中，不推荐）

Flutter 客户端目前处于早期阶段，功能不完善。**日常使用请用上面的 Web 端。**

```bash
cd frontend/notebook_app

# PC
flutter run -d windows

# Android
flutter run -d android
```

Flutter 客户端连接地址在 `lib/config.dart` 中配置。

## 项目结构

```
notebook/
├── backend/                   # Go 后端 + Web 前端
│   ├── main.go                # 入口，路由
│   ├── config.yaml            # 配置文件
│   ├── internal/
│   │   ├── handler/           # API 处理器（auth, note, image）
│   │   ├── model/             # 数据模型
│   │   ├── store/             # SQLite 数据库层
│   │   └── middleware/        # JWT 鉴权中间件
│   └── static/                # Web 前端（HTML/CSS/JS）
│       ├── index.html         # 笔记列表
│       ├── login.html         # 登录页
│       ├── editor.html        # 编辑器
│       ├── css/
│       └── js/
├── frontend/notebook_app/     # Flutter 客户端
└── README.md
```

## API 接口

详见 [ARCHITECTURE.md](ARCHITECTURE.md)

## 配置

编辑 `backend/config.yaml`：

```yaml
server:
  port: 8080
jwt:
  access_secret: "你的密钥"
  refresh_secret: "你的刷新密钥"
default_user:
  username: "admin"
  password: "你的密码"
```

## 用户管理

使用命令行工具 `usermgr` 管理用户（本地操作，不暴露网络接口）：

```bash
cd backend
go build -o usermgr.exe ./cmd/usermgr/
.\usermgr.exe

# 交互式命令
> list                 # 查看所有用户
> add alice password   # 添加用户
> del alice            # 删除用户
> exit                 # 退出
```

密码使用 bcrypt 哈希存储，工具本地直连 SQLite 文件操作。
```
