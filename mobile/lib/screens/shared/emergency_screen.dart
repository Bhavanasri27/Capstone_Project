import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Works without logging in: emergency numbers (from the server) + built-in safety tips.
class EmergencyScreen extends StatelessWidget {
  const EmergencyScreen({super.key});

  IconData _icon(String kind) {
    switch (kind) {
      case 'fire':
        return Icons.local_fire_department;
      case 'ambulance':
        return Icons.medical_services;
      case 'police':
        return Icons.local_police;
      case 'gas':
        return Icons.gas_meter;
      case 'electricity':
        return Icons.bolt;
      case 'security':
        return Icons.security;
      default:
        return Icons.phone;
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('emergency'))),
      body: AsyncBody<List<EmergencyContact>>(
        load: api.emergencyContacts,
        builder: (context, contacts, refresh) => RefreshList(
          onRefresh: refresh,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: kDanger, size: 30),
                const SizedBox(width: 10),
                Expanded(child: Text(context.tr('emergency_warning'))),
              ]),
            ),
            SectionTitle(context.tr('emergency_numbers')),
            for (final c in contacts)
              AppCard(
                onTap: () => callNumber(context, c.phone),
                child: Row(children: [
                  CircleAvatar(
                      backgroundColor: kDanger.withOpacity(0.1),
                      child: Icon(_icon(c.kind), color: kDanger)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(c.phone, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: kDanger),
                    onPressed: () => callNumber(context, c.phone),
                    icon: const Icon(Icons.call),
                  ),
                ]),
              ),
            SectionTitle(context.tr('safety_tips')),
            for (final k in const ['gas', 'fire', 'shock', 'flood'])
              AppCard(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    leading: Icon(_tipIcon(k), color: kDanger),
                    title: Text(context.tr('tip_${k}_t'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(context.tr('tip_${k}_b'), style: const TextStyle(height: 1.45))],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  IconData _tipIcon(String k) {
    switch (k) {
      case 'gas':
        return Icons.gas_meter;
      case 'fire':
        return Icons.local_fire_department;
      case 'shock':
        return Icons.bolt;
      default:
        return Icons.water;
    }
  }
}
