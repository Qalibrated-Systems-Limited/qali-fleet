import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'fleet_data.dart';
import 'fleet_store.dart';
import 'sync_banner.dart';
import 'ui.dart';

/// The driver portal, as in the prototype: start-of-day report first, then
/// the home page of big buttons, the forms, and "My entries".

String? _driverName(WidgetRef ref) {
  final u = ref.watch(activeFleetUserProvider);
  return u is DriverUser ? u.name : null;
}

void _signOut(WidgetRef ref) => signOutOfFleet(ref);

Widget _tabs(BuildContext context, String current) => PortalTabs(
  current: current,
  onHome: () => context.go('/fleet/driver'),
  onEntries: () => context.go('/fleet/driver/entries'),
);

/// Loads the records, then builds with them and the signed-in driver.
class _WithFleet extends ConsumerWidget {
  const _WithFleet({required this.builder});
  final Widget Function(BuildContext context, FleetData d, String driver)
  builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driver = _driverName(ref);
    final fleet = ref.watch(fleetProvider);
    if (driver == null) return const Scaffold(backgroundColor: Fx.bg);
    return fleet.when(
      loading: () => const Scaffold(
        backgroundColor: Fx.bg,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) =>
          Scaffold(body: Center(child: Text('Could not open the records: $e'))),
      data: (d) => builder(context, d, driver),
    );
  }
}

/// Records what the driver did; the store applies it and, when signed in to
/// the QaliFleet server, sends it to the office.
Future<void> _record(WidgetRef ref, String kind, Json payload) =>
    ref.read(fleetProvider.notifier).record(kind, payload);

/// A driver entry, as the prototype's driverSave.
Future<void> _entry(WidgetRef ref, String type, Vehicle? v, Json data) =>
    _record(ref, 'entry', {'type': type, 'vehicle': v?.id ?? '', 'data': data});

// ── home ─────────────────────────────────────────────────────────────────────

class DriverHomeScreen extends ConsumerStatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  ConsumerState<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends ConsumerState<DriverHomeScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Driving hours run while the page is open.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _WithFleet(
      builder: (context, d, driver) {
        if (d.needReport(driver)) {
          return StartOfDayReportScreen(driver: driver, data: d);
        }
        return PortalScaffold(
          title: 'QaliFleet Driver',
          onSignOut: () => _signOut(ref),
          tabs: _tabs(context, 'home'),
          children: [const SyncBanner(), ..._home(context, d, driver)],
        );
      },
    );
  }

  List<Widget> _home(BuildContext context, FleetData d, String driver) {
    final first = driver.split(' ').first;
    final v = d.myVehicle(driver);
    if (v == null) {
      return [
        H2('Hello $first'),
        const ErrBox(
          'No truck or machine is assigned to you yet. Please tell the office.',
        ),
      ];
    }
    final report = d.todayCheck(driver);
    final blocks = d.blockedFor(v.id);
    final booking = d.bookingCover(v.id);
    final pending = d.pendingRenewalsFor(v.id);
    final reminders = d.myDocReminders(driver);
    return [
      H2('Hello $first'),
      VehicleCard(v),
      if (report != null)
        DoneBox('✓ Start-of-day report sent at ${report['at']}'),
      if (report != null && report['docsOnBoard'] == 'No')
        const ErrBox('The papers are not on board. The office has been told.'),
      if (blocks.isNotEmpty)
        ErrBox(
          '${blocks.map((b) => b.text).join('; ')}. Driving is blocked until these are in order '
          '(Renew a document). Other documents do not block driving.',
          bold: 'Do not drive.',
        ),
      if (v.isTruck &&
          booking != null &&
          d.certBlock(v.id, inspectionItem) != null)
        FxCard(
          child: Muted(
            'Inspection booked for ${FleetData.fmtDate(FleetData.str(booking, 'bookedFor'))} at '
            '${FleetData.str(booking, 'venue') ?? 'venue not given'} with proof on file. '
            'Driving is allowed until then.',
          ),
        ),
      if (pending.isNotEmpty)
        FxCard(
          leftColor: Fx.amberText,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Renewal waiting for approval',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
              for (final r in pending)
                Muted(
                  '${r['item']}: sent ${FleetData.fmtDate(FleetData.str(r, 'submittedOn'))}. The scan you sent is '
                  'the proof for driving until the office decides.',
                ),
            ],
          ),
        ),
      if (reminders.isNotEmpty)
        FxCard(
          leftColor: Fx.bad,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Renew soon',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
              for (final x in reminders)
                Muted(
                  '${x.m['item']} · ${x.d < 0
                      ? 'expired'
                      : x.d == 0
                      ? 'ends today'
                      : 'ends ${FleetData.fmtDate(FleetData.str(x.m, 'expires'))}'}',
                ),
              MainButton(
                'Renew a document',
                light: true,
                onPressed: () => context.push('/fleet/driver/renew'),
              ),
            ],
          ),
        ),
      if (v.isTruck && blocks.isEmpty)
        BigButton(
          icon: '🚚',
          label: 'Trip done',
          onTap: () => context.push('/fleet/driver/form/trip'),
        ),
      if (v.isTruck)
        BigButton(
          icon: '💵',
          label: 'End-of-day cash',
          onTap: () => context.push('/fleet/driver/cash'),
        ),
      ..._driving(context, d, driver, v, blocks),
      BigButton(
        icon: '📄',
        label: 'Renew a document',
        onTap: () => context.push('/fleet/driver/renew'),
      ),
      BigButton(
        icon: '🏗️',
        label: 'Project day',
        onTap: () => context.push('/fleet/driver/form/project'),
      ),
      BigButton(
        icon: '⛽',
        label: 'Fuel',
        onTap: () => context.push('/fleet/driver/form/fuel'),
      ),
      BigButton(
        icon: '🧾',
        label: 'Expense',
        onTap: () => context.push('/fleet/driver/form/expense'),
      ),
      BigButton(
        icon: '⚠️',
        label: 'Problem',
        onTap: () => context.push('/fleet/driver/form/problem'),
      ),
    ];
  }

  List<Widget> _driving(
    BuildContext context,
    FleetData d,
    String driver,
    Vehicle v,
    List<DriveBlock> blocks,
  ) {
    final info = d.driveInfo(driver);
    final maxH = d.maxDriveHours;
    final brk = d.breakAfterHours;
    final retain = FleetData.n(d.settings['retainYears']) == 0
        ? 5
        : FleetData.n(d.settings['retainYears']);
    final consent =
        FleetData.str(d.settings, 'consentText') ??
        '[Consent wording to be confirmed by counsel.]';
    final note = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text:
                  'Driving in the last 24 hours: ${info.totalHours.toStringAsFixed(1)} of ${FleetData.fmt(maxH)} hours allowed.',
            ),
            if (info.open != null && info.openHours >= brk)
              const TextSpan(
                text: ' Take a break now.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
          ],
        ),
        style: const TextStyle(color: Fx.muted, fontSize: 16),
      ),
    );
    final notice = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Muted(
        'Photos and location stamps are used for fuel control and safety, and are kept for '
        '${FleetData.fmt(retain)} years. $consent',
      ),
    );
    if (info.open == null && blocks.isNotEmpty) {
      return [
        ErrBox(
          'Do not drive: ${blocks.map((b) => b.text).join('; ')}. Enter the certificate under Renew a document.',
        ),
      ];
    }
    if (info.open != null) {
      return [
        note,
        BigButton(
          icon: '🛑',
          label: 'Stop driving or take a break',
          onTap: () => _record(ref, 'drive_stop', {}),
        ),
        notice,
      ];
    }
    if (info.totalHours >= maxH) {
      return [
        note,
        ErrBox(
          "You have reached ${FleetData.fmt(maxH)} hours' driving in 24 hours. Rest before you drive again.",
        ),
        notice,
      ];
    }
    return [
      note,
      BigButton(
        icon: '▶️',
        label: 'Start driving',
        onTap: () => _record(ref, 'drive_start', {}),
      ),
      notice,
    ];
  }
}

