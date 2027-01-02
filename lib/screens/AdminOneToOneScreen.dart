// =========================================================================
// 👤 ONE-BY-ONE (1on1) CLASSES — owner / manager
//
//   top      : 1on1 trainers • 1on1 students • in class time now • free trainers
//   filter   : 🔎 trainer or student (name / phone) • All / English / Hindi
//   trainer  : card with a DAY TIMELINE (5 AM – 9 PM) showing his busy slots,
//              then his students in time order (● now), "+ Add student" on the card
//   add/edit : search student → trainer (busy slots shown) → start + quick length
//              (1 h / 1½ h / 2 h) → Save. Clashes are refused by the server.
//   Online only. Materials, tests, attendance = same as his stage.
//
//   Uses: GET    /api/admin/one-to-one
//         GET    /api/admin/one-to-one/search?q=
//         PUT    /api/admin/one-to-one/student/:id   { trainerId, start, end }
//         DELETE /api/admin/one-to-one/student/:id
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart'; // AdminMenuIcon
import 'package:lets_speake_manager/Api/admin_live.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _teal = Color(0xFF1AA6A6);
const Color _amber = Color(0xFFE59E1B);
const Color _blue = Color(0xFF2E86C9);

// the day on the timeline: 5 AM → 9 PM
const int _dayStart = 5 * 60;
const int _dayEnd = 21 * 60;

class AdminOneToOneScreen extends StatefulWidget {
  final bool embedded;
  const AdminOneToOneScreen({super.key, this.embedded = false});

  @override
  State<AdminOneToOneScreen> createState() => _AdminOneToOneScreenState();
}

