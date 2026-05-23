import 'dart:convert';
import 'dart:io';
import 'dart:ffi' show nullptr;
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:win32/win32.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:highlight/highlight.dart' as hl;
import 'package:markdown/markdown.dart' as md;
import '../config.dart';
import '../models/note.dart';
import '../models/notebook.dart';
import '../services/api.dart';
import '../services/cache.dart';

class NoteEditPage extends StatefulWidget {
  final ApiService api;
  final Note? note;
  const NoteEditPage({super.key, required this.api, this.note});

  @override
  State<NoteEditPage> createState() => _NoteEditPageState();
}

class _NoteEditPageState extends State<NoteEditPage> {
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;
  final _cmKey = GlobalKey();
  List<Notebook> _notebooks = [];
  int? _selectedNotebookId;
  bool _saving = false;
  bool _showPreview = false;
  late Note? _note;
  bool _syncing = false;

  static const double _lineHeight = 24.0;

  @override
  void initState() {
    super.initState();
    _note = widget.note;
    _titleCtrl = TextEditingController(text: _note?.title ?? '');
    _contentCtrl = TextEditingController(text: _note?.content ?? '');
    _selectedNotebookId = _note?.notebookId;
    _contentCtrl.addListener(_onContentCtrlChange);
    _loadNotebooks();
  }

  void _onContentCtrlChange() {
    if (_syncing) return;
    // 工具栏修改了 contentCtrl → 推送 CodeMirror
    _pushToCM(_contentCtrl.text);
  }

  void _pushToCM(String text) {
    final state = _cmKey.currentState;
    if (state is _CodeMirrorEditorState) {
      state.setContent(text);
    }
  }

  // ---- 目录 ----

  List<_TocItem> _buildToc() {
    final items = <_TocItem>[];
    final lines = _contentCtrl.text.split('\n');
    final headingRe = RegExp(r'^(#{1,6})\s+(.+)$');
    for (int i = 0; i < lines.length; i++) {
      final match = headingRe.firstMatch(lines[i]);
      if (match != null) {
        items.add(_TocItem(
          level: match.group(1)!.length,
          text: match.group(2)!,
          line: i,
        ));
      }
    }
    return items;
  }

