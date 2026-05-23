package handler

import (
	"encoding/json"
	"net/http"

	"notebook/backend/internal/middleware"
	"notebook/backend/internal/model"
	"notebook/backend/internal/store"

	"golang.org/x/crypto/bcrypt"
)

// AuthHandler 认证相关 handler
type AuthHandler struct {
	Store  *store.Store
	JWT    *middleware.JWTConfig
}

// Login POST /api/v1/auth/login
func (h *AuthHandler) Login(w http.ResponseWriter, r *http.Request) {
	var req model.LoginRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "请求格式错误")
		return
	}
	if req.Username == "" || req.Password == "" {
		middleware.WriteError(w, http.StatusBadRequest, "用户名和密码不能为空")
		return
	}

	user, err := h.Store.GetUserByUsername(req.Username)
	if err != nil {
		middleware.WriteError(w, http.StatusUnauthorized, "用户名或密码错误")
		return
	}
	if err := bcrypt.CompareHashAndPassword([]byte(user.Password), []byte(req.Password)); err != nil {
		middleware.WriteError(w, http.StatusUnauthorized, "用户名或密码错误")
		return
	}

	accessToken, err := h.JWT.GenerateAccessToken(user.ID)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "生成令牌失败")
		return
	}
	refreshToken, err := h.JWT.GenerateRefreshToken(user.ID)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "生成令牌失败")
		return
	}

	// 返回时不带密码
	middleware.WriteJSON(w, http.StatusOK, model.AuthResponse{
		AccessToken:  accessToken,
		RefreshToken: refreshToken,
		User: model.User{
			ID:       user.ID,
			Username: user.Username,
		},
	})
}

// Refresh POST /api/v1/auth/refresh
func (h *AuthHandler) Refresh(w http.ResponseWriter, r *http.Request) {
	var req model.RefreshRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		middleware.WriteError(w, http.StatusBadRequest, "请求格式错误")
		return
	}

	userID, err := h.JWT.ValidateRefreshToken(req.RefreshToken)
	if err != nil {
		middleware.WriteError(w, http.StatusUnauthorized, "刷新令牌无效或已过期")
		return
	}

	// 确认用户仍然存在
	user, err := h.Store.GetUserByID(userID)
	if err != nil {
		middleware.WriteError(w, http.StatusUnauthorized, "用户不存在")
		return
	}

	accessToken, err := h.JWT.GenerateAccessToken(user.ID)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "生成令牌失败")
		return
	}
	refreshToken, err := h.JWT.GenerateRefreshToken(user.ID)
	if err != nil {
		middleware.WriteError(w, http.StatusInternalServerError, "生成令牌失败")
		return
	}

	middleware.WriteJSON(w, http.StatusOK, model.AuthResponse{
		AccessToken:  accessToken,
		RefreshToken: refreshToken,
		User: model.User{
			ID:       user.ID,
			Username: user.Username,
		},
	})
}
