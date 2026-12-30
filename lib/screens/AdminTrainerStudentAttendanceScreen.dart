// =========================================================================
// 📉 CLASS ATTENDANCE BY TRAINER
//
//   "Ramu • English Stage 1 • Stream E1 → 60% came, 40% absent"
//
//   • every class trainer, lowest attendance first (red < 60%, amber < 75%)
//   • Today / Last 7 days / This month · English / Hindi
//   • tap a trainer → their students: present / absent days, %, last came
//       → open profile · chat · call
//       → "Tell the trainer" = push notification to the trainer's phone with
//         the low-attendance students' names, so they call them
//   Uses: GET  /api/admin/trainer-attendance
//         GET  /api/admin/trainer-attendance/:trainerId
//         POST /api/admin/trainer-attendance/notify
// =========================================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:lets_speake_manager/Api/batch_slots.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:lets_speake_manager/screens/fee_tools.dart';
import 'package:url_launcher/url_launcher.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);
const Color _grey = Color(0xFF98A2B3);

const _ranges = [
  ('today', 'Today'),
  ('7d', 'Last 7 days'),
  ('month', 'This month'),
];

Color _pctColor(int? p) =>
    p == null ? _grey : (p >= 75 ? _green : (p >= 60 ? _amber : _red));
int? _int(dynamic v) =>
    v == null ? null : (v is num ? v.round() : int.tryParse(v.toString()));

/// "21-12-2026" → "21 Dec"
String _shortDay(String key) {
  const m = [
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
  final p = key.split('-');
  if (p.length != 3) return key;
  final mo = int.tryParse(p[1]) ?? 0;
  return '${int.tryParse(p[0]) ?? p[0]} ${mo >= 1 && mo <= 12 ? m[mo - 1] : ''}';
}

Widget _chip(
  String label,
  bool on,
  VoidCallback onTap, {
  Color color = _navy,
}) => Padding(
  padding: const EdgeInsets.only(right: 8, bottom: 8),
  child: InkWell(
    borderRadius: BorderRadius.circular(20),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: on ? color : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: on ? color : _border),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: on ? Colors.white : _text,
        ),
      ),
    ),
  ),
);

Widget _bar(int? pct) => ClipRRect(
  borderRadius: BorderRadius.circular(6),
  child: LinearProgressIndicator(
    value: pct == null ? 0 : pct / 100,
    minHeight: 8,
    backgroundColor: const Color(0xFFEAF1F6),
    valueColor: AlwaysStoppedAnimation(_pctColor(pct)),
  ),
);

Widget _pctBadge(int? pct, {double size = 15}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  decoration: BoxDecoration(
    color: _pctColor(pct).withValues(alpha: 0.12),
    borderRadius: BorderRadius.circular(10),
  ),
  child: Text(
    pct == null ? 'No class' : '$pct%',
    style: GoogleFonts.poppins(
      fontSize: size,
      fontWeight: FontWeight.w800,
      color: _pctColor(pct),
    ),
  ),
);

Future<Map<String, dynamic>> _get(String path) async {
  final r = await http
      .get(
        Uri.parse('${ApiEndpoints.baseUrl}$path'),
        headers: ApiHeaders.auth(),
      )
      .timeout(const Duration(seconds: 40));
  final d = jsonDecode(r.body);
  if (r.statusCode != 200)
    throw (d is Map ? d['message'] : null) ??
        'Could not load (${r.statusCode})';
  return Map<String, dynamic>.from(d);
}

// =========================================================================
// LIST OF TRAINERS
// =========================================================================
class AdminTrainerStudentAttendanceScreen extends StatefulWidget {
  final bool embedded;

  /// shown INSIDE Trainer Attendance ("Students by trainer" tab) → no app bar of its own
  final bool bodyOnly;
  final Widget?
  header; // 🧭 parent's "Trainer check-in | Students by trainer" pill (compact card)
  const AdminTrainerStudentAttendanceScreen({
    super.key,
    this.embedded = false,
    this.bodyOnly = false,
    this.header,
  });