  void _showToc() {
    final items = _buildToc();
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有标题，请使用 # 或 ## 或 ### 创建标题'), duration: Duration(seconds: 2)),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Container(
        constraints: const BoxConstraints(maxHeight: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('目录', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final item = items[i];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.only(left: 16 + item.level * 16.0, right: 16),
                    leading: Icon(
                      item.level == 1 ? Icons.article : Icons.arrow_right,
                      size: 18,
                      color: Colors.grey,
                    ),
                    title: Text(item.text, style: TextStyle(
                      fontSize: 14,
                      fontWeight: item.level <= 2 ? FontWeight.w600 : FontWeight.normal,
                    )),
                    onTap: () {
                      Navigator.pop(ctx);
                      _jumpToLine(item.line);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _jumpToLine(int line) {
    // 计算目标行的大概文本偏移量
    final lines = _contentCtrl.text.split('\n');
    int charPos = 0;
    for (int i = 0; i < line && i < lines.length; i++) {
      charPos += lines[i].length + 1; // +1 for \n
    }
    charPos = charPos.clamp(0, _contentCtrl.text.length);
    // TOC 跳转：更新 contentCtrl（CodeMirror 监听后会同步）
  }

  // ---- 原有功能 ----

  Future<void> _loadNotebooks() async {
    try {
      _notebooks = await widget.api.listNotebooks();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _save() async {
    setState(() { _saving = true; });
    try {
      final title = _titleCtrl.text.trim();
      final content = _contentCtrl.text;
      if (_note != null) {
        final updated = await widget.api.updateNote(
          _note!.id, title: title, content: content, notebookId: _selectedNotebookId,
        );
        _note = updated;
      } else {
        _note = await widget.api.createNote(
          title: title, content: content, notebookId: _selectedNotebookId,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('保存成功'), duration: Duration(seconds: 1)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() { _saving = false; });
    }
  }

  Future<void> _uploadImage() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false);
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.path == null) return;

    try {
      final data = await widget.api.uploadImage(file.path!, file.name);
      final url = data['url'] as String? ?? '';
      if (url.isEmpty) return;
      final state = _cmKey.currentState;
      if (state is _CodeMirrorEditorState) {
        state.focusEditor();
        state.evaluateJS("insertText('![]($url)\\n')");
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('上传图片失败: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _insertMarkdown(String before, String after) {
    // 直接通过 CodeMirror 的 JS API 插入 Markdown 语法
    final state = _cmKey.currentState;
    if (state is _CodeMirrorEditorState) {
      state.focusEditor();
      final escapedBefore = before.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', '\\n');
      final escapedAfter = after.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', '\\n');
      state.evaluateJS("wrapSelection('$escapedBefore', '$escapedAfter')");
    }
  }

  @override
  void dispose() {
    _contentCtrl.removeListener(_onContentCtrlChange);
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_note != null ? '编辑笔记' : '新建笔记'),
        actions: [
          IconButton(icon: const Icon(Icons.list), tooltip: '目录', onPressed: _showToc),
          IconButton(icon: const Icon(Icons.image), tooltip: '插入图片', onPressed: _uploadImage),
          IconButton(
            icon: Icon(_showPreview ? Icons.edit : Icons.visibility),
            tooltip: _showPreview ? '编辑' : '预览',
            onPressed: () => setState(() { _showPreview = !_showPreview; }),
          ),
          IconButton(
            icon: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save),
            tooltip: '保存',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(hintText: '笔记标题', border: OutlineInputBorder(), isDense: true),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (_notebooks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  const Text('笔记本：', style: TextStyle(color: Colors.grey)),
                  const SizedBox(width: 8),
                  DropdownButton<int?>(
                    value: _selectedNotebookId,
                    isDense: true,
                    underline: const SizedBox(),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('无')),
                      ..._notebooks.map((nb) => DropdownMenuItem(value: nb.id, child: Text(nb.name))),
                    ],
                    onChanged: (v) => setState(() { _selectedNotebookId = v; }),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ToolBtn(icon: Icons.title, label: '标题', onTap: () => _insertMarkdown('## ', '')),
                  _ToolBtn(icon: Icons.format_bold, label: '加粗', onTap: () => _insertMarkdown('**', '**')),
                  _ToolBtn(icon: Icons.format_italic, label: '斜体', onTap: () => _insertMarkdown('*', '*')),
                  _ToolBtn(icon: Icons.format_list_bulleted, label: '列表', onTap: () => _insertMarkdown('- ', '')),
                  _ToolBtn(icon: Icons.format_list_numbered, label: '编号', onTap: () => _insertMarkdown('1. ', '')),
                  _ToolBtn(icon: Icons.code, label: '代码', onTap: () => _insertMarkdown('`', '`')),
                  _ToolBtn(icon: Icons.link, label: '链接', onTap: () => _insertMarkdown('[', '](url)')),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _showPreview
              ? _PreviewWidget(
                  text: _contentCtrl.text,
                  baseUrl: AppConfig.baseUrl,
                )
              : _CodeMirrorEditor(
                  key: _cmKey,
                  contentCtrl: _contentCtrl,
                  api: widget.api,
                ),
          ),
        ],
      ),
    );
  }
}

// ---- 段落分块预览 ----

class _PreviewWidget extends StatelessWidget {
  final String text;
  final String baseUrl;

  const _PreviewWidget({required this.text, required this.baseUrl});

  @override
  Widget build(BuildContext context) {
    final blocks = _splitBlocks(text);
    return ListView.builder(
      itemCount: blocks.length,
      itemBuilder: (context, index) {
        return Markdown(
          key: ValueKey(index),
          data: blocks[index],
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          imageBuilder: (uri, title, alt) {
            if (uri.scheme.isEmpty) {
              uri = Uri.parse('$baseUrl$uri');
            }
            return CachedNetworkImage(
              imageUrl: uri.toString(),
              cacheManager: imageCacheManager,
              placeholder: (_, __) => const SizedBox(
                width: 40, height: 40,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              errorWidget: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.grey),
            );
          },
          // Note: code highlighting via builders currently conflicting with flutter_markdown inline parsing.
          // Using default code block rendering for now.
        );
      },
    );
  }
}

// 按双空行分段，代码块保持完整不拆
List<String> _splitBlocks(String text) {
  final blocks = <String>[];
  final allLines = text.split('\n');
  final buf = StringBuffer();
  bool inCode = false;
  int i = 0;

  while (i < allLines.length) {
    final line = allLines[i];
    final trimmed = line.trimLeft();

    if (trimmed.startsWith('```') && !inCode) {
      if (buf.isNotEmpty) { blocks.add(buf.toString().trim()); buf.clear(); }
      buf.writeln(line);
      inCode = true;
    } else if (trimmed == '```' && inCode) {
      buf.writeln(line);
      inCode = false;
      blocks.add(buf.toString().trim());
      buf.clear();
    } else if (inCode) {
      buf.writeln(line);
    } else if (line.isEmpty) {
      if (buf.isNotEmpty) { blocks.add(buf.toString().trim()); buf.clear(); }
    } else {
      buf.writeln(line);
    }
    i++;
  }

  if (buf.isNotEmpty) { blocks.add(buf.toString().trim()); }
  return blocks.where((b) => b.isNotEmpty).toList();
}

// ---- 代码块高亮 Builder ----

class _CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    // 提取代码文本和语言
    String code = '';
    String? lang;
    for (final child in element.children ?? []) {
      if (child is md.Element && child.tag == 'code') {
        code = (child.children?.firstOrNull as md.Text?)?.text ?? '';
        final cls = child.attributes['class'] ?? '';
        if (cls.startsWith('language-')) {
          lang = cls.substring(9);
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF2D2D2D),
          borderRadius: BorderRadius.circular(6),
          border: const Border(left: BorderSide(color: Color(0xFF4EC9B0), width: 3)),
        ),
        padding: const EdgeInsets.all(14),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: _highlightCode(code, lang),
        ),
      ),
    );
  }
}

