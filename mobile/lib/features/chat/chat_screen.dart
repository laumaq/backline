// Écran /chat et /chat/track/:id — chat du groupe (canal général ou par
// morceau), realtime. Les messages peuvent référencer un morceau.
// Design : bulles type messagerie (moi à droite en accent, autres à gauche).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/app_drawer.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/states.dart';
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
    if (me == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Envoi impossible : aucun membre lié à ce compte.'),
          ),
        );
      }
      return;
    }
    setState(() => _sending = true);
    try {
      await ChatRepository().send(
        channel: widget.channel,
        authorId: me.id,
        body: body,
        trackId: widget.channel.startsWith('track:')
            ? widget.channel.substring(6)
            : null,
      );
      _input.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Envoi impossible : $e')),
        );
      }
    }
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
    final me = ref.watch(memberProvider).valueOrNull;
    final isTab = widget.title == null; // onglet bottom bar -> drawer + menu
    return Scaffold(
      drawer: isTab ? const AppDrawer() : null,
      appBar: AppBar(
        leading: isTab ? const MenuButton() : null,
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
                  return const EmptyState(
                    icon: Icons.chat_bubble_outline,
                    message: 'Aucun message pour le moment.',
                  );
                }
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final m = list[i];
                    final mine = me != null && m.authorId == me.id;
                    return _Bubble(message: m, mine: mine);
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Message…',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: AppColors.sunGradient,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send, size: 20),
                      color: AppColors.onPrimary,
                    ),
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

/// Bulle de message : à droite en dégradé ambre si c'est le membre courant,
/// à gauche en surface sinon.
class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final bool mine;
  const _Bubble({required this.message, required this.mine});

  @override
  Widget build(BuildContext context) {
    final bg = mine
        ? AppColors.primary.withValues(alpha: 0.16)
        : AppColors.surfaceContainerHigh;
    final border = mine
        ? AppColors.primary.withValues(alpha: 0.5)
        : AppColors.outlineVariant;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 4),
              bottomRight: Radius.circular(mine ? 4 : 18),
            ),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!mine)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    message.authorName,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              GestureDetector(
                onTap: message.trackId != null
                    ? () => context.push('/tracks/${message.trackId}')
                    : null,
                child: Text(
                  message.body ?? '',
                  style: TextStyle(
                    color: message.trackId != null ? AppColors.primary : null,
                    decoration: message.trackId != null
                        ? TextDecoration.underline
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
