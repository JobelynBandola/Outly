import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_form.dart';

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _stamp(DateTime t) {
  final now = DateTime.now();
  final today = now.year == t.year && now.month == t.month && now.day == t.day;
  if (today) return _clock(t);
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${t.day} ${months[t.month - 1]}, ${_clock(t)}';
}

/// Group chat for one gala. Messages live in galas/{id}/messages.
class GroupChatTab extends StatefulWidget {
  const GroupChatTab({super.key, required this.group});
  final SharedGala group;
  @override
  State<GroupChatTab> createState() => _GroupChatTabState();
}

class _GroupChatTabState extends State<GroupChatTab> {
  final input = TextEditingController();
  bool sending = false;
  // Created once so typing or sending does not re-subscribe to Firestore.
  late final Stream<List<ChatMessage>> messageStream =
      Cloud.instance.messages(widget.group.id);

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await Cloud.instance.sendMessage(widget.group.id, text);
      input.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// One-tap messages for the moments that matter on an outing.
  static const quickReplies = [
    'On my way 🚶',
    "I'm here 📍",
    'Running late ⏰',
    'Where is everyone?',
    'Need a pick-up 🚗',
  ];

  Future<void> sendQuick(String text) async {
    if (sending) return;
    setState(() => sending = true);
    try {
      await Cloud.instance.sendMessage(widget.group.id, text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> confirmDelete(ChatMessage message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete message?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await Cloud.instance.deleteMessage(widget.group.id, message);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Cloud.instance.uid;
    final group = widget.group;
    final canPost = group.canPost(me);
    final isOwner = group.ownerId == me;
    return Column(
      children: [
        Expanded(
          child: StreamBuilder<List<ChatMessage>>(
            stream: messageStream,
            builder: (context, snap) {
              if (snap.hasError) {
                return const Center(child: Text('Could not load the chat.'));
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final messages = snap.data!;
              if (messages.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      canPost
                          ? 'No messages yet. Say hi to the group!'
                          : 'No messages yet.',
                      style: TextStyle(color: context.muted),
                    ),
                  ),
                );
              }
              // Newest first, so the list is reversed and sticks to the bottom.
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[i];
                  final mine = m.senderId == me;
                  final older = i + 1 < messages.length ? messages[i + 1] : null;
                  final showName = !mine && (older == null || older.senderId != m.senderId);
                  final member = group.member(m.senderId);
                  return _Bubble(
                    message: m,
                    mine: mine,
                    showName: showName,
                    colorValue: member?.colorValue ?? avatarColors.first,
                    onLongPress: (mine || isOwner) ? () => confirmDelete(m) : null,
                  );
                },
              );
            },
          ),
        ),
        if (canPost)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final text in quickReplies)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(text),
                      onPressed: sending ? null : () => sendQuick(text),
                    ),
                  ),
              ],
            ),
          ),
        if (canPost)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Message the group',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: sending ? null : send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            width: double.infinity,
            color: context.soft,
            padding: const EdgeInsets.all(12),
            child: Text(
              'You have view-only access, so you can read the chat but not post.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.muted, fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.showName,
    required this.colorValue,
    this.onLongPress,
  });
  final ChatMessage message;
  final bool mine;
  final bool showName;
  final int colorValue;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: mine ? context.brandColor : context.soft,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showName)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  message.senderName,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(colorValue),
                  ),
                ),
              ),
            Text(
              message.text,
              style: TextStyle(
                color: mine ? context.onBrand : Theme.of(context).colorScheme.onSurface,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                _stamp(message.sentAt),
                style: TextStyle(
                  fontSize: 10.5,
                  color: (mine ? context.onBrand : context.muted).withAlpha(200),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            showName
                ? Avatar(name: message.senderName, colorValue: colorValue, radius: 14)
                : const SizedBox(width: 28),
            const SizedBox(width: 6),
          ],
          Flexible(child: bubble),
        ],
      ),
    );
  }
}