// ── start-of-day report ──────────────────────────────────────────────────────

class StartOfDayReportScreen extends ConsumerStatefulWidget {
  const StartOfDayReportScreen({
    super.key,
    required this.driver,
    required this.data,
  });
  final String driver;
  final FleetData data;

  @override
  ConsumerState<StartOfDayReportScreen> createState() => _ReportState();
}

class _ReportState extends ConsumerState<StartOfDayReportScreen> {
  late final TextEditingController _reading;
  final _defects = TextEditingController();
  final _plan = TextEditingController();
  final Map<int, String> _ticks = {};
  String? _docs;
  String? _safe;
  String? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final v = widget.data.myVehicle(widget.driver)!;
    _reading = TextEditingController(
      text: v.meter == 0 ? '' : FleetData.fmt(v.meter).replaceAll(',', ''),
    );
  }

  @override
  void dispose() {
    _reading.dispose();
    _defects.dispose();
    _plan.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final d = widget.data;
    final v = d.myVehicle(widget.driver)!;
    final items = v.isTruck ? truckCheckItems : equipmentCheckItems;
    try {
      if (_reading.text.trim().isEmpty) {
        throw const ValidationError('Please enter the reading.');
      }
      final reading = FleetData.n(_reading.text.trim());
      if (reading < v.meter) {
        throw ValidationError(
          'The reading must be ${FleetData.fmt(v.meter)} or more.',
        );
      }
      for (var i = 0; i < items.length; i++) {
        if (_ticks[i] == null) {
          throw const ValidationError(
            'Please tick OK or Defect for every item in the check.',
          );
        }
      }
      final defectGroups = [
        for (var i = 0; i < items.length; i++)
          if (_ticks[i] == 'Defect') items[i].$1,
      ];
      if (defectGroups.isNotEmpty && _defects.text.trim().isEmpty) {
        throw const ValidationError('Please describe the defects you ticked.');
      }
      if (_docs == null) {
        throw const ValidationError(
          "Please say whether the vehicle's papers are on board.",
        );
      }
      if (_safe == null) {
        throw const ValidationError(
          'Please say whether it is safe to start work.',
        );
      }
      if (_plan.text.trim().isEmpty) {
        throw const ValidationError('Please write your plan for today.');
      }
      final data = <String, dynamic>{
        'reading': reading,
        'items': {
          for (var i = 0; i < items.length; i++) items[i].$1: _ticks[i],
        },
        'defectGroups': defectGroups,
        'defects': _defects.text.trim(),
        'safe': _safe,
        'plan': _plan.text.trim(),
        'at': d.nowTime(),
        'docsOnBoard': _docs,
        'blocks': d.blockedFor(v.id).map((b) => b.text).toList(),
      };
      await _entry(ref, 'check', v, data);
      if (mounted) toast(context, 'Report sent');
    } on ValidationError catch (e) {
      setState(() => _error = e.message);
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final v = d.myVehicle(widget.driver)!;
    final items = v.isTruck ? truckCheckItems : equipmentCheckItems;
    final blocks = d.blockedFor(v.id);
    return Scaffold(
      backgroundColor: Fx.bg,
      appBar: AppBar(
        backgroundColor: Fx.brand,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        title: const Text(
          'QaliFleet Driver',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: () => _signOut(ref),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text(
              'Sign out',
              style: TextStyle(
                decoration: TextDecoration.underline,
                decorationColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _tabs(context, 'home'),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const SyncBanner(),
          const H2('Start-of-day report'),
          Muted(
            '${widget.driver.split(' ').first}, send this once a day, before your first entry.',
          ),
          const SizedBox(height: 12),
          VehicleCard(v),
          if (blocks.isNotEmpty)
            ErrBox(
              '${blocks.map((b) => b.text).join('; ')}. Driving is blocked until these are in order '
              '(Renew a document). Other documents do not block driving.',
              bold: 'Do not drive.',
            ),
          if (_error != null) ErrBox(_error!),
          FieldLabel(v.meterLabel),
          FxText(controller: _reading, number: true),
          H3(v.isTruck ? 'Walk-around check' : 'Pre-start check'),
          for (var i = 0; i < items.length; i++)
            Container(
              key: ValueKey('check-$i'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Fx.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    items[i].$1,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 19,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 8),
                    child: Muted(items[i].$2, size: 13),
                  ),
                  YesNo(
                    value: _ticks[i],
                    yes: 'OK',
                    no: 'Defect',
                    onChanged: (val) => setState(() => _ticks[i] = val),
                  ),
                ],
              ),
            ),
          const FieldLabel(
            "Are the vehicle's papers on board? (licence disc, insurance certificate, inspection certificate)",
          ),
          YesNo(
            key: const ValueKey('docs'),
            value: _docs,
            onChanged: (val) => setState(() => _docs = val),
          ),
          const FieldLabel(
            'Describe any defects',
            note: 'needed if you ticked a defect',
          ),
          FxText(controller: _defects, lines: 3),
          const FieldLabel('Is it safe to start work today?'),
          YesNo(
            key: const ValueKey('safe'),
            value: _safe,
            onChanged: (val) => setState(() => _safe = val),
          ),
          const FieldLabel('What is your plan for today?'),
          FxText(
            key: const ValueKey('plan'),
            controller: _plan,
            hint: 'e.g. Quarry to Site A, 6 loads',
          ),
          MainButton('Send report', onPressed: _submit),
        ],
      ),
    );
  }
}

