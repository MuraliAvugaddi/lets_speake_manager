// =========================================================================
// ADMISSIONS — people who called / came to ask about the institute
//
//   top        month ‹ › • People | Report
//   numbers    talked • joined (%) • came to class • waiting  (+ already students, shown apart)
//   funnel     talked → joined → came to class
//   PEOPLE     search • All / Joined / Waiting / Already student • manager
//              card: name, phone, date, manager, English level, status → tap = details
//   DETAILS    status, education, course, what we talked, later calls (+ add one inline),
//              Journey / Edit / Remove
//   NEW        name • phone (checked while typing: already a student? already talked?) •
//              education • course • class • what we talked • English level
//              A number that is ALREADY a student cannot be saved as a new admission
//              (only as a "re-join talk" for a dropout coming back).
//   REPORT     per manager (conversion bar) and day by day
//
//   Uses: /api/admin/admissions (GET, POST), /:id (PUT, DELETE), /:id/note (POST),
//         /api/admin/admissions/report?month=, /api/admin/admissions/check?phone=
// =========================================================================
import 'package:lets_speake_manager/Api/idem_key.dart'; // 🔁 double click = one action
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart'; // AdminMenuIcon
import 'package:lets_speake_manager/Api/admin_live.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:lets_speake_manager/screens/StudentJourneyScreen.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);
const Color _teal = Color(0xFF1AA6A6);
const Color _purple = Color(0xFF7A5AF8);

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _levels = ['Not tested', 'Beginner', 'Basic', 'Okay', 'Good', 'Very good'];

class AdminAdmissionsScreen extends StatefulWidget {
  final bool embedded;
  const AdminAdmissionsScreen({super.key, this.embedded = false});

  @override
  State<AdminAdmissionsScreen> createState() => _AdminAdmissionsScreenState();
}

