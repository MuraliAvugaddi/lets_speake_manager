// =========================================================================
// 🗂️ MY ATTENDANCE — office staff (owner / manager / accountant / quality)
//
//   • one big "Mark attendance" button — no location needed
//     on time (office start + grace minutes) = Present, after that = Late
//   • my days this month (Present / Late)
//   • owner / manager also see: the whole office team today + set office time
//   Uses: POST /api/staff/attendance/mark
//         GET  /api/staff/attendance/me?month=
//         GET  /api/staff/attendance            (owner / manager)
//         GET  /api/staff/attendance/month      (owner / manager — whole team, one month)
//         PUT  /api/staff/attendance/settings   (owner / manager)
// =========================================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:lets_speake_manager/Api/admin_role.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

Color _statusColor(String s) =>
    s == 'Present' ? _green : (s == 'Late' ? _amber : _red);

class AdminMyAttendanceScreen extends StatefulWidget {
  final bool embedded;
  const AdminMyAttendanceScreen({super.key, this.embedded = false});

  @override
  State<AdminMyAttendanceScreen> createState() =>
      _AdminMyAttendanceScreenState();
}

class _AdminMyAttendanceScreenState extends State<AdminMyAttendanceScreen> {
  bool _loading = true;
  bool _marking = false;
  String? _error;
  Map<String, dynamic> _me = {};
  Map<String, dynamic> _team = {};
  Map<String, dynamic> _teamMonth = {};
  String _teamView = 'today'; // today | month
  late String _month = _thisMonth();

  bool get _isBoss => AdminRole.isOwnerOrManager;

  static String _thisMonth() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  String _monthLabel(String ym) {
    final p = ym.split('-');
    final m = int.tryParse(p.length > 1 ? p[1] : '') ?? 1;
    return '${_months[(m - 1).clamp(0, 11)]} ${p[0]}';
  }

