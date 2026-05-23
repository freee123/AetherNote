// API client
const API = {
  base: '',
  token: localStorage.getItem('token') || '',

  setToken(t) { this.token = t; localStorage.setItem('token', t); },
  clearToken() { this.token = ''; localStorage.removeItem('token'); },
  isAuth() { return !!this.token; },

  headers() {
    const h = {'Content-Type': 'application/json'};
    if (this.token) h['Authorization'] = 'Bearer ' + this.token;
    return h;
  },

  async get(path) {
    const r = await fetch(this.base + path, {headers: this.headers()});
    if (r.status === 401) { this.clearToken(); location.href = '/login'; return null; }
    return r.json();
  },

  async post(path, body) {
    const r = await fetch(this.base + path, {method: 'POST', headers: this.headers(), body: JSON.stringify(body)});
    if (r.status === 401) { this.clearToken(); location.href = '/login'; return null; }
    return r.json();
  },

  async put(path, body) {
    const r = await fetch(this.base + path, {method: 'PUT', headers: this.headers(), body: JSON.stringify(body)});
    if (r.status === 401) { this.clearToken(); location.href = '/login'; return null; }
    return r.json();
  },

  async del(path) {
    const r = await fetch(this.base + path, {method: 'DELETE', headers: this.headers()});
    if (r.status === 401) { this.clearToken(); location.href = '/login'; return null; }
    return r.status === 204 ? {} : r.json();
  },

  async upload(file) {
    const form = new FormData();
    form.append('image', file);
    const h = {};
    if (this.token) h['Authorization'] = 'Bearer ' + this.token;
    const r = await fetch(this.base + '/api/v1/images/upload', {method: 'POST', headers: h, body: form});
    return r.json();
  }
};
