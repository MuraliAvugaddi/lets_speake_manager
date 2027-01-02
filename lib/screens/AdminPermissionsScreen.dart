// =========================================================================
// 🕐 PERMISSIONS & 🌴 LEAVES — trainers (owner / manager)
//
//   NOW tab
//     ⏳ requests from the trainer app  → Approve / Reject
//     ✅ approved, not gone yet          → Log out (now or at a time, e.g. 5:00 PM)
//     🚶 out now (timer running)         → Log in (back, e.g. 6:20 PM) → hours counted
//     🌴 on leave today
//   MONTHLY REPORT tab
//     every trainer: permission hours + count, leave days → tap for day-by-day list
//   Buttons: "Give permission" (trainer asked by phone) • "Add leave"
//
//   Uses: GET  /api/admin/permissions/live
//         GET  /api/admin/permissions/report?month=YYYY-MM
//         POST /api/admin/permissions/:id/approve | reject | out | back
//         POST /api/admin/permissions/give • POST /api/admin/leaves
//         DELETE /api/admin/permissions/:id
//         GET  /api/admin/teachers (trainer list for the pickers)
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
const Color _amber = Color(0xFFE59E1B);
const Color _purple = Color(0xFF7A5AF8);
const Color _teal = Color(0xFF1AA6A6);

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

class AdminPermissionsScreen extends StatefulWidget {
  final bool embedded;
  const AdminPermissionsScreen({super.key, this.embedded = false});

  @override
  State<AdminPermissionsScreen> createState() => _AdminPermissionsScreenState();
}

