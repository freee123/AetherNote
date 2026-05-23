import 'dart:io';

class AppConfig {
  // 后端地址：桌面端用 localhost，Android 模拟器用 10.0.2.2
  static String get defaultBaseUrl {
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://localhost:8080';
  }

  // 可在这里改成实际服务器地址
  static String baseUrl = defaultBaseUrl;
}
