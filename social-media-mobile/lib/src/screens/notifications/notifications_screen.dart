import 'package:flutter/material.dart';
import '../../models/notification_item.dart';
import '../../components/segment_tabs.dart';
import '../../components/notification_card.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with AutomaticKeepAliveClientMixin {
  int _tab = 0;
  late List<NotificationItem> _items;

  @override
  void initState() {
    super.initState();
    _items = List.from(mockNotifications);
  }

  List<NotificationItem> get _filtered {
    if (_tab == 0) return _items;
    if (_tab == 1) return _items.where((i) => i.type == NotificationType.mention).toList();
    return _items.where((i) => i.type == NotificationType.follow).toList();
  }

  void _dismissItem(NotificationItem item) {
    setState(() => _items.removeWhere((i) => i.id == item.id));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Archived'),
      action: SnackBarAction(label: 'Undo', onPressed: () {
        setState(() => _items.insert(0, item));
      }),
    ));
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.cardColor,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
          tooltip: 'Back',
        ),
        title: Text('Notifications', style: TextStyle(color: primary, fontSize: 20, fontWeight: FontWeight.w800)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: SegmentTabs(labels: const ['All', '@ Mentions', 'Follows'], currentIndex: _tab, onChanged: (i) => setState(() => _tab = i))),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 80, top: 8),
                itemCount: _filtered.length,
                itemBuilder: (c, idx) {
                  final item = _filtered[idx];
                  return Dismissible(
                    key: ValueKey(item.id),
                    direction: DismissDirection.endToStart,
                    onDismissed: (d) => _dismissItem(item),
                    background: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      padding: const EdgeInsets.only(right: 20),
                      alignment: Alignment.centerRight,
                      decoration: BoxDecoration(color: Colors.red.shade400, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.archive, color: Colors.white),
                    ),
                    child: GestureDetector(
                      onTap: () {},
                      child: NotificationCard(item: item),
                    ),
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
