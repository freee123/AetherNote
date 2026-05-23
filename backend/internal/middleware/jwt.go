package middleware

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

type contextKey string

const UserIDKey contextKey = "user_id"

// JWTConfig JWT 鉴权配置
type JWTConfig struct {
	AccessSecret    string
	RefreshSecret   string
	AccessTTLHours  int
	RefreshTTLHours int
}

// GenerateAccessToken 生成短期访问令牌
func (c *JWTConfig) GenerateAccessToken(userID int64) (string, error) {
	claims := jwt.MapClaims{
		"user_id": userID,
		"exp":     time.Now().Add(time.Duration(c.AccessTTLHours) * time.Hour).Unix(),
		"iat":     time.Now().Unix(),
		"type":    "access",
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	return token.SignedString([]byte(c.AccessSecret))
}

// GenerateRefreshToken 生成长期刷新令牌
func (c *JWTConfig) GenerateRefreshToken(userID int64) (string, error) {
	claims := jwt.MapClaims{
		"user_id": userID,
		"exp":     time.Now().Add(time.Duration(c.RefreshTTLHours) * time.Hour).Unix(),
		"iat":     time.Now().Unix(),
		"type":    "refresh",
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	return token.SignedString([]byte(c.RefreshSecret))
}

// ValidateAccessToken 验证访问令牌，返回 userID
func (c *JWTConfig) ValidateAccessToken(tokenStr string) (int64, error) {
	return c.validateToken(tokenStr, c.AccessSecret, "access")
}

// ValidateRefreshToken 验证刷新令牌，返回 userID
func (c *JWTConfig) ValidateRefreshToken(tokenStr string) (int64, error) {
	return c.validateToken(tokenStr, c.RefreshSecret, "refresh")
}

func (c *JWTConfig) validateToken(tokenStr, secret, expectedType string) (int64, error) {
	token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
		if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, jwt.ErrSignatureInvalid
		}
		return []byte(secret), nil
	})
	if err != nil || !token.Valid {
		return 0, err
	}
	claims, ok := token.Claims.(jwt.MapClaims)
	if !ok {
		return 0, jwt.ErrTokenInvalidClaims
	}
	if claims["type"] != expectedType {
		return 0, jwt.ErrTokenInvalidClaims
	}
	userIDFloat, ok := claims["user_id"].(float64)
	if !ok {
		return 0, jwt.ErrTokenInvalidClaims
	}
	return int64(userIDFloat), nil
}

// Auth 鉴权中间件，返回包裹后的 handler
func Auth(jc *JWTConfig) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			authHeader := r.Header.Get("Authorization")
			if authHeader == "" || !strings.HasPrefix(authHeader, "Bearer ") {
				WriteError(w, http.StatusUnauthorized, "缺少认证令牌")
				return
			}
			tokenStr := strings.TrimPrefix(authHeader, "Bearer ")
			userID, err := jc.ValidateAccessToken(tokenStr)
			if err != nil {
				WriteError(w, http.StatusUnauthorized, "令牌无效或已过期")
				return
			}
			ctx := context.WithValue(r.Context(), UserIDKey, userID)
			next.ServeHTTP(w, r.WithContext(ctx))
		})
	}
}

// GetUserID 从请求上下文中获取当前用户 ID
func GetUserID(r *http.Request) int64 {
	id, _ := r.Context().Value(UserIDKey).(int64)
	return id
}

// ---- 供 handler 使用的 JSON 辅助函数 ----

// WriteJSON 写 JSON 响应
func WriteJSON(w http.ResponseWriter, status int, data interface{}) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(data)
}

// WriteError 写 JSON 错误响应
func WriteError(w http.ResponseWriter, status int, msg string) {
	WriteJSON(w, status, map[string]string{"error": msg})
}
