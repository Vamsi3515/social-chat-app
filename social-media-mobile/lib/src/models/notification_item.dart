enum NotificationType { like, mention, follow, comment, reply }

class NotificationItem {
  final String id;
  final NotificationType type;
  final String actorName; 
  final String message;
  final DateTime time;
  final bool highlighted;

  const NotificationItem({
    required this.id,
    required this.type,
    required this.actorName,
    required this.message,
    required this.time,
    this.highlighted = false,
  });
}

final mockNotifications = <NotificationItem>[
  NotificationItem(
    id: 'n1',
    type: NotificationType.like,
    actorName: 'Mike Johnson',
    message: 'liked your post',
    time: DateTime.now().subtract(const Duration(hours: 3)),
    highlighted: true,
  ),
  NotificationItem(
    id: 'n2',
    type: NotificationType.mention,
    actorName: 'Sarah Wilson',
    message: 'mentioned you in a comment',
    time: DateTime.now().subtract(const Duration(hours: 5)),
  ),
  NotificationItem(
    id: 'n3',
    type: NotificationType.follow,
    actorName: 'Emma Davis',
    message: 'started following you',
    time: DateTime.now().subtract(const Duration(days: 1)),
  ),
  NotificationItem(
    id: 'n4',
    type: NotificationType.comment,
    actorName: 'Olivia Brown',
    message: 'commented: Nice photo!',
    time: DateTime.now().subtract(const Duration(hours: 8)),
  ),
];