// ── trip, fuel, expense, project day, problem ────────────────────────────────

const _formTitles = {
  'trip': 'Trip done',
  'fuel': 'Fuel',
  'expense': 'Expense',
  'project': 'Project day',
  'problem': 'Problem',
};

const _fieldNames = {
  'home': 'odometer at base',
  'project': 'which project',
  'hours': 'hours worked',
  'from': 'where you loaded',
  'to': 'where you delivered',
  'reading': 'odometer',
  'litres': 'litres',
  'station': 'station',
  'category': 'what it was for',
  'amount': 'amount',
  'kind': 'what happened',
  'safe': 'whether it is safe to keep working',
};

class EntryFormScreen extends ConsumerWidget {
  const EntryFormScreen({super.key, required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _WithFleet(
    builder: (context, d, driver) {
      final v = d.myVehicle(driver);
      if (v == null ||
          (kind == 'trip' && !v.isTruck) ||
          d.needReport(driver) ||
          !_formTitles.containsKey(kind)) {
        return PortalScaffold(
          title: 'QaliFleet Driver',
          tabs: _tabs(context, 'home'),
          children: [
            LinkButton('Back', onPressed: () => context.go('/fleet/driver')),
          ],
        );
      }
      return _EntryForm(kind: kind, data: d, driver: driver, vehicle: v);
    },
  );
}

class _EntryForm extends ConsumerStatefulWidget {
  const _EntryForm({
    required this.kind,
    required this.data,
    required this.driver,
    required this.vehicle,
  });
  final String kind;
  final FleetData data;
  final String driver;
  final Vehicle vehicle;

  @override
  ConsumerState<_EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends ConsumerState<_EntryForm> {
  final _c = <String, TextEditingController>{};
  final _sel = <String, String?>{};
  String? _photo;
  String? _error;
  bool _busy = false;
  final _scroll = ScrollController();

  TextEditingController c(String key, [String initial = '']) => _c.putIfAbsent(
    key,
    () =>
        TextEditingController(text: initial)
          ..addListener(() => setState(() {})),
  );

  String val(String key) =>
      _sel.containsKey(key) ? (_sel[key] ?? '') : (_c[key]?.text.trim() ?? '');
  double numv(String key) => FleetData.n(val(key));

  void need(List<String> keys) {
    final miss = keys
        .where((k) => val(k).isEmpty)
        .map((k) => _fieldNames[k] ?? k)
        .toList();
    if (miss.isNotEmpty) {
      throw ValidationError('Please fill in: ${miss.join(', ')}.');
    }
  }

  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    if (widget.kind == 'fuel') {
      c(
        'reading',
        v.meter == 0 ? '' : v.meter.toStringAsFixed(v.meter % 1 == 0 ? 0 : 1),
      );
    }
    if (widget.kind == 'trip') {
      _sel['pay'] = 'Invoice';
      _sel['empty'] = 'No';
    }
    if (widget.kind == 'project') _sel['unit'] = v.isTruck ? 'Loads' : 'm³';
  }

  @override
  void dispose() {
    for (final x in _c.values) {
      x.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Json? get _openLoad => widget.data.openLoadFor(widget.vehicle);

  void _check() {
    final v = widget.vehicle;
    switch (widget.kind) {
      case 'trip':
        need([if (_openLoad == null) 'from', 'to', 'reading', 'amount']);
        if (!(numv('amount') > 0)) {
          throw const ValidationError(
            'Enter the amount the client is charged.',
          );
        }
        if (val('empty') == 'Yes') {
          need(['home']);
          if (numv('home') < numv('reading')) {
            throw const ValidationError(
              'The odometer at base must be at least the odometer now.',
            );
          }
        }
        if (numv('reading') < v.meter) {
          throw ValidationError(
            'The odometer must be ${FleetData.fmt(v.meter)} km or more.',
          );
        }
      case 'fuel':
        need(['litres', 'station', 'reading']);
        if (numv('litres') <= 0) {
          throw const ValidationError('Litres must be more than zero.');
        }
      case 'expense':
        need(['category', 'amount']);
        if (numv('amount') <= 0) {
          throw const ValidationError('Amount must be more than zero.');
        }
      case 'project':
        need(['project', 'hours']);
        if (numv('hours') <= 0 || numv('hours') > 24) {
          throw const ValidationError('Hours worked must be between 0 and 24.');
        }
      case 'problem':
        need(['kind', 'safe']);
    }
  }

  Json _data() {
    final v = widget.vehicle;
    switch (widget.kind) {
      case 'trip':
        final open = _openLoad;
        return {
          'loadId': open?['id'],
          'from': open != null ? open['from'] : val('from'),
          'to': val('to'),
          'customer': val('customer'),
          'odoStart': v.meter,
          'odoNow': numv('reading'),
          'km': numv('reading') - v.meter,
          'note': val('note'),
          'backEmpty': val('empty') == 'Yes',
          'homeReading': val('empty') == 'Yes' ? numv('home') : null,
          'amount': numv('amount'),
          'pay': val('pay').isEmpty ? 'Invoice' : val('pay'),
        };
      case 'fuel':
        return {
          'litres': numv('litres'),
          'station': val('station'),
          'reading': numv('reading'),
        };
      case 'expense':
        return {
          'category': val('category'),
          'amount': numv('amount'),
          'note': val('note'),
        };
      case 'project':
        return {
          'projectId': val('project'),
          'hours': numv('hours'),
          'output': numv('output'),
          'unit': val('unit'),
          'breakdown': numv('breakdown'),
        };
      default:
        return {'kind': val('kind'), 'safe': val('safe'), 'desc': val('desc')};
    }
  }

  Future<void> _submit() async {
    try {
      _check();
    } on ValidationError catch (e) {
      setState(() => _error = e.message);
      unawaited(
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
      return;
    }
    setState(() => _busy = true);
    final data = _data()..['photo'] = _photo;
    await _entry(ref, widget.kind, widget.vehicle, data);
    if (!mounted) return;
    toast(context, 'Saved');
    context.go('/fleet/driver');
  }

  /// The standard rate for the route, and a warning when the amount is far from it.
  String _rateHint() {
    final v = widget.vehicle;
    final open = _openLoad;
    final from = open != null ? '${open['from']}' : val('from');
    final to = val('to');
    final amt = numv('amount');
    if (from.isEmpty || to.isEmpty) return '';
    final std = widget.data.routeRate(from, to, v.capacity);
    final tol = FleetData.n(widget.data.settings['rateTolerance']) == 0
        ? 10
        : FleetData.n(widget.data.settings['rateTolerance']);
    if (std == null) {
      return v.isTruck && v.capacity == null
          ? 'The load size of this truck is not set yet. The office will add it.'
          : 'No standard rate for this route and load size yet. The office will add one.';
    }
    if (!(amt > 0)) {
      return 'Standard rate for this route: ${FleetData.fmt(std)}.';
    }
    final diff = (amt - std) / std * 100;
    return diff.abs() > tol
        ? 'Standard rate is ${FleetData.fmt(std)}. This differs by ${diff.abs().round()}%, so the office will check it.'
        : 'Standard rate is ${FleetData.fmt(std)}. Within the allowed difference.';
  }

  List<Widget> _fields() {
    final d = widget.data;
    final v = widget.vehicle;
    Widget select(
      String key,
      List<(String, String)> options, {
      String? hint = 'Choose...',
    }) => FxSelect(
      value: _sel[key],
      options: options,
      hint: hint,
      onChanged: (x) => setState(() => _sel[key] = x),
    );
    List<(String, String)> plain(List<String> xs) => [
      for (final x in xs) (x, x),
    ];

    switch (widget.kind) {
      case 'trip':
        final open = _openLoad;
        final reading = val('reading');
        final r = FleetData.n(reading);
        return [
          if (open != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Muted(
                'Still carrying the load from ${open['from']}. Add this delivery.',
              ),
            )
          else ...[
            const FieldLabel('Where did you load?'),
            FxText(
              key: const ValueKey('f-from'),
              controller: c('from'),
              hint: 'e.g. Quarry',
            ),
          ],
          const FieldLabel('Where did you deliver?'),
          FxText(
            key: const ValueKey('f-to'),
            controller: c('to'),
            hint: 'e.g. Site A',
          ),
          const FieldLabel('Customer', note: 'optional'),
          select('customer', plain(d.customers())),
          const FieldLabel('Odometer now (km)'),
          FxText(
            key: const ValueKey('f-reading'),
            controller: c('reading'),
            number: true,
            hint: '${FleetData.fmt(v.meter)} or more',
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Muted(
              reading.isNotEmpty && r >= v.meter
                  ? 'Distance: ${FleetData.fmt(r - v.meter)} km'
                  : 'You started at ${FleetData.fmt(v.meter)} km',
            ),
          ),
          const FieldLabel('Amount charged'),
          FxText(
            key: const ValueKey('f-amount'),
            controller: c('amount'),
            number: true,
            hint: 'e.g. 15000',
          ),
          if (_rateHint().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Muted(_rateHint()),
            ),
          const FieldLabel('How does the client pay?'),
          select('pay', const [
            ('Invoice', 'Invoice (the office bills them)'),
            ('Cash', 'I collect it on delivery'),
          ], hint: null),
          const FieldLabel('Delivery note number', note: 'optional'),
          FxText(key: const ValueKey('f-note'), controller: c('note')),
          const FieldLabel('Is the truck back empty after this delivery?'),
          select('empty', const [
            ('No', 'No, still carrying'),
            ('Yes', 'Yes, back empty'),
          ], hint: null),
          if (val('empty') == 'Yes') ...[
            const FieldLabel('Odometer when back at base (km)'),
            FxText(
              key: const ValueKey('f-home'),
              controller: c('home'),
              number: true,
            ),
          ],
        ];
      case 'fuel':
        return [
          const FieldLabel('Litres put in'),
          FxText(
            key: const ValueKey('f-litres'),
            controller: c('litres'),
            number: true,
            hint: 'e.g. 120',
          ),
          const FieldLabel('Where?'),
          select('station', plain(d.stations())),
          FieldLabel(v.meterLabel),
          FxText(
            key: const ValueKey('f-reading'),
            controller: c('reading'),
            number: true,
          ),
          const FieldLabel('Photo of slip', note: 'optional'),
          PhotoField(
            path: _photo,
            onChanged: (p) => setState(() => _photo = p),
          ),
        ];
      case 'expense':
        return [
          const FieldLabel('What was it for?'),
          select('category', plain(d.settingStrings('expenseCats'))),
          const FieldLabel('How much?'),
          FxText(
            key: const ValueKey('f-amount'),
            controller: c('amount'),
            number: true,
            hint: 'e.g. 80',
          ),
          const FieldLabel('Note', note: 'optional'),
          FxText(key: const ValueKey('f-note'), controller: c('note')),
          const FieldLabel('Photo of receipt', note: 'optional'),
          PhotoField(
            path: _photo,
            onChanged: (p) => setState(() => _photo = p),
          ),
        ];
      case 'project':
        return [
          const FieldLabel('Which project?'),
          select('project', [
            for (final p in d.activeProjects()) ('${p['id']}', '${p['name']}'),
          ]),
          const FieldLabel('Hours worked today'),
          FxText(
            key: const ValueKey('f-hours'),
            controller: c('hours'),
            number: true,
            hint: 'e.g. 8',
          ),
          const FieldLabel('How much did you move or do?', note: 'optional'),
          FxText(
            key: const ValueKey('f-output'),
            controller: c('output'),
            number: true,
          ),
          const FieldLabel('Unit'),
          select(
            'unit',
            plain(const ['Loads', 'Tonnes', 'm³', 'Km', 'Hours', 'Other']),
            hint: null,
          ),
          const FieldLabel('Hours lost to breakdown', note: 'optional'),
          FxText(
            key: const ValueKey('f-breakdown'),
            controller: c('breakdown'),
            number: true,
            hint: '0',
          ),
        ];
      default:
        return [
          const FieldLabel('What happened?'),
          select(
            'kind',
            plain(const [
              'Breakdown',
              'Tyre',
              'Accident or damage',
              'Load problem',
              'Fuel problem',
              'Other',
            ]),
          ),
          const FieldLabel('Is it safe to keep working?'),
          YesNo(
            value: _sel['safe'],
            onChanged: (x) => setState(() => _sel['safe'] = x),
          ),
          const FieldLabel('Tell us what happened', note: 'optional'),
          FxText(
            key: const ValueKey('f-desc'),
            controller: c('desc'),
            lines: 3,
          ),
          const FieldLabel('Photo', note: 'optional'),
          PhotoField(
            path: _photo,
            onChanged: (p) => setState(() => _photo = p),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Fx.bg,
      appBar: AppBar(
        backgroundColor: Fx.brand,
        foregroundColor: Colors.white,
        title: const Text(
          'QaliFleet Driver',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          H2(_formTitles[widget.kind]!),
          VehicleCard(widget.vehicle),
          if (_error != null) ErrBox(_error!),
          ..._fields(),
          MainButton('Save', onPressed: _submit, busy: _busy),
          LinkButton('Cancel', onPressed: () => context.go('/fleet/driver')),
        ],
      ),
    );
  }
}

// ── renew a document, book an inspection ─────────────────────────────────────

class RenewListScreen extends ConsumerWidget {
  const RenewListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _WithFleet(
    builder: (context, d, driver) {
      final v = d.myVehicle(driver);
      final list = d.docsForMe(driver);
      final blocks = v == null ? <DriveBlock>[] : d.blockedFor(v.id);
      final booking = v == null ? null : d.bookingCover(v.id);
      final mine = d
          .list('renewRequests')
          .where(
            (r) => r['submittedBy'] == driver && r['status'] != 'Approved',
          );
      return PortalScaffold(
        title: 'QaliFleet Driver',
        tabs: _tabs(context, 'home'),
        children: [
          const H2('Renew a document'),
          const Muted(
            'When a document has been renewed, enter its new dates and a photo or scan of it. '
            'The office approves it before it takes effect.',
          ),
          for (final r in mine)
            FxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r['item']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  Muted(
                    r['status'] == 'Pending'
                        ? 'Waiting for approval'
                        : 'Rejected: ${FleetData.str(r, 'reason') ?? 'no reason given'}',
                  ),
                ],
              ),
            ),
          for (final b in blocks.where((b) => b.reason == 'missing'))
            FxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.item,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  Muted(
                    'None is on file for ${d.ownerName(v!.id)}. The vehicle cannot be driven until one is entered.',
                  ),
                  MainButton(
                    'Enter certificate',
                    light: true,
                    onPressed: () =>
                        context.push('/fleet/driver/renew/new', extra: b.item),
                  ),
                ],
              ),
            ),
          if (blocks.any((b) => b.key == 'INSPECTION'))
            FxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Annual inspection',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                  const Muted(
                    'Book the vehicle for inspection and add the proof of booking. '
                    'Driving is allowed until the booked date.',
                  ),
                  MainButton(
                    'Book inspection',
                    light: true,
                    onPressed: () => context.push('/fleet/driver/book'),
                  ),
                ],
              ),
            ),
          if (booking != null)
            FxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Inspection booked',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                  Muted(
                    'Booked for ${FleetData.fmtDate(FleetData.str(booking, 'bookedFor'))} at '
                    '${FleetData.str(booking, 'venue') ?? 'venue not given'} with proof on file. '
                    'Driving is allowed until then.',
                  ),
                ],
              ),
            ),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Muted(
                'No documents to renew for your vehicle or yourself.',
              ),
            ),
          for (final m in list)
            Builder(
              builder: (context) {
                final st = d.mandStatus(m);
                final expires = FleetData.str(m, 'expires');
                return FxCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m['item']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                      Muted(
                        '${d.ownerName(FleetData.str(m, 'owner'))}${expires == null ? '' : ' · ends ${FleetData.fmtDate(expires)}'}',
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Pill(st.t, c: st.c),
                      ),
                      MainButton(
                        'Renew this',
                        light: true,
                        onPressed: () =>
                            context.push('/fleet/driver/renew/${m['id']}'),
                      ),
                    ],
                  ),
                );
              },
            ),
          LinkButton('Back', onPressed: () => context.go('/fleet/driver')),
        ],
      );
    },
  );
}

