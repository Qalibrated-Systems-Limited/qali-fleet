import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'fleet_data.dart';
import 'fleet_store.dart';
import 'ui.dart';

/// What an approver does on the phone: renewals to approve, cash to confirm,
/// document reminders, today's start-of-day reports and open problems.
/// Dashboards and registers stay on the web.
class OfficeScreen extends ConsumerWidget {
  const OfficeScreen({super.key});

  Future<String?> _reason(BuildContext context, String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'The driver will see the reason',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(fleetUserProvider);
    final fleet = ref.watch(fleetProvider);
    if (user is! OfficeUser) return const Scaffold(backgroundColor: Fx.bg);
    Future<void> save(void Function(FleetData d) change) =>
        ref.read(fleetProvider.notifier).change(change);

    return fleet.when(
      loading: () => const Scaffold(
        backgroundColor: Fx.bg,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (d) {
        final reminders = d.docReminders();
        final renewals = d.pendingRenewals();
        final cash = d.pendingCash();
        final reports = d.checksOn(d.todayIso());
        final problems = d.openProblems();
        return PortalScaffold(
          title: 'QaliFleet Office',
          onSignOut: () => ref.read(fleetUserProvider.notifier).signOut(),
          children: [
            H2('Hello ${user.name.split(' ').first}'),
            Muted(user.role),

            H3('Renewals waiting for approval (${renewals.length})'),
            if (renewals.isEmpty) const Muted('Nothing waiting.'),
            for (final r in renewals)
              FxCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d.ownerName(FleetData.str(r, 'owner'))}: ${r['item']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    Muted(
                      '${FleetData.fmtDate(FleetData.str(r, 'starts'))} to ${FleetData.fmtDate(FleetData.str(r, 'expires'))}'
                      '${FleetData.str(r, 'ref') == null ? '' : ' · ${r['ref']}'}',
                    ),
                    Muted(
                      'Sent by ${r['submittedBy']} · waiting ${d.daysSince(FleetData.str(r, 'submittedOn'))} days',
                    ),
                    if (FleetData.str(r, 'fileData') != null &&
                        File('${r['fileData']}').existsSync())
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File('${r['fileData']}'),
                            height: 140,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    if (user.canApprove)
                      Row(
                        children: [
                          Expanded(
                            child: MainButton(
                              'Approve',
                              onPressed: () async {
                                await save(
                                  (d) => d.approveRenewal(
                                    '${r['id']}',
                                    user.record,
                                  ),
                                );
                                if (context.mounted) {
                                  toast(context, 'Renewal approved');
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: MainButton(
                              'Reject',
                              light: true,
                              onPressed: () async {
                                final why = await _reason(
                                  context,
                                  'Why is this renewal rejected?',
                                );
                                if (why == null) return;
                                await save(
                                  (d) => d.rejectRenewal(
                                    '${r['id']}',
                                    user.record,
                                    why,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Muted(
                          'A Fleet manager or the Managing Director approves renewals.',
                        ),
                      ),
                  ],
                ),
              ),

            H3('Payments waiting for confirmation (${cash.length})'),
            if (cash.isEmpty) const Muted('Nothing waiting.'),
            for (final e in cash)
              Builder(
                builder: (context) {
                  final t = d.tripById(e['tripId']);
                  return FxCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${e['submittedBy']}: ${t == null ? '' : '${t['from']} → ${t['to']}'}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        Muted(
                          'Cash ${FleetData.fmt(FleetData.n(e['cash']))} · direct ${FleetData.fmt(FleetData.n(e['direct']))}'
                          '${FleetData.str(e, 'mode') == null ? '' : ' (${e['mode']})'}'
                          '${t == null ? '' : ' · bill ${FleetData.fmt(FleetData.n(t['revenue']))}'}',
                        ),
                        if (FleetData.str(e, 'expected') != null)
                          Muted(
                            'Rest expected ${FleetData.fmtDate(FleetData.str(e, 'expected'))}',
                          ),
                        if (user.canConfirmCash)
                          Row(
                            children: [
                              Expanded(
                                child: MainButton(
                                  'Confirm',
                                  onPressed: () async {
                                    await save(
                                      (d) => d.confirmCash(
                                        '${e['id']}',
                                        user.record,
                                      ),
                                    );
                                    if (context.mounted) {
                                      toast(context, 'Payment confirmed');
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: MainButton(
                                  'Reject',
                                  light: true,
                                  onPressed: () async {
                                    final why = await _reason(
                                      context,
                                      'Why is this payment rejected?',
                                    );
                                    if (why == null) return;
                                    await save(
                                      (d) => d.rejectCash(
                                        '${e['id']}',
                                        user.record,
                                        why,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Muted(
                              'A Fleet manager or the Accountant confirms payments.',
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),

            H3('Documents to renew (${reminders.length})'),
            if (reminders.isEmpty) const Muted('Nothing due.'),
            for (final x in reminders)
              FxCard(
                leftColor: x.d < 0 ? Fx.bad : Fx.amberText,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d.ownerName(FleetData.str(x.m, 'owner'))}: ${x.m['item']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    Muted(
                      x.d < 0
                          ? 'Expired ${-x.d} days ago${blockingItems.contains(x.m['item']) ? ' · blocks driving' : ''}'
                          : x.d == 0
                          ? 'Ends today'
                          : 'Ends in ${x.d} days',
                    ),
                  ],
                ),
              ),

            H3("Today's start-of-day reports (${reports.length})"),
            if (reports.isEmpty) const Muted('None sent yet today.'),
            for (final c in reports)
              FxCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c['driver']} · ${d.ownerName(FleetData.str(c, 'vehicle'))}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    Muted(
                      'At ${c['at']} · reading ${FleetData.fmt(FleetData.n(c['reading']))} · safe: ${c['safe']}',
                    ),
                    Muted('${c['plan']}'),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Pill(
                        (c['defectGroups'] as List<dynamic>? ?? const [])
                                .isEmpty
                            ? 'No defects'
                            : 'Defects: ${(c['defectGroups'] as List<dynamic>).join(', ')}',
                        c:
                            (c['defectGroups'] as List<dynamic>? ?? const [])
                                .isEmpty
                            ? 'ok'
                            : 'due',
                      ),
                    ),
                  ],
                ),
              ),

            H3('Open problems (${problems.length})'),
            if (problems.isEmpty) const Muted('None open.'),
            for (final p in problems.take(30))
              FxCard(
                leftColor: p['safe'] == 'No' ? Fx.bad : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${p['kind']} · ${d.ownerName(FleetData.str(p, 'vehicle'))}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    Muted(
                      '${FleetData.fmtDate(FleetData.str(p, 'date'))} · ${p['driver']} · safe: ${p['safe']}',
                    ),
                    if (FleetData.str(p, 'desc') != null) Muted('${p['desc']}'),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const Muted(
              'Dashboards, registers and reports are on the web.',
              size: 14,
            ),
          ],
        );
      },
    );
  }
}