class _AdminAdmissionsScreenState extends State<AdminAdmissionsScreen> {
  String _tab = 'list'; // list | report
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _report = {};
  late String _month = _thisMonth();
  String _status = 'all'; // all | joined | waiting | already   (filtered here → counts on the buttons)
  String _managerId = ''; // '' = all managers
  String _q = '';
  final TextEditingController _qC = TextEditingController();
  Timer? _debounce;
  void Function()? _stopLive;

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
    // another manager added one / a student just registered → refresh
    _stopLive = AdminLive.on(['admission_update', 'new_user_registered'], () => _load(quiet: true));
  }

  @override
  void dispose() {
    _stopLive?.call();
    _debounce?.cancel();
    _qC.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) setState(() => _loading = true);
    try {
      final base = ApiEndpoints.baseUrl;
      final qs = 'month=$_month&status=all'
          '${_managerId.isNotEmpty ? '&managerId=$_managerId' : ''}'
          '${_q.trim().length >= 2 ? '&q=${Uri.encodeQueryComponent(_q.trim())}' : ''}';
      final res = await Future.wait([
        http.get(Uri.parse('$base/admin/admissions?$qs'), headers: ApiHeaders.auth()).timeout(const Duration(seconds: 30)),
        http.get(Uri.parse('$base/admin/admissions/report?month=$_month'), headers: ApiHeaders.auth()).timeout(const Duration(seconds: 30)),
      ]);
      if (res[0].statusCode != 200) throw 'Could not load (${res[0].statusCode})';
      if (!mounted) return;
      setState(() {
        final d = jsonDecode(res[0].body);
        _rows = List<Map<String, dynamic>>.from(
          ((d['admissions'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
        );
        if (res[1].statusCode == 200) _report = Map<String, dynamic>.from(jsonDecode(res[1].body));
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

  /// POST / PUT / DELETE → reply map, or null on error.
  /// 409: {existingId} (already talked to) or {student} (already a student).
  Future<Map?> _send(String method, String path, [Map<String, dynamic>? body]) async {
    setState(() => _busy = true);
    try {
      final uri = Uri.parse('${ApiEndpoints.baseUrl}$path');
      // 🔁 a new admission is sent with a one-time key → a double click saves it once
      final h = {...ApiHeaders.json(), if (method == 'POST' && path == '/admin/admissions') ...IdemKey.header('adm')};
      final r = await (method == 'POST'
              ? http.post(uri, headers: h, body: jsonEncode(body ?? {}))
              : method == 'PUT'
                  ? http.put(uri, headers: h, body: jsonEncode(body ?? {}))
                  : http.delete(uri, headers: h))
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode == 409 && d is Map && (d['existingId'] != null || d['student'] != null)) {
        _toast('${d['message']}', _amber);
        return d;
      }
      if (r.statusCode >= 300) throw (d is Map ? d['message'] : null) ?? 'Failed';
      _toast('${d['message'] ?? 'Saved'}', _green);
      await _load(quiet: true);
      return d is Map ? d : {};
    } catch (e) {
      _toast(e.toString(), _red);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ═════════ helpers ═════════

  int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  /// "02-01-2027" → "2 Jan"
  String _short(dynamic key) {
    final p = '${key ?? ''}'.split('-');
    if (p.length != 3) return '${key ?? ''}';
    final m = int.tryParse(p[1]) ?? 1;
    return '${int.tryParse(p[0]) ?? p[0]} ${_mon[(m - 1).clamp(0, 11)]}';
  }

  String _date(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    if (d == null) return '';
    return '${d.day} ${_mon[d.month - 1]} ${d.year}';
  }

  int _daysSince(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    return d == null ? 0 : DateTime.now().difference(d).inDays;
  }

  /// joined • in class | joined • no class yet | already a student | waiting N days
  (String, Color, IconData) _statusOf(Map a) {
    if (a['alreadyStudent'] == true) return ('Already a student', _purple, Icons.badge_rounded);
    if (a['joined'] == true) {
      return a['cameToClass'] == true
          ? ('Joined • in class', _green, Icons.check_circle_rounded)
          : ('Joined • no class yet', _teal, Icons.how_to_reg_rounded);
    }
    final d = _daysSince(a['createdAt']);
    return (d == 0 ? 'Waiting • today' : 'Waiting • $d day${d == 1 ? '' : 's'}', _amber, Icons.hourglass_top_rounded);
  }

  bool _is(Map a, String s) {
    switch (s) {
      case 'joined':
        return a['joined'] == true;
      case 'already':
        return a['alreadyStudent'] == true;
      case 'waiting':
        return a['joined'] != true && a['alreadyStudent'] != true;
      default:
        return true;
    }
  }

  List<Map<String, dynamic>> get _shown => _rows.where((a) => _is(a, _status)).toList();

  Widget _chip(String t, Color c, {IconData? icon}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: c), const SizedBox(width: 4)],
          Text(t, style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: c)),
        ]),
      );

  Widget _stars(int n, {double size = 16}) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++) Icon(i <= n ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: _amber),
      ]);

  Widget _avatar(String name, Color c, {double r = 20}) => CircleAvatar(
        radius: r,
        backgroundColor: c.withValues(alpha: 0.12),
        child: Text(name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
            style: GoogleFonts.poppins(color: c, fontWeight: FontWeight.w800, fontSize: r * 0.75)),
      );

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
        child: child,
      );

  Widget _section(String t) => Text(t.toUpperCase(),
      style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w700, color: _secondary, letterSpacing: 0.6));

  // ═════════ new / edit admission ═════════

  Future<void> _form({Map<String, dynamic>? old}) async {
    final name = TextEditingController(text: old?['name'] ?? '');
    final phone = TextEditingController(text: old?['phone'] ?? '');
    final edu = TextEditingController(text: old?['education'] ?? '');
    final talk = TextEditingController(text: old?['conversation'] ?? '');
    String language = '${old?['language'] ?? ''}';
    String mode = '${old?['mode'] ?? ''}';
    int rating = _n(old?['englishRating']);
    String? err;
    // 🔍 live phone check
    Map? found; // { student, admission }
    String checked = '';
    bool checking = false;
    bool rejoin = false; // dropout coming back → allowed as a "re-join talk"
    Timer? t;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(builder: (ctx, setD) {
          final digits = phone.text.replaceAll(RegExp(r'\D'), '');
          final p10 = digits.length >= 10 ? digits.substring(digits.length - 10) : '';
          final student = found?['student'] is Map ? Map<String, dynamic>.from(found!['student']) : null;
          final earlier = found?['admission'] is Map ? Map<String, dynamic>.from(found!['admission']) : null;
          final isNew = old == null;
          final sameRow = earlier != null && !isNew && '${earlier['_id']}' == '${old?['_id']}';
          final blocked = isNew && student != null && checked == p10 && !rejoin;

          void runCheck() {
            t?.cancel();
            if (p10.isEmpty || p10 == checked) return;
            t = Timer(const Duration(milliseconds: 400), () async {
              setD(() => checking = true);
              try {
                final r = await http
                    .get(Uri.parse('${ApiEndpoints.baseUrl}/admin/admissions/check?phone=$p10'), headers: ApiHeaders.auth())
                    .timeout(const Duration(seconds: 15));
                if (r.statusCode == 200) found = jsonDecode(r.body) as Map;
              } catch (_) {}
              checked = p10;
              rejoin = false;
              if (ctx.mounted) setD(() => checking = false);
            });
          }

          InputDecoration deco(String label, IconData icon, {String? hint}) => InputDecoration(
                labelText: label,
                hintText: hint,
                prefixIcon: Icon(icon, size: 20),
                isDense: true,
                filled: true,
                fillColor: _bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _border)),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _border)),
              );

          Widget seg(String label, List<String> values, String sel, void Function(String) set) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: _text)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(11), border: Border.all(color: _border)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final v in values)
                        InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setD(() => set(sel == v ? '' : v)),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: sel == v ? _navy : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(v[0].toUpperCase() + v.substring(1),
                                style: GoogleFonts.poppins(
                                    fontSize: 12.5, fontWeight: FontWeight.w700, color: sel == v ? Colors.white : _text)),
                          ),
                        ),
                    ]),
                  ),
                ],
              );

          // ⚠️ what the phone check found
          Widget? warning() {
            if (checking) {
              return Row(children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                Text('Checking this number…', style: GoogleFonts.poppins(fontSize: 12, color: _secondary)),
              ]);
            }
            if (p10.isEmpty || checked != p10) return null;
            if (student != null && (isNew || '${old?['userId']}' != '${student['_id']}')) {
              final stages = ((student['stages'] as List?) ?? const []).join(', ');
              final dropout = student['isDropout'] == true;
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _red.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _red.withValues(alpha: 0.3)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.badge_rounded, color: _red, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('This number is already a student',
                          style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w800, color: _red)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    '${student['name']} • ${'${student['mode']}' == 'offline' ? 'Offline' : 'Online'}'
                    '${stages.isNotEmpty ? ' • $stages' : ''} • joined ${_date(student['joinedAt'])}'
                    '${dropout ? ' • DROPOUT' : ''}',
                    style: GoogleFonts.poppins(fontSize: 12, color: _text),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx, false);
                        Get.to(() => StudentJourneyScreen(userId: '${student['_id']}', name: '${student['name']}'));
                      },
                      icon: const Icon(Icons.timeline_rounded, size: 18),
                      label: const Text('Open journey'),
                    ),
                    if (isNew && dropout)
                      FilterChip(
                        selected: rejoin,
                        onSelected: (v) => setD(() => rejoin = v),
                        label: Text('Save as re-join talk', style: GoogleFonts.poppins(fontSize: 12)),
                      ),
                  ]),
                ]),
              );
            }
            if (earlier != null && !sameRow) {
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _amber.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _amber.withValues(alpha: 0.35)),
                ),
                child: Row(children: [
                  const Icon(Icons.history_rounded, color: _amber, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Already talked: ${earlier['name']} on ${earlier['date']} by ${earlier['managerName']}',
                      style: GoogleFonts.poppins(fontSize: 12, color: _text, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx, false);
                      _details(earlier);
                    },
                    child: const Text('Open it'),
                  ),
                ]),
              );
            }
            if (sameRow || student != null) return null;
            return Row(children: [
              const Icon(Icons.check_circle_rounded, color: _green, size: 16),
              const SizedBox(width: 6),
              Text('New number — not a student yet', style: GoogleFonts.poppins(fontSize: 12, color: _green)),
            ]);
          }

          final w = warning();
          final wide = MediaQuery.of(ctx).size.width >= 760;
          final nameField = TextField(controller: name, decoration: deco('Full name', Icons.person_rounded));
          final phoneField = TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            maxLength: 14,
            decoration:
                deco('Phone number', Icons.phone_rounded, hint: 'Same number they use for the app').copyWith(counterText: ''),
            onChanged: (_) {
              setD(() {});
              runCheck();
            },
          );

          return Dialog(
            backgroundColor: Colors.white,
            insetPadding: const EdgeInsets.all(20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // header
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 12, 10),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: _navy.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
                      child: Icon(isNew ? Icons.person_add_alt_1_rounded : Icons.edit_rounded, color: _navy, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(isNew ? 'New admission' : 'Edit admission',
                            style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w800, color: _text)),
                        Text('When they make an account with this phone, it links by itself.',
                            style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary)),
                      ]),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx, false), icon: const Icon(Icons.close_rounded)),
                  ]),
                ),
                const Divider(height: 1, color: _border),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (wide)
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: nameField),
                          const SizedBox(width: 10),
                          Expanded(child: phoneField),
                        ])
                      else ...[
                        nameField,
                        const SizedBox(height: 10),
                        phoneField,
                      ],
                      if (w != null) ...[const SizedBox(height: 10), w],
                      const SizedBox(height: 12),
                      TextField(controller: edu, decoration: deco('Education', Icons.school_rounded, hint: 'e.g. BBA, 12th, working')),
                      const SizedBox(height: 14),
                      Wrap(spacing: 18, runSpacing: 12, children: [
                        seg('Course', const ['English', 'Hindi', 'Both'], language, (v) => language = v),
                        seg('Class', const ['online', 'offline'], mode, (v) => mode = v),
                      ]),
                      const SizedBox(height: 14),
                      TextField(
                        controller: talk,
                        maxLines: 4,
                        maxLength: 3000,
                        decoration: deco('What we talked', Icons.chat_bubble_outline_rounded,
                                hint: 'Their goal, timing, fee questions, when they will join…')
                            .copyWith(alignLabelWithHint: true),
                      ),
                      const SizedBox(height: 6),
                      Text('English level (your quick test)',
                          style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: _text)),
                      const SizedBox(height: 4),
                      Row(children: [
                        for (var i = 1; i <= 5; i++)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setD(() => rating = rating == i ? 0 : i),
                            icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: _amber, size: 28),
                          ),
                        const SizedBox(width: 8),
                        _chip(_levels[rating.clamp(0, 5)], rating == 0 ? _secondary : _amber),
                      ]),
                      if (err != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(err!, style: GoogleFonts.poppins(fontSize: 12, color: _red)),
                        ),
                    ]),
                  ),
                ),
                const Divider(height: 1, color: _border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                  child: Row(children: [
                    if (blocked)
                      Expanded(
                        child: Text('Existing student — not a new admission',
                            style: GoogleFonts.poppins(fontSize: 12, color: _red, fontWeight: FontWeight.w600)),
                      )
                    else
                      const Spacer(),
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _navy,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: blocked || checking
                          ? null
                          : () {
                              if (name.text.trim().length < 2) return setD(() => err = 'Enter the name');
                              if (p10.isEmpty) return setD(() => err = 'Enter a valid 10-digit phone number');
                              Navigator.pop(ctx, true);
                            },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(isNew ? (rejoin ? 'Save re-join talk' : 'Save admission') : 'Save changes'),
                    ),
                  ]),
                ),
              ]),
            ),
          );
        }),
      ),
    );
    t?.cancel();
    if (ok != true) return;
    final body = {
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'education': edu.text.trim(),
      'conversation': talk.text.trim(),
      'englishRating': rating,
      'language': language,
      'mode': mode,
      if (rejoin) 'force': true,
    };
    final r = old == null
        ? await _send('POST', '/admin/admissions', body)
        : await _send('PUT', '/admin/admissions/${old['_id']}', body);
    // already added by someone → open that one (add a note there)
    if (r != null && r['existingId'] != null) {
      final ex = _rows.firstWhereOrNull((x) => '${x['_id']}' == '${r['existingId']}');
      if (ex != null) _details(ex);
    }
  }

  // ═════════ details ═════════

  Future<void> _details(Map a0) async {
    Map a = a0;
    final note = TextEditingController();
    await showDialog(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(builder: (ctx, setD) {
          final (label, c, icon) = _statusOf(a);
          final notes = ((a['notes'] as List?) ?? const []).whereType<Map>().toList();
          Widget info(IconData i, String k, String v) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(i, size: 18, color: _secondary),
                  const SizedBox(width: 10),
                  SizedBox(width: 96, child: Text(k, style: GoogleFonts.poppins(fontSize: 12, color: _secondary))),
                  Expanded(child: Text(v.isEmpty ? '—' : v, style: GoogleFonts.poppins(fontSize: 13, color: _text))),
                ]),
              );

          return Dialog(
            backgroundColor: Colors.white,
            insetPadding: const EdgeInsets.all(20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _avatar('${a['name']}', c, r: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${a['name']}', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w800, color: _text)),
                        Text('${a['phone']}  •  by ${a['managerName']} on ${_short(a['date'])}',
                            style: GoogleFonts.poppins(fontSize: 12, color: _secondary)),
                        const SizedBox(height: 6),
                        _chip(label, c, icon: icon),
                      ]),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                  ]),
                ),
                const Divider(height: 1, color: _border),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (a['alreadyStudent'] == true)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: _purple.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
                          child: Text(
                            'This number had a student account before this talk, so it is not counted as a new admission.',
                            style: GoogleFonts.poppins(fontSize: 12, color: _purple, fontWeight: FontWeight.w600),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(children: [
                          const Icon(Icons.record_voice_over_rounded, size: 18, color: _secondary),
                          const SizedBox(width: 10),
                          SizedBox(width: 96, child: Text('English', style: GoogleFonts.poppins(fontSize: 12, color: _secondary))),
                          _stars(_n(a['englishRating'])),
                          const SizedBox(width: 6),
                          Text(_levels[_n(a['englishRating']).clamp(0, 5)], style: GoogleFonts.poppins(fontSize: 12, color: _text)),
                        ]),
                      ),
                      info(Icons.school_rounded, 'Education', '${a['education'] ?? ''}'),
                      info(Icons.translate_rounded, 'Asked for',
                          [a['language'], a['mode']].where((e) => '${e ?? ''}'.isNotEmpty).join(' • ')),
                      if (a['userId'] != null) info(Icons.how_to_reg_rounded, 'Account', 'Made on ${_date(a['joinedAt'])}'),
                      _section('What we talked'),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(12)),
                        child: Text('${a['conversation'] ?? ''}'.isEmpty ? 'Nothing written' : '${a['conversation']}',
                            style: GoogleFonts.poppins(fontSize: 13, color: _text, height: 1.45)),
                      ),
                      const SizedBox(height: 14),
                      _section('Later calls (${notes.length})'),
                      const SizedBox(height: 6),
                      for (final n in notes)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _bg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border(left: BorderSide(color: _navy.withValues(alpha: 0.5), width: 3)),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${n['text']}', style: GoogleFonts.poppins(fontSize: 12.5, color: _text)),
                            Text('${n['byName']} • ${_date(n['at'])}', style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
                          ]),
                        ),
                      // ➕ add a call note right here
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: note,
                            decoration: InputDecoration(
                              hintText: 'Add a call note, e.g. "Called again, joins Monday"',
                              isDense: true,
                              filled: true,
                              fillColor: _bg,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                              enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: _navy),
                          tooltip: 'Add note',
                          onPressed: () async {
                            final text = note.text.trim();
                            if (text.isEmpty) return;
                            final r = await _send('POST', '/admin/admissions/${a['_id']}/note', {'text': text});
                            if (r != null && r['admission'] is Map) {
                              note.clear();
                              setD(() => a = Map<String, dynamic>.from(r['admission']));
                            }
                          },
                          icon: const Icon(Icons.send_rounded, size: 18),
                        ),
                      ]),
                      const SizedBox(height: 8),
                    ]),
                  ),
                ),
                const Divider(height: 1, color: _border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 20, 14),
                  child: Row(children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: _red),
                      onPressed: () async {
                        final yes = await showDialog<bool>(
                          context: ctx,
                          builder: (c2) => AlertDialog(
                            backgroundColor: Colors.white,
                            title: Text('Remove ${a['name']}?', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                            content: const Text('This admission entry and its notes will be deleted.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Cancel')),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: _red),
                                onPressed: () => Navigator.pop(c2, true),
                                child: const Text('Remove'),
                              ),
                            ],
                          ),
                        );
                        if (yes != true) return;
                        final r = await _send('DELETE', '/admin/admissions/${a['_id']}');
                        if (r != null && ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Remove'),
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _form(old: Map<String, dynamic>.from(a));
                      },
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text('Edit'),
                    ),
                    if (a['userId'] != null) ...[
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _navy),
                        onPressed: () {
                          Navigator.pop(ctx);
                          Get.to(() => StudentJourneyScreen(userId: '${a['userId']}', name: '${a['name']}'));
                        },
                        icon: const Icon(Icons.timeline_rounded, size: 18),
                        label: const Text('Journey'),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          );
        }),
      ),
    );
    note.dispose();
  }

  // ═════════ UI ═════════

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !widget.embedded,
        leading: widget.embedded && AdminShellNavigation.shouldShowMenuButton(context)
            ? IconButton(icon: AdminMenuIcon(Icons.menu_rounded), onPressed: AdminShellNavigation.openDrawer)
            : null,
        titleSpacing: widget.embedded && !AdminShellNavigation.shouldShowMenuButton(context) ? 20.0 : null,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Admissions', style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 17, color: _text)),
          Text('New people we talked to • who joined', style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
              ),
              onPressed: _busy ? null : () => _form(),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(wide ? 'New admission' : 'New', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          ),
          IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1, color: _border)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _navy))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(wide ? 22 : 14, 16, wide ? 22 : 14, 40),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(_error!, style: GoogleFonts.poppins(color: _red, fontSize: 12)),
                          ),
                        _topBar(),
                        const SizedBox(height: 14),
                        _summary(wide),
                        const SizedBox(height: 14),
                        if (_tab == 'list') ..._people(wide) else ..._reportView(wide),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  /// ‹ January 2027 ›   [ People | Report ]
  Widget _topBar() {
    final month = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Previous month',
          onPressed: () {
            setState(() => _month = _shiftMonth(_month, -1));
            _load();
          },
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        SizedBox(
          width: 140,
          child: Text(_monthLabel(_month),
              textAlign: TextAlign.center, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w800, color: _text)),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Next month',
          onPressed: _month == _thisMonth()
              ? null
              : () {
                  setState(() => _month = _shiftMonth(_month, 1));
                  _load();
                },
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]),
    );
    Widget tab(String key, String label, IconData icon) {
      final on = _tab == key;
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _tab = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(color: on ? _navy : Colors.transparent, borderRadius: BorderRadius.circular(9)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: on ? Colors.white : _text),
            const SizedBox(width: 6),
            Text(label, style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? Colors.white : _text)),
          ]),
        ),
      );
    }

    final tabs = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        tab('list', 'People', Icons.people_alt_rounded),
        tab('report', 'Report', Icons.bar_chart_rounded),
      ]),
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 10,
      spacing: 10,
      children: [month, tabs],
    );
  }

  /// numbers + conversion bar
  Widget _summary(bool wide) {
    final t = _report['totals'] is Map ? Map<String, dynamic>.from(_report['totals']) : <String, dynamic>{};
    final today = _report['today'] is Map ? Map<String, dynamic>.from(_report['today']) : <String, dynamic>{};
    final talked = _n(t['talked']), joined = _n(t['joined']), came = _n(t['came']), waiting = _n(t['waiting']);
    final already = _n(t['already']);
    String pct(int a, int b) => b == 0 ? '' : '${(a * 100 / b).round()}%';
    Widget tile(IconData icon, String v, String label, String sub, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: c, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v, style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w800, color: _text, height: 1.1)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: _text)),
                  Text(sub.isEmpty ? ' ' : sub,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
                ]),
              ),
            ]),
          ),
        );
    final tiles = [
      tile(Icons.forum_rounded, '$talked', 'Talked', 'Today ${_n(today['talked'])}', _navy),
      tile(Icons.how_to_reg_rounded, '$joined', 'Joined', pct(joined, talked).isEmpty ? '' : '${pct(joined, talked)} of talked', _green),
      tile(Icons.co_present_rounded, '$came', 'Came to class', pct(came, joined).isEmpty ? '' : '${pct(came, joined)} of joined', _teal),
      tile(Icons.hourglass_top_rounded, '$waiting', 'Waiting', 'Not joined yet', _amber),
    ];

    Widget part(int n, Color c) => n <= 0 ? const SizedBox.shrink() : Expanded(flex: n, child: Container(height: 10, color: c));
    final funnel = (talked == 0 && already == 0)
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _card(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('Conversion', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700, color: _text)),
                  const Spacer(),
                  if (already > 0) _chip('$already already students • not counted', _purple, icon: Icons.badge_rounded),
                ]),
                if (talked > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Row(children: [
                      part(came, _teal),
                      part(joined - came, _green),
                      part(waiting, _amber.withValues(alpha: 0.5)),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Wrap(spacing: 14, runSpacing: 4, children: [
                    _legend('Came to class', _teal),
                    _legend('Joined, no class yet', _green),
                    _legend('Waiting', _amber),
                  ]),
                ],
              ]),
            ),
          );

    return Column(children: [
      wide
          ? Row(children: [for (var i = 0; i < 4; i++) ...[if (i > 0) const SizedBox(width: 10), tiles[i]]])
          : Column(children: [
              Row(children: [tiles[0], const SizedBox(width: 8), tiles[1]]),
              const SizedBox(height: 8),
              Row(children: [tiles[2], const SizedBox(width: 8), tiles[3]]),
            ]),
      funnel,
    ]);
  }

  Widget _legend(String l, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(l, style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
      ]);

  // ═════════ PEOPLE ═════════

  List<Widget> _people(bool wide) {
    final managers = ((_report['managers'] as List?) ?? []).whereType<Map>().toList();
    final list = _shown;
    Widget statusBtn(String key, String label) {
      final on = _status == key;
      final n = _rows.where((a) => _is(a, key)).length;
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _status = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: on ? _navy : Colors.transparent, borderRadius: BorderRadius.circular(9)),
          child: Text('$label  $n',
              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: on ? Colors.white : _text)),
        ),
      );
    }

    final search = SizedBox(
      height: 44,
      child: TextField(
        controller: _qC,
        onChanged: (v) {
          setState(() => _q = v);
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 400), () => _load(quiet: true));
        },
        style: GoogleFonts.poppins(fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search name or phone',
          hintStyle: GoogleFonts.poppins(fontSize: 13, color: _secondary),
          prefixIcon: const Icon(Icons.search_rounded, color: _secondary),
          suffixIcon: _q.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _qC.clear();
                    setState(() => _q = '');
                    _load(quiet: true);
                  },
                ),
          contentPadding: EdgeInsets.zero,
          filled: true,
          fillColor: _bg,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: _border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: _border)),
        ),
      ),
    );
    final statusBar = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(11), border: Border.all(color: _border)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          statusBtn('all', 'All'),
          statusBtn('joined', 'Joined'),
          statusBtn('waiting', 'Waiting'),
          if (_rows.any((a) => a['alreadyStudent'] == true)) statusBtn('already', 'Already student'),
        ]),
      ),
    );
    final Widget? managerPick = managers.length < 2
        ? null
        : PopupMenuButton<String>(
            tooltip: 'Manager',
            onSelected: (v) {
              setState(() => _managerId = v);
              _load(quiet: true);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('All managers')),
              for (final m in managers) PopupMenuItem(value: '${m['managerId']}', child: Text('${m['name']}')),
            ],
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(11), border: Border.all(color: _border)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.badge_outlined, size: 18, color: _secondary),
                const SizedBox(width: 6),
                Text(
                  _managerId.isEmpty
                      ? 'All managers'
                      : '${managers.firstWhereOrNull((m) => '${m['managerId']}' == _managerId)?['name'] ?? 'Manager'}',
                  style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: _text),
                ),
                const Icon(Icons.arrow_drop_down_rounded, color: _secondary),
              ]),
            ),
          );

    return [
      _card(
        padding: const EdgeInsets.all(10),
        child: wide
            ? Row(children: [
                Expanded(child: search),
                const SizedBox(width: 10),
                statusBar,
                if (managerPick != null) ...[const SizedBox(width: 10), managerPick],
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                search,
                const SizedBox(height: 8),
                statusBar,
                if (managerPick != null) ...[const SizedBox(height: 8), managerPick],
              ]),
      ),
      const SizedBox(height: 12),
      if (list.isEmpty)
        _card(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
          child: Column(children: [
            Icon(_rows.isEmpty ? Icons.person_add_alt_rounded : Icons.search_off_rounded,
                size: 44, color: _secondary.withValues(alpha: 0.6)),
            const SizedBox(height: 8),
            Text(_rows.isEmpty ? 'No admissions in ${_monthLabel(_month)}' : 'Nothing matches',
                style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700, color: _text)),
            Text(
              _rows.isEmpty ? 'After you talk to someone, tap "New admission".' : 'Change the search or the filter.',
              style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
            ),
            if (_rows.isEmpty) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: () => _form(),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('New admission'),
              ),
            ],
          ]),
        )
      else if (wide)
        LayoutBuilder(builder: (_, c) {
          final w = (c.maxWidth - 12) / 2;
          return Wrap(spacing: 12, runSpacing: 12, children: [for (final a in list) SizedBox(width: w, child: _personCard(a))]);
        })
      else
        for (final a in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: _personCard(a)),
    ];
  }

  Widget _personCard(Map a) {
    final (label, c, icon) = _statusOf(a);
    final notes = ((a['notes'] as List?) ?? const []).length;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _details(a),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _avatar('${a['name']}', c),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('${a['name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w700, color: _text)),
                  ),
                  Text(_short(a['date']), style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
                ]),
                Text('${a['phone']}  •  by ${a['managerName']}', style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _chip(label, c, icon: icon),
                  if ('${a['language'] ?? ''}'.isNotEmpty) _chip('${a['language']}', _navy),
                  if ('${a['mode'] ?? ''}'.isNotEmpty) _chip('${a['mode']}', _secondary),
                  if (_n(a['englishRating']) > 0) _stars(_n(a['englishRating']), size: 14),
                  if (notes > 0) _chip('$notes call${notes == 1 ? '' : 's'}', _secondary, icon: Icons.call_rounded),
                ]),
                if ('${a['conversation'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('${a['conversation']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 12, color: _text, height: 1.35)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  // ═════════ REPORT ═════════

  List<Widget> _reportView(bool wide) {
    final managers = ((_report['managers'] as List?) ?? []).whereType<Map>().toList();
    final days = ((_report['days'] as List?) ?? []).whereType<Map>().toList();
    Widget part(int n, Color c) => n <= 0 ? const SizedBox.shrink() : Expanded(flex: n, child: Container(height: 8, color: c));
    Widget bar(Map m) {
      if (_n(m['talked']) == 0) return Container(height: 8, decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(5)));
      return ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Row(children: [
          part(_n(m['came']), _teal),
          part(_n(m['joined']) - _n(m['came']), _green),
          part(_n(m['waiting']), _amber.withValues(alpha: 0.45)),
        ]),
      );
    }

    Widget numbers(Map m) => Wrap(spacing: 6, runSpacing: 4, children: [
          _chip('Talked ${m['talked']}', _navy),
          _chip('Joined ${m['joined']}', _green),
          _chip('Came ${m['came']}', _teal),
          _chip('Waiting ${m['waiting']}', _amber),
          if (_n(m['already']) > 0) _chip('Already ${m['already']}', _purple),
        ]);

    Widget head(IconData i, String t) => Row(children: [
          Icon(i, color: _navy, size: 20),
          const SizedBox(width: 8),
          Text(t, style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w800, color: _text)),
        ]);

    final mgr = _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        head(Icons.leaderboard_rounded, 'By manager'),
        const SizedBox(height: 12),
        if (managers.isEmpty) Text('No admissions this month', style: GoogleFonts.poppins(fontSize: 12, color: _secondary)),
        for (final m in managers)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _avatar('${m['name']}', _navy, r: 16),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${m['name']}', style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w700, color: _text)),
                ),
                Text('${m['percent']}%',
                    style: GoogleFonts.poppins(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _n(m['percent']) >= 50 ? _green : _amber)),
                const SizedBox(width: 4),
                Text('joined', style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
              ]),
              const SizedBox(height: 8),
              bar(m),
              const SizedBox(height: 6),
              numbers(m),
            ]),
          ),
      ]),
    );

    final daysCard = _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        head(Icons.calendar_month_rounded, 'Day by day'),
        const SizedBox(height: 12),
        if (days.isEmpty) Text('No days yet', style: GoogleFonts.poppins(fontSize: 12, color: _secondary)),
        for (final d in days)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              SizedBox(
                width: 64,
                child: Text(_short(d['date']), style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: _text)),
              ),
              Expanded(child: bar(d)),
              const SizedBox(width: 12),
              SizedBox(
                width: 120,
                child: Text('${d['joined']}/${d['talked']} joined • ${d['percent']}%',
                    textAlign: TextAlign.right, style: GoogleFonts.poppins(fontSize: 11.5, color: _text)),
              ),
            ]),
          ),
        if (days.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(spacing: 14, runSpacing: 4, children: [
            _legend('Came to class', _teal),
            _legend('Joined, no class yet', _green),
            _legend('Waiting', _amber),
          ]),
        ],
      ]),
    );

    return [
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: mgr),
          const SizedBox(width: 14),
          Expanded(child: daysCard),
        ])
      else ...[
        mgr,
        const SizedBox(height: 12),
        daysCard,
      ],
    ];
  }
}