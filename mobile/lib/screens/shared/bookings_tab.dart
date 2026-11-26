import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';

/// Bookings list for every role. Residents can cancel; providers accept/decline/start/complete;
/// the admin sees everything (read-only).
class BookingsTab extends StatelessWidget {
  const BookingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final role = context.watch<AuthState>().user!.role;
    return AsyncBody<List<Booking>>(
      load: api.bookings,
      builder: (context, list, refresh) {
        if (list.isEmpty) {
          return RefreshList(onRefresh: refresh, children: [
            const SizedBox(height: 60),
            EmptyView(icon: Icons.event_busy_outlined, text: context.tr('no_bookings')),
          ]);
        }
        return RefreshList(
          onRefresh: refresh,
          children: [
            for (final b in list) _BookingCard(booking: b, role: role, onChanged: refresh),
          ],
        );
      },
    );
  }
}

class _BookingCard extends StatefulWidget {
  const _BookingCard({required this.booking, required this.role, required this.onChanged});
  final Booking booking;
  final String role;
  final Future<void> Function() onChanged;

  @override
  State<_BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends State<_BookingCard> {
  bool _busy = false;

  Future<void> _set(String status) async {
    if (status == 'cancelled' || status == 'rejected') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.tr(status == 'cancelled' ? 'confirm_cancel' : 'confirm_decline')),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.tr('no'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(ctx.tr('yes')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    final api = context.read<ApiClient>();
    try {
      await api.setBookingStatus(widget.booking.id, status);
      await widget.onChanged();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _btn(String label, String status, {bool primary = true, Color? color}) {
    final style = primary
        ? FilledButton.styleFrom(minimumSize: const Size(0, 42), backgroundColor: color)
        : null;
    return Expanded(
      child: primary
          ? FilledButton(
              style: style, onPressed: _busy ? null : () => _set(status), child: Text(label))
          : OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: _busy ? null : () => _set(status),
              child: Text(label)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final role = widget.role;
    final actions = <Widget>[];

    if (role == 'resident' && (b.status == 'pending' || b.status == 'confirmed')) {
      actions.add(_btn(context.tr('cancel_booking'), 'cancelled', primary: false));
    } else if (role == 'provider') {
      if (b.status == 'pending') {
        actions.add(_btn(context.tr('decline'), 'rejected', primary: false));
        actions.add(const SizedBox(width: 10));
        actions.add(_btn(context.tr('accept'), 'confirmed'));
      } else if (b.status == 'confirmed') {
        actions.add(_btn(context.tr('start_work'), 'in_progress'));
        actions.add(const SizedBox(width: 10));
        actions.add(_btn(context.tr('complete'), 'completed', color: const Color(0xFF059669)));
      } else if (b.status == 'in_progress') {
        actions.add(_btn(context.tr('complete'), 'completed', color: const Color(0xFF059669)));
      }
    }

    // Who is the "other party" depends on the viewer.
    final String otherName = role == 'resident' ? b.providerName : b.residentName;
    final String otherPhone = role == 'resident' ? b.providerPhone : b.residentPhone;

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CategoryAvatar(b.category, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(role == 'admin' ? '${b.residentName} -> ${b.providerName}' : otherName,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(context.tr('cat_${b.category}'), style: TextStyle(color: Colors.grey.shade700)),
            ]),
          ),
          StatusChip(b.status),
        ]),
        const SizedBox(height: 4),
        if (b.start != null && b.end != null)
          InfoRow(Icons.event, fmtSlot(b.start!, b.end!)),
        if (role == 'provider' && b.residentFlat != null)
          InfoRow(Icons.door_front_door_outlined, '${context.tr('flat')} ${b.residentFlat}'),
        InfoRow(Icons.notes, b.description),
        if (b.complaintCode != null) InfoRow(Icons.tag, b.complaintCode!),
        if (role != 'admin')
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => callNumber(context, otherPhone),
              icon: const Icon(Icons.call, size: 18),
              label: Text('${context.tr('call')} $otherName'),
            ),
          ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(children: actions),
        ],
      ]),
    );
  }
}