class RenewFormScreen extends ConsumerStatefulWidget {
  const RenewFormScreen({super.key, required this.mandId, this.newItem});

  /// The document being renewed, or 'new' with [newItem] for a missing one.
  final String mandId;
  final String? newItem;

  @override
  ConsumerState<RenewFormScreen> createState() => _RenewFormState();
}

class _RenewFormState extends ConsumerState<RenewFormScreen> {
  String? _starts;
  String? _ends;
  final _ref = TextEditingController();
  String? _scan;
  String? _error;

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _WithFleet(
    builder: (context, d, driver) {
      final v = d.myVehicle(driver);
      final Json? m = widget.mandId == 'new'
          ? (widget.newItem == null || v == null
                ? null
                : {'id': null, 'item': widget.newItem, 'owner': v.id})
          : d
                .list('mandatories')
                .where((x) => x['id'] == widget.mandId)
                .firstOrNull;
      if (m == null) {
        return PortalScaffold(
          title: 'QaliFleet Driver',
          children: [
            const ErrBox(
              'This document is no longer on the register. Please tell the office.',
            ),
            LinkButton(
              'Back',
              onPressed: () => context.go('/fleet/driver/renew'),
            ),
          ],
        );
      }
      Future<void> submit() async {
        try {
          if (_starts == null || _ends == null) {
            throw const ValidationError(
              'Please enter the start and end dates.',
            );
          }
          if (_ends!.compareTo(_starts!) < 0) {
            throw const ValidationError(
              'The end date is before the start date.',
            );
          }
          if (_scan == null) {
            throw const ValidationError(
              'Please take a photo or add a scan of the document.',
            );
          }
        } on ValidationError catch (e) {
          setState(() => _error = e.message);
          return;
        }
        final data = {
          'mandId': m['id'],
          'item': m['item'],
          'starts': _starts,
          'ends': _ends,
          'ref': _ref.text.trim(),
          'fileName': _scan!.split('/').last,
          'fileData': _scan,
        };
        await _entry(ref, 'renewal', v, data);
        if (!context.mounted) return;
        toast(context, 'Renewal sent for approval');
        context.go('/fleet/driver');
      }

      return PortalScaffold(
        title: 'QaliFleet Driver',
        children: [
          H2('Renew: ${m['item']}'),
          Muted(
            '${d.ownerName(FleetData.str(m, 'owner'))}. Copy the dates printed on the new document.',
          ),
          if (_error != null) ErrBox(_error!),
          const FieldLabel('Start date'),
          FxDate(value: _starts, onChanged: (x) => setState(() => _starts = x)),
          const FieldLabel('End date'),
          FxDate(value: _ends, onChanged: (x) => setState(() => _ends = x)),
          const FieldLabel('Certificate or policy number', note: 'optional'),
          FxText(controller: _ref),
          const FieldLabel('Photo or scan of the document'),
          PhotoField(path: _scan, onChanged: (p) => setState(() => _scan = p)),
          MainButton('Send renewal', onPressed: submit),
          LinkButton(
            'Cancel',
            onPressed: () => context.go('/fleet/driver/renew'),
          ),
        ],
      );
    },
  );
}

