package main

import (
	"bufio"
	"database/sql"
	"fmt"
	"os"
	"strings"

	_ "github.com/mattn/go-sqlite3"
	"golang.org/x/crypto/bcrypt"
)

func main() {
	dbPath := "data.db"
	if len(os.Args) > 1 && os.Args[1] != "" {
		dbPath = os.Args[1]
	}

	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		fmt.Printf("打开数据库失败: %v\n", err)
		os.Exit(1)
	}
	defer db.Close()

	scanner := bufio.NewScanner(os.Stdin)
	fmt.Println("AetherNote 用户管理工具")
	fmt.Println("命令: list | add <用户名> <密码> | del <用户名> | exit")
	fmt.Print("> ")

	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" {
			fmt.Print("> ")
			continue
		}
		parts := strings.Fields(line)
		switch parts[0] {
		case "list":
			cmdList(db)
		case "add":
			if len(parts) < 3 {
				fmt.Println("用法: add <用户名> <密码>")
			} else {
				cmdAdd(db, parts[1], parts[2])
			}
		case "del":
			if len(parts) < 2 {
				fmt.Println("用法: del <用户名>")
			} else {
				cmdDel(db, parts[1])
			}
		case "exit":
			return
		default:
			fmt.Println("未知命令:", parts[0])
		}
		fmt.Print("> ")
	}
}

func cmdList(db *sql.DB) {
	rows, err := db.Query("SELECT id, username, created_at FROM users ORDER BY id")
	if err != nil {
		fmt.Printf("查询失败: %v\n", err)
		return
	}
	defer rows.Close()
	fmt.Println("ID | 用户名 | 创建时间")
	fmt.Println("---|--------|----------")
	for rows.Next() {
		var id int
		var name, created string
		rows.Scan(&id, &name, &created)
		fmt.Printf("%-3d| %-7s| %s\n", id, name, created)
	}
}

func cmdAdd(db *sql.DB, username, password string) {
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		fmt.Printf("生成密码哈希失败: %v\n", err)
		return
	}
	_, err = db.Exec("INSERT INTO users (username, password) VALUES (?, ?)", username, string(hash))
	if err != nil {
		if strings.Contains(err.Error(), "UNIQUE") {
			fmt.Printf("用户 %s 已存在\n", username)
		} else {
			fmt.Printf("添加失败: %v\n", err)
		}
		return
	}
	fmt.Printf("用户 %s 添加成功\n", username)
}

func cmdDel(db *sql.DB, username string) {
	result, err := db.Exec("DELETE FROM users WHERE username = ?", username)
	if err != nil {
		fmt.Printf("删除失败: %v\n", err)
		return
	}
	n, _ := result.RowsAffected()
	if n == 0 {
		fmt.Printf("用户 %s 不存在\n", username)
	} else {
		fmt.Printf("用户 %s 已删除\n", username)
	}
}
