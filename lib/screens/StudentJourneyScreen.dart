// =========================================================================
// STUDENT JOURNEY — everything about one student, from the very first call
//
//   header     name • phone • online/offline • current stages • dropout / 1on1
//   numbers    stages finished • attendance % • months paid • tests
//   timeline   (in date order)
//     Admission talk   who talked, when, education, conversation, English level, later notes
//                      (talk AFTER the account existed → "Talk — already a student")
//     Account created
//     Stages           finished (green) → now (navy), English + Hindi
//     Attendance       per stage: bar, came / late / short / absent, first → last class
//     Fees             every month: paid / due
//     Tests            every result
//     Trainer reviews • Dropout (reason + call notes) • Online/offline changes
//
//   Uses: GET /api/admin/students/:id/journey
//   No IntrinsicHeight (it caused the "BOTTOM OVERFLOWED BY 1 PIXEL" stripes):
//   the left line is drawn with a Stack, so any text can wrap freely.
// =========================================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);
const Color _purple = Color(0xFF7A5AF8);
const Color _teal = Color(0xFF1AA6A6);

const _mon = [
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

class StudentJourneyScreen extends StatefulWidget {
  final String userId;
  final String name;
  const StudentJourneyScreen({
    super.key,
    required this.userId,
    this.name = 'Student',
  });

  @override
  State<StudentJourneyScreen> createState() => _StudentJourneyScreenState();
}

/// one entry of the timeline
class _Step {
  final IconData icon;
  final String title;
  final String when;
  final Color color;
  final List<Widget> body;
  final DateTime? sort; // for date order (null = keep its place)
  const _Step(
    this.icon,
    this.title,
    this.when,
    this.color,
    this.body, {
    this.sort,
  });
}

class _StudentJourneyScreenState extends State<StudentJourneyScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _d = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await http
          .get(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/admin/students/${widget.userId}/journey',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 40));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['message'] : null) ??
            'Could not load (${r.statusCode})';
      if (!mounted) return;
      setState(() {
        _d = Map<String, dynamic>.from(d);
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ═════════ helpers ═════════

  DateTime? _dt(dynamic v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

  /// "02-01-2027" (admission date key) → DateTime
  DateTime? _key(dynamic v) {
    final p = '${v ?? ''}'.split('-');
    if (p.length != 3) return null;
    return DateTime.tryParse(
      '${p[2]}-${p[1].padLeft(2, '0')}-${p[0].padLeft(2, '0')}',
    );
  }

  String _date(dynamic v) {
    final d = v is DateTime ? v : _dt(v);
    if (d == null) return '';
    return '${d.day} ${_mon[d.month - 1]} ${d.year}';
  }

  String _stage(dynamic s) => '${s ?? ''}'.replaceAll('stage', 'Stage ');
  List<Map> _list(dynamic v) =>
      (v is List ? v : const []).whereType<Map>().toList();
  int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  Widget _chip(String t, Color c, {IconData? icon, bool solid = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: solid ? c : c.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: solid ? Colors.white : c),
              const SizedBox(width: 4),
            ],
            Text(
              t,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: solid ? Colors.white : c,
              ),
            ),
          ],
        ),
      );

  Widget _txt(
    String t, {
    Color color = _text,
    double size = 12.5,
    FontWeight w = FontWeight.w400,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      t,
      style: GoogleFonts.poppins(
        fontSize: size,
        color: color,
        fontWeight: w,
        height: 1.4,
      ),
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Text(
      t.toUpperCase(),
      style: GoogleFonts.poppins(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: _secondary,
        letterSpacing: 0.6,
      ),
    ),
  );

  // ═════════ build ═════════

  @override
  Widget build(BuildContext context) {
    final s = _d['student'] is Map
        ? Map<String, dynamic>.from(_d['student'])
        : <String, dynamic>{};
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
              'Student journey',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: _text,
              ),
            ),
            Text(
              'From the first call till today',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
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
                    size: 42,
                    color: _secondary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(color: _red),
                  ),
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 880),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(s),
                        const SizedBox(height: 12),
                        _summary(s),
                        const SizedBox(height: 18),
                        _timeline(_steps(s)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // ═════════ header ═════════

  Widget _header(Map s) {
    final name = '${s['name'] ?? widget.name}';
    final joined = _dt(s['joinedAt']);
    final days = joined == null
        ? null
        : DateTime.now().difference(joined).inDays;
    final now = [
      for (final x in ((s['english']?['now'] as List?) ?? const []))
        'English ${_stage(x)}',
      for (final x in ((s['hindi']?['now'] as List?) ?? const []))
        'Hindi ${_stage(x)}',
    ];
    final offline = '${s['mode']}' == 'offline';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: _navy,
            child: Text(
              name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _text,
                  ),
                ),
                Text(
                  [
                    if ('${s['phone'] ?? ''}'.isNotEmpty) '${s['phone']}',
                    if (joined != null)
                      'Joined ${_date(joined)}${days != null ? ' • ${days == 0 ? 'today' : '$days days ago'}' : ''}',
                  ].join('  •  '),
                  style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _chip(
                      offline ? 'Offline' : 'Online',
                      offline ? _amber : _teal,
                      icon: offline
                          ? Icons.apartment_rounded
                          : Icons.wifi_rounded,
                    ),
                    for (final st in now)
                      _chip(st, _navy, icon: Icons.play_arrow_rounded),
                    if (s['oneToOne'] is Map)
                      _chip(
                        '1on1 with ${s['oneToOne']['trainerName']}',
                        _teal,
                        icon: Icons.person_pin_rounded,
                      ),
                    if (s['isDropout'] == true)
                      _chip(
                        'Dropout',
                        _red,
                        icon: Icons.person_off_rounded,
                        solid: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(Map s) {
    final att = _list(_d['attendance']);
    final came = att.fold<int>(0, (t, a) => t + _n(a['came']));
    final total = att.fold<int>(0, (t, a) => t + _n(a['total']));
    final fees = _d['fees'] is Map
        ? Map<String, dynamic>.from(_d['fees'])
        : <String, dynamic>{};
    final done =
        ((s['english']?['done'] as List?) ?? const []).length +
        ((s['hindi']?['done'] as List?) ?? const []).length;
    final pct = total == 0 ? null : (came * 100 / total).round();
    Widget tile(IconData icon, String v, String l, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: c),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v,
                    style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: c,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    l,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 10.5,
                      color: _secondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final tiles = [
      tile(
        Icons.workspace_premium_rounded,
        '$done',
        'Stages finished',
        _purple,
      ),
      tile(
        Icons.fact_check_rounded,
        pct == null ? '—' : '$pct%',
        'Attendance',
        pct == null || pct >= 60 ? _green : _red,
      ),
      tile(
        Icons.payments_rounded,
        '${fees['paidMonths'] ?? 0}',
        'Months paid',
        _amber,
      ),
      tile(
        Icons.quiz_rounded,
        '${_list(_d['tests']).length}',
        'Tests taken',
        _teal,
      ),
    ];
    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth >= 640) {
          return Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                tiles[i],
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(children: [tiles[0], const SizedBox(width: 8), tiles[1]]),
            const SizedBox(height: 8),
            Row(children: [tiles[2], const SizedBox(width: 8), tiles[3]]),
          ],
        );
      },
    );
  }

  // ═════════ timeline ═════════

  Widget _timeline(List<_Step> steps) => Column(
    children: [
      for (var i = 0; i < steps.length; i++)
        _stepView(steps[i], last: i == steps.length - 1),
    ],
  );

  Widget _stepView(_Step s, {required bool last}) => Stack(
    children: [
      // the line on the left (a Stack sizes to the card → no IntrinsicHeight, no overflow)
      if (!last)
        Positioned(
          left: 17,
          top: 36,
          bottom: 0,
          child: Container(width: 2, color: _border),
        ),
      Positioned(
        left: 0,
        top: 0,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: s.color.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
          child: Icon(s.icon, size: 18, color: s.color),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 50, bottom: 14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      s.title,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _text,
                      ),
                    ),
                  ),
                  if (s.when.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, top: 2),
                      child: Text(
                        s.when,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: _secondary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ...s.body,
            ],
          ),
        ),
      ),
    ],
  );

  List<_Step> _steps(Map s) {
    // talk + account in date order (a talk after the account = existing student)
    final first = <_Step>[..._admissionSteps(), _accountStep(s)];
    first.sort((a, b) {
      if (a.sort == null || b.sort == null) return 0;
      return a.sort!.compareTo(b.sort!);
    });
    return [
      ...first,
      _stagesStep(s),
      _attendanceStep(),
      _feesStep(),
      _testsStep(),
      ..._promotionsStep(),
      ..._dropoutSteps(),
      ..._modeStep(),
    ];
  }

  List<_Step> _admissionSteps() {
    final list = _list(_d['admissions']);
    if (list.isEmpty) {
      return [
        _Step(Icons.edit_note_rounded, 'Admission talk', '', _secondary, [
          _txt(
            'No admission entry — this student joined without a manager note.',
            color: _secondary,
          ),
        ]),
      ];
    }
    return [
      for (final a in list)
        _Step(
          Icons.edit_note_rounded,
          a['alreadyStudent'] == true
              ? 'Talk with ${a['managerName']} • already a student'
              : 'Admission talk • ${a['managerName']}',
          '${a['date'] ?? ''}',
          _navy,
          sort: _dt(a['createdAt']) ?? _key(a['date']),
          [
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  Icon(
                    i <= _n(a['englishRating'])
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 18,
                    color: _amber,
                  ),
                const SizedBox(width: 6),
                Text(
                  'English level',
                  style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if ('${a['education'] ?? ''}'.isNotEmpty)
                  _chip(
                    '${a['education']}',
                    _purple,
                    icon: Icons.school_rounded,
                  ),
                if ('${a['language'] ?? ''}'.isNotEmpty)
                  _chip(
                    '${a['language']}',
                    _navy,
                    icon: Icons.translate_rounded,
                  ),
                if ('${a['mode'] ?? ''}'.isNotEmpty)
                  _chip('${a['mode']}', _teal, icon: Icons.place_rounded),
              ],
            ),
            if ('${a['conversation'] ?? ''}'.isNotEmpty) ...[
              _label('What we talked'),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${a['conversation']}',
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    color: _text,
                    height: 1.45,
                  ),
                ),
              ),
            ],
            if (_list(a['notes']).isNotEmpty) _label('Later calls'),
            for (final n in _list(a['notes']))
              _txt(
                '${_date(n['at'])} • ${n['byName']}: ${n['text']}',
                color: _secondary,
                size: 12,
              ),
          ],
        ),
    ];
  }

  _Step _accountStep(Map s) => _Step(
    Icons.person_add_alt_1_rounded,
    'Account created',
    _date(s['joinedAt']),
    _green,
    sort: _dt(s['joinedAt']),
    [
      _txt(
        '${'${s['mode']}' == 'offline' ? 'Offline' : 'Online'} student'
        '${s['oneToOne'] is Map ? ' • 1on1 with ${s['oneToOne']['trainerName']}' : ''}',
      ),
    ],
  );

  _Step _stagesStep(Map s) {
    Widget lang(String name, dynamic m) {
      final now = ((m is Map ? m['now'] : null) as List? ?? const []);
      final done = ((m is Map ? m['done'] : null) as List? ?? const []);
      if (now.isEmpty && done.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final x in done)
                  _chip(_stage(x), _green, icon: Icons.check_rounded),
                for (final x in now)
                  _chip(
                    '${_stage(x)} • now',
                    _navy,
                    icon: Icons.play_arrow_rounded,
                    solid: true,
                  ),
              ],
            ),
          ],
        ),
      );
    }

    final none =
        ((s['english']?['now'] as List?) ?? []).isEmpty &&
        ((s['english']?['done'] as List?) ?? []).isEmpty &&
        ((s['hindi']?['now'] as List?) ?? []).isEmpty &&
        ((s['hindi']?['done'] as List?) ?? []).isEmpty;
    return _Step(Icons.stairs_rounded, 'Stages', '', _purple, [
      lang('English', s['english']),
      lang('Hindi', s['hindi']),
      if (none) _txt('No stage given yet', color: _secondary),
    ]);
  }

  _Step _attendanceStep() {
    final list = _list(_d['attendance']);
    return _Step(Icons.fact_check_rounded, 'Attendance', '', _green, [
      if (list.isEmpty) _txt('No classes yet', color: _secondary),
      for (final a in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${a['language']} ${_stage(a['stage'])}',
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _text,
                      ),
                    ),
                  ),
                  Text(
                    '${a['percent']}%',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _n(a['percent']) >= 60 ? _green : _red,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (_n(a['percent']) / 100).clamp(0, 1).toDouble(),
                  minHeight: 7,
                  backgroundColor: _border,
                  color: _n(a['percent']) >= 60 ? _green : _red,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _chip('On time ${a['present']}', _green),
                  _chip('Late ${a['late']}', _amber),
                  _chip('Short ${a['partial']}', _purple),
                  _chip('Absent ${a['absent']}', _red),
                  Text(
                    '${_date(a['first'])} → ${_date(a['last'])}',
                    style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
                  ),
                ],
              ),
            ],
          ),
        ),
    ]);
  }

  _Step _feesStep() {
    final f = _d['fees'] is Map
        ? Map<String, dynamic>.from(_d['fees'])
        : <String, dynamic>{};
    final months = _list(f['months']);
    return _Step(
      Icons.payments_rounded,
      'Fees',
      months.isEmpty ? '' : 'Total paid ₹${f['totalPaid'] ?? 0}',
      _amber,
      [
        if (months.isEmpty) _txt('No fee months yet', color: _secondary),
        for (final m in months)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    '${m['month']}',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _text,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    '₹${m['paid']} paid${_n(m['due']) > 0 ? ' of ₹${m['due']}' : ''}',
                    style: GoogleFonts.poppins(fontSize: 12, color: _text),
                  ),
                ),
                () {
                  final st = '${m['status']}';
                  final c = st == 'paid'
                      ? _green
                      : (_n(m['paid']) > 0 ? _amber : _red);
                  return _chip(st.replaceAll('_', ' '), c);
                }(),
              ],
            ),
          ),
      ],
    );
  }

  _Step _testsStep() {
    final list = _list(_d['tests']);
    return _Step(
      Icons.quiz_rounded,
      'Tests',
      list.isEmpty ? '' : '${list.length} taken',
      _teal,
      [
        if (list.isEmpty) _txt('No tests yet', color: _secondary),
        for (final t in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_date(t['at'])} • ${t['language']} ${_stage(t['stage'])}',
                    style: GoogleFonts.poppins(fontSize: 12, color: _text),
                  ),
                ),
                _chip(
                  '${t['score']}/${t['total']} • ${t['percent']}%',
                  _n(t['percent']) >= 50 ? _green : _red,
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<_Step> _promotionsStep() {
    final list = _list(_d['promotions']);
    if (list.isEmpty) return const [];
    return [
      _Step(
        Icons.trending_up_rounded,
        'Trainer reviews / promotions',
        '',
        _navy,
        [
          for (final p in list)
            _txt(
              '${p['month']} • ${p['language']} ${_stage(p['stage'])} • ${p['decision']} (${p['status']}) by ${p['trainer']}'
              '${'${p['reason'] ?? ''}'.isNotEmpty ? ' • ${p['reason']}' : ''}',
            ),
        ],
      ),
    ];
  }

  List<_Step> _dropoutSteps() {
    final list = _list(_d['dropouts']);
    return [
      for (final d in list)
        _Step(
          d['status'] == 'rejoined'
              ? Icons.replay_rounded
              : Icons.person_off_rounded,
          d['status'] == 'rejoined' ? 'Dropout → came back' : 'Dropout',
          _date(d['at']),
          _red,
          [
            _txt(
              '${d['language']} ${_stage(d['stage'])}${'${d['reasonType'] ?? ''}'.isNotEmpty ? ' • ${d['reasonType']}' : ''}',
              w: FontWeight.w700,
            ),
            _txt('Reason: ${d['reason']}'),
            if ('${d['via'] ?? ''}'.isNotEmpty)
              _txt('Asked by: ${d['via']}', color: _secondary),
            if (_list(d['notes']).isNotEmpty) _label('Call notes'),
            for (final n in _list(d['notes']))
              _txt(
                '${_date(n['at'])} • ${n['byName']}: ${n['text']}',
                color: _secondary,
                size: 12,
              ),
          ],
        ),
    ];
  }

  List<_Step> _modeStep() {
    final list = _list(_d['modeChanges']);
    if (list.isEmpty) return const [];
    return [
      _Step(
        Icons.swap_horiz_rounded,
        'Online / offline changes',
        '',
        _secondary,
        [
          for (final m in list)
            _txt(
              '${_date(m['at'])} • ${m['from']} → ${m['to']} (${m['duration']})'
              '${'${m['reason'] ?? ''}'.isNotEmpty ? ' • ${m['reason']}' : ''}',
            ),
        ],
      ),
    ];
  }
}