  @override
  State<AdminTrainerStudentAttendanceScreen> createState() =>
      _AdminTrainerStudentAttendanceScreenState();
}

class _AdminTrainerStudentAttendanceScreenState
    extends State<AdminTrainerStudentAttendanceScreen> {
  String _range = '7d';
  String _language = 'All';
  String _show = 'all'; // all | low
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  List<Map<String, dynamic>> get _trainers => List<Map<String, dynamic>>.from(
    (_data['trainers'] ?? []).map((t) => Map<String, dynamic>.from(t)),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final lang = _language == 'All' ? '' : '&language=$_language';
      _data = await _get('/admin/trainer-attendance?range=$_range$lang');
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
    final th = _int(_data['threshold']) ?? 60;
    var list = _trainers;
    if (_show == 'low')
      list = list.where((t) => (_int(t['percent']) ?? 101) < th).toList();
    final totals = Map<String, dynamic>.from(_data['totals'] ?? {});

    final body = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(wide ? 22 : 12, 14, wide ? 22 : 12, 40),
        children: _content(list, th, totals),
      ),
    );
    if (widget.bodyOnly) return Container(color: _bg, child: body);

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
              'Class Attendance by Trainer',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              'Which trainer\'s students come • by stage and stream',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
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
      body: body,
    );
  }

  // 🔹 Small chip for the compact header (32px tall)
  Widget _tiny(
    String label,
    bool on,
    VoidCallback onTap, {
    Color color = _navy,
    IconData? icon,
  }) => InkWell(
    borderRadius: BorderRadius.circular(20),
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: on ? color : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: on ? color : _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: on ? Colors.white : color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: on ? Colors.white : _text,
            ),
          ),
        ],
      ),
    ),
  );

  // ───────── 📅 Calendar: pick one day or a from–to range ─────────
  bool get _isCustom => RegExp(r'^\d{2}-\d{2}-\d{4}').hasMatch(_range);

  String _key(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  DateTime? _fromKey(String k) {
    final p = k.split('-');
    if (p.length != 3) return null;
    final d = int.tryParse(p[0]),
        m = int.tryParse(p[1]),
        y = int.tryParse(p[2]);
    return d == null || m == null || y == null ? null : DateTime(y, m, d);
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTimeRange? initial;
    if (_isCustom) {
      final parts = _range.split('_');
      final a = _fromKey(parts.first), b = _fromKey(parts.last);
      if (a != null && b != null) initial = DateTimeRange(start: a, end: b);
    }
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025, 1, 1),
      lastDate: today,
      initialDateRange:
          initial ??
          DateTimeRange(
            start: today.subtract(const Duration(days: 6)),
            end: today,
          ),
      helpText: 'Pick one day or a range (tap the same day twice for one day)',
      saveText: 'Show',
      builder: (ctx, child) => Theme(
        data: ThemeData.light(useMaterial3: true).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _navy,
            onPrimary: Colors.white,
            surface: Colors.white,
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
            child: child,
          ),
        ),
      ),
    );
    if (picked == null) return;
    final a = _key(picked.start), b = _key(picked.end);
    setState(() => _range = a == b ? a : '${a}_$b');
    _load();
  }

  Widget _calendarButton() {
    final on = _isCustom;
    final label = on
        ? '${_data['rangeLabel'] ?? 'Custom dates'}'
        : 'Pick dates';
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _pickDates,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: on ? _navy : _navy.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? _navy : _navy.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_month_rounded,
              size: 16,
              color: on ? Colors.white : _navy,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: on ? Colors.white : _text,
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: on ? Colors.white : _secondary,
            ),
          ],
        ),
      ),
    );
  }

  // 🧭 Compact header: one white card → [section pill]  then one row of small filters
  Widget _compactHeader(int th) {
    final sep = Container(
      width: 1,
      height: 22,
      color: _border,
      margin: const EdgeInsets.symmetric(horizontal: 4),
    );
    final filters = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final r in _ranges)
          _tiny(r.$2, _range == r.$1, () {
            if (_range == r.$1) return;
            setState(() => _range = r.$1);
            _load();
          }),
        sep,
        for (final l in ['All', 'English', 'Hindi'])
          _tiny(l, _language == l, () {
            if (_language == l) return;
            setState(() => _language = l);
            _load();
          }, color: const Color(0xFF0E7490)),
        sep,
        _tiny(
          'Low < $th%',
          _show == 'low',
          () => setState(() => _show = _show == 'low' ? 'all' : 'low'),
          color: _red,
          icon: Icons.trending_down_rounded,
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.header != null) widget.header!,
              _calendarButton(),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: _border),
          ),
          filters,
        ],
      ),
    );
  }

  List<Widget> _content(
    List<Map<String, dynamic>> list,
    int th,
    Map<String, dynamic> totals,
  ) => [
    if (widget.bodyOnly) ...[
      _compactHeader(th),
      const SizedBox(height: 10),
    ] else ...[
      Wrap(
        children: [
          for (final r in _ranges)
            _chip(r.$2, _range == r.$1, () {
              if (_range == r.$1) return;
              setState(() => _range = r.$1);
              _load();
            }),
        ],
      ),
      Wrap(
        children: [
          for (final l in ['All', 'English', 'Hindi'])
            _chip(l == 'All' ? 'All languages' : l, _language == l, () {
              if (_language == l) return;
              setState(() => _language = l);
              _load();
            }, color: const Color(0xFF0E7490)),
          _chip(
            'Only low (< $th%)',
            _show == 'low',
            () => setState(() => _show = _show == 'low' ? 'all' : 'low'),
            color: _red,
          ),
        ],
      ),
      const SizedBox(height: 4),
    ],
    _howItWorks(th),
    const SizedBox(height: 12),
    if (_loading)
      const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(child: CircularProgressIndicator(color: _navy)),
      )
    else if (_error != null)
      _message(Icons.cloud_off_rounded, 'Could not load', _error!, retry: _load)
    else ...[
      _totalsCard(totals),
      const SizedBox(height: 12),
      if (list.isEmpty)
        _message(
          Icons.check_circle_rounded,
          _show == 'low' ? 'No trainer below $th% 🎉' : 'No trainer classes',
          _show == 'low'
              ? 'Every class is above $th% for ${_data['rangeLabel'] ?? 'this time'}.'
              : '',
        )
      else
        // 🧭 English ▸ Stage 1 ▸ [Offline] [E1] [E2] … (not one mixed list)
        ..._stageGroups(list, th),
    ],
  ];

  // ═══════════════ 🧭 grouped by LANGUAGE → STAGE → STREAM ═══════════════
  int _stageNo(Map t) {
    final m = RegExp(r'(\d)').firstMatch('${t['stage'] ?? ''}');
    return m == null ? 99 : int.parse(m.group(1)!);
  }

  /// "Offline" • "E1" … "E5" • "Online" (Hindi / no stream)
  String _slot(Map t) {
    if ('${t['mode'] ?? ''}' == 'offline') return 'Offline';
    final sec = '${t['section'] ?? ''}'.trim().toUpperCase();
    if (sec.length == 1 && sec.codeUnitAt(0) >= 65 && sec.codeUnitAt(0) <= 90)
      return 'E${sec.codeUnitAt(0) - 64}';
    return 'Online';
  }

  int _slotOrder(Map t) {
    final s = _slot(t);
    if (s == 'Offline') return 0;
    if (s.startsWith('E')) return int.tryParse(s.substring(1)) ?? 50;
    return 60;
  }

  /// attendance % of many trainers together (present ÷ (present + absent))
  int? _groupPct(List<Map<String, dynamic>> l) {
    var p = 0, a = 0;
    for (final t in l) {
      p += _int(t['presentDays']) ?? 0;
      a += _int(t['absentDays']) ?? 0;
    }
    return p + a == 0 ? null : (p * 100 / (p + a)).round();
  }

  int _sum(List<Map<String, dynamic>> l, String k) =>
      l.fold(0, (n, t) => n + (_int(t[k]) ?? 0));

  List<Widget> _stageGroups(List<Map<String, dynamic>> list, int th) {
    final out = <Widget>[];
    final langs =
        <String>{for (final t in list) '${t['language'] ?? ''}'}.toList()..sort(
          (a, b) =>
              (a == 'English'
                      ? 0
                      : a == 'Hindi'
                      ? 1
                      : 2)
                  .compareTo(
                    b == 'English'
                        ? 0
                        : b == 'Hindi'
                        ? 1
                        : 2,
                  ),
        );
    for (final lang in langs) {
      final ofLang = list
          .where((t) => '${t['language'] ?? ''}' == lang)
          .toList();
      final pct = _groupPct(ofLang);
      out.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  lang.isEmpty ? 'Other' : lang,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  '${pct == null ? '–' : '$pct%'} came  •  ${_sum(ofLang, 'students')} students  •  ${ofLang.length} trainers',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      final stages = <int>{for (final t in ofLang) _stageNo(t)}.toList()
        ..sort();
      for (final st in stages) {
        final l = ofLang.where((t) => _stageNo(t) == st).toList()
          ..sort((a, b) {
            final o = _slotOrder(a).compareTo(_slotOrder(b));
            return o != 0 ? o : '${a['name']}'.compareTo('${b['name']}');
          });
        out.add(_stageCard(st, l, th));
      }
      out.add(const SizedBox(height: 6));
    }
    return out;
  }

  Widget _stageCard(int stage, List<Map<String, dynamic>> l, int th) {
    final pct = _groupPct(l);
    final low = _sum(l, 'low');
    final hasToday = l.any((t) => _int(t['todayPresent']) != null);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // stage header: name • % • bar • numbers
          Row(
            children: [
              Text(
                stage == 99 ? 'No stage' : 'Stage $stage',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _text,
                ),
              ),
              const SizedBox(width: 10),
              _pctBadge(pct, size: 13),
              const SizedBox(width: 12),
              Expanded(child: _bar(pct)),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _mini(
                Icons.groups_rounded,
                '${_sum(l, 'students')} students',
                _navy,
              ),
              _mini(
                Icons.co_present_rounded,
                '${l.length} trainer${l.length == 1 ? '' : 's'}',
                _secondary,
              ),
              if (hasToday)
                _mini(
                  Icons.today_rounded,
                  'Today ${_sum(l, 'todayPresent')} came • ${_sum(l, 'todayAbsent')} absent',
                  _text,
                ),
              if (low > 0)
                _mini(Icons.trending_down_rounded, '$low below $th%', _red),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 1100
                  ? 4
                  : c.maxWidth >= 820
                  ? 3
                  : c.maxWidth >= 520
                  ? 2
                  : 1;
              final w = (c.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final t in l)
                    SizedBox(width: w, child: _slotCard(t, th)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// one stream of a stage: [OFFLINE] / [STREAM E1] • trainer • % • today
  Widget _slotCard(Map<String, dynamic> t, int th) {
    final pct = _int(t['percent']);
    final low = _int(t['low']) ?? 0;
    final tp = _int(t['todayPresent']);
    final ta = _int(t['todayAbsent']);
    final slot = _slot(t);
    final slotColor = slot == 'Offline'
        ? const Color(0xFF8B6A00)
        : const Color(0xFF2C6F9F);
    final bad = pct != null && pct < th;
    return Material(
      color: bad ? _red.withValues(alpha: 0.04) : const Color(0xFFF8FBFD),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AdminTrainerStudentsScreen(
              trainerId: '${t['trainerId']}',
              range: _range,
              title: '${t['name']}',
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: bad ? _red.withValues(alpha: 0.40) : _border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: slotColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      slot == 'Offline' || slot == 'Online'
                          ? slot.toUpperCase()
                          : 'STREAM $slot',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    pct == null ? 'No class' : '$pct%',
                    style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _pctColor(pct),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${t['name'] ?? 'Trainer'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _text,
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
              const SizedBox(height: 6),
              _bar(pct),
              const SizedBox(height: 7),
              Text(
                '${t['students'] ?? 0} students • ${t['classDays'] ?? 0} class days',
                style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tp != null
                          ? 'Today: $tp came • $ta absent'
                          : 'Today: no class yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: tp != null ? _text : _secondary,
                      ),
                    ),
                  ),
                  if (low > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _red.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        '$low < $th%',
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: _red,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _howItWorks(int th) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF7FC),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.lightbulb_outline_rounded, size: 18, color: _amber),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Class days = days this class ran in the chosen time. % = days students came ÷ class days. '
            'Red = below $th% → open the trainer, see who is not coming, tell the trainer or chat with the student.',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: _secondary,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _totalsCard(Map<String, dynamic> t) {
    final pct = _int(t['percent']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0A4A75), Color(0xFF1279B8)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_data['rangeLabel'] ?? ''} • all classes',
                  style: GoogleFonts.poppins(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  pct == null ? 'No classes yet' : '$pct% came',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${t['students'] ?? 0} students • ${_trainers.length} trainers',
                  style: GoogleFonts.poppins(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '✅ ${t['present'] ?? 0} present days',
                style: GoogleFonts.poppins(color: Colors.white, fontSize: 12.5),
              ),
              const SizedBox(height: 4),
              Text(
                '❌ ${t['absent'] ?? 0} absent days',
                style: GoogleFonts.poppins(color: Colors.white, fontSize: 12.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _trainerCard(Map<String, dynamic> t, int th) {
    final pct = _int(t['percent']);
    final low = _int(t['low']) ?? 0;
    final tp = _int(t['todayPresent']);
    final ta = _int(t['todayAbsent']);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AdminTrainerStudentsScreen(
              trainerId: '${t['trainerId']}',
              range: _range,
              title: '${t['name']}',
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: pct != null && pct < th
                  ? _red.withValues(alpha: 0.45)
                  : _border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: _navy.withValues(alpha: 0.1),
                    child: Text(
                      ('${t['name'] ?? 'T'}').trim().isEmpty
                          ? 'T'
                          : '${t['name']}'.trim()[0].toUpperCase(),
                      style: GoogleFonts.poppins(
                        color: _navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${t['name'] ?? 'Trainer'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: _text,
                          ),
                        ),
                        Text(
                          '${t['classLabel'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: _secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _pctBadge(pct),
                ],
              ),
              const SizedBox(height: 12),
              _bar(pct),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _mini(
                    Icons.groups_rounded,
                    '${t['students'] ?? 0} students',
                    _navy,
                  ),
                  _mini(
                    Icons.event_available_rounded,
                    '${t['classDays'] ?? 0} class days',
                    _secondary,
                  ),
                  _mini(
                    Icons.check_circle_rounded,
                    '${t['presentDays'] ?? 0} present',
                    _green,
                  ),
                  _mini(
                    Icons.cancel_rounded,
                    '${t['absentDays'] ?? 0} absent',
                    _red,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (tp != null)
                    Expanded(
                      child: Text(
                        'Today: $tp came • $ta absent',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: _text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: Text(
                        'Today: no class yet',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: _secondary,
                        ),
                      ),
                    ),
                  if (low > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$low below $th%',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: _red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, color: _secondary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _mini(IconData i, String t, Color c) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Icon(i, size: 14, color: c),
    const SizedBox(width: 4),
    Text(t, style: GoogleFonts.poppins(fontSize: 11.5, color: _text)),
  ],
);

Widget _message(
  IconData icon,
  String title,
  String body, {
  VoidCallback? retry,
}) => Padding(
  padding: const EdgeInsets.only(top: 50),
  child: Column(
    children: [
      Icon(icon, size: 46, color: _secondary),
      const SizedBox(height: 10),
      Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: _text,
        ),
      ),
      if (body.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            body,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
          ),
        ),
      if (retry != null)
        TextButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
    ],
  ),
);

// =========================================================================
// ONE TRAINER → THEIR STUDENTS
// =========================================================================
class AdminTrainerStudentsScreen extends StatefulWidget {
  final String trainerId;
  final String range;
  final String title;
  const AdminTrainerStudentsScreen({
    super.key,
    required this.trainerId,
    required this.range,
    required this.title,
  });

  @override
  State<AdminTrainerStudentsScreen> createState() =>
      _AdminTrainerStudentsScreenState();
}

class _AdminTrainerStudentsScreenState
    extends State<AdminTrainerStudentsScreen> {
  late String _range = widget.range;
  String _show = 'all'; // all | low | today
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Map<String, dynamic> _trainer = {};
  List<Map<String, dynamic>> _students = [];
  int _th = 60;
  String _rangeLabel = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _get(
        '/admin/trainer-attendance/${widget.trainerId}?range=$_range',
      );
      _trainer = Map<String, dynamic>.from(d['trainer'] ?? {});
      _students = List<Map<String, dynamic>>.from(
        (d['students'] ?? []).map((s) => Map<String, dynamic>.from(s)),
      );
      _th = _int(d['threshold']) ?? 60;
      _rangeLabel = '${d['rangeLabel'] ?? ''}';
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

  Future<void> _tellTrainer() async {
    final low = _students
        .where((s) => (_int(s['percent']) ?? 101) < _th)
        .length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: AlertDialog(
          backgroundColor: Colors.white,
          title: Text(
            'Tell ${_trainer['name'] ?? 'the trainer'}?',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          content: Text(
            'A notification goes to the trainer\'s phone with the $low student${low == 1 ? '' : 's'} below $_th% '
            '($_rangeLabel), asking them to call the students and find out why.',
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: _secondary,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _navy),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _sending = true);
    try {
      final r = await http
          .post(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/admin/trainer-attendance/notify',
            ),
            headers: ApiHeaders.json(),
            body: jsonEncode({'trainerId': widget.trainerId, 'range': _range}),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['message'] : null) ?? 'Could not send';
      _toast('${d['message'] ?? 'Sent'}', d['sent'] == true ? _green : _navy);
    } catch (e) {
      _toast(e.toString(), _red);
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _openProfile(Map<String, dynamic> s) async {
    try {
      final d = await _get(
        '/admin/student/${s['userId']}?_t=${DateTime.now().millisecondsSinceEpoch}',
      );
      final u = d['user'] is Map ? Map<String, dynamic>.from(d['user']) : d;
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      AdminShellNavigation.openUserControl(u);
    } catch (_) {
      _toast('Could not open the student', _red);
    }
  }

  Future<void> _call(Map<String, dynamic> s) async {
    final phone = '${s['phone'] ?? ''}'.trim();
    if (phone.isEmpty) return;
    final cc = '${s['countryCode'] ?? '91'}'.replaceAll(RegExp(r'\D'), '');
    await launchUrl(Uri.parse('tel:+$cc$phone'));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
    var list = _students;
    if (_show == 'low')
      list = list.where((s) => (_int(s['percent']) ?? 101) < _th).toList();
    if (_show == 'today')
      list = list.where((s) => s['today'] == 'absent').toList();

    // group by class timing
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final s in list) {
      groups
          .putIfAbsent(
            BatchSlots.shortOf(s['batch'], fallback: 'Timing not set'),
            () => [],
          )
          .add(s);
    }
    final lowCount = _students
        .where((s) => (_int(s['percent']) ?? 101) < _th)
        .length;
    final absentToday = _students.where((s) => s['today'] == 'absent').length;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              '${_trainer['classLabel'] ?? ''}',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _navy))
          : _error != null
          ? _message(
              Icons.cloud_off_rounded,
              'Could not load',
              _error!,
              retry: _load,
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  wide ? 22 : 12,
                  14,
                  wide ? 22 : 12,
                  40,
                ),
                children: [
                  Wrap(
                    children: [
                      for (final r in _ranges)
                        _chip(r.$2, _range == r.$1, () {
                          if (_range == r.$1) return;
                          setState(() => _range = r.$1);
                          _load();
                        }),
                    ],
                  ),
                  _summary(lowCount),
                  const SizedBox(height: 12),
                  Wrap(
                    children: [
                      _chip(
                        'All (${_students.length})',
                        _show == 'all',
                        () => setState(() => _show = 'all'),
                      ),
                      _chip(
                        'Below $_th% ($lowCount)',
                        _show == 'low',
                        () => setState(() => _show = 'low'),
                        color: _red,
                      ),
                      _chip(
                        'Absent today ($absentToday)',
                        _show == 'today',
                        () => setState(() => _show = 'today'),
                        color: _amber,
                      ),
                    ],
                  ),
                  if (list.isEmpty)
                    _message(Icons.check_circle_rounded, 'Nobody here 🎉', '')
                  else
                    for (final g in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                        child: Text(
                          '🕒 ${g.key} • ${g.value.length}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: _text,
                          ),
                        ),
                      ),
                      for (final s in g.value) _studentRow(s),
                    ],
                ],
              ),
            ),
    );
  }

  Widget _summary(int lowCount) {
    final pct = _int(_trainer['percent']);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_rangeLabel • ${_trainer['classDays'] ?? 0} class days',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: _secondary,
                      ),
                    ),
                    Text(
                      pct == null
                          ? 'No class yet'
                          : '$pct% came • ${100 - pct}% absent',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _pctColor(pct),
                      ),
                    ),
                  ],
                ),
              ),
              _pctBadge(pct, size: 17),
            ],
          ),
          const SizedBox(height: 10),
          _bar(pct),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _mini(
                Icons.groups_rounded,
                '${_trainer['students'] ?? 0} students',
                _navy,
              ),
              _mini(
                Icons.check_circle_rounded,
                '${_trainer['presentDays'] ?? 0} present days',
                _green,
              ),
              _mini(
                Icons.cancel_rounded,
                '${_trainer['absentDays'] ?? 0} absent days',
                _red,
              ),
              if (_int(_trainer['todayPresent']) != null)
                _mini(
                  Icons.today_rounded,
                  'Today ${_trainer['todayPresent']} came • ${_trainer['todayAbsent']} absent',
                  _text,
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: lowCount > 0 ? _red : _grey,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: lowCount == 0 || _sending ? null : _tellTrainer,
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.notifications_active_rounded),
              label: Text(
                lowCount == 0
                    ? 'Everyone is above $_th% 👍'
                    : 'Tell the trainer about $lowCount low student${lowCount == 1 ? '' : 's'}',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _studentRow(Map<String, dynamic> s) {
    final pct = _int(s['percent']);
    final today = '${s['today'] ?? ''}';
    final last = '${s['lastPresent'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: pct != null && pct < _th
              ? _red.withValues(alpha: 0.35)
              : _border,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _openProfile(s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${s['name'] ?? 'Student'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: _text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (today == 'present')
                        _tag('Came today', _green)
                      else if (today == 'absent')
                        _tag('Absent today', _red),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${s['stageLabel'] ?? ''} • ${s['present'] ?? 0} came • ${s['absent'] ?? 0} absent'
                    '${last.isNotEmpty ? ' • last came ${_shortDay(last)}' : ' • not came yet'}',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      color: _secondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(width: 160, child: _bar(pct)),
                ],
              ),
            ),
          ),
          _pctBadge(pct, size: 13),
          IconButton(
            tooltip: 'Chat in the app',
            onPressed: () =>
                openStudentChat({'_id': s['userId'], 'name': s['name']}),
            icon: const Icon(Icons.forum_rounded, color: _navy),
          ),
          IconButton(
            tooltip: 'Call',
            onPressed: () => _call(s),
            icon: const Icon(Icons.call_rounded, color: _green),
          ),
        ],
      ),
    );
  }

  Widget _tag(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: c.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      t,
      style: GoogleFonts.poppins(
        fontSize: 10,
        color: c,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
