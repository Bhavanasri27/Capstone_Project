import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  int _reload = 0;

  Future<void> _markAll() async {
    try {
      await context.read<ApiClient>().markAllRead();
      if (mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('notifications')),
        actions: [
          IconButton(
            tooltip: context.tr('mark_all_read'),
            onPressed: _markAll,
            icon: const Icon(Icons.done_all),
          ),
        ],
      ),
      body: AsyncBody<List<AppNotification>>(
        key: ValueKey(_reload),
        load: api.notifications,
        builder: (context, list, refresh) {
          if (list.isEmpty) {
            return RefreshList(onRefresh: refresh, children: [
              const SizedBox(height: 60),
              EmptyView(icon: Icons.notifications_none, text: context.tr('no_notifications')),
            ]);
          }
          return RefreshList(
            onRefresh: refresh,
            children: [
              for (final n in list)
                AppCard(
                  color: n.isRead ? Colors.white : kBrand.withOpacity(0.06),
                  onTap: () async {
                    if (!n.isRead) {
                      try {
                        await api.markRead(n.id);
                        await refresh();
                      } catch (_) {}
                    }
                  },
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(n.isRead ? Icons.notifications_none : Icons.notifications_active,
                        color: n.isRead ? Colors.grey : kBrand),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.title,
                            style: TextStyle(
                                fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(n.body),
                        const SizedBox(height: 4),
                        Text(fmtDateTime(n.createdAt),
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                      ]),
                    ),
                  ]),
                ),
            ],
          );
        },
      ),
    );
  }
}
