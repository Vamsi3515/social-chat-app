import 'package:flutter/material.dart';
import '../models/notification_item.dart';

class NotificationCard extends StatelessWidget {
  final NotificationItem item;

  const NotificationCard({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final highlightedBg = Colors.green.shade50;
    final isHighlighted = item.highlighted;


    final iconBgColor = Colors.green.shade100;

    final iconColor = item.type == NotificationType.like ? Colors.red : Colors.white;

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha((0.03 * 255).round()), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(_iconForType(item.type), color: iconColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${item.actorName} ${item.message}', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.grey[900])),
                  const SizedBox(height: 6),
                  Text(_timeAgo(item.time), style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForType(NotificationType t) {
    switch (t) {
      case NotificationType.like:
        return Icons.favorite;
      case NotificationType.mention:
        return Icons.comment;
      case NotificationType.follow:
        return Icons.person_add;
      case NotificationType.comment:
        return Icons.chat_bubble;
      case NotificationType.reply:
        return Icons.reply;
      case NotificationType.follow_request_received:
        return Icons.person_add;
      case NotificationType.follow_request_accepted:
        return Icons.check_circle;
    }
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${(diff.inDays / 7).floor()}w';
  }
}
