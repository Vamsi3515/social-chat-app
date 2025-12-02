import 'package:flutter/material.dart';
import '../../components/avatar_initial.dart';
import '../../models/chat.dart';

class ChatScreen extends StatefulWidget {
  final ChatModel chat;
  const ChatScreen({super.key, required this.chat});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class Message {
  final String text;
  final String time;
  final bool mine;
  final bool isImage;
  final String? caption;

  Message({required this.text, required this.time, required this.mine, this.isImage = false, this.caption});
}

class _ChatScreenState extends State<ChatScreen> {
  final List<Message> _messages = [];
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();

    _messages.addAll([
      Message(text: 'Hey! How was your day?', time: '2:30 PM', mine: false),
      Message(text: 'It was great! Just finished work. How about you?', time: '2:32 PM', mine: true),
      Message(text: 'assets/placeholder.txt', time: '2:35 PM', mine: false, isImage: true, caption: 'Check out this sunset I captured!'),
      Message(text: 'Wow! Stunning colors.', time: '2:36 PM', mine: true),
    ]);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _scrollToBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendMessage(String text) {
    if (text.trim().isEmpty) return;
    setState(() {
      _messages.add(Message(text: text.trim(), time: 'Now', mine: true));
    });
    _ctrl.clear();
    Future.delayed(const Duration(milliseconds: 50), _scrollToBottom);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.cardColor,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            AvatarInitial(initials: _initials(chat.name), size: 36, showOnline: chat.online),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(chat.name, style: TextStyle(color: theme.textTheme.bodyMedium?.color, fontWeight: FontWeight.w700)),
                Text(chat.online ? 'Online · Typing…' : 'Offline', style: TextStyle(color: theme.textTheme.bodySmall?.color, fontSize: 12)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(icon: Icon(Icons.call, color: theme.iconTheme.color), onPressed: () {}),
          IconButton(icon: Icon(Icons.videocam, color: theme.iconTheme.color), onPressed: () {}),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                itemCount: _messages.length,
                itemBuilder: (context, i) {
                  final m = _messages[i];
                  return _buildMessage(m);
                },
              ),
            ),
            const Divider(height: 1),
            _buildInputBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(Message m) {
    if (m.isImage) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // sender avatar
            AvatarInitial(initials: _initials(widget.chat.name), size: 36, showOnline: false),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // placeholder image box
                        Container(
                          height: 140,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: LinearGradient(colors: [Theme.of(context).colorScheme.primary, Theme.of(context).colorScheme.primary.withOpacity(0.9)]),
                          ),
                          child: const Center(child: Icon(Icons.image, color: Colors.white, size: 28)),
                        ),
                        if (m.caption != null) ...[
                          const SizedBox(height: 8),
                          Text(m.caption!, style: TextStyle(fontSize: 14, color: Theme.of(context).textTheme.bodyMedium?.color)),
                        ],
                        const SizedBox(height: 6),
                        Text(m.time, style: TextStyle(fontSize: 11, color: Theme.of(context).textTheme.bodySmall?.color)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // text message bubble
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
        color: m.mine ? null : Theme.of(context).cardColor,
        gradient: m.mine
            ? LinearGradient(colors: [Theme.of(context).colorScheme.primary, Theme.of(context).colorScheme.primary.withOpacity(0.9)])
            : null,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            m.text,
            style: TextStyle(color: m.mine ? Colors.white : Theme.of(context).textTheme.bodyMedium?.color, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(m.time, style: TextStyle(fontSize: 11, color: m.mine ? Colors.white70 : Theme.of(context).textTheme.bodySmall?.color)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: m.mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!m.mine) ...[
            AvatarInitial(initials: _initials(widget.chat.name), size: 36, showOnline: false),
            const SizedBox(width: 10),
            Flexible(child: bubble),
          ] else ...[
            Flexible(child: bubble),
          ],
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
                child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(28),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        decoration: const InputDecoration(
                          hintText: 'Message...',
                          border: InputBorder.none,
                        ),
                        onSubmitted: _sendMessage,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.emoji_emotions_outlined, color: Theme.of(context).iconTheme.color?.withOpacity(0.7)),
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Material(
              color: Theme.of(context).colorScheme.primary,
              shape: const CircleBorder(),
              child: IconButton(
                color: Colors.white,
                onPressed: () => _sendMessage(_ctrl.text),
                icon: const Icon(Icons.send),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.split(' ');
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}
