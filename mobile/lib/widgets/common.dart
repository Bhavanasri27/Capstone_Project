import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../screens/shared/notifications_screen.dart';
import '../screens/admin/apartment_settings_screen.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../state/settings_state.dart';
import '../theme.dart';

// ---------------------------------------------------------------- helpers

IconData categoryIcon(String c) {
  switch (c) {
    case 'plumbing':
      return Icons.plumbing;
    case 'electrical':
      return Icons.electrical_services;
    case 'water_supply':
      return Icons.water_drop;
    case 'appliance':
      return Icons.kitchen;
    default:
      return Icons.handyman;
  }
}

Color statusColor(String s) {
  switch (s) {
    case 'open':
    case 'pending':
      return const Color(0xFFD97706);
    case 'assigned':
    case 'confirmed':
      return const Color(0xFF2563EB);
    case 'in_progress':
      return const Color(0xFF7C3AED);
    case 'resolved':
    case 'completed':
      return const Color(0xFF059669);
    case 'closed':
      return const Color(0xFF475569);
    default: // rejected, cancelled
      return const Color(0xFFDC2626);
  }
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String _two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime d) => '${_two(d.day)} ${_months[d.month - 1]} ${d.year}';
String fmtTime(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String fmtDateTime(DateTime d) => '${fmtDate(d)}, ${fmtTime(d)}';
String fmtSlot(DateTime s, DateTime e) =>
    '${_two(s.day)} ${_months[s.month - 1]}, ${fmtTime(s)} - ${fmtTime(e)}';

String errorText(Object e) =>
    e is ApiException ? e.message : 'Something went wrong. Please try again.';

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : null,
      behavior: SnackBarBehavior.floating,
    ));
}

Future<void> callNumber(BuildContext context, String phone) async {
  final uri = Uri(scheme: 'tel', path: phone);
  var ok = false;
  try {
    ok = await launchUrl(uri);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    showSnack(context, '${context.trRead('cannot_call')} $phone', error: true);
  }
}

// ---------------------------------------------------------------- basic views

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 56, color: Colors.grey.shade500),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(160, 46)),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.tr('retry')),
            ),
          ]),
        ),
      );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 60, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
          ]),
        ),
      );
}

/// Loads data once, shows spinner / error+retry, and offers pull-to-refresh via [refresh].
class AsyncBody<T> extends StatefulWidget {
  const AsyncBody({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() refresh) builder;

  @override
  State<AsyncBody<T>> createState() => _AsyncBodyState<T>();
}

class _AsyncBodyState<T> extends State<AsyncBody<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
      if (_data != null) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView();
    if (_data == null) {
      return ErrorView(message: errorText(_error ?? 'error'), onRetry: _load);
    }
    return widget.builder(context, _data as T, () => _load(silent: true));
  }
}

/// A scrollable list with pull-to-refresh that also works when the list is empty or short.
class RefreshList extends StatelessWidget {
  const RefreshList({
    super.key,
    required this.onRefresh,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 96),
  });
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          children: children,
        ),
      );
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color,
    this.margin0 = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;
  final bool margin0; // true removes the bottom margin (for grids / rows)

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: color ?? Colors.white,
        margin: EdgeInsets.only(bottom: margin0 ? 0 : 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        context.tr('status_$status'),
        style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar(this.category, {super.key, this.size = 44});
  final String category;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: kBrand.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(categoryIcon(category), color: kBrand, size: size * 0.55),
      );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(color: Colors.grey.shade800))),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

/// FilledButton that shows a spinner and ignores taps while [busy].
class BusyButton extends StatelessWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.busy = false, this.icon, this.color});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => FilledButton(
        style: color == null ? null : FilledButton.styleFrom(backgroundColor: color),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(
                width: 22, height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ]),
      );
}

// ---------------------------------------------------------------- language + account

class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});
  @override
  Widget build(BuildContext context) {
    final lang = context.watch<SettingsState>().lang;
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: 'en', label: Text('EN')),
        ButtonSegment(value: 'te', label: Text('తెలుగు')),
      ],
      selected: {lang},
      onSelectionChanged: (v) => context.read<AuthState>().changeLanguage(v.first),
    );
  }
}

class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final user = auth.user;
    final lang = context.watch<SettingsState>().lang;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (v) async {
        if (v == 'en' || v == 'te') {
          await auth.changeLanguage(v);
        } else if (v == 'settings') {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ApartmentSettingsScreen()));
        } else if (v == 'logout') {
          await auth.logout();
        }
      },
      itemBuilder: (_) => [
        if (user != null)
          PopupMenuItem<String>(
            enabled: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.name, style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
              Text(user.email, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'en', child: Text('English', style: TextStyle(fontWeight: lang == 'en' ? FontWeight.bold : FontWeight.normal))),
        PopupMenuItem(value: 'te', child: Text('తెలుగు', style: TextStyle(fontWeight: lang == 'te' ? FontWeight.bold : FontWeight.normal))),
        if (user?.role == 'admin')
          PopupMenuItem(value: 'settings', child: Text(context.tr('apartment_settings'))),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'logout', child: Text(context.tr('logout'))),
      ],
    );
  }
}

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});
  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _count = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final n = await context.read<ApiClient>().unreadCount();
      if (mounted) setState(() => _count = n);
    } catch (_) {
      // Badge is best-effort.
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: context.tr('notifications'),
        icon: Badge(
          label: Text('$_count'),
          isLabelVisible: _count > 0,
          child: const Icon(Icons.notifications_outlined),
        ),
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
          _refresh();
        },
      );
}

List<Widget> homeActions() => const [NotificationBell(), AccountMenu()];

// Used by screens that need a reusable category label/dropdown.
List<DropdownMenuItem<String>> categoryItems(BuildContext context) => [
      for (final c in const ['plumbing', 'electrical', 'water_supply', 'appliance', 'general_repair'])
        DropdownMenuItem(value: c, child: Text(context.tr('cat_$c'))),
    ];

// Convenience for call-owner cards.
class OwnerCard extends StatelessWidget {
  const OwnerCard({super.key, required this.apartment, this.message});
  final Apartment apartment;
  final String? message;
  @override
  Widget build(BuildContext context) => AppCard(
        color: const Color(0xFFFFF7ED),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.support_agent, color: Color(0xFFD97706)),
            const SizedBox(width: 8),
            Expanded(
                child: Text(context.tr('owner_contact'),
                    style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
          if (message != null) ...[const SizedBox(height: 6), Text(message!)],
          const SizedBox(height: 8),
          Text(apartment.ownerName, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(apartment.ownerPhone),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            onPressed: () => callNumber(context, apartment.ownerPhone),
            icon: const Icon(Icons.call),
            label: Text(context.tr('call_owner')),
          ),
        ]),
      );
}