class _AdminOneToOneScreenState extends State<AdminOneToOneScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _trainers = [];
  int _total = 0;
  String _lang = 'All'; // All | English | Hindi
  String _q = '';
  final TextEditingController _qC = TextEditingController();
  void Function()? _stopLive;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _stopLive = AdminLive.on(['student_update'], () => _load(quiet: true));
    // "● now" and the red now-line move with the clock
    _tick = Timer.periodic(
      const Duration(minutes: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _stopLive?.call();
    _tick?.cancel();
    _qC.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) setState(() => _loading = true);
    try {
      final r = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}/admin/one-to-one'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) throw 'Could not load (${r.statusCode})';
      final d = jsonDecode(r.body);
      if (!mounted) return;
      setState(() {
        _trainers = List<Map<String, dynamic>>.from(
          ((d['trainers'] as List?) ?? []).whereType<Map>().map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _total = ((d['totalStudents'] ?? 0) as num).toInt();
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

  void _toast(String msg, Color c) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: c,
        behavior: SnackBarBehavior.floating,
        width: 520,
      ),
    );
  }

  // ═════════ helpers ═════════

  String _stageOf(String? st) => (st == null || st.isEmpty || st == 'null')
      ? 'No stage'
      : st.replaceAll('stage', 'Stage ');
  String _plural(int n, String w) => '$n $w${n == 1 ? '' : 's'}';

  TimeOfDay _parse(String? hhmm, TimeOfDay fallback) {
    final p = (hhmm ?? '').split(':');
    if (p.length != 2) return fallback;
    return TimeOfDay(
      hour: int.tryParse(p[0]) ?? fallback.hour,
      minute: int.tryParse(p[1]) ?? fallback.minute,
    );
  }

  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  int _mins(String? hhmm) {
    final p = (hhmm ?? '').split(':');
    return p.length == 2
        ? (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0)
        : 0;
  }

  String _clock(int m) {
    final h = m ~/ 60, mi = m % 60;
    return '${h % 12 == 0 ? 12 : h % 12}:${mi.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }

  String _len(int m) => m % 60 == 0
      ? '${m ~/ 60} h'
      : (m >= 60 ? '${m ~/ 60} h ${m % 60} m' : '$m m');
  int get _nowMin {
    final n = DateTime.now();
    return n.hour * 60 + n.minute;
  }

  List<Map> _studentsOf(Map t) =>
      ((t['students'] as List?) ?? []).whereType<Map>().toList();

  bool _studentMatch(Map s) {
    final q = _q.trim().toLowerCase();
    return q.isEmpty ||
        '${s['name'] ?? ''}'.toLowerCase().contains(q) ||
        (q.length >= 3 && '${s['phone'] ?? ''}'.contains(q));
  }

  /// trainers shown: language + (trainer name OR one of his students matches)
  List<Map<String, dynamic>> get _shown => _trainers.where((t) {
    if (_lang != 'All' && t['language'] != _lang) return false;
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return true;
    return '${t['name'] ?? ''}'.toLowerCase().contains(q) ||
        _studentsOf(t).any(_studentMatch);
  }).toList();

  // ═════════ add / edit ═════════

  /// 🔎 search a student by name or phone
  Future<Map<String, dynamic>?> _pickStudent() async {
    List<Map<String, dynamic>> results = [];
    bool searching = false;
    String typed = '';
    Timer? debounce;
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 720),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          Future<void> run(String q) async {
            typed = q.trim();
            if (typed.length < 2) return setS(() => results = []);
            setS(() => searching = true);
            try {
              final r = await http
                  .get(
                    Uri.parse(
                      '${ApiEndpoints.baseUrl}/admin/one-to-one/search?q=${Uri.encodeQueryComponent(typed)}',
                    ),
                    headers: ApiHeaders.auth(),
                  )
                  .timeout(const Duration(seconds: 20));
              final d = jsonDecode(r.body);
              results = List<Map<String, dynamic>>.from(
                ((d['students'] as List?) ?? []).whereType<Map>().map(
                  (e) => Map<String, dynamic>.from(e),
                ),
              );
            } catch (_) {
              results = [];
            }
            if (ctx.mounted) setS(() => searching = false);
          }

          Widget stageChip(String text, Color c) => Container(
            margin: const EdgeInsets.only(right: 6, top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: c,
              ),
            ),
          );

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                12,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 10,
              ),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _teal.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_search_rounded,
                          color: _teal,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Step 1 • Find the student',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _text,
                              ),
                            ),
                            Text(
                              'Online students only • needs a stage first',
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
                  const SizedBox(height: 12),
                  TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Type name or phone number',
                      filled: true,
                      fillColor: _bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _border),
                      ),
                      isDense: true,
                    ),
                    onChanged: (v) {
                      debounce?.cancel();
                      debounce = Timer(
                        const Duration(milliseconds: 350),
                        () => run(v),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 3,
                    child: searching
                        ? const LinearProgressIndicator(color: _navy)
                        : null,
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: results.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  typed.length < 2
                                      ? Icons.keyboard_rounded
                                      : Icons.search_off_rounded,
                                  size: 44,
                                  color: _secondary.withValues(alpha: 0.5),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  typed.length < 2
                                      ? 'Type at least 2 letters of the name\nor 3+ digits of the phone number'
                                      : (searching
                                            ? 'Searching…'
                                            : 'No student found for "$typed"'),
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    color: _secondary,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: results.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final s = results[i];
                              final offline = s['mode'] == 'offline';
                              final en = '${s['englishStage'] ?? ''}';
                              final hi = '${s['hindiStage'] ?? ''}';
                              final one = s['oneToOne'] is Map
                                  ? Map<String, dynamic>.from(s['oneToOne'])
                                  : null;
                              return Material(
                                color: offline ? const Color(0xFFFAFAFA) : _bg,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: offline
                                      ? null
                                      : () => Navigator.pop(ctx, s),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: _border),
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              (offline ? _secondary : _navy)
                                                  .withValues(alpha: 0.10),
                                          child: Text(
                                            '${s['name'] ?? '?'}'.isEmpty
                                                ? '?'
                                                : '${s['name']}'[0]
                                                      .toUpperCase(),
                                            style: GoogleFonts.poppins(
                                              color: offline
                                                  ? _secondary
                                                  : _navy,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${s['name']}',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                  color: offline
                                                      ? _secondary
                                                      : _text,
                                                ),
                                              ),
                                              Text(
                                                '${s['phone'] ?? ''}',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 11.5,
                                                  color: _secondary,
                                                ),
                                              ),
                                              Wrap(
                                                children: [
                                                  if (offline)
                                                    stageChip(
                                                      'Offline — 1on1 is online only',
                                                      _red,
                                                    ),
                                                  if (!offline && en.isNotEmpty)
                                                    stageChip(
                                                      'English ${_stageOf(en)}',
                                                      _blue,
                                                    ),
                                                  if (!offline && hi.isNotEmpty)
                                                    stageChip(
                                                      'Hindi ${_stageOf(hi)}',
                                                      _teal,
                                                    ),
                                                  if (!offline &&
                                                      en.isEmpty &&
                                                      hi.isEmpty)
                                                    stageChip(
                                                      'No stage yet',
                                                      _amber,
                                                    ),
                                                  if (one != null)
                                                    stageChip(
                                                      '👤 1on1 with ${one['trainerName']} • ${one['slot']}',
                                                      _navy,
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!offline)
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            color: _secondary,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// trainer + start / length for this student (busy slots of the trainer shown)
  Future<void> _edit(
    Map<String, dynamic> student, {
    Map<String, dynamic>? current,
    String? trainerId,
  }) async {
    if (_trainers.isEmpty) {
      return _toast(
        'First make a 1on1 trainer: Staff Accounts → Trainer type "1on1 trainer"',
        _amber,
      );
    }
    String tid =
        trainerId ??
        current?['trainerId']?.toString() ??
        _trainers.first['_id'].toString();
    if (!_trainers.any((t) => '${t['_id']}' == tid))
      tid = _trainers.first['_id'].toString();
    TimeOfDay start = _parse(
      current?['start'],
      const TimeOfDay(hour: 5, minute: 30),
    );
    TimeOfDay end = _parse(
      current?['end'],
      const TimeOfDay(hour: 7, minute: 0),
    );
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(
          builder: (ctx, setD) {
            final t = _trainers.firstWhere(
              (x) => '${x['_id']}' == tid,
              orElse: () => _trainers.first,
            );
            final lang = '${t['language'] ?? 'English'}';
            final stage =
                '${student[lang == 'Hindi' ? 'hindiStage' : 'englishStage'] ?? student['stage'] ?? ''}';
            final noStage = stage.isEmpty || stage == 'null';
            final s = start.hour * 60 + start.minute;
            final e = end.hour * 60 + end.minute;
            // his OTHER students' slots → clash warning before saving
            final others = _studentsOf(
              t,
            ).where((x) => '${x['_id']}' != '${student['_id']}').toList();
            final clash = others
                .where(
                  (x) => _mins('${x['start']}') < e && s < _mins('${x['end']}'),
                )
                .toList();

            Widget timeBox(
              String label,
              TimeOfDay v,
              void Function(TimeOfDay) set,
            ) => Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final x = await showTimePicker(
                    context: ctx,
                    initialTime: v,
                    helpText: label,
                  );
                  if (x != null) setD(() => set(x));
                },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: _secondary,
                              ),
                            ),
                            Text(
                              v.format(ctx),
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _text,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.schedule_rounded,
                        size: 18,
                        color: _secondary,
                      ),
                    ],
                  ),
                ),
              ),
            );
            void setLength(int m) => setD(() {
              final total = start.hour * 60 + start.minute + m;
              end = TimeOfDay(hour: (total ~/ 60) % 24, minute: total % 60);
            });

            return AlertDialog(
              backgroundColor: Colors.white,
              titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 4),
              title: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: _navy,
                    child: Text(
                      '${student['name'] ?? '?'}'.isEmpty
                          ? '?'
                          : '${student['name']}'[0].toUpperCase(),
                      style: GoogleFonts.poppins(
                        color: Colors.white,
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
                          '${student['name']}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            color: _text,
                          ),
                        ),
                        Text(
                          current == null
                              ? 'Step 2 • trainer and time'
                              : 'Change trainer / time',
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
              content: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Text(
                      '1on1 trainer',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: tid,
                      isExpanded: true,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(
                          Icons.person_pin_rounded,
                          size: 20,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: [
                        for (final x in _trainers)
                          DropdownMenuItem(
                            value: '${x['_id']}',
                            child: Text(
                              '${x['name']} • ${x['language']} • ${_plural(((x['count'] ?? 0) as num).toInt(), 'student')}',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                          ),
                      ],
                      onChanged: (v) => setD(() => tid = v ?? tid),
                    ),
                    const SizedBox(height: 10),
                    // 🗓 his day: busy slots + the one being set
                    Text(
                      '${t['name']}\'s day',
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _secondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _timeline(
                      others,
                      preview: (s, e),
                      clashes: clash.isNotEmpty,
                      height: 30,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        timeBox('Starts', start, (v) {
                          final len = (e - s) > 0
                              ? e - s
                              : 90; // keep the same length
                          start = v;
                          final total = v.hour * 60 + v.minute + len;
                          end = TimeOfDay(
                            hour: (total ~/ 60) % 24,
                            minute: total % 60,
                          );
                        }),
                        const SizedBox(width: 8),
                        timeBox('Ends', end, (v) => end = v),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final m in const [60, 90, 120])
                          ChoiceChip(
                            label: Text(
                              _len(m),
                              style: GoogleFonts.poppins(fontSize: 12),
                            ),
                            selected: e - s == m,
                            onSelected: (_) => setLength(m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (noStage || clash.isNotEmpty ? _red : _teal)
                            .withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        noStage
                            ? '⚠️ ${student['name']} has no $lang stage. Give a stage first.'
                            : clash.isNotEmpty
                            ? '⚠️ Clashes with ${clash.map((x) => '${x['name']} (${x['slot']})').join(', ')}'
                            : '✅ $lang ${_stageOf(stage)} • ${e > s ? _len(e - s) : ''} • materials and tests same as his stage',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: noStage || clash.isNotEmpty ? _red : _text,
                        ),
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
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: () {
                    if (e <= s)
                      return setD(
                        () => err = 'End time must be after start time',
                      );
                    Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(current == null ? 'Give 1on1 class' : 'Save'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final r = await http
          .put(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/admin/one-to-one/student/${student['_id']}',
            ),
            headers: ApiHeaders.json(),
            body: jsonEncode({
              'trainerId': tid,
              'start': _hhmm(start),
              'end': _hhmm(end),
            }),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode >= 300)
        throw (d is Map ? d['message'] : null) ?? 'Could not save';
      _toast('✅ ${d['message'] ?? 'Saved'}', _green);
      _load(quiet: true);
    } catch (e) {
      _toast(e.toString(), _red);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add({String? trainerId}) async {
    final s = await _pickStudent();
    if (s == null || !mounted) return;
    await _edit(
      s,
      current: s['oneToOne'] is Map
          ? Map<String, dynamic>.from(s['oneToOne'])
          : null,
      trainerId: trainerId,
    );
  }

  Future<void> _remove(Map s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          'Stop 1on1 for ${s['name']}?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'He goes back to the normal class of his stage (his stream / timing).',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep 1on1'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Stop 1on1'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await http
          .delete(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/admin/one-to-one/student/${s['_id']}',
            ),
            headers: ApiHeaders.json(),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode >= 300)
        throw (d is Map ? d['message'] : null) ?? 'Failed';
      _toast('${d['message'] ?? 'Done'}', _green);
      _load(quiet: true);
    } catch (e) {
      _toast(e.toString(), _red);
    }
  }

  // ═════════ UI ═════════

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final list = _shown;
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
              'One-by-one classes',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              '1 trainer + 1 student • online',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              onPressed: _busy ? null : () => _add(),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(
                wide ? 'Add 1on1 student' : 'Add',
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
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
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  wide ? 22 : 14,
                  14,
                  wide ? 22 : 14,
                  40,
                ),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                _error!,
                                style: GoogleFonts.poppins(
                                  color: _red,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          _summary(wide),
                          const SizedBox(height: 12),
                          _filterBar(wide),
                          const SizedBox(height: 14),
                          if (_trainers.isEmpty)
                            _emptyBox(
                              Icons.person_pin_rounded,
                              'No 1on1 trainers yet',
                              'Staff Accounts → create or edit a trainer → Trainer type "1on1 trainer".',
                            )
                          else if (list.isEmpty)
                            _emptyBox(
                              Icons.search_off_rounded,
                              'Nothing matches',
                              'Change or clear the search / language.',
                            )
                          else if (wide && list.length > 1)
                            LayoutBuilder(
                              builder: (_, c) {
                                final w = (c.maxWidth - 14) / 2;
                                return Wrap(
                                  spacing: 14,
                                  runSpacing: 14,
                                  children: [
                                    for (final t in list)
                                      SizedBox(
                                        width: w,
                                        child: _trainerCard(t),
                                      ),
                                  ],
                                );
                              },
                            )
                          else
                            for (final t in list)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: _trainerCard(t),
                              ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _emptyBox(IconData icon, String title, String sub) => Container(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
    ),
    child: Column(
      children: [
        Icon(icon, size: 46, color: _secondary.withValues(alpha: 0.6)),
        const SizedBox(height: 8),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _text,
          ),
        ),
        Text(
          sub,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
        ),
      ],
    ),
  );

  /// 🔢 trainers • students • in class time now • free trainers
  Widget _summary(bool wide) {
    final now = _nowMin;
    final allStudents = [for (final t in _trainers) ..._studentsOf(t)];
    final inSlot = allStudents
        .where(
          (s) => _mins('${s['start']}') <= now && now <= _mins('${s['end']}'),
        )
        .length;
    final freeTrainers = _trainers.where((t) => _studentsOf(t).isEmpty).length;
    Widget tile(String v, String label, IconData icon, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: c, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v,
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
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
        '${_trainers.length}',
        '1on1 trainers',
        Icons.person_pin_rounded,
        _navy,
      ),
      tile('$_total', '1on1 students', Icons.groups_rounded, _teal),
      tile(
        '$inSlot',
        'Class time now',
        Icons.radio_button_checked_rounded,
        _green,
      ),
      tile(
        '$freeTrainers',
        'Trainers with no student',
        Icons.event_available_rounded,
        _amber,
      ),
    ];
    return wide
        ? Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                tiles[i],
              ],
            ],
          )
        : Column(
            children: [
              Row(children: [tiles[0], const SizedBox(width: 8), tiles[1]]),
              const SizedBox(height: 8),
              Row(children: [tiles[2], const SizedBox(width: 8), tiles[3]]),
            ],
          );
  }

  Widget _filterBar(bool wide) {
    final search = SizedBox(
      height: 44,
      child: TextField(
        controller: _qC,
        onChanged: (v) => setState(() => _q = v),
        style: GoogleFonts.poppins(fontSize: 13, color: _text),
        decoration: InputDecoration(
          hintText: 'Search trainer or student (name / phone)',
          hintStyle: GoogleFonts.poppins(fontSize: 13, color: _secondary),
          prefixIcon: const Icon(Icons.search_rounded, color: _secondary),
          suffixIcon: _q.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() {
                    _qC.clear();
                    _q = '';
                  }),
                ),
          contentPadding: EdgeInsets.zero,
          filled: true,
          fillColor: _bg,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: _border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: _border),
          ),
        ),
      ),
    );
    Widget langBtn(String l) {
      final on = _lang == l;
      final n = l == 'All'
          ? _trainers.length
          : _trainers.where((t) => t['language'] == l).length;
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _lang = l),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on ? _navy : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            '$l  $n',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: on ? Colors.white : _text,
            ),
          ),
        ),
      );
    }

    final lang = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [langBtn('All'), langBtn('English'), langBtn('Hindi')],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: wide
          ? Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: 10),
                lang,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [search, const SizedBox(height: 8), lang],
            ),
    );
  }

  /// 🗓 5 AM → 9 PM bar: his students' slots (teal), the new slot (navy / red on clash), the red "now" line
  Widget _timeline(
    List<Map> slots, {
    (int, int)? preview,
    bool clashes = false,
    double height = 26,
  }) {
    const span = _dayEnd - _dayStart;
    double x(int m, double w) =>
        ((m.clamp(_dayStart, _dayEnd) - _dayStart) / span) * w;
    final now = _nowMin;
    return Column(
      children: [
        LayoutBuilder(
          builder: (_, c) {
            final w = c.maxWidth;
            return SizedBox(
              height: height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: _bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _border),
                      ),
                    ),
                  ),
                  for (final s in slots)
                    Positioned(
                      left: x(_mins('${s['start']}'), w),
                      width:
                          (x(_mins('${s['end']}'), w) -
                                  x(_mins('${s['start']}'), w))
                              .clamp(3.0, w),
                      top: 3,
                      bottom: 3,
                      child: Tooltip(
                        message: '${s['name']} • ${s['slot'] ?? ''}',
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _teal.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${s['name']}'.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: GoogleFonts.poppins(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (preview != null && preview.$2 > preview.$1)
                    Positioned(
                      left: x(preview.$1, w),
                      width: (x(preview.$2, w) - x(preview.$1, w)).clamp(
                        3.0,
                        w,
                      ),
                      top: 1,
                      bottom: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: (clashes ? _red : _navy).withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: clashes ? _red : _navy,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                  if (now >= _dayStart && now <= _dayEnd)
                    Positioned(
                      left: x(now, w) - 1,
                      width: 2,
                      top: 0,
                      bottom: 0,
                      child: Container(color: _red),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            for (final h in const [5, 8, 11, 14, 17, 21])
              Expanded(
                child: Text(
                  h <= 12 ? '$h ${h == 12 ? 'PM' : 'AM'}' : '${h - 12} PM',
                  textAlign: h == 5
                      ? TextAlign.left
                      : (h == 21 ? TextAlign.right : TextAlign.center),
                  style: GoogleFonts.poppins(fontSize: 9, color: _secondary),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _trainerCard(Map<String, dynamic> t) {
    final all = _studentsOf(
      t,
    )..sort((a, b) => _mins('${a['start']}').compareTo(_mins('${b['start']}')));
    final students =
        _q.trim().isEmpty ||
            '${t['name'] ?? ''}'.toLowerCase().contains(_q.trim().toLowerCase())
        ? all
        : all.where(_studentMatch).toList();
    final busyMins = all.fold<int>(
      0,
      (m, s) =>
          m + (_mins('${s['end']}') - _mins('${s['start']}')).clamp(0, 1440),
    );
    final now = _nowMin;
    final langColor = t['language'] == 'Hindi' ? _teal : _blue;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // header
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            decoration: BoxDecoration(
              color: langColor.withValues(alpha: 0.05),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: _navy,
                  child: Text(
                    '${t['name'] ?? '?'}'.isEmpty
                        ? '?'
                        : '${t['name']}'[0].toUpperCase(),
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${t['name']}',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _chip('👤 1on1 • ${t['language']}', langColor),
                          _chip(_plural(all.length, 'student'), _teal),
                          if (busyMins > 0)
                            _chip('${_len(busyMins)} a day', _navy),
                        ],
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _add(trainerId: '${t['_id']}'),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    'Add student',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _timeline(all),
                const SizedBox(height: 10),
                if (all.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _bg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.event_available_rounded,
                          color: _amber,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Free the whole day — tap "Add student" to give him a 1on1 student.',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: _text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final s in students)
                  () {
                    final st = _mins('${s['start']}'),
                        en = _mins('${s['end']}');
                    final live = st <= now && now <= en;
                    final done = now > en;
                    final c = live ? _green : (done ? _secondary : _navy);
                    return Container(
                      margin: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        color: live
                            ? _green.withValues(alpha: 0.05)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: live ? _green.withValues(alpha: 0.5) : _border,
                        ),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              width: 98,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: c.withValues(alpha: 0.07),
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(14),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    _clock(st),
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: c,
                                    ),
                                  ),
                                  Text(
                                    'to ${_clock(en)}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 10.5,
                                      color: _secondary,
                                    ),
                                  ),
                                  Text(
                                    _len((en - st).clamp(0, 1440)),
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      color: _secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${s['name']}',
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.poppins(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: _text,
                                            ),
                                          ),
                                        ),
                                        if (live)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              left: 6,
                                            ),
                                            child: _chip(
                                              '● class time now',
                                              _green,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _chip(
                                          '${s['language']} ${s['stageLabel']}',
                                          '${s['language']}' == 'Hindi'
                                              ? _teal
                                              : _blue,
                                        ),
                                        if ('${s['phone'] ?? ''}'.isNotEmpty)
                                          Text(
                                            '${s['phone']}',
                                            style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              color: _secondary,
                                            ),
                                          ),
                                        if ('${s['feeStatus'] ?? ''}' ==
                                            'unpaid')
                                          _chip('Fee unpaid', _red),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'More',
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                color: _secondary,
                              ),
                              onSelected: (v) {
                                if (v == 'edit')
                                  _edit(
                                    Map<String, dynamic>.from(s),
                                    current: Map<String, dynamic>.from(s),
                                  );
                                if (v == 'stop') _remove(s);
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.edit_calendar_rounded,
                                        size: 18,
                                        color: _navy,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Change time / trainer',
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'stop',
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.person_remove_alt_1_rounded,
                                        size: 18,
                                        color: _red,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Stop 1on1 (back to normal class)',
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          color: _red,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: c.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: GoogleFonts.poppins(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: c,
      ),
    ),
  );
}
