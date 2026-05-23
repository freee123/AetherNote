import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'services/api.dart';
import 'services/cache.dart';
import 'models/note.dart';
import 'pages/login_page.dart';
import 'pages/note_list_page.dart';
import 'pages/note_edit_page.dart';

final _storage = FlutterSecureStorage();
final apiService = ApiService(storage: _storage);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initImageCache();
  runApp(const NotebookApp());
}

class NotebookApp extends StatelessWidget {
  const NotebookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '笔记本',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: const AppBoot(),
      routes: {
        '/login': (_) => LoginPage(api: apiService),
        '/notes': (_) => NoteListPage(api: apiService),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/edit') {
          return MaterialPageRoute(
            builder: (_) => NoteEditPage(api: apiService, note: settings.arguments as Note?),
          );
        }
        return null;
      },
    );
  }
}

// 启动引导：检查是否有已保存的 token
class AppBoot extends StatefulWidget {
  const AppBoot({super.key});

  @override
  State<AppBoot> createState() => _AppBootState();
}

class _AppBootState extends State<AppBoot> {
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await apiService.loadTokens();
    if (!mounted) return;
    final hasToken = apiService.accessToken != null;
    Navigator.of(context).pushReplacementNamed(hasToken ? '/notes' : '/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.book, size: 72, color: Colors.teal),
          const SizedBox(height: 16),
          const Text('笔记本', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          const CircularProgressIndicator(),
        ]),
      ),
    );
  }
}
