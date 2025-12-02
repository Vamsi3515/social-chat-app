import 'package:flutter/material.dart';
import 'avatar_initial.dart';
import '../models/call.dart';

class CallListItem extends StatefulWidget {
  final CallModel call;
  final int index;

  const CallListItem({super.key, required this.call, required this.index});

  @override
  State<CallListItem> createState() => _CallListItemState();
}

class _CallListItemState extends State<CallListItem> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<Offset> _offset;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
    final curve = CurvedAnimation(parent: _ctl, curve: Curves.easeOut);
    _offset = Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(curve);
    _opacity = Tween<double>(begin: 0, end: 1).animate(curve);
    Future.delayed(Duration(milliseconds: 60 * widget.index), () {
      if (mounted) _ctl.forward();
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final missed = widget.call.missed;
    final theme = Theme.of(context);
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _opacity,
        child: SlideTransition(
          position: _offset,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            leading: AvatarInitial(initials: _initials(widget.call.name), size: 48),
            title: Text(widget.call.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Row(
              children: [
                if (widget.call.type == CallType.video) Icon(Icons.videocam, size: 14, color: theme.colorScheme.primary),
                if (widget.call.type == CallType.audio) Icon(Icons.call, size: 14, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(missed ? 'Missed • ${widget.call.timeAgo}' : '${widget.call.timeAgo}', style: TextStyle(color: theme.textTheme.bodySmall?.color)),
              ],
            ),
            trailing: IconButton(
              onPressed: () {},
              icon: Icon(Icons.call, color: theme.colorScheme.primary),
              tooltip: 'Call ${widget.call.name}',
            ),
            onTap: () {},
          ),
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
