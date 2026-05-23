import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config.dart';
import '../models/note.dart';
import '../models/notebook.dart';

class ApiService {
  late final Dio _dio;
  final FlutterSecureStorage _storage;
  String? _accessToken;

  ApiService({required FlutterSecureStorage storage}) : _storage = storage {
    _dio = Dio(BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
    ));
    _dio.interceptors.add(_AuthInterceptor(this));
  }

  bool _isRefreshing = false;

  // ---- token 管理 ----

  Future<void> loadTokens() async {
    _accessToken = await _storage.read(key: 'access_token');
  }

  Future<void> _saveTokens(String access, String refresh) async {
    _accessToken = access;
    await _storage.write(key: 'access_token', value: access);
    await _storage.write(key: 'refresh_token', value: refresh);
  }

  Future<void> clearTokens() async {
    _accessToken = null;
    await _storage.deleteAll();
  }

  String? get accessToken => _accessToken;

  // ---- 认证 ----

  Future<Map<String, dynamic>> login(String username, String password) async {
    final resp = await _dio.post('/api/v1/auth/login', data: {
      'username': username,
      'password': password,
    });
    final data = resp.data as Map<String, dynamic>;
    await _saveTokens(data['access_token'] as String, data['refresh_token'] as String);
    return data;
  }

  Future<void> _refreshToken() async {
    final refresh = await _storage.read(key: 'refresh_token');
    if (refresh == null) throw Exception('无刷新令牌');
    final resp = await _dio.post('/api/v1/auth/refresh', data: {
      'refresh_token': refresh,
    });
    final data = resp.data as Map<String, dynamic>;
    await _saveTokens(data['access_token'] as String, data['refresh_token'] as String);
  }

  // ---- 笔记 ----

  Future<NoteListData> listNotes({int page = 1, int pageSize = 20, String? search, int? notebookId}) async {
    final params = <String, dynamic>{'page': page, 'page_size': pageSize};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (notebookId != null) params['notebook_id'] = notebookId;
    final resp = await _dio.get('/api/v1/notes', queryParameters: params);
    return NoteListData.fromJson(resp.data as Map<String, dynamic>);
  }

  Future<Note> getNote(int id) async {
    final resp = await _dio.get('/api/v1/notes/$id');
    return Note.fromJson((resp.data as Map<String, dynamic>)['note'] as Map<String, dynamic>);
  }

  Future<Note> createNote({required String title, required String content, int? notebookId}) async {
    final body = <String, dynamic>{'title': title, 'content': content};
    if (notebookId != null) body['notebook_id'] = notebookId;
    final resp = await _dio.post('/api/v1/notes', data: body);
    return Note.fromJson((resp.data as Map<String, dynamic>)['note'] as Map<String, dynamic>);
  }

  Future<Note> updateNote(int id, {String? title, String? content, bool? isPinned, int? notebookId}) async {
    final body = <String, dynamic>{};
    if (title != null) body['title'] = title;
    if (content != null) body['content'] = content;
    if (isPinned != null) body['is_pinned'] = isPinned;
    body['notebook_id'] = notebookId;
    final resp = await _dio.put('/api/v1/notes/$id', data: body);
    return Note.fromJson((resp.data as Map<String, dynamic>)['note'] as Map<String, dynamic>);
  }

  Future<void> deleteNote(int id) async {
    await _dio.delete('/api/v1/notes/$id');
  }

  // ---- 笔记本 ----

  Future<List<Notebook>> listNotebooks() async {
    final resp = await _dio.get('/api/v1/notebooks');
    final list = (resp.data as Map<String, dynamic>)['notebooks'] as List<dynamic>? ?? [];
    return list.map((e) => Notebook.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Notebook> createNotebook(String name) async {
    final resp = await _dio.post('/api/v1/notebooks', data: {'name': name});
    return Notebook.fromJson((resp.data as Map<String, dynamic>)['notebook'] as Map<String, dynamic>);
  }

  Future<void> deleteNotebook(int id) async {
    await _dio.delete('/api/v1/notebooks/$id');
  }

  // ---- 图片 ----

  Future<Map<String, dynamic>> uploadImage(String filePath, String fileName) async {
    final formData = FormData.fromMap({
      'image': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    final resp = await _dio.post('/api/v1/images/upload', data: formData);
    return resp.data as Map<String, dynamic>;
  }
}

// ---- Dio 鉴权拦截器 ----

class _AuthInterceptor extends Interceptor {
  final ApiService api;

  _AuthInterceptor(this.api);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (api._accessToken != null && !options.path.contains('/auth/')) {
      options.headers['Authorization'] = 'Bearer ${api._accessToken}';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401 && !api._isRefreshing) {
      try {
        api._isRefreshing = true;
        await api._refreshToken();
        api._isRefreshing = false;

        final opts = err.requestOptions;
        opts.headers['Authorization'] = 'Bearer ${api._accessToken}';
        final retryResp = await api._dio.fetch(opts);
        handler.resolve(retryResp);
        return;
      } catch (_) {
        api._isRefreshing = false;
        await api.clearTokens();
      }
    }
    handler.next(err);
  }
}
