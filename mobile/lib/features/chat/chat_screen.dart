// Écran /chat et /chat/track/:id — chat du groupe (canal général ou par
// morceau), realtime. Les messages peuvent référencer un morceau.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_providers.dart';
import '../tracks/tracks_list_screen.dart';
import 'chat_repository.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String channel;
  final String? title;
  const ChatScreen({super.key, required this.channel, this.title});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final me = ref.read(memberProvider).valueOrNull;
    if (me != null) {
      ChatRepository().markRead(widget.channel, me.id);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty) return;
    final me = ref.read(memberProvider).valueOrNull;
    if (me == null) return;
    setState(() => _sending = true);
    await ChatRepository().send(
      channel: widget.channel,
      authorId: me.id,
      body: body,
      trackId: widget.channel.startsWith('track:')
          ? widget.channel.substring(6)
          : null,
    );
    _input.clear();
    if (mounted) setState(() => _sending = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ChatRepository();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? 'Chat général'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Canaux',
            onSelected: (v) => context.go(v),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: '/chat',
                child: ListTile(
                  leading: Icon(Icons.forum),
                  title: Text('Chat général'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              ...(ref.watch(tracksProvider).valueOrNull ?? [])
                  .map(
                    (t) => PopupMenuItem(
                      value: '/chat/track/${t.id}',
                      child: ListTile(
                        leading: const Icon(Icons.music_note),
                        title: Text(t.title),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
            ],
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: repo.watch(widget.channel),
              builder: (context, snap) {
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return const Center(
                    child: Text('Aucun message pour le moment.'),
                  );
                }
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final m = list[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.authorName,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          GestureDetector(
                            onTap: m.trackId != null
                                ? () => context.push('/tracks/${m.trackId}')
                                : null,
                            child: Text(
                              m.body ?? '',
                              style: TextStyle(
                                color: m.trackId != null
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                                decoration: m.trackId != null
                                    ? TextDecoration.underline
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: const InputDecoration(
                        hintText: 'Message…',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
