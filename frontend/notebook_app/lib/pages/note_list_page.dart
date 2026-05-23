import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/note.dart';
import '../models/notebook.dart';
import '../services/api.dart';

class NoteListPage extends StatefulWidget {
  final ApiService api;
  const NoteListPage({super.key, required this.api});

  @override
  State<NoteListPage> createState() => _NoteListPageState();
}

class _NoteListPageState extends State<NoteListPage> {
  List<NoteSummary> _notes = [];
  List<Notebook> _notebooks = [];
  int? _selectedNotebookId;
  bool _loading = true;
  bool _loadingMore = false;
  int _page = 1;
  final int _pageSize = 20;
  bool _hasMore = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await Future.wait([_loadNotes(), _loadNotebooks()]);
  }

  Future<void> _loadNotes({bool append = false}) async {
    if (!append) {
      _page = 1;
      setState(() { _loading = true; });
    }
    try {
      final data = await widget.api.listNotes(
        page: _page,
        pageSize: _pageSize,
        search: _searchQuery.isNotEmpty ? _searchQuery : null,
        notebookId: _selectedNotebookId,
      );
      setState(() {
        _notes = append ? [..._notes, ...data.notes] : data.notes;
        _hasMore = data.hasMore;
      });
    } catch (_) {} finally {
      if (mounted) setState(() { _loading = false; _loadingMore = false; });
    }
  }

  Future<void> _loadNotebooks() async {
    try {
      _notebooks = await widget.api.listNotebooks();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _onRefresh() async {
    await _loadNotes();
    await _loadNotebooks();
  }

  Future<void> _createNotebook() async {
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => _NameDialog(title: '新建笔记本', hint: '笔记本名称'),
    );
    if (name != null && name.isNotEmpty) {
      try {
        await widget.api.createNotebook(name);
        await _loadNotebooks();
      } catch (_) {}
    }
  }

  Future<void> _deleteNote(NoteSummary note) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除笔记'),
        content: Text('确定删除「${note.title.isNotEmpty ? note.title : "无标题"}」吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok == true) {
      await widget.api.deleteNote(note.id);
      _onRefresh();
    }
  }

  Future<void> _openEditor(NoteSummary? note) async {
    if (note != null) {
      // 列表只有摘要，请请求详情接口获取全文
      try {
        final fullNote = await widget.api.getNote(note.id);
        if (!mounted) return;
        final result = await Navigator.of(context).pushNamed('/edit', arguments: fullNote);
        if (result == true) _onRefresh();
      } catch (_) {}
    } else {
      // 新建笔记
      final result = await Navigator.of(context).pushNamed('/edit', arguments: null);
      if (result == true) _onRefresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_selectedNotebookId != null
          ? _notebooks.firstWhere((n) => n.id == _selectedNotebookId, orElse: () => Notebook(id: 0, userId: 0, name: '')).name
          : '笔记'),
        actions: [
          IconButton(icon: const Icon(Icons.search), onPressed: () => _showSearch()),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: '登出',
            onPressed: () async {
              await widget.api.clearTokens();
              if (!mounted) return;
              Navigator.of(context).pushReplacementNamed('/login');
            },
          ),
        ],
      ),
      drawer: _buildDrawer(),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _notes.isEmpty
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.note_add, size: 64, color: Colors.grey.shade400),
                const SizedBox(height: 16),
                Text('没有笔记', style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
                const SizedBox(height: 8),
                TextButton(onPressed: () => _openEditor(null), child: const Text('创建第一篇笔记')),
              ]),
            )
          : RefreshIndicator(
              onRefresh: _onRefresh,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 80),
                itemCount: _notes.length + (_hasMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _notes.length) {
                    if (!_loadingMore) {
                      _loadingMore = true;
                      _page++;
                      _loadNotes(append: true);
                    }
                    return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
                  }
                  return _NoteCard(
                    note: _notes[index],
                    notebookName: _notebooks
                      .where((n) => n.id == _notes[index].notebookId)
                      .map((n) => n.name)
                      .firstOrNull,
                    onTap: () => _openEditor(_notes[index]),
                    onLongPress: () => _deleteNote(_notes[index]),
                  );
                },
              ),
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(null),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showSearch() {
    showSearch(context: context, delegate: _NoteSearchDelegate(
      api: widget.api,
      notebookName: (int? nbId) => _notebooks.where((n) => n.id == nbId).map((n) => n.name).firstOrNull,
      onTap: (note) => _openEditor(note),
    ));
  }

  Widget _buildDrawer() {
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(child: Text('笔记本', style: Theme.of(context).textTheme.titleMedium)),
                  IconButton(icon: const Icon(Icons.add), onPressed: _createNotebook, tooltip: '新建笔记本'),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.inbox),
              title: const Text('全部笔记'),
              selected: _selectedNotebookId == null,
              onTap: () {
                setState(() { _selectedNotebookId = null; });
                Navigator.pop(context);
                _loadNotes();
              },
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _notebooks.length,
                itemBuilder: (context, index) {
                  final nb = _notebooks[index];
                  return ListTile(
                    leading: const Icon(Icons.folder, size: 20),
                    title: Text(nb.name),
                    selected: _selectedNotebookId == nb.id,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, size: 18),
                      onPressed: () async {
                        await widget.api.deleteNotebook(nb.id);
                        if (_selectedNotebookId == nb.id) {
                          _selectedNotebookId = null;
                        }
                        await _loadNotebooks();
                        await _loadNotes();
                      },
                    ),
                    onTap: () {
                      setState(() { _selectedNotebookId = nb.id; });
                      Navigator.pop(context);
                      _loadNotes();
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
}