Widget _highlightCode(String code, String? language) {
  try {
    final result = hl.highlight.parse(code, language: language ?? 'plaintext');
    final spans = <InlineSpan>[];
    for (final node in result.nodes ?? <hl.Node>[]) {
      _addNode(spans, node);
    }
    if (spans.isEmpty) {
      return Text(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFFD4D4D4)));
    }
    return Text.rich(
      TextSpan(style: const TextStyle(fontFamily: 'monospace', fontSize: 13), children: spans),
    );
  } catch (_) {
    return Text(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Color(0xFFD4D4D4)));
  }
}

void _addNode(List<InlineSpan> spans, hl.Node node) {
  final text = node.value;
  final cls = node.className;
  final children = node.children;

  if (children != null && children.isNotEmpty) {
    final childSpans = <InlineSpan>[];
    for (final c in children) { _addNode(childSpans, c); }
    spans.add(TextSpan(text: text, style: TextStyle(color: _hlColor(cls)), children: childSpans));
  } else if (text != null && text.isNotEmpty) {
    spans.add(TextSpan(text: text, style: TextStyle(color: _hlColor(cls))));
  }
}

Color _hlColor(String? cls) {
  switch (cls) {
    case 'keyword': return const Color(0xFF569CD6);
    case 'string': return const Color(0xFFCE9178);
    case 'number': return const Color(0xFFB5CEA8);
    case 'comment': return const Color(0xFF6A9955);
    case 'function': case 'title': return const Color(0xFFDCDCAA);
    case 'type': case 'built_in': return const Color(0xFF4EC9B0);
    case 'attr': case 'params': case 'variable': return const Color(0xFF9CDCFE);
    default: return const Color(0xFFD4D4D4);
  }
}

class _TocItem {
  final int level;
  final String text;
  final int line;
  _TocItem({required this.level, required this.text, required this.line});
}

// ---- CodeMirror WebView 编辑器 ----

class _CodeMirrorEditor extends StatefulWidget {
  final TextEditingController contentCtrl;
  final ApiService api;

  const _CodeMirrorEditor({super.key, required this.contentCtrl, required this.api});

  @override
  State<_CodeMirrorEditor> createState() => _CodeMirrorEditorState();
}

class _CodeMirrorEditorState extends State<_CodeMirrorEditor> {
  InAppWebViewController? _webCtrl;
  bool _ready = false;