class BookInspectionScreen extends ConsumerStatefulWidget {
  const BookInspectionScreen({super.key});

  @override
  ConsumerState<BookInspectionScreen> createState() => _BookState();
}

class _BookState extends ConsumerState<BookInspectionScreen> {
  String? _date;
  final _venue = TextEditingController();
  final _ref = TextEditingController();
  String? _proof;
  String? _error;

  @override
  void dispose() {
    _venue.dispose();
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _WithFleet(
    builder: (context, d, driver) {
      final v = d.myVehicle(driver);
      Future<void> submit() async {
        try {
          if (v == null) {
            throw const ValidationError('No vehicle is assigned to you.');
          }
          if (_date == null) {
            throw const ValidationError('Please enter the inspection date.');
          }
          if (_venue.text.trim().isEmpty) {
            throw const ValidationError('Please enter the inspection venue.');
          }
          if (_proof == null) {
            throw const ValidationError(
              'Please add the proof of booking. A booking without proof does not allow driving.',
            );
          }
        } on ValidationError catch (e) {
          setState(() => _error = e.message);
          return;
        }
        final data = {
          'bookedFor': _date,
          'venue': _venue.text.trim(),
          'ref': _ref.text.trim(),
          'fileName': _proof!.split('/').last,
          'fileData': _proof,
        };
        await _entry(ref, 'booking', v, data);
        if (!context.mounted) return;
        toast(context, 'Booking sent');
        context.go('/fleet/driver');
      }

      return PortalScaffold(
        title: 'QaliFleet Driver',
        children: [
          const H2('Book annual inspection'),
          const Muted(
            'Enter the date the vehicle is booked for inspection and a photo or scan of the booking. '
            'Driving is allowed until that date.',
          ),
          if (_error != null) ErrBox(_error!),
          const FieldLabel('Inspection date booked'),
          FxDate(value: _date, onChanged: (x) => setState(() => _date = x)),
          const FieldLabel('Venue (inspection centre)'),
          FxText(controller: _venue),
          const FieldLabel('Booking reference', note: 'optional'),
          FxText(controller: _ref),
          const FieldLabel('Proof of booking (photo or scan)'),
          PhotoField(
            path: _proof,
            onChanged: (p) => setState(() => _proof = p),
          ),
          MainButton('Send booking', onPressed: submit),
          LinkButton(
            'Cancel',
            onPressed: () => context.go('/fleet/driver/renew'),
          ),
        ],
      );
    },
  );
}

// ── end-of-day cash ──────────────────────────────────────────────────────────

class CashScreen extends ConsumerStatefulWidget {
  const CashScreen({super.key});

