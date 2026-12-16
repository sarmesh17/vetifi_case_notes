import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/chat_repository.dart';
import '../models/chat.dart';
import '../state/chat_controller.dart';

/// Lists saved chats with search. Tapping one returns its id to the chat screen.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<ChatSummary>? _chats;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // Ignore results of an older search that finishes after a newer one.
    final loadId = ++_loadId;
    final chats = await context.read<ChatRepository>().listChats(query: _search.text);
    if (!mounted || loadId != _loadId) return;
    setState(() => _chats = chats);
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _load);
  }

  Future<void> _delete(ChatSummary chat) async {
    final controller = context.read<ChatController>();
    final repository = context.read<ChatRepository>();
    // A swiped-away row must leave the list right away.
    setState(() => _chats = _chats!.where((c) => c.id != chat.id).toList());
    await repository.deleteChat(chat.id);
    if (controller.chatId == chat.id) controller.newChat();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: SearchBar(
              key: const Key('historySearch'),
              controller: _search,
              hintText: 'Search notes, species, signs…',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: _onSearchChanged,
              trailing: [
                if (_search.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _search.clear();
                      _load();
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      body: switch (chats) {
        null => const Center(child: CircularProgressIndicator()),
        [] => Center(
            child: Text(_search.text.isEmpty ? 'No chats yet' : 'No chats match "${_search.text}"'),
          ),
        _ => ListView.separated(
            itemCount: chats.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final chat = chats[i];
              return Dismissible(
                key: ValueKey(chat.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: const Icon(Icons.delete_outline),
                ),
                onDismissed: (_) => _delete(chat),
                child: ListTile(
                  title: Text(chat.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    chat.lastMessage?.isNotEmpty == true ? chat.lastMessage! : '${chat.messageCount} messages',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_formatDate(chat.updatedAt), style: Theme.of(context).textTheme.labelSmall),
                      const SizedBox(height: 4),
                      Text('${chat.messageCount}', style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ),
                  onTap: () => Navigator.of(context).pop(chat.id),
                ),
              );
            },
          ),
      },
    );
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static String _formatDate(DateTime d) {
    final now = DateTime.now();
    final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    if (d.year == now.year && d.month == now.month && d.day == now.day) return time;
    return '${d.day} ${_months[d.month - 1]}';
  }
}