  void _win32Focus() {
    if (!Platform.isWindows) return;
    try {
      final top = GetForegroundWindow();
      if (top == 0) return;
      final buf = calloc.allocate<Utf16>(256);
      var child = FindWindowEx(top, 0, nullptr, nullptr);
      while (child != 0) {
        GetClassName(child, buf, 256);
        final cn = buf.toDartString();
        if (cn.startsWith('Chrome_WidgetWin_')) {
          SetFocus(child);
          break;
        }
        child = FindWindowEx(top, child, nullptr, nullptr);
      }
      calloc.free(buf);
    } catch (_) {}
  }
  String? _pendingContent;
  String? _htmlPath;

  @override
  void initState() {
    super.initState();
    _loadHtml();
  }

  Future<void> _loadHtml() async {
    final html = await rootBundle.loadString('assets/editor.html');
    final dir = Directory.systemTemp.createTempSync('cm_editor_');
    final file = File('${dir.path}/editor.html');
    await file.writeAsString(html);
    _htmlPath = file.uri.toString(); // file:///C:/...
    if (mounted) setState(() {});
  }

  Future<void> _onWebViewCreated(InAppWebViewController ctrl) async {
    _webCtrl = ctrl;

    // 接收 JS 回调（标记同步中，防止回传）
    ctrl.addJavaScriptHandler(
      handlerName: 'onChange',
      callback: (args) {
        if (args.isNotEmpty) {
          final parent = context.findAncestorStateOfType<_NoteEditPageState>();
          if (parent != null) parent._syncing = true;
          widget.contentCtrl.text = args[0] as String;
          if (parent != null) parent._syncing = false;
        }
      },
    );

    ctrl.addJavaScriptHandler(
      handlerName: 'onImagePaste',
      callback: (args) async {
        if (args.isNotEmpty) {
          await _handleImagePaste(args[0] as String);
        }
      },
    );
  }

  Future<void> _initEditor() async {
    if (_webCtrl == null) return;
    final content = _pendingContent ?? widget.contentCtrl.text;
    final b64 = base64Encode(utf8.encode(content));
    await _webCtrl!.evaluateJavascript(source: "initEditorB64('$b64')");
    _ready = true;
  }

  void setContent(String text) {
    if (_webCtrl != null && _ready) {
      final b64 = base64Encode(utf8.encode(text));
      _webCtrl!.evaluateJavascript(source: "setContentB64('$b64')");
    } else {
      _pendingContent = text;
    }
  }

  void evaluateJS(String js) {
    _webCtrl?.evaluateJavascript(source: js);
  }

  void focusEditor() {
    _webCtrl?.evaluateJavascript(source: 'focusEditor()');
  }

  Future<void> _insertText(String text) async {
    if (_webCtrl == null || !_ready) return;
    final escaped = text.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', '\\n');
    await _webCtrl!.evaluateJavascript(source: "insertText('$escaped')");
  }

  Future<void> _handleImagePaste(String base64Data) async {
    // 从 base64 中提取图片数据并保存到临时文件
    final parts = base64Data.split(',');
    if (parts.length < 2) return;
    final bytes = base64Decode(parts[1]);
    final tmpDir = Directory.systemTemp;
    final tmpFile = File('${tmpDir.path}/paste_image_${DateTime.now().millisecondsSinceEpoch}.png');
    await tmpFile.writeAsBytes(bytes);

    try {
      final data = await widget.api.uploadImage(tmpFile.path, 'paste.png');
      final url = data['url'] as String? ?? '';
      if (url.isNotEmpty) {
        await _webCtrl!.evaluateJavascript(source: "insertText('![]($url)\\n')");
      }
    } finally {
      tmpFile.delete().ignore();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_htmlPath == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_htmlPath!)),
      initialSettings: InAppWebViewSettings(
        transparentBackground: true,
        javaScriptEnabled: true,
      ),
      onWebViewCreated: _onWebViewCreated,
      onLoadStop: (ctrl, url) {
        _initEditor();
        _win32Focus();
      },
      gestureRecognizers: null,
    );
  }
}

class _ToolBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ToolBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 20, color: Colors.grey.shade700),
        ),
      ),
    );
  }
}