  @override
  ConsumerState<CashScreen> createState() => _CashState();
}

class _CashRow {
  _CashRow(this.trip, {String cash = ''})
    : cash = TextEditingController(text: cash);
  final Json trip;
  final TextEditingController cash;
  final direct = TextEditingController();
  String? mode;
  String? expected;
}

class _CashState extends ConsumerState<CashScreen> {
  List<_CashRow>? _rows;
  String? _error;

  @override
  void dispose() {
    for (final r in _rows ?? const <_CashRow>[]) {
      r.cash.dispose();
      r.direct.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _WithFleet(
    builder: (context, d, driver) {
      _rows ??= [
        for (final t in d.cashDue(driver))
          _CashRow(
            t,
            cash: (!d.declared(t) && t['payMode'] == 'Cash')
                ? FleetData.n(
                    t['revenue'],
                  ).toStringAsFixed(FleetData.n(t['revenue']) % 1 == 0 ? 0 : 2)
                : '',
          )..expected = d.expectedOf(t),
      ];
      final rows = _rows!;
      final waiting = d.cashWaiting(driver);
      final rejected = d.cashRejected(driver);

      if (rows.isEmpty) {
        return PortalScaffold(
          title: 'QaliFleet Driver',
          tabs: _tabs(context, 'home'),
          children: [
            const H2('End-of-day cash'),
            if (waiting > 0)
              DoneBox('$waiting payment(s) waiting for the office to confirm.'),
            const Muted('Nothing else to declare today.'),
            LinkButton('Back', onPressed: () => context.go('/fleet/driver')),
          ],
        );
      }

      String left(_CashRow r) {
        if (r.cash.text.isEmpty || r.direct.text.isEmpty) return '';
        final l =
            d.baseOwed(r.trip) -
            FleetData.n(r.cash.text) -
            FleetData.n(r.direct.text);
        return l > 0.005
            ? 'Still owed: ${FleetData.fmt(l)} (enter the expected payment date)'
            : l < -0.005
            ? 'More than owed: ${FleetData.fmt(-l)}'
            : 'Fully paid';
      }

      Future<void> submit() async {
        try {
          final items = <Json>[];
          for (final r in rows) {
            final t = r.trip;
            if (r.cash.text.isEmpty || r.direct.text.isEmpty) {
              throw const ValidationError(
                'Enter the cash received and the direct payments for every delivery. Use 0 where there was none.',
              );
            }
            final cash = FleetData.n(r.cash.text);
            final direct = FleetData.n(r.direct.text);
            final l = d.baseOwed(t) - cash - direct;
            if (l < -0.005) {
              throw ValidationError(
                'The cash and direct payments for ${t['from'] ?? 'a delivery'} → ${t['to'] ?? ''} '
                'are more than the amount owed.',
              );
            }
            if (l > 0.005 && r.expected == null) {
              throw const ValidationError(
                'Enter the expected payment date for every amount still owed.',
              );
            }
            items.add({
              'tripId': t['id'],
              'cash': cash,
              'direct': direct,
              'mode': r.mode ?? '',
              'expected': l > 0.005 ? r.expected : null,
            });
          }
          final v = d.myVehicle(driver);
          await _entry(ref, 'cash', v, {'items': items});
          if (!context.mounted) return;
          toast(context, 'Cash declared');
          context.go('/fleet/driver');
        } on ValidationError catch (e) {
          setState(() => _error = e.message);
        }
      }

      return PortalScaffold(
        title: 'QaliFleet Driver',
        tabs: _tabs(context, 'home'),
        children: [
          const H2('End-of-day cash'),
          if (waiting > 0)
            DoneBox('$waiting payment(s) waiting for the office to confirm.'),
          for (final x in rejected)
            ErrBox(
              'Rejected: ${x['reason'] ?? ''}. Please declare it again below.',
            ),
          const Muted(
            'For each delivery, enter the cash you received and what the client paid directly. '
            'If anything is still owed, enter when it will be paid.',
          ),
          if (_error != null) ErrBox(_error!),
          for (final r in rows)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Fx.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${FleetData.fmtDate(FleetData.str(r.trip, 'end'))} · ${r.trip['from'] ?? ''} → ${r.trip['to'] ?? ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  Muted(
                    '${r.trip['customer'] ?? ''} · bill ${FleetData.fmt(FleetData.n(r.trip['revenue']))}'
                    '${d.declared(r.trip) ? ' · owed from earlier: ${FleetData.fmt(d.balanceOf(r.trip))}' : ''}',
                    size: 14,
                  ),
                  const FieldLabel('Cash received'),
                  FxText(
                    controller: r.cash,
                    number: true,
                    onChanged: (_) => setState(() {}),
                  ),
                  const FieldLabel('Paid directly by the client (0 if none)'),
                  FxText(
                    controller: r.direct,
                    number: true,
                    onChanged: (_) => setState(() {}),
                  ),
                  const FieldLabel('How was it paid directly?'),
                  FxSelect(
                    value: r.mode,
                    hint: 'None',
                    options: const [
                      ('Bank transfer', 'Bank transfer'),
                      ('M-Pesa', 'M-Pesa'),
                      ('Cheque', 'Cheque'),
                      ('Other', 'Other'),
                    ],
                    onChanged: (x) => setState(() => r.mode = x),
                  ),
                  if (left(r).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Muted(left(r)),
                    ),
                  const FieldLabel('Expected payment date (if still owed)'),
                  FxDate(
                    value: r.expected,
                    onChanged: (x) => setState(() => r.expected = x),
                  ),
                ],
              ),
            ),
          MainButton('Send end-of-day cash', onPressed: submit),
          LinkButton('Cancel', onPressed: () => context.go('/fleet/driver')),
        ],
      );
    },
  );
}

// ── my entries ───────────────────────────────────────────────────────────────

class MyEntriesScreen extends ConsumerWidget {
  const MyEntriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _WithFleet(
    builder: (context, d, driver) {
      final list = d.entriesOf(driver);
      return PortalScaffold(
        title: 'QaliFleet Driver',
        onSignOut: () => _signOut(ref),
        tabs: _tabs(context, 'mine'),
        children: [
          const H2('My entries'),
          if (list.isEmpty) const Muted('Nothing saved yet.'),
          for (final e in list)
            FxCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              FleetData.entryLabels[e['type']] ??
                              '${e['type']}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          text: ' · ${e['date']}',
                          style: const TextStyle(color: Fx.muted),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 18),
                  ),
                  Muted(d.summary(e)),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Pill('Sent to office'),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