// ---- 笔记卡片 ----

class _NoteCard extends StatelessWidget {
  final NoteSummary note;
  final String? notebookName;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _NoteCard({required this.note, this.notebookName, required this.onTap, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MM-dd HH:mm');
    final preview = note.summary.replaceAll(RegExp(r'[#*`\n]'), ' ').trim();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        title: Text(
          note.title.isNotEmpty ? note.title : '无标题',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: note.isPinned ? FontWeight.bold : FontWeight.normal),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (preview.isNotEmpty)
              Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
            const SizedBox(height: 4),
            Row(
              children: [
                if (note.isPinned) const Icon(Icons.push_pin, size: 14, color: Colors.teal),
                if (note.isPinned) const SizedBox(width: 4),
                if (notebookName != null) ...[
                  Icon(Icons.folder, size: 14, color: Colors.grey.shade500),
                  const SizedBox(width: 2),
                  Text(notebookName!, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                  const SizedBox(width: 8),
                ],
                Text(fmt.format(note.updatedAt), style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
              ],
            ),
          ],
        ),
        trailing: note.isPinned ? const Icon(Icons.push_pin, color: Colors.teal, size: 18) : null,
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

// ---- 新建/重命名对话框 ----

class _NameDialog extends StatelessWidget {
  final String title;
  final String hint;
  const _NameDialog({required this.title, required this.hint});

  @override
  Widget build(BuildContext context) {
    final ctrl = TextEditingController();
    return AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, decoration: InputDecoration(hintText: hint), autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        TextButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('确定')),
      ],
    );
  }
}

// ---- 搜索代理 ----

class _NoteSearchDelegate extends SearchDelegate<String> {
  final ApiService api;
  final String? Function(int?) notebookName;
  final void Function(NoteSummary) onTap;

  _NoteSearchDelegate({required this.api, required this.notebookName, required this.onTap});

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back),
    onPressed: () => close(context, ''),
  );

  @override
  Widget buildSuggestions(BuildContext context) => _searchResults();

  @override
  Widget buildResults(BuildContext context) => _searchResults();

  Widget _searchResults() {
    return FutureBuilder<NoteListData>(
      future: api.listNotes(search: query),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final notes = snapshot.data!.notes;
        if (notes.isEmpty) return Center(child: Text('无结果', style: TextStyle(color: Colors.grey.shade600)));
        return ListView.builder(
          itemCount: notes.length,
          itemBuilder: (context, index) {
            final note = notes[index];
            return ListTile(
              title: Text(note.title.isNotEmpty ? note.title : '无标题', maxLines: 1),
              subtitle: Text(note.summary.replaceAll(RegExp(r'[#*`\n]'), ' ').trim(), maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () {
                close(context, '');
                onTap(note);
              },
            );
          },
        );
      },
    );
  }
}