  String _shiftMonth(String ym, int by) {
    final p = ym.split('-');
    var y = int.parse(p[0]);
    var m = int.parse(p[1]) + by;
    while (m < 1) {
      m += 12;
      y--;
    }
    while (m > 12) {
      m -= 12;
      y++;
    }
    return '$y-${m.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final r = await http
        .get(
          Uri.parse('${ApiEndpoints.baseUrl}$path'),
          headers: ApiHeaders.auth(),
        )
        .timeout(const Duration(seconds: 30));
    final d = jsonDecode(r.body);
    if (r.statusCode != 200)
      throw (d is Map ? d['message'] : null) ?? 'Could not load';
    return Map<String, dynamic>.from(d);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _get('/staff/attendance/me?month=$_month'),
        if (_isBoss) _get('/staff/attendance'),
        if (_isBoss)
          _get(
            '/staff/attendance/month?month=$_month',
          ).catchError((_) => <String, dynamic>{}),
      ]);
      _me = results[0];
      if (_isBoss && results.length > 2) {
        _team = results[1];
        _teamMonth = results[2];
      }
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  void _toast(String msg, Color c) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: c,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _mark() async {
    setState(() => _marking = true);
    try {
      final r = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}/staff/attendance/mark'),
            headers: ApiHeaders.json(),
            body: '{}',
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['message'] : null) ?? 'Could not mark';
      final status = (d['today'] is Map ? d['today']['status'] : '') ?? '';
      _toast('${d['message'] ?? 'Done'}', status == 'Late' ? _amber : _green);
      await _load();
    } catch (e) {
      _toast(e.toString(), _red);
    }
    if (mounted) setState(() => _marking = false);
  }

  Future<void> _editTime() async {
    final s = Map<String, dynamic>.from(_me['settings'] ?? {});
    TimeOfDay parse(String v, int h, int m) {
      final p = v.split(':');
      return TimeOfDay(
        hour: int.tryParse(p[0]) ?? h,
        minute: int.tryParse(p.length > 1 ? p[1] : '') ?? m,
      );
    }

    var morning = parse(
      '${s['morningStart'] ?? s['startTime'] ?? '05:30'}',
      5,
      30,
    );
    var afternoon = parse('${s['afternoonStart'] ?? '15:30'}', 15, 30);
    var grace = ((s['graceMinutes'] ?? 0) as num).toInt();
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(
          builder: (ctx, setD) {
            Widget timeRow(
              String title,
              IconData icon,
              TimeOfDay t,
              void Function(TimeOfDay) set,
            ) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: _navy),
              title: Text(
                title,
                style: GoogleFonts.poppins(fontSize: 13, color: _secondary),
              ),
              subtitle: Text(
                t.format(ctx),
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _text,
                ),
              ),
              trailing: const Icon(Icons.edit_rounded, size: 18),
              onTap: () async {
                final v = await showTimePicker(context: ctx, initialTime: t);
                if (v != null) setD(() => set(v));
              },
            );
            return AlertDialog(
              backgroundColor: Colors.white,
              title: Text(
                'Office attendance time',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  color: _text,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  timeRow(
                    'Morning — mark before',
                    Icons.wb_twilight_rounded,
                    morning,
                    (v) => morning = v,
                  ),
                  timeRow(
                    'Afternoon — mark before',
                    Icons.wb_sunny_rounded,
                    afternoon,
                    (v) => afternoon = v,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    grace == 0
                        ? 'No extra minutes'
                        : 'Still on time $grace min after',
                    style: GoogleFonts.poppins(fontSize: 13, color: _text),
                  ),
                  Slider(
                    value: grace.toDouble(),
                    min: 0,
                    max: 60,
                    divisions: 12,
                    label: '$grace min',
                    activeColor: _navy,
                    onChanged: (v) => setD(() => grace = v.round()),
                  ),
                  Text(
                    'After that the button marks Late (minutes late are shown).\nBefore 12:00 noon = morning, after = afternoon.',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      color: _secondary,
                    ),
                  ),
                  if (err != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        err!,
                        style: GoogleFonts.poppins(fontSize: 12, color: _red),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: () {
                    if (morning.hour >= 12)
                      return setD(
                        () => err = 'Morning time must be before 12:00 noon',
                      );
                    if (afternoon.hour < 12)
                      return setD(
                        () => err = 'Afternoon time must be after 12:00 noon',
                      );
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (ok != true) return;
    String hhmm(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    try {
      final r = await http
          .put(
            Uri.parse('${ApiEndpoints.baseUrl}/staff/attendance/settings'),
            headers: ApiHeaders.json(),
            body: jsonEncode({
              'morningStart': hhmm(morning),
              'afternoonStart': hhmm(afternoon),
              'graceMinutes': grace,
            }),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['message'] : null) ?? 'Could not save';
      _toast('${d['message'] ?? 'Saved'}', _green);
      _load();
    } catch (e) {
      _toast(e.toString(), _red);
    }
  }

  // ───────── month helpers ─────────
  void _goMonth(int by) {
    final next = _shiftMonth(_month, by);
    if (next.compareTo(_thisMonth()) > 0) return;
    setState(() => _month = next);
    _load();
  }

  Widget _monthNav() {
    final isNow = _month == _thisMonth();
    Widget arrow(IconData i, VoidCallback? f) => InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: f,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: f == null ? Colors.transparent : _navy.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(i, size: 20, color: f == null ? _border : _navy),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        arrow(Icons.chevron_left_rounded, () => _goMonth(-1)),
        SizedBox(
          width: 132,
          child: Text(
            _monthLabel(_month),
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: _text,
            ),
          ),
        ),
        arrow(Icons.chevron_right_rounded, isNow ? null : () => _goMonth(1)),
      ],
    );
  }

  /// day key "DD-MM-YYYY" → status for one person: Present | Late | Absent | Off | Future | Today
  String _dayState(DateTime d, Map<String, dynamic> days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final k =
        '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
    final r = days[k];
    if (r is Map && r['status'] != null) return '${r['status']}';
    if (d.isAfter(today)) return 'Future';
    if (d.weekday == DateTime.sunday) return 'Off';
    if (d == today) return 'Today';
    return 'Absent';
  }

  Color _cellColor(String st) {
    switch (st) {
      case 'Present':
        return _green;
      case 'Late':
        return _amber;
      case 'Partial': // one shift marked, the other missing
        return const Color(0xFF7FB8E0);
      case 'Absent':
        return _red;
      case 'Today':
        return _navy;
      default:
        return const Color(0xFFE7EEF3);
    }
  }

  /// 🗓️ Month calendar: one coloured square per day (Mon → Sun)
  Widget _calendar(Map<String, dynamic> days, {double cell = 38}) {
    final p = _month.split('-');
    final y = int.parse(p[0]), m = int.parse(p[1]);
    final first = DateTime(y, m, 1);
    final count = DateTime(y, m + 1, 0).day;
    final lead = first.weekday - 1; // Monday first
    const heads = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final cells = <Widget>[
      for (final h in heads)
        Center(
          child: Text(
            h,
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _secondary,
            ),
          ),
        ),
      for (int i = 0; i < lead; i++) const SizedBox(),
      for (int d = 1; d <= count; d++)
        () {
          final date = DateTime(y, m, d);
          final st = _dayState(date, days);
          final c = _cellColor(st);
          final strong =
              st == 'Present' ||
              st == 'Late' ||
              st == 'Absent' ||
              st == 'Partial';
          final k =
              '${d.toString().padLeft(2, '0')}-${m.toString().padLeft(2, '0')}-$y';
          final r = days[k];
          String shiftTip(String name, dynamic x) => x is Map
              ? '$name: ${x['status']} ${x['time']}${(x['lateByMinutes'] ?? 0) > 0 ? ' (${x['lateByMinutes']} min late)' : ''}'
              : '$name: not marked';
          final tip = r is Map
              ? (r.containsKey('morning') || r.containsKey('afternoon')
                    ? '$k\n${shiftTip('Morning', r['morning'])}\n${shiftTip('Afternoon', r['afternoon'])}'
                    : '$k • ${r['status']} at ${r['time']}${(r['lateByMinutes'] ?? 0) > 0 ? ' (${r['lateByMinutes']} min late)' : ''}')
              : '$k • ${st == 'Off'
                    ? 'Sunday'
                    : st == 'Future'
                    ? '—'
                    : st == 'Today'
                    ? 'Today — not marked yet'
                    : 'Not marked'}';
          return Tooltip(
            message: tip,
            child: Container(
              decoration: BoxDecoration(
                color: strong
                    ? c.withValues(alpha: 0.14)
                    : (st == 'Today' ? Colors.white : c),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: strong
                      ? c.withValues(alpha: 0.55)
                      : (st == 'Today' ? _navy : Colors.transparent),
                  width: st == 'Today' ? 1.5 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                '$d',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: strong || st == 'Today'
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: strong ? c : (st == 'Today' ? _navy : _secondary),
                ),
              ),
            ),
          );
        }(),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 1.15,
      children: cells,
    );
  }

  Widget _legend() {
    Widget dot(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(t, style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        dot(_green, 'Present'),
        dot(_amber, 'Late'),
        dot(const Color(0xFF7FB8E0), 'One shift missing'),
        dot(_red, 'Absent'),
        dot(const Color(0xFFE7EEF3), 'Sunday / later'),
      ],
    );
  }

  Widget _stat(String value, String label, Color c) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: _secondary,
            ),
          ),
        ],
      ),
    ),
  );

  /// counts for a days-map inside the selected month
  Map<String, int> _countsOf(Map<String, dynamic> days) {
    final p = _month.split('-');
    final y = int.parse(p[0]), m = int.parse(p[1]);
    int pr = 0, la = 0, ab = 0;
    for (int d = 1; d <= DateTime(y, m + 1, 0).day; d++) {
      final st = _dayState(DateTime(y, m, d), days);
      if (st == 'Present') pr++;
      if (st == 'Late' || st == 'Partial')
        la++; // one shift missing counts with late
      if (st == 'Absent') ab++;
    }
    return {'present': pr, 'late': la, 'absent': ab};
  }

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
      boxShadow: [
        BoxShadow(
          color: _navy.withValues(alpha: 0.04),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final wide = w >= 1000;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !widget.embedded,
        leading:
            widget.embedded &&
                AdminShellNavigation.shouldShowMenuButton(context)
            ? IconButton(
                icon: AdminMenuIcon(Icons.menu_rounded),
                onPressed: AdminShellNavigation.openDrawer,
              )
            : null,
        titleSpacing:
            widget.embedded &&
                !AdminShellNavigation.shouldShowMenuButton(context)
            ? 20.0
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'My Attendance',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              'Office staff • mark twice: morning + afternoon',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
          if (_isBoss)
            IconButton(
              tooltip: 'Office time',
              onPressed: _editTime,
              icon: const Icon(Icons.settings_rounded, color: _text),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, color: _text),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _navy))
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 44,
                    color: _secondary,
                  ),
                  const SizedBox(height: 8),
                  Text(_error!, style: GoogleFonts.poppins(color: _secondary)),
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  w >= 700 ? 22 : 12,
                  16,
                  w >= 700 ? 22 : 12,
                  40,
                ),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: wide
                          // 💻 laptop: left = me (today + my month) • right = team
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 400,
                                  child: Column(
                                    children: [
                                      _todayCard(),
                                      const SizedBox(height: 16),
                                      _monthCard(),
                                    ],
                                  ),
                                ),
                                if (_isBoss) ...[
                                  const SizedBox(width: 16),
                                  Expanded(child: _teamCard()),
                                ],
                              ],
                            )
                          // 📱 phone: one column
                          : Column(
                              children: [
                                _todayCard(),
                                const SizedBox(height: 14),
                                if (_isBoss) ...[
                                  _teamCard(),
                                  const SizedBox(height: 14),
                                ],
                                _monthCard(),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  // "379 min late" → "6 h 19 m late"
  String _lateText(dynamic m) {
    final n = (m is num) ? m.toInt() : int.tryParse('$m') ?? 0;
    if (n <= 0) return '';
    if (n < 60) return '$n min late';
    return '${n ~/ 60} h${n % 60 > 0 ? ' ${n % 60} m' : ''} late';
  }

  String _todayLabel() {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final d = DateTime.now();
    return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
  }

  Widget _todayCard() {
    final s = Map<String, dynamic>.from(_me['settings'] ?? {});
    final ts = _me['todayShifts'] is Map
        ? Map<String, dynamic>.from(_me['todayShifts'])
        : <String, dynamic>{};
    Map<String, dynamic>? of(String k) =>
        ts[k] is Map ? Map<String, dynamic>.from(ts[k]) : null;
    final now =
        '${s['shift'] ?? (DateTime.now().hour < 12 ? 'morning' : 'afternoon')}';
    final current =
        of(now) ??
        (_me['today'] is Map ? Map<String, dynamic>.from(_me['today']) : null);
    final nowName = now == 'morning' ? 'Morning' : 'Afternoon';

    // one shift = one clean tile: icon square • name • deadline • status
    Widget shiftTile(String key, IconData icon, String name, String until) {
      final r = of(key);
      final isNow = key == now;
      final later = key == 'afternoon' && now == 'morning';
      final missed = key == 'morning' && now == 'afternoon' && r == null;
      final st = r != null
          ? '${r['status']}'
          : (missed ? 'Missed' : (later ? 'Later' : 'Open'));
      final c = r != null
          ? _statusColor(st)
          : (missed ? _red : (isNow ? _navy : _secondary));
      final big = r != null
          ? '${r['time']}'
          : (missed ? 'Missed' : (later ? 'Opens 12 PM' : 'Not marked'));
      final small = r != null
          ? (st == 'Late' ? _lateText(r['lateByMinutes']) : 'On time')
          : 'Deadline $until';
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isNow ? Colors.white : _bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isNow ? _navy.withValues(alpha: 0.45) : _border,
              width: isNow ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 17, color: c),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _text,
                      ),
                    ),
                  ),
                  if (isNow)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _navy,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'NOW',
                        style: GoogleFonts.poppins(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                big,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: r != null ? _text : c,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (r != null) ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Expanded(
                    child: Text(
                      r != null
                          ? '$st${small.isNotEmpty && st == 'Late' ? ' • $small' : ''}'
                          : small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: r != null ? c : _secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final done = current != null;
    final cc = done ? _statusColor('${current['status']}') : _navy;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // header: Today • date
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Today',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _text,
                      ),
                    ),
                    Text(
                      _todayLabel(),
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: _secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$nowName shift',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                shiftTile(
                  'morning',
                  Icons.wb_twilight_rounded,
                  'Morning',
                  '${s['morningUntil'] ?? '5:30 AM'}',
                ),
                const SizedBox(width: 10),
                shiftTile(
                  'afternoon',
                  Icons.light_mode_outlined,
                  'Afternoon',
                  '${s['afternoonUntil'] ?? '3:30 PM'}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (done)
            // marked: calm status strip instead of a giant icon
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: cc.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border(left: BorderSide(color: cc, width: 4)),
              ),
              child: Row(
                children: [
                  Icon(
                    current['status'] == 'Late'
                        ? Icons.schedule_rounded
                        : Icons.check_circle_rounded,
                    color: cc,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$nowName marked ${current['status'] == 'Late' ? 'late' : 'on time'} at ${current['time']}',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _text,
                          ),
                        ),
                        Text(
                          now == 'morning'
                              ? 'Afternoon opens after 12:00 noon.'
                              : 'You are done for today.',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: _secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _marking ? null : _mark,
                icon: _marking
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.4,
                        ),
                      )
                    : const Icon(Icons.fingerprint_rounded, size: 24),
                label: Text(
                  'Mark ${nowName.toLowerCase()} attendance',
                  style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'One tap • no location needed',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary),
            ),
          ],
        ],
      ),
    );
  }

  // ═════════ 👥 OFFICE TEAM: Today | This month ═════════
  Widget _teamCard() {
    Widget seg(String key, String label) {
      final on = _teamView == key;
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _teamView = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: on ? _navy : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: on ? Colors.white : _navy,
            ),
          ),
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.groups_rounded, color: _navy, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Office team',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: _text,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [seg('today', 'Today'), seg('month', 'Month')],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_teamView == 'today') ..._teamToday() else ..._teamMonthView(),
        ],
      ),
    );
  }

  List<Widget> _teamToday() {
    final people = List<Map<String, dynamic>>.from(
      (_team['people'] ?? []).map((p) => Map<String, dynamic>.from(p)),
    );
    final focus = '${_team['shift'] ?? 'morning'}';
    Widget pill(IconData icon, String name, dynamic x) {
      final m = x is Map
          ? Map<String, dynamic>.from(x)
          : <String, dynamic>{'status': 'Absent'};
      final st = '${m['status'] ?? 'Absent'}';
      final c = st == 'Absent' ? _secondary : _statusColor(st);
      return Tooltip(
        message: st == 'Absent'
            ? '$name: not marked'
            : '$name: $st at ${m['time']}',
        child: Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: st == 'Absent' ? Colors.white : c.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: st == 'Absent' ? _border : c.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: c),
              const SizedBox(width: 5),
              Text(
                st == 'Absent' ? '—' : '${m['time']}',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: c,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          focus == 'morning' ? 'Morning shift • now' : 'Afternoon shift • now',
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _secondary,
            letterSpacing: 0.2,
          ),
        ),
      ),
      Row(
        children: [
          _stat('${_team['present'] ?? 0}', 'Present', _green),
          const SizedBox(width: 8),
          _stat('${_team['late'] ?? 0}', 'Late', _amber),
          const SizedBox(width: 8),
          _stat('${_team['absent'] ?? 0}', 'Not yet', _red),
        ],
      ),
      const SizedBox(height: 10),
      if (people.isEmpty)
        Text(
          'No office staff',
          style: GoogleFonts.poppins(color: _secondary, fontSize: 12),
        ),
      for (final p in people)
        _personRow(
          p,
          // morning • afternoon (older server: one pill)
          trailing: p.containsKey('morning')
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    pill(Icons.wb_twilight_rounded, 'Morning', p['morning']),
                    pill(
                      Icons.light_mode_outlined,
                      'Afternoon',
                      p['afternoon'],
                    ),
                  ],
                )
              : Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(
                      '${p['status']}',
                    ).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    p['status'] == 'Absent'
                        ? 'Not marked'
                        : '${p['status']} • ${p['time']}',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _statusColor('${p['status']}'),
                    ),
                  ),
                ),
        ),
    ];
  }

  List<Widget> _teamMonthView() {
    final people = List<Map<String, dynamic>>.from(
      (_teamMonth['people'] ?? []).map((p) => Map<String, dynamic>.from(p)),
    );
    final t = Map<String, dynamic>.from(_teamMonth['totals'] ?? {});
    return [
      Center(child: _monthNav()),
      const SizedBox(height: 12),
      if (_teamMonth.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Text(
              'Month view needs the latest server update.',
              style: GoogleFonts.poppins(color: _secondary, fontSize: 12),
            ),
          ),
        )
      else ...[
        Row(
          children: [
            _stat(
              '${t['present'] ?? 0}',
              _teamMonth['perShift'] == true
                  ? 'On time (shifts)'
                  : 'Present days',
              _green,
            ),
            const SizedBox(width: 8),
            _stat(
              '${t['late'] ?? 0}',
              _teamMonth['perShift'] == true ? 'Late (shifts)' : 'Late days',
              _amber,
            ),
            const SizedBox(width: 8),
            _stat(
              '${t['absent'] ?? 0}',
              _teamMonth['perShift'] == true
                  ? 'Missed (shifts)'
                  : 'Absent days',
              _red,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'Lowest attendance first • tap a person to see their calendar',
            style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
          ),
        ),
        if (people.isEmpty)
          Text(
            'No office staff',
            style: GoogleFonts.poppins(color: _secondary, fontSize: 12),
          ),
        for (final p in people) _monthPersonRow(p),
      ],
    ];
  }

  Widget _avatar(String name, Color c) => CircleAvatar(
    radius: 18,
    backgroundColor: c.withValues(alpha: 0.12),
    child: Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: GoogleFonts.poppins(
        color: c,
        fontWeight: FontWeight.w800,
        fontSize: 13.5,
      ),
    ),
  );

  Widget _personRow(Map<String, dynamic> p, {required Widget trailing}) =>
      Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            _avatar('${p['name']}', _statusColor('${p['status']}')),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p['name']}',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: _text,
                    ),
                  ),
                  Text(
                    '${p['roleName'] ?? ''}',
                    style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      );

  Widget _monthPersonRow(Map<String, dynamic> p) {
    final pct = p['percent'] is num ? (p['percent'] as num).round() : null;
    final c = pct == null
        ? _secondary
        : (pct >= 90 ? _green : (pct >= 75 ? _amber : _red));
    Widget n(String v, Color col) => SizedBox(
      width: 34,
      child: Text(
        v,
        textAlign: TextAlign.center,
        style: GoogleFonts.poppins(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: col,
        ),
      ),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openPerson(p),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            _avatar('${p['name']}', c),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: _text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: pct == null ? 0 : pct / 100,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE7EEF3),
                      valueColor: AlwaysStoppedAnimation(c),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${p['roleName'] ?? ''}${(p['lateMinutes'] ?? 0) > 0 ? ' • ${p['lateMinutes']} min late in total' : ''}',
                    style: GoogleFonts.poppins(
                      fontSize: 10.5,
                      color: _secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Present',
              child: n('${p['present'] ?? 0}', _green),
            ),
            Tooltip(message: 'Late', child: n('${p['late'] ?? 0}', _amber)),
            Tooltip(message: 'Absent', child: n('${p['absent'] ?? 0}', _red)),
            Container(
              width: 54,
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                pct == null ? '—' : '$pct%',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: c,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: _secondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// tap a team member → their month calendar in a sheet
  void _openPerson(Map<String, dynamic> p) {
    final days = p['days'] is Map
        ? Map<String, dynamic>.from(p['days'])
        : <String, dynamic>{};
    final c = _countsOf(days);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 460),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _avatar('${p['name']}', _navy),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p['name']}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: _text,
                          ),
                        ),
                        Text(
                          '${p['roleName'] ?? ''} • ${_monthLabel(_month)}',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: _secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('${c['present']}', 'Present', _green),
                  const SizedBox(width: 8),
                  _stat('${c['late']}', 'Late', _amber),
                  const SizedBox(width: 8),
                  _stat('${c['absent']}', 'Absent', _red),
                ],
              ),
              const SizedBox(height: 14),
              _calendar(days),
              const SizedBox(height: 10),
              _legend(),
            ],
          ),
        ),
      ),
    );
  }

  // ═════════ 🗓️ MY MONTH: calendar + numbers ═════════
  Widget _monthCard() {
    final list = List<Map<String, dynamic>>.from(
      (_me['days'] ?? []).map((d) => Map<String, dynamic>.from(d)),
    );
    final days = <String, dynamic>{for (final d in list) '${d['date']}': d};
    final c = _countsOf(days);
    final total = c['present']! + c['late']! + c['absent']!;
    final pct = total == 0
        ? null
        : ((c['present']! + c['late']!) * 100 / total).round();
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note_rounded, color: _navy, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'My month',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: _text,
                  ),
                ),
              ),
              _monthNav(),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _stat('${c['present']}', 'Present', _green),
              const SizedBox(width: 6),
              _stat('${c['late']}', 'Late', _amber),
              const SizedBox(width: 6),
              _stat('${c['absent']}', 'Absent', _red),
              const SizedBox(width: 6),
              _stat(pct == null ? '—' : '$pct%', 'Came', _navy),
            ],
          ),
          const SizedBox(height: 14),
          _calendar(days),
          const SizedBox(height: 10),
          _legend(),
        ],
      ),
    );
  }
}