class _AdminPermissionsScreenState extends State<AdminPermissionsScreen> {
  String _tab = 'now'; // now | report
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _live = {};
  Map<String, dynamic> _report = {};
  late String _month = _thisMonth();
  final Set<String> _open = {}; // expanded trainers in the report
  bool _busy = false;
  Timer? _tick;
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
    // 🔄 trainer asked / another manager changed something → refresh
    _stopLive = AdminLive.on(['permission_update'], () => _load(quiet: true));
    // ⏱ "out for 45m" keeps counting
    _tick = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _load(quiet: true),
    );
  }

  @override
  void dispose() {
    _qC.dispose();
    _stopLive?.call();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) setState(() => _loading = true);
    try {
      final base = ApiEndpoints.baseUrl;
      final res = await Future.wait([
        http
            .get(
              Uri.parse('$base/admin/permissions/live'),
              headers: ApiHeaders.auth(),
            )
            .timeout(const Duration(seconds: 30)),
        http
            .get(
              Uri.parse('$base/admin/permissions/report?month=$_month'),
              headers: ApiHeaders.auth(),
            )
            .timeout(const Duration(seconds: 30)),
      ]);
      if (res[0].statusCode != 200)
        throw 'Could not load (${res[0].statusCode})';
      if (!mounted) return;
      setState(() {
        _live = Map<String, dynamic>.from(jsonDecode(res[0].body));
        if (res[1].statusCode == 200)
          _report = Map<String, dynamic>.from(jsonDecode(res[1].body));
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
      ),
    );
  }

  /// POST / DELETE helper → toast + reload
  Future<bool> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      final uri = Uri.parse('${ApiEndpoints.baseUrl}$path');
      final r = method == 'DELETE'
          ? await http
                .delete(uri, headers: ApiHeaders.json())
                .timeout(const Duration(seconds: 30))
          : await http
                .post(
                  uri,
                  headers: ApiHeaders.json(),
                  body: jsonEncode(body ?? {}),
                )
                .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode >= 300)
        throw (d is Map ? d['message'] : null) ?? 'Failed';
      _toast('${d['message'] ?? 'Done'}', _green);
      await _load(quiet: true);
      return true;
    } catch (e) {
      _toast(e.toString(), _red);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<TimeOfDay?> _pickTime(String help, {TimeOfDay? initial}) =>
      showTimePicker(
        context: context,
        helpText: help,
        initialTime: initial ?? TimeOfDay.now(),
        builder: (ctx, child) =>
            Theme(data: ThemeData.light(useMaterial3: true), child: child!),
      );

  String _dateKey(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  String _stageText(Map p) {
    final st = '${p['stage'] ?? ''}'.replaceAll('stage', 'Stage ');
    final mode = '${p['mode'] ?? ''}';
    return [
      st,
      if (mode.isNotEmpty) mode[0].toUpperCase() + mode.substring(1),
    ].where((e) => e.trim().isNotEmpty).join(' • ');
  }

  // ═════════ actions ═════════

  Future<void> _logOut(Map p, {bool pick = false}) async {
    String? time;
    if (pick) {
      final t = await _pickTime('Logout time');
      if (t == null) return;
      time = _hhmm(t);
    }
    await _send('POST', '/admin/permissions/${p['_id']}/out', {
      if (time != null) 'time': time,
    });
  }

  Future<void> _logIn(Map p, {bool pick = false}) async {
    String? time;
    if (pick) {
      final t = await _pickTime('Login time (came back)');
      if (t == null) return;
      time = _hhmm(t);
    }
    await _send('POST', '/admin/permissions/${p['_id']}/back', {
      if (time != null) 'time': time,
    });
  }

  Future<void> _reject(Map p) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          'Reject ${p['name'] ?? ''}?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: note,
          decoration: const InputDecoration(
            labelText: 'Note for the trainer (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (ok == true)
      await _send('POST', '/admin/permissions/${p['_id']}/reject', {
        'note': note.text.trim(),
      });
  }

  Future<void> _delete(Map p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          'Remove this entry?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          '${p['date']} • ${p['kind'] == 'leave' ? 'Leave' : 'Permission'}',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) await _send('DELETE', '/admin/permissions/${p['_id']}');
  }

  /// 👤 pick a trainer — search by name, English / Hindi, grouped stage by stage
  Future<Map<String, dynamic>?> _pickTrainer() async {
    List<Map<String, dynamic>> all = [];
    try {
      final r = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}/admin/teachers'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      all =
          List<Map<String, dynamic>>.from(
                (d['teachers'] ?? []).whereType<Map>().map(
                  (e) => Map<String, dynamic>.from(e),
                ),
              )
              .where(
                (t) => '${t['role'] ?? 'teacher'}'.toLowerCase() == 'teacher',
              )
              .toList();
    } catch (e) {
      _toast('Could not load trainers', _red);
      return null;
    }
    if (!mounted) return null;
    String q = '';
    String lang = _lang; // start with the screen's filter
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final list = all
              .where(
                (t) => '${t['name']}'.toLowerCase().contains(q.toLowerCase()),
              )
              .where(
                (t) => lang == 'All' || '${t['language'] ?? 'English'}' == lang,
              )
              .toList();
          // group: "English|stage2"
          final groups = <String, List<Map<String, dynamic>>>{};
          for (final t in list) {
            groups
                .putIfAbsent(
                  '${t['language'] ?? 'English'}|${t['teacherStage'] ?? ''}',
                  () => [],
                )
                .add(t);
          }
          final keys = groups.keys.toList()
            ..sort((a, b) => _stageOrder(a).compareTo(_stageOrder(b)));
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.82,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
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
                  const SizedBox(height: 10),
                  Text(
                    'Pick a trainer',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Search trainer name',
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
                    onChanged: (v) => setS(() => q = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final l in const ['All', 'English', 'Hindi'])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              l,
                              style: GoogleFonts.poppins(fontSize: 12),
                            ),
                            selected: lang == l,
                            onSelected: (_) => setS(() => lang = l),
                          ),
                        ),
                      const Spacer(),
                      Text(
                        '${list.length} trainers',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: _secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: list.isEmpty
                        ? Center(
                            child: Text(
                              'No trainer found',
                              style: GoogleFonts.poppins(color: _secondary),
                            ),
                          )
                        : ListView(
                            children: [
                              for (final k in keys) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    12,
                                    4,
                                    4,
                                  ),
                                  child: Text(
                                    _stageTitle(k).toUpperCase(),
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: _secondary,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                for (final t in groups[k]!)
                                  Card(
                                    elevation: 0,
                                    margin: const EdgeInsets.only(bottom: 6),
                                    color: _bg,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: const BorderSide(color: _border),
                                    ),
                                    child: ListTile(
                                      dense: true,
                                      leading: _avatar({
                                        'name': t['name'],
                                      }, _navy),
                                      title: Text(
                                        '${t['name']}',
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                          color: _text,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      subtitle: Text(
                                        [
                                          '${t['mode'] ?? ''}' == 'offline'
                                              ? 'Offline'
                                              : 'Online',
                                          if ('${t['teacherSection'] ?? ''}'
                                                  .toLowerCase() ==
                                              'club')
                                            'Club',
                                          if ('${t['teacherSection'] ?? ''}'
                                                  .toLowerCase() ==
                                              'onetoone')
                                            '1on1',
                                        ].join(' • '),
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          color: _secondary,
                                        ),
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                      ),
                                      onTap: () => Navigator.pop(ctx, t),
                                    ),
                                  ),
                              ],
                            ],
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

  /// manager gives permission (trainer asked on the phone)
  Future<void> _givePermission() async {
    final t = await _pickTrainer();
    if (t == null || !mounted) return;
    final reason = TextEditingController();
    TimeOfDay at = TimeOfDay.now();
    bool goneNow = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(
          builder: (ctx, setD) => AlertDialog(
            backgroundColor: Colors.white,
            title: Text(
              'Permission • ${t['name']}',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in const [
                      'Hospital',
                      'Bank work',
                      'Family',
                      'Personal',
                      'Government office',
                    ])
                      ActionChip(
                        label: Text(
                          r,
                          style: GoogleFonts.poppins(fontSize: 11.5),
                        ),
                        onPressed: () => setD(() => reason.text = r),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reason,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Reason'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout_rounded, color: _navy),
                  title: Text(
                    'Goes at',
                    style: GoogleFonts.poppins(fontSize: 13, color: _secondary),
                  ),
                  subtitle: Text(
                    at.format(ctx),
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _text,
                    ),
                  ),
                  trailing: const Icon(Icons.edit_rounded, size: 18),
                  onTap: () async {
                    final v = await showTimePicker(
                      context: ctx,
                      initialTime: at,
                    );
                    if (v != null) setD(() => at = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: goneNow,
                  activeColor: _navy,
                  title: Text(
                    'Already gone → log out at this time',
                    style: GoogleFonts.poppins(fontSize: 12.5, color: _text),
                  ),
                  onChanged: (v) => setD(() => goneNow = v),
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
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    await _send('POST', '/admin/permissions/give', {
      'userId': t['_id'],
      'reason': reason.text.trim(),
      'fromTime': _hhmm(at),
      'outNow': goneNow,
    });
  }

  /// 🌴 manager enters a leave (one day, half day or many days)
  Future<void> _addLeave() async {
    final t = await _pickTrainer();
    if (t == null || !mounted) return;
    final reason = TextEditingController();
    DateTime from = DateTime.now();
    DateTime to = DateTime.now();
    String half = ''; // '' full day • morning • afternoon
    String fmt(DateTime d) =>
        '${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(
          builder: (ctx, setD) {
            final oneDay =
                from.year == to.year &&
                from.month == to.month &&
                from.day == to.day;
            Future<void> pick(bool isFrom) async {
              final v = await showDatePicker(
                context: ctx,
                initialDate: isFrom ? from : to,
                firstDate: DateTime.now().subtract(const Duration(days: 62)),
                lastDate: DateTime.now().add(const Duration(days: 120)),
              );
              if (v == null) return;
              setD(() {
                if (isFrom) {
                  from = v;
                  if (to.isBefore(from)) to = from;
                } else {
                  to = v.isBefore(from) ? from : v;
                }
              });
            }

            Widget dateBox(String label, DateTime d, bool isFrom) => Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => pick(isFrom),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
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
                        fmt(d),
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );

            return AlertDialog(
              backgroundColor: Colors.white,
              title: Text(
                'Leave • ${t['name']}',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  color: _text,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      dateBox('From', from, true),
                      const SizedBox(width: 8),
                      dateBox('To', to, false),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (oneDay)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final h in const ['', 'morning', 'afternoon'])
                          ChoiceChip(
                            label: Text(
                              h == ''
                                  ? 'Full day'
                                  : (h == 'morning'
                                        ? '🌅 Morning only'
                                        : '🌇 Afternoon only'),
                              style: GoogleFonts.poppins(fontSize: 12),
                            ),
                            selected: half == h,
                            onSelected: (_) => setD(() => half = h),
                          ),
                      ],
                    )
                  else
                    Text(
                      'Sundays are skipped',
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: _secondary,
                      ),
                    ),
                  TextField(
                    controller: reason,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'Reason (e.g. sick, function)',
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
                  style: FilledButton.styleFrom(backgroundColor: _purple),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save leave'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (ok != true) return;
    final oneDay = _dateKey(from) == _dateKey(to);
    await _send('POST', '/admin/leaves', {
      'userId': t['_id'],
      'from': _dateKey(from),
      'to': _dateKey(to),
      'reason': reason.text.trim(),
      if (oneDay && half.isNotEmpty) 'half': half,
    });
  }

  // ═════════ filters (both tabs) ═════════

  String _q = ''; // 🔎 trainer name
  String _lang = 'All'; // All | English | Hindi
  String _stageF = 'all'; // all | stage1…7
  bool _showAll = false; // report: also trainers with nothing this month
  String? _selDay; // 📅 calendar: the day tapped ("DD-MM-YYYY")
  final TextEditingController _qC = TextEditingController();

  bool _ok(Map p) {
    final q = _q.trim().toLowerCase();
    if (q.isNotEmpty && !'${p['name'] ?? ''}'.toLowerCase().contains(q))
      return false;
    if (_lang != 'All' && '${p['language'] ?? 'English'}' != _lang)
      return false;
    if (_stageF != 'all' && '${p['stage'] ?? ''}' != _stageF) return false;
    return true;
  }

  bool get _filtering =>
      _q.trim().isNotEmpty || _lang != 'All' || _stageF != 'all';

  String _stageKey(Map p) =>
      '${p['language'] ?? 'English'}|${p['stage'] ?? ''}';
  String _stageTitle(String key) {
    final p = key.split('|');
    final st = p.length > 1 && p[1].isNotEmpty
        ? p[1].replaceAll('stage', 'Stage ')
        : 'No stage';
    return '${p[0]} • $st';
  }

  int _stageOrder(String key) {
    final p = key.split('|');
    final n =
        int.tryParse(
          (p.length > 1 ? p[1] : '').replaceAll(RegExp(r'[^0-9]'), ''),
        ) ??
        9;
    return (p[0] == 'Hindi' ? 100 : 0) + n;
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
              'Permissions & Leaves',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              'Trainers • hours out + leave days',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
          if (wide) ...[
            _topButton(
              Icons.more_time_rounded,
              'Give permission',
              _navy,
              _givePermission,
            ),
            const SizedBox(width: 8),
            _topButton(
              Icons.beach_access_rounded,
              'Add leave',
              _purple,
              _addLeave,
            ),
            const SizedBox(width: 6),
          ],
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
                          if (!wide) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: _actionButton(
                                    Icons.more_time_rounded,
                                    'Give permission',
                                    _navy,
                                    _givePermission,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _actionButton(
                                    Icons.beach_access_rounded,
                                    'Add leave',
                                    _purple,
                                    _addLeave,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                          _tabs(),
                          const SizedBox(height: 12),
                          _filterBar(wide),
                          const SizedBox(height: 14),
                          ...(_tab == 'now' ? _nowTab(wide) : _reportTab(wide)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _topButton(
    IconData icon,
    String label,
    Color c,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: c,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      onPressed: _busy ? null : onTap,
      icon: Icon(icon, size: 17),
      label: Text(
        label,
        style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    ),
  );

  Widget _actionButton(
    IconData icon,
    String label,
    Color c,
    VoidCallback onTap,
  ) => Material(
    color: c,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 19),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// 🔢 Out now • Waiting • On leave today • This month
  Widget _summary(bool wide) {
    int n(String k) => ((_live[k] as List?) ?? []).length;
    final t = _report['totals'] is Map
        ? Map<String, dynamic>.from(_report['totals'])
        : <String, dynamic>{};
    final num ld = (t['leaveDays'] ?? 0) as num;
    Widget tile(
      String v,
      String label,
      IconData icon,
      Color c,
      VoidCallback onTap,
    ) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
      ),
    );
    final tiles = [
      tile(
        '${n('out')}',
        'Out now',
        Icons.directions_walk_rounded,
        _red,
        () => setState(() => _tab = 'now'),
      ),
      tile(
        '${n('requested')}',
        'Waiting for you',
        Icons.hourglass_top_rounded,
        _amber,
        () => setState(() => _tab = 'now'),
      ),
      tile(
        '${n('leavesToday')}',
        'On leave today',
        Icons.beach_access_rounded,
        _purple,
        () => setState(() => _tab = 'now'),
      ),
      tile(
        '${t['permissionText'] ?? '0h'}',
        'Permission this month',
        Icons.schedule_rounded,
        _navy,
        () => setState(() => _tab = 'report'),
      ),
      tile(
        ld == ld.roundToDouble() ? '${ld.toInt()}' : '$ld',
        'Leave days this month',
        Icons.event_busy_rounded,
        _teal,
        () => setState(() => _tab = 'report'),
      ),
    ];
    if (wide) {
      return Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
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
  }

  Widget _tabs() {
    final waiting = (_live['requested'] as List?)?.length ?? 0;
    final out = (_live['out'] as List?)?.length ?? 0;
    Widget pill(String key, String label, IconData icon, int badge) {
      final sel = _tab == key;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tab = key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel ? _navy : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: sel ? Colors.white : _secondary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : _text,
                  ),
                ),
                if (badge > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: sel ? Colors.white : _red,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$badge',
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: sel ? _navy : Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          pill('now', 'Today', Icons.bolt_rounded, waiting + out),
          pill('report', 'Monthly report', Icons.bar_chart_rounded, 0),
        ],
      ),
    );
  }

  /// 🔎 trainer search • English / Hindi • stage
  Widget _filterBar(bool wide) {
    final search = SizedBox(
      height: 44,
      child: TextField(
        controller: _qC,
        onChanged: (v) => setState(() => _q = v),
        style: GoogleFonts.poppins(fontSize: 13, color: _text),
        decoration: InputDecoration(
          hintText: 'Search trainer name',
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
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _lang = l),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: on ? _navy : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            l,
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
    final stage = PopupMenuButton<String>(
      tooltip: 'Stage',
      onSelected: (v) => setState(() => _stageF = v),
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'all', child: Text('All stages')),
        for (var i = 1; i <= 7; i++)
          PopupMenuItem(value: 'stage$i', child: Text('Stage $i')),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _stageF == 'all'
              ? Colors.white
              : _navy.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: _stageF == 'all' ? _border : _navy),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.layers_rounded, size: 17, color: _navy),
            const SizedBox(width: 6),
            Text(
              _stageF == 'all'
                  ? 'All stages'
                  : _stageF.replaceAll('stage', 'Stage '),
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: _secondary,
            ),
          ],
        ),
      ),
    );
    final clear = _filtering
        ? TextButton.icon(
            onPressed: () => setState(() {
              _q = '';
              _qC.clear();
              _lang = 'All';
              _stageF = 'all';
            }),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: Text(
              'Clear',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        : const SizedBox.shrink();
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
                const SizedBox(width: 10),
                stage,
                clear,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                search,
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [lang, stage, clear],
                ),
              ],
            ),
    );
  }

  Widget _section(String title, int n, Color c, {String? sub}) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 8),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _text,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$n',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
        ),
        if (sub != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              sub,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _avatar(Map p, Color c) => CircleAvatar(
    radius: 20,
    backgroundColor: c.withValues(alpha: 0.12),
    child: Text(
      '${p['name'] ?? '?'}'.isEmpty ? '?' : '${p['name']}'[0].toUpperCase(),
      style: GoogleFonts.poppins(color: c, fontWeight: FontWeight.w800),
    ),
  );

  Widget _classChip(Map p) {
    final st = '${p['stage'] ?? ''}'.replaceAll('stage', 'Stage ');
    final mode = '${p['mode'] ?? ''}';
    final c = '${p['language']}' == 'Hindi' ? _teal : const Color(0xFF2E86C9);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        [
          p['language'] ?? '',
          st,
          if (mode.isNotEmpty) mode[0].toUpperCase() + mode.substring(1),
        ].where((e) => '$e'.trim().isNotEmpty).join(' • '),
        style: GoogleFonts.poppins(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: c,
        ),
      ),
    );
  }

  Widget _reasonBox(Map p) => '${p['reason'] ?? ''}'.isEmpty
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 15,
                color: _secondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${p['reason']}',
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    color: _text,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        );

  Widget _btn(
    String label,
    Color c,
    VoidCallback onTap, {
    bool outline = false,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(left: 8),
    child: outline
        ? OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c,
              side: BorderSide(color: c.withValues(alpha: 0.5)),
            ),
            onPressed: _busy ? null : onTap,
            icon: Icon(icon ?? Icons.schedule_rounded, size: 16),
            label: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        : FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c),
            onPressed: _busy ? null : onTap,
            icon: Icon(icon ?? Icons.check_rounded, size: 16),
            label: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
  );

  /// one live card (waiting / approved / out / leave)
  Widget _liveCard(Map p, {required String kind}) {
    final (Color c, String badge) = switch (kind) {
      'requested' => (
        _amber,
        'asks for ${p['fromLabel']}${(p['hours'] ?? 0) > 0 ? ' • ~${p['hours']}h' : ''}',
      ),
      'approved' => (
        _green,
        p['fromLabel'] == '' ? 'approved' : 'goes ${p['fromLabel']}',
      ),
      'out' => (_red, 'OUT ${p['timeText'] == '' ? '0m' : p['timeText']}'),
      _ => (
        _purple,
        p['half'] == 'morning'
            ? 'Morning off'
            : p['half'] == 'afternoon'
            ? 'Afternoon off'
            : 'Full day',
      ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: kind == 'out' || kind == 'requested'
              ? c.withValues(alpha: 0.45)
              : _border,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: c,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(16),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _avatar(p, c),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${p['name'] ?? 'Trainer'}',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _text,
                                ),
                              ),
                              const SizedBox(height: 3),
                              _classChip(p),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: c.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            badge,
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: c,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (kind == 'out')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Logged out at ${p['outLabel']}${'${p['byName']}'.isNotEmpty ? ' • by ${p['byName']}' : ''}',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: _secondary,
                          ),
                        ),
                      ),
                    _reasonBox(p),
                    // 👔 which manager entered / approved it
                    if (_byOf(p).isNotEmpty && kind != 'out')
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '👔 by ${_byOf(p)}',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _secondary,
                          ),
                        ),
                      ),
                    if (kind != 'leave') ...[
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.end,
                        runSpacing: 6,
                        children: [
                          if (kind == 'requested') ...[
                            _btn(
                              'Reject',
                              _red,
                              () => _reject(p),
                              outline: true,
                              icon: Icons.close_rounded,
                            ),
                            _btn(
                              'Approve',
                              _green,
                              () => _send(
                                'POST',
                                '/admin/permissions/${p['_id']}/approve',
                              ),
                            ),
                          ],
                          if (kind == 'approved') ...[
                            _btn(
                              'Cancel',
                              _red,
                              () => _reject(p),
                              outline: true,
                              icon: Icons.close_rounded,
                            ),
                            _btn(
                              'Log out at…',
                              _navy,
                              () => _logOut(p, pick: true),
                              outline: true,
                            ),
                            _btn(
                              'Log out now',
                              _navy,
                              () => _logOut(p),
                              icon: Icons.logout_rounded,
                            ),
                          ],
                          if (kind == 'out') ...[
                            _btn(
                              'Log in at…',
                              _green,
                              () => _logIn(p, pick: true),
                              outline: true,
                            ),
                            _btn(
                              'Back now — log in',
                              _green,
                              () => _logIn(p),
                              icon: Icons.login_rounded,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// cards in a grid on a laptop, one column on a phone
  Widget _grid(List<Widget> cards, bool wide) => !wide || cards.length < 2
      ? Column(children: cards)
      : LayoutBuilder(
          builder: (_, c) {
            final w = (c.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              children: [for (final x in cards) SizedBox(width: w, child: x)],
            );
          },
        );

  List<Widget> _nowTab(bool wide) {
    List<Map> listOf(String k) =>
        ((_live[k] as List?) ?? []).whereType<Map>().where(_ok).toList();
    final req = listOf('requested');
    final appr = listOf('approved');
    final out = listOf('out');
    final leaves = listOf('leavesToday');
    if (req.isEmpty && appr.isEmpty && out.isEmpty && leaves.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: Column(
            children: [
              Icon(
                _filtering
                    ? Icons.filter_alt_off_rounded
                    : Icons.verified_user_rounded,
                size: 48,
                color: _filtering ? _secondary : _green,
              ),
              const SizedBox(height: 8),
              Text(
                _filtering ? 'No trainer matches' : 'Everyone is in class 👍',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _text,
                ),
              ),
              Text(
                _filtering
                    ? 'Change or clear the search / filters.'
                    : 'No permission requests, nobody out, no leaves today.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
              ),
            ],
          ),
        ),
      ];
    }
    return [
      if (req.isNotEmpty) ...[
        _section(
          'Waiting for you',
          req.length,
          _amber,
          sub: 'approve or reject',
        ),
        _grid([for (final p in req) _liveCard(p, kind: 'requested')], wide),
      ],
      if (out.isNotEmpty) ...[
        _section(
          'Out now',
          out.length,
          _red,
          sub: 'log them in when they come back',
        ),
        _grid([for (final p in out) _liveCard(p, kind: 'out')], wide),
      ],
      if (appr.isNotEmpty) ...[
        _section('Approved — not gone yet', appr.length, _green),
        _grid([for (final p in appr) _liveCard(p, kind: 'approved')], wide),
      ],
      if (leaves.isNotEmpty) ...[
        _section('On leave today', leaves.length, _purple),
        _grid([for (final p in leaves) _liveCard(p, kind: 'leave')], wide),
      ],
    ];
  }

  List<Widget> _reportTab(bool wide) {
    final all = ((_report['trainers'] as List?) ?? [])
        .whereType<Map>()
        .where(_ok)
        .toList();
    final people = _showAll
        ? all
        : all.where((p) => ((p['days'] as List?) ?? []).isNotEmpty).toList();
    String days(num v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    // totals of what is shown
    var mins = 0, perms = 0;
    num leave = 0;
    for (final p in people) {
      final t = p['totals'] is Map ? p['totals'] as Map : const {};
      mins += ((t['permissionMinutes'] ?? 0) as num).toInt();
      perms += ((t['permissions'] ?? 0) as num).toInt();
      leave += (t['leaveDays'] ?? 0) as num;
    }
    String hm(int m) => m == 0
        ? '0h'
        : (m ~/ 60 > 0
              ? '${m ~/ 60}h${m % 60 > 0 ? ' ${m % 60}m' : ''}'
              : '${m}m');

    // group by language + stage
    final groups = <String, List<Map>>{};
    for (final p in people) {
      groups.putIfAbsent(_stageKey(p), () => []).add(p);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) => _stageOrder(a).compareTo(_stageOrder(b)));

    Widget stat(String v, String label, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Column(
          children: [
            Text(
              v,
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: c,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
      ),
    );

    return [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () {
                setState(() {
                  _month = _shiftMonth(_month, -1);
                  _selDay = null;
                });
                _load(quiet: true);
              },
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                _monthLabel(_month),
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _text,
                ),
              ),
            ),
            IconButton(
              onPressed: _month == _thisMonth()
                  ? null
                  : () {
                      setState(() {
                        _month = _shiftMonth(_month, 1);
                        _selDay = null;
                      });
                      _load(quiet: true);
                    },
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          stat(hm(mins), 'Permission time', _navy),
          const SizedBox(width: 8),
          stat('$perms', 'Permissions', _amber),
          const SizedBox(width: 8),
          stat(days(leave), 'Leave days', _purple),
          const SizedBox(width: 8),
          stat(
            '${people.where((p) => ((p['days'] as List?) ?? []).isNotEmpty).length}',
            'Trainers',
            _teal,
          ),
        ],
      ),
      const SizedBox(height: 12),
      _calendar(people),
      _handledBy(people),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: Text(
              _filtering
                  ? 'Filtered • ${people.length} trainer${people.length == 1 ? '' : 's'}'
                  : 'Stage by stage',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _secondary,
              ),
            ),
          ),
          Text(
            'Show trainers with nothing',
            style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary),
          ),
          Switch(
            value: _showAll,
            activeColor: _navy,
            onChanged: (v) => setState(() => _showAll = v),
          ),
        ],
      ),
      if (keys.isEmpty)
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Text(
            _filtering
                ? 'No trainer matches the search / filters.'
                : 'No permissions or leaves in ${_monthLabel(_month)}.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 12.5, color: _secondary),
          ),
        ),
      for (final k in keys) _stageGroup(k, groups[k]!, days, hm),
    ];
  }

  /// every entry of the month with its trainer (for the calendar)
  List<Map<String, dynamic>> _entries(List<Map> people) => [
    for (final p in people)
      for (final r in ((p['days'] as List?) ?? []).whereType<Map>())
        {
          ...Map<String, dynamic>.from(r),
          'name': p['name'],
          'language': p['language'],
          'stage': p['stage'],
          'mode': p['mode'],
        },
  ];

  /// who entered / approved it (old entries: the manager who last changed it)
  String _byOf(Map r) {
    final created = '${r['createdByName'] ?? ''}';
    final approved = '${r['approvedByName'] ?? ''}';
    final last = '${r['byName'] ?? ''}';
    if (r['kind'] == 'leave') return created.isNotEmpty ? created : last;
    if (r['createdByRole'] == 'trainer') {
      return approved.isNotEmpty
          ? 'asked in app • approved by $approved'
          : 'asked in app';
    }
    return created.isNotEmpty
        ? created
        : (approved.isNotEmpty ? approved : last);
  }

  /// 📅 month calendar: each day = how many permissions 🕐 / leaves 🌴 • tap → who + which manager
  Widget _calendar(List<Map> people) {
    final all = _entries(people);
    final byDay = <String, List<Map<String, dynamic>>>{};
    for (final r in all) {
      byDay.putIfAbsent('${r['date']}', () => []).add(r);
    }
    final p = _month.split('-');
    final year = int.parse(p[0]);
    final month = int.parse(p[1]);
    final first = DateTime(year, month, 1);
    final daysIn = DateTime(year, month + 1, 0).day;
    final lead = first.weekday - 1; // Monday first
    final now = DateTime.now();
    String key(int d) =>
        '${d.toString().padLeft(2, '0')}-${month.toString().padLeft(2, '0')}-$year';
    final busiest = byDay.values.fold<int>(
      0,
      (m, l) => l.length > m ? l.length : m,
    );

    Widget cell(int d) {
      final k = key(d);
      final list = byDay[k] ?? const [];
      final perm = list.where((r) => r['kind'] != 'leave').length;
      final leave = list.where((r) => r['kind'] == 'leave').length;
      final sel = _selDay == k;
      final isToday = now.year == year && now.month == month && now.day == d;
      final heat = busiest == 0 || list.isEmpty
          ? 0.0
          : 0.06 + 0.16 * (list.length / busiest);
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selDay = sel ? null : k),
        child: Container(
          margin: const EdgeInsets.all(2),
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          decoration: BoxDecoration(
            color: sel
                ? _navy
                : (list.isEmpty ? Colors.white : _navy.withValues(alpha: heat)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isToday ? _amber : (sel ? _navy : _border),
              width: isToday ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$d',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: sel
                      ? Colors.white
                      : (list.isEmpty ? _secondary : _text),
                ),
              ),
              const Spacer(),
              if (perm > 0)
                Text(
                  '🕐 $perm',
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : _navy,
                  ),
                ),
              if (leave > 0)
                Text(
                  '🌴 $leave',
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : _purple,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final selList = _selDay == null
        ? const <Map<String, dynamic>>[]
        : (byDay[_selDay!] ?? const []);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_rounded, color: _navy, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Calendar • ${_monthLabel(_month)}',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _text,
                  ),
                ),
              ),
              Text(
                '🕐 permission   🌴 leave • tap a day',
                style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final w in const [
                'Mon',
                'Tue',
                'Wed',
                'Thu',
                'Fri',
                'Sat',
                'Sun',
              ])
                Expanded(
                  child: Text(
                    w,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: w == 'Sun' ? _red : _secondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (_, c) {
              final w = c.maxWidth / 7;
              final h = w > 90 ? 64.0 : 56.0;
              final total = lead + daysIn;
              final rows = (total / 7).ceil();
              return Column(
                children: [
                  for (var r = 0; r < rows; r++)
                    Row(
                      children: [
                        for (var col = 0; col < 7; col++)
                          SizedBox(
                            width: w,
                            height: h,
                            child: () {
                              final d = r * 7 + col - lead + 1;
                              return d < 1 || d > daysIn
                                  ? const SizedBox.shrink()
                                  : cell(d);
                            }(),
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
          if (_selDay != null) ...[
            const Divider(height: 22, color: _border),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_selDay!} • ${selList.length == 0 ? 'nobody took permission or leave' : '${selList.length} entr${selList.length == 1 ? 'y' : 'ies'}'}',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _text,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _selDay = null),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
            for (final r in selList)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _avatar(r, r['kind'] == 'leave' ? _purple : _navy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${r['name']}',
                                style: GoogleFonts.poppins(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _text,
                                ),
                              ),
                              _classChip(r),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            r['kind'] == 'leave'
                                ? '🌴 Leave • ${r['half'] == 'morning'
                                      ? 'morning only'
                                      : r['half'] == 'afternoon'
                                      ? 'afternoon only'
                                      : 'full day'}'
                                : '🕐 ${r['outLabel']} → ${r['status'] == 'out' ? 'still out' : r['backLabel']}  •  ${r['timeText']}',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: r['kind'] == 'leave' ? _purple : _navy,
                            ),
                          ),
                          if ('${r['reason'] ?? ''}'.isNotEmpty)
                            Text(
                              '💬 ${r['reason']}',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: _text,
                              ),
                            ),
                          if (_byOf(r).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.badge_rounded,
                                    size: 14,
                                    color: _secondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'by ${_byOf(r)}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: _secondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// 👔 which manager gave / entered how many permissions and leaves this month
  Widget _handledBy(List<Map> people) {
    final counts = <String, List<int>>{}; // manager → [permissions, leaves]
    for (final r in _entries(people)) {
      final who = r['kind'] == 'leave'
          ? ('${r['createdByName'] ?? ''}'.isNotEmpty
                ? '${r['createdByName']}'
                : '${r['byName'] ?? ''}')
          : ('${r['approvedByName'] ?? ''}'.isNotEmpty
                ? '${r['approvedByName']}'
                : ('${r['createdByName'] ?? ''}'.isNotEmpty &&
                          r['createdByRole'] != 'trainer'
                      ? '${r['createdByName']}'
                      : '${r['byName'] ?? ''}'));
      if (who.isEmpty) continue;
      final c = counts.putIfAbsent(who, () => [0, 0]);
      r['kind'] == 'leave' ? c[1]++ : c[0]++;
    }
    if (counts.isEmpty) return const SizedBox.shrink();
    final list = counts.entries.toList()
      ..sort(
        (a, b) => (b.value[0] + b.value[1]).compareTo(a.value[0] + a.value[1]),
      );
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.badge_rounded, color: _navy, size: 19),
              const SizedBox(width: 8),
              Text(
                'Handled by manager',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in list)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        e.key,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (e.value[0] > 0)
                        Text(
                          '🕐 ${e.value[0]}  ',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _navy,
                          ),
                        ),
                      if (e.value[1] > 0)
                        Text(
                          '🌴 ${e.value[1]}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _purple,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// "English • Stage 2   3 trainers • 2h 10m • 1 leave day" + its trainers
  Widget _stageGroup(
    String key,
    List<Map> list,
    String Function(num) days,
    String Function(int) hm,
  ) {
    var mins = 0;
    num leave = 0;
    for (final p in list) {
      final t = p['totals'] is Map ? p['totals'] as Map : const {};
      mins += ((t['permissionMinutes'] ?? 0) as num).toInt();
      leave += (t['leaveDays'] ?? 0) as num;
    }
    list.sort((a, b) {
      final ta = a['totals'] is Map ? a['totals'] as Map : const {};
      final tb = b['totals'] is Map ? b['totals'] as Map : const {};
      return ((tb['leaveDays'] ?? 0) as num).compareTo(
                (ta['leaveDays'] ?? 0) as num,
              ) !=
              0
          ? ((tb['leaveDays'] ?? 0) as num).compareTo(
              (ta['leaveDays'] ?? 0) as num,
            )
          : ((tb['permissionMinutes'] ?? 0) as num).compareTo(
              (ta['permissionMinutes'] ?? 0) as num,
            );
    });
    final c = key.startsWith('Hindi') ? _teal : const Color(0xFF2E86C9);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.06),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.layers_rounded, size: 18, color: c),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _stageTitle(key),
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _text,
                    ),
                  ),
                ),
                Text(
                  '${list.length} trainer${list.length == 1 ? '' : 's'} • 🕐 ${hm(mins)} • 🌴 ${days(leave)} d',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _secondary,
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: _border),
            _trainerRow(list[i], days),
          ],
        ],
      ),
    );
  }

  Widget _trainerRow(Map p, String Function(num) days) {
    final id = '${p['userId']}';
    final open = _open.contains(id);
    final t = p['totals'] is Map
        ? Map<String, dynamic>.from(p['totals'])
        : <String, dynamic>{};
    final rows = ((p['days'] as List?) ?? []).whereType<Map>().toList();
    Widget chip(String text, Color c) => Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: c,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: rows.isEmpty
              ? null
              : () => setState(() => open ? _open.remove(id) : _open.add(id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                _avatar(p, _navy),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p['name']}',
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _text,
                        ),
                      ),
                      Text(
                        rows.isEmpty
                            ? 'Nothing this month ✅'
                            : '${rows.length} entr${rows.length == 1 ? 'y' : 'ies'} • tap to see days',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: _secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if ((t['permissions'] ?? 0) > 0)
                  chip(
                    '🕐 ${t['permissionText']} (${t['permissions']})',
                    _navy,
                  ),
                if ((t['leaveDays'] ?? 0) > 0)
                  chip('🌴 ${days(t['leaveDays'] as num)} d', _purple),
                if (rows.isNotEmpty)
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: _secondary,
                  ),
              ],
            ),
          ),
        ),
        if (open)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 86,
                          child: Text(
                            '${r['date']}',
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _text,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r['kind'] == 'leave'
                                    ? '🌴 Leave • ${r['half'] == 'morning'
                                          ? 'morning only'
                                          : r['half'] == 'afternoon'
                                          ? 'afternoon only'
                                          : 'full day'}'
                                    : '🕐 ${r['outLabel']} → ${r['status'] == 'out' ? 'still out' : r['backLabel']}  •  ${r['timeText']}',
                                style: GoogleFonts.poppins(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: r['kind'] == 'leave' ? _purple : _navy,
                                ),
                              ),
                              if ('${r['reason'] ?? ''}'.isNotEmpty)
                                Text(
                                  '${r['reason']}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    color: _secondary,
                                  ),
                                ),
                              if (_byOf(r).isNotEmpty)
                                Text(
                                  '👔 by ${_byOf(r)}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _secondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _delete(r),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: _red,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
