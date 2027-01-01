// =========================================================================
// 📝 TRAINER PROMOTIONS — what trainers decided at the end of the month
//
//   Trainer (Stage 1 • E2) sends for each student:
//     ⬆️ Promote · 🔁 Stay back · 🚪 Dropout (+reason) · 📞 Need to talk
//   Here the admin / manager sees it per trainer class, with stages done,
//   fees and attendance, and approves:
//     Promote  → next stage; admin picks the stream there (all to one stream,
//                or split: 10 to E1, 10 to E2 …) and sees how full each stream is
//     Stay     → stays in the same stage
//     Dropout  → dropout (study material Stage 1 … now stays open)
//     Talk     → call / WhatsApp, write call notes, then decide
//   Nothing changes for a student until it is approved here.
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:lets_speake_manager/Api/admin_live.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:url_launcher/url_launcher.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _blue = Color(0xFF2E86C9);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);

const _sections = ['A', 'B', 'C', 'D', 'E'];
String _stream(String? s) {
  final i = _sections.indexOf((s ?? '').toUpperCase());
  return i < 0 ? '' : 'E${i + 1}';
}

String _stageLabel(String? s) => (s ?? '').replaceAll('stage', 'Stage ');

// 🕐 batch timing of a row ("05:30 AM - 07:00 AM"); '' → "No timing"
String _timingOf(Map x) => (x['batchTime'] ?? '').toString().trim();

/// minutes from midnight of the START time, so timings sort morning → night
int _startMin(String t) {
  final m = RegExp(r'(\d{1,2}):(\d{2})\s*([AaPp][Mm])').firstMatch(t);
  if (m == null) return 99999;
  var h = int.parse(m.group(1)!) % 12;
  if (m.group(3)!.toUpperCase() == 'PM') h += 12;
  return h * 60 + int.parse(m.group(2)!);
}

class _D {
  final String key, label;
  final IconData icon;
  final Color color;
  const _D(this.key, this.label, this.icon, this.color);
}

const _decisions = [
  _D('promote', 'Promote', Icons.arrow_upward_rounded, _green),
  _D('stay', 'Stay back', Icons.replay_rounded, _blue),
  _D('dropout', 'Dropout', Icons.logout_rounded, _red),
  _D('talk', 'Need to talk', Icons.phone_in_talk_rounded, _amber),
];
_D _dOf(String? k) =>
    _decisions.firstWhere((d) => d.key == k, orElse: () => _decisions.first);

Future<({bool ok, String message, Map<String, dynamic> data})> _api(
  String method,
  String path, {
  Map? body,
}) async {
  try {
    final uri = Uri.parse('${ApiEndpoints.baseUrl}$path');
    final res = method == 'GET'
        ? await http
              .get(uri, headers: ApiHeaders.auth())
              .timeout(const Duration(seconds: 30))
        : await http
              .post(
                uri,
                headers: ApiHeaders.json(),
                body: jsonEncode(body ?? {}),
              )
              .timeout(const Duration(seconds: 60));
    final d = jsonDecode(res.body);
    final m = d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    return (
      ok: res.statusCode == 200,
      message: (m['message'] ?? '').toString(),
      data: m,
    );
  } catch (_) {
    return (
      ok: false,
      message: 'No internet / server not reachable',
      data: <String, dynamic>{},
    );
  }
}

void _snack(String title, String msg, Color c) => Get.snackbar(
  title,
  msg,
  backgroundColor: c.withOpacity(0.95),
  colorText: Colors.white,
  snackPosition: SnackPosition.TOP,
  margin: const EdgeInsets.all(14),
  duration: const Duration(seconds: 4),
);

Future<void> _dial(String phone, {bool whatsapp = false}) async {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  final ten = d.length > 10 ? d.substring(d.length - 10) : d;
  await launchUrl(
    whatsapp ? Uri.parse('https://wa.me/91$ten') : Uri.parse('tel:+91$ten'),
    mode: LaunchMode.externalApplication,
  );
}

class AdminPromotionRequestsScreen extends StatefulWidget {
  final bool embedded;
  const AdminPromotionRequestsScreen({super.key, this.embedded = false});

  @override
  State<AdminPromotionRequestsScreen> createState() =>
      _AdminPromotionRequestsScreenState();
}

class _AdminPromotionRequestsScreenState
    extends State<AdminPromotionRequestsScreen> {
  String _status = 'pending'; // pending | approved | rejected
  String _decision = 'all';
  String _timing = 'all'; // 🕐 batch timing filter ('all' = every timing)
  String _lang = 'all'; // 🌐 all | English | Hindi
  int _stage = 0; // 🪜 0 = every stage, 1…7 = only that stage's trainers
  // 🔎 search: trainer name • student name / phone
  String _tq = '';
  String _sq = '';
  final TextEditingController _tqC = TextEditingController();
  final TextEditingController _sqC = TextEditingController();

  bool _trainerOk(Map g) {
    final q = _tq.trim().toLowerCase();
    return q.isEmpty || '${g['trainerName'] ?? ''}'.toLowerCase().contains(q);
  }

  bool _studentOk(Map x) {
    final q = _sq.trim().toLowerCase();
    if (q.isEmpty) return true;
    final phone = (x['student'] is Map ? '${x['student']['phone'] ?? ''}' : '');
    return '${x['studentName'] ?? ''}'.toLowerCase().contains(q) || (q.length >= 3 && phone.contains(q));
  }

  bool get _searching => _tq.trim().isNotEmpty || _sq.trim().isNotEmpty;
  bool _loading = true;
  bool _busy = false;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _groups = [];
  final Set<String> _selected = {};
  final Set<String> _open = {}; // expanded groups
  String _month = ''; // history tabs: '' = this month
  List<Map<String, dynamic>> _months = [];

  // 🔄 auto-refresh: live signal from the server + every 30 s (admin stays logged in)
  Timer? _poll;
  void Function()? _stopLive;

  @override
  void initState() {
    super.initState();
    _load();
    _stopLive = AdminLive.on(
      ['promotion_request', 'student_update'],
      () => _load(silent: true),
      debounce: const Duration(seconds: 1),
    );
    _poll = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _tqC.dispose();
    _sqC.dispose();
    _poll?.cancel();
    _stopLive?.call();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_busy && silent) return;
    if (!silent) setState(() => _loading = true);
    final month = _status != 'pending' && _month.isNotEmpty
        ? '&month=$_month'
        : '';
    final r = await _api(
      'GET',
      '/admin/promotion-requests?status=$_status$month',
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.ok) {
        _summary = Map<String, dynamic>.from(r.data['summary'] ?? {});
        _groups = List<Map<String, dynamic>>.from(
          (r.data['groups'] ?? []).map((g) => Map<String, dynamic>.from(g)),
        );
        _months = List<Map<String, dynamic>>.from(
          (r.data['months'] ?? []).map((m) => Map<String, dynamic>.from(m)),
        );
        if (_status != 'pending' && _month.isEmpty && _months.isNotEmpty)
          _month = '${_months.first['month']}';
        if (_open.isEmpty && _groups.isNotEmpty)
          _open.add(_groups.first['key'].toString());
      } else if (!silent) {
        _snack('Could not load', r.message, _red);
      }
      // picked timing gone (e.g. all its students decided) → show every timing again
      if (_timing != 'all' && !_timings.contains(_timing)) _timing = 'all';
      _selected.removeWhere((id) => !_allRows.any((x) => x['id'] == id));
    });
  }

  int _stageOf(Map g) =>
      int.tryParse('${g['stage'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '')) ??
      0;

  /// trainer group inside the picked language + stage?
  bool _groupOk(Map g) =>
      (_lang == 'all' || '${g['language']}' == _lang) &&
      (_stage == 0 || _stageOf(g) == _stage) &&
      _trainerOk(g); // 🔎 trainer search

  /// every row of a trainer group (only the picked language / stage)
  List<Map<String, dynamic>> _rawRows(Map g) => !_groupOk(g)
      ? const []
      : List<Map<String, dynamic>>.from(
          (g['rows'] ?? []).map((x) => Map<String, dynamic>.from(x)),
        ).where(_studentOk).toList(); // 🔎 student search

  bool _timingOk(Map x) => _timing == 'all' || _timingOf(x) == _timing;

  /// rows shown = picked decision + picked timing
  List<Map<String, dynamic>> _rowsOf(Map g) => _rawRows(g)
      .where(
        (x) =>
            (_decision == 'all' || x['decision'] == _decision) && _timingOk(x),
      )
      .toList();

  /// all batch timings in this list, morning → night
  List<String> get _timings {
    final set = <String>{
      for (final g in _groups)
        for (final x in _rawRows(g)) _timingOf(x),
    };
    final list = set.toList()
      ..sort((a, b) => _startMin(a).compareTo(_startMin(b)));
    return list;
  }

  List<Map<String, dynamic>> get _allRows => [
    for (final g in _groups) ..._rowsOf(g),
  ];

  // ------------------------------------------------------------- actions
  Future<void> _decide(
    List<Map<String, dynamic>> items, {
    String note = '',
  }) async {
    if (items.isEmpty) return;
    setState(() => _busy = true);
    final r = await _api(
      'POST',
      '/admin/promotion-requests/decide',
      body: {'items': items, 'note': note},
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final results = List<Map>.from(r.data['results'] ?? []);
    final bad = results.where((x) => x['ok'] != true).toList();
    _snack(
      r.ok && bad.isEmpty
          ? 'Done ✅'
          : (r.ok ? 'Done, some skipped' : 'Not done'),
      [
        r.message,
        ...bad.take(4).map((x) => '${x['name'] ?? ''}: ${x['reason']}'),
      ].join('\n'),
      r.ok && bad.isEmpty ? _green : _amber,
    );
    _selected.clear();
    await _load();
  }

  /// Approve the selected rows of one group. Promote rows → stream picker first.
  Future<void> _approve(
    Map<String, dynamic> group,
    List<Map<String, dynamic>> rows, {
    String? asDecision,
  }) async {
    if (rows.isEmpty) return;
    final promote = rows
        .where((x) => (asDecision ?? x['decision']) == 'promote')
        .toList();
    final others = rows
        .where((x) => (asDecision ?? x['decision']) != 'promote')
        .toList();

    final items = <Map<String, dynamic>>[];
    if (promote.isNotEmpty) {
      final picked = await _pickStreams(group, promote);
      if (picked == null) return;
      for (final x in promote) {
        items.add({
          'id': x['id'],
          'action': 'approve',
          if (asDecision != null) 'decision': asDecision,
          if (picked[x['id']] != null) 'toSection': picked[x['id']],
        });
      }
    }
    if (others.isNotEmpty) {
      String? reason;
      if (asDecision == 'dropout') {
        reason = await _askText(
          'Why is ${others.first['studentName']} dropping out?',
          'Reason',
          required: true,
          initial: (others.first['reason'] ?? '').toString(),
        );
        if (reason == null) return;
      } else {
        final lines = others
            .map((x) {
              final d = _dOf(asDecision ?? x['decision']);
              return '• ${x['studentName']} — ${d.label}${d.key == 'dropout' ? ' (${x['reason']})' : ''}';
            })
            .join('\n');
        final ok = await Get.dialog<bool>(
          AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              'Approve ${others.length}?',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            content: SingleChildScrollView(
              child: Text(
                lines,
                style: GoogleFonts.poppins(fontSize: 12.5, color: _text),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(result: false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Get.back(result: true),
                child: const Text('Approve'),
              ),
            ],
          ),
        );
        if (ok != true) return;
      }
      for (final x in others) {
        items.add({
          'id': x['id'],
          'action': 'approve',
          if (asDecision != null) 'decision': asDecision,
          if (reason != null) 'reason': reason,
        });
      }
    }
    await _decide(items);
  }

  Future<void> _reject(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    final note = await _askText(
      'Say no to ${rows.length} request${rows.length == 1 ? '' : 's'}?',
      'Note for the trainer (optional)',
      required: false,
    );
    if (note == null) return;
    await _decide([
      for (final x in rows) {'id': x['id'], 'action': 'reject'},
    ], note: note);
  }

  Future<String?> _askText(
    String title,
    String hint, {
    required bool required,
    String initial = '',
  }) {
    final c = TextEditingController(text: initial);
    return Get.dialog<String>(
      StatefulBuilder(
        builder: (context, setLocal) {
          final ok = !required || c.text.trim().length >= 3;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            content: TextField(
              controller: c,
              autofocus: true,
              maxLines: 3,
              onChanged: (_) => setLocal(() {}),
              decoration: InputDecoration(
                hintText: hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                ),
                onPressed: ok ? () => Get.back(result: c.text.trim()) : null,
                child: const Text('OK'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 🧭 Promote → which stream of the next stage? Shows how full each stream is.
  /// Returns request id → section ("A"…"E") — empty map when no stream is needed.
  Future<Map<String, String?>?> _pickStreams(
    Map<String, dynamic> group,
    List<Map<String, dynamic>> rows,
  ) async {
    final language = group['language'].toString();
    // streams only for English online students going to a next stage
    final needs = rows.where((x) {
      final st = Map<String, dynamic>.from(x['student'] ?? {});
      return language == 'English' &&
          x['next'] != null &&
          st['mode'] == 'online';
    }).toList();
    if (needs.isEmpty) {
      final last = rows.any((x) => x['next'] == null);
      final ok = await Get.dialog<bool>(
        AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            last ? 'Course completed 🎓' : 'Promote ${rows.length}?',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          content: Text(
            rows
                .map(
                  (x) =>
                      '• ${x['studentName']} → ${x['next'] == null ? 'Course completed' : _stageLabel(x['next'])}',
                )
                .join('\n'),
            style: GoogleFonts.poppins(fontSize: 12.5, color: _text),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Get.back(result: true),
              child: const Text('Promote'),
            ),
          ],
        ),
      );
      return ok == true ? <String, String?>{} : null;
    }
    final next = needs.first['next'].toString();
    final load = await _api(
      'GET',
      '/admin/promotion-requests/stream-load?language=$language&stage=$next',
    );
    if (!load.ok) {
      _snack('Could not load streams', load.message, _red);
      return null;
    }
    if (!mounted) return null;
    return showModalBottomSheet<Map<String, String?>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _StreamPickerSheet(
        language: language,
        nextStage: next,
        rows: rows,
        needs: needs,
        load: load.data,
      ),
    );
  }

  Future<void> _talkSheet(
    Map<String, dynamic> group,
    Map<String, dynamic> x,
  ) async {
    final res = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _TalkSheet(row: x, pending: _status == 'pending'),
    );
    if (res == null) {
      await _load(); // notes may have been added
      return;
    }
    // res = final decision chosen after the call
    if (res == 'close') {
      await _decide([
        {'id': x['id'], 'action': 'approve', 'decision': 'stay'},
      ]);
    } else {
      await _approve(group, [x], asDecision: res);
    }
  }

  // ------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
    final groups = _groups.where((g) => _rowsOf(g).isNotEmpty).toList();
    if (_stage != 0 || _lang != 'all') {
      groups.sort((a, b) {
        final st = _stageOf(a).compareTo(_stageOf(b));
        if (st != 0) return st;
        return '${a['section']}'.compareTo('${b['section']}');
      });
    }
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: _text),
        actionsIconTheme: const IconThemeData(color: _text),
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
              'Trainer Promotions',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              'Promote • stay back • dropout • need to talk',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: _green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Live',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    color: _secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                wide ? 22 : 12,
                14,
                wide ? 22 : 12,
                40,
              ),
              children: [
                if (_status == 'pending') _howItWorks(),
                _statusTabs(),
                if (_status != 'pending') ...[
                  const SizedBox(height: 10),
                  _monthBar(),
                ],
                const SizedBox(height: 10),
                _searchBar(), // 🔎 trainer + student search
                const SizedBox(height: 10),
                _filterBar(),
                const SizedBox(height: 10),
                _decisionChips(),
                const SizedBox(height: 12),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (groups.isEmpty)
                  _empty()
                else
                  for (final g in groups) _groupCard(g, wide),
              ],
            ),
          ),
          if (_busy)
            Container(
              color: Colors.black12,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _howItWorks() {
    Widget step(String n, String t) => Expanded(
      child: Row(
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: _navy,
            child: Text(
              n,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              t,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                color: _text,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          step('1', 'Trainer sends at month end'),
          step('2', 'You approve or say no'),
          step('3', 'Student moves automatically'),
        ],
      ),
    );
  }

  Widget _monthBar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        const Icon(Icons.calendar_month_rounded, size: 18, color: _navy),
        const SizedBox(width: 8),
        for (final m in _months)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              showCheckmark: false,
              selectedColor: _navy,
              backgroundColor: Colors.white,
              side: BorderSide(color: _month == m['month'] ? _navy : _border),
              label: Text(
                '${m['label']}',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _month == m['month'] ? Colors.white : _text,
                ),
              ),
              selected: _month == m['month'],
              onSelected: (_) {
                setState(() {
                  _month = '${m['month']}';
                  _open.clear();
                });
                _load();
              },
            ),
          ),
      ],
    ),
  );

  Widget _statusTabs() {
    Widget tab(String key, String label) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (_status == key) return;
          setState(() {
            _status = key;
            _selected.clear();
            _open.clear();
          });
          _load();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: _status == key ? _navy : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _status == key ? _navy : _border),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _status == key ? Colors.white : _text,
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        tab('pending', 'Waiting (${_summary['total'] ?? 0})'),
        const SizedBox(width: 8),
        tab('approved', 'Approved ✓'),
        const SizedBox(width: 8),
        tab('rejected', 'Said no ✕'),
      ],
    );
  }

  /// 🎛 ONE small filter card:
  ///   [All | English | Hindi]   [🪜 Stage 1 ▾]   [🕐 05:30 AM - 07:00 AM ▾]   Clear
  /// 🔎 two search boxes: trainer name • student name (or phone)
  Widget _searchBar() {
    Widget box(TextEditingController c, String hint, IconData icon, String value, void Function(String) set) => TextField(
          controller: c,
          onChanged: (v) => setState(() {
            set(v);
            _selected.clear();
            // searching → open the matching trainers so the students show at once
            _open
              ..clear()
              ..addAll(v.trim().isEmpty
                  ? const <String>[]
                  : _groups.where((g) => _rowsOf(g).isNotEmpty).map((g) => '${g['key']}'));
          }),
          style: GoogleFonts.poppins(fontSize: 13, color: _text),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            prefixIcon: Icon(icon, size: 20, color: _secondary),
            hintText: hint,
            hintStyle: GoogleFonts.poppins(fontSize: 12.5, color: _secondary),
            suffixIcon: value.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() {
                      c.clear();
                      set('');
                      _open.clear();
                    }),
                  ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
            enabledBorder:
                OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
          ),
        );
    final trainer = box(_tqC, 'Search trainer name', Icons.co_present_rounded, _tq, (v) => _tq = v);
    final student = box(_sqC, 'Search student name or phone', Icons.person_search_rounded, _sq, (v) => _sq = v);
    return LayoutBuilder(
      builder: (_, c) => c.maxWidth < 640
          ? Column(children: [trainer, const SizedBox(height: 8), student])
          : Row(children: [Expanded(child: trainer), const SizedBox(width: 10), Expanded(child: student)]),
    );
  }

  Widget _filterBar() {
    int n({String? lang, int st = -1, String? time}) {
      var c = 0;
      final l = lang ?? _lang;
      final s = st == -1 ? _stage : st;
      for (final g in _groups) {
        if (l != 'all' && '${g['language']}' != l) continue;
        if (s != 0 && _stageOf(g) != s) continue;
        if (!_trainerOk(g)) continue; // 🔎
        for (final x in List.from(g['rows'] ?? [])) {
          if (!_studentOk(x)) continue; // 🔎
          final tOk = time == null
              ? _timingOk(x)
              : (time == 'all' || _timingOf(x) == time);
          if ((_decision == 'all' || x['decision'] == _decision) && tOk) c++;
        }
      }
      return c;
    }

    int trainers(int st) => _groups
        .where(
          (g) =>
              (_lang == 'all' || '${g['language']}' == _lang) &&
              (st == 0 || _stageOf(g) == st) &&
              _trainerOk(g) &&
              (_sq.trim().isEmpty || List.from(g['rows'] ?? []).any((x) => _studentOk(x))),
        )
        .length;

    final stages = <int>{
      for (final g in _groups)
        if (_lang == 'all' || '${g['language']}' == _lang) _stageOf(g),
    }.where((x) => x > 0).toList()..sort();

    void apply(VoidCallback f) => setState(() {
      f();
      _selected.clear();
      _open.clear(); // see the trainer list first, then open one
    });

    Widget langBtn(String l) {
      final on = _lang == l;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => apply(() {
          _lang = l;
          if (_stage != 0 && trainers(_stage) == 0) _stage = 0;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? _navy : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            l == 'all' ? 'All' : l,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: on ? Colors.white : _text,
            ),
          ),
        ),
      );
    }

    Widget drop<T>({
      required IconData icon,
      required String label,
      required bool active,
      required List<(T, String, String)> items, // value, title, small text
      required void Function(T) onPick,
    }) => PopupMenuButton<T>(
      tooltip: '',
      position: PopupMenuPosition.under,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      constraints: const BoxConstraints(minWidth: 260, maxHeight: 420),
      onSelected: onPick,
      itemBuilder: (_) => [
        for (final it in items)
          PopupMenuItem<T>(
            value: it.$1,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    it.$2,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _text,
                    ),
                  ),
                ),
                Text(
                  it.$3,
                  style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: active ? _blue.withOpacity(.10) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? _blue : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: active ? _blue : _secondary),
            const SizedBox(width: 7),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? _blue : _text,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 19,
              color: active ? _blue : _secondary,
            ),
          ],
        ),
      ),
    );

    final timings = _timings;
    final anyFilter = _lang != 'all' || _stage != 0 || _timing != 'all' || _searching;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // language
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final l in const ['all', 'English', 'Hindi']) langBtn(l),
              ],
            ),
          ),
          // stage
          drop<int>(
            icon: Icons.stairs_rounded,
            label: _stage == 0 ? 'All stages' : 'Stage $_stage',
            active: _stage != 0,
            items: [
              (0, 'All stages', '${trainers(0)} trainers • ${n(st: 0)}'),
              for (final st in stages)
                (st, 'Stage $st', '${trainers(st)} trainers • ${n(st: st)}'),
            ],
            onPick: (v) => apply(() => _stage = v),
          ),
          // timing
          if (timings.isNotEmpty)
            drop<String>(
              icon: Icons.schedule_rounded,
              label: _timing == 'all'
                  ? 'All timings'
                  : (_timing.isEmpty ? 'No timing' : _timing),
              active: _timing != 'all',
              items: [
                ('all', 'All timings', '${n(time: 'all')}'),
                for (final t in timings)
                  (t, t.isEmpty ? 'No timing' : t, '${n(time: t)}'),
              ],
              onPick: (v) => apply(() => _timing = v),
            ),
          if (anyFilter)
            TextButton.icon(
              onPressed: () => apply(() {
                _lang = 'all';
                _stage = 0;
                _timing = 'all';
                _tq = '';
                _sq = '';
                _tqC.clear();
                _sqC.clear();
              }),
              icon: const Icon(Icons.close_rounded, size: 16),
              label: Text(
                'Clear',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          // what you are looking at, in words
          Text(
            anyFilter
                ? 'Showing ${trainers(_stage)} trainer${trainers(_stage) == 1 ? '' : 's'} • ${n()} students'
                : 'All trainers • ${n()} students',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: _secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _decisionChips() {
    int countOf(String k) {
      if (_status == 'pending' &&
          _timing == 'all' &&
          _stage == 0 &&
          _lang == 'all' &&
          !_searching)
        return (_summary[k == 'all' ? 'total' : k] ?? 0) as int;
      var n = 0;
      for (final g in _groups) {
        for (final x in _rawRows(g)) {
          if (_timingOk(x) && (k == 'all' || x['decision'] == k)) n++;
        }
      }
      return n;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _chip('all', 'All', Icons.list_alt_rounded, _navy, countOf('all')),
          for (final d in _decisions)
            _chip(d.key, d.label, d.icon, d.color, countOf(d.key)),
        ],
      ),
    );
  }

  Widget _chip(String key, String label, IconData icon, Color color, int n) {
    final on = _decision == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() {
          _decision = key;
          _selected.clear();
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? color : color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: on ? Colors.white : color),
              const SizedBox(width: 5),
              Text(
                '$label  $n',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: on ? Colors.white : color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty() => Padding(
    padding: const EdgeInsets.only(top: 60),
    child: Column(
      children: [
        const Icon(Icons.inbox_rounded, size: 48, color: _secondary),
        const SizedBox(height: 10),
        Text(
          _status == 'pending'
              ? 'No trainer requests waiting'
              : 'Nothing here yet',
          style: GoogleFonts.poppins(
            color: _secondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Trainers send them from their app → Promotions',
          style: GoogleFonts.poppins(color: _secondary, fontSize: 11.5),
        ),
      ],
    ),
  );

  Widget _groupCard(Map<String, dynamic> g, bool wide) {
    final key = g['key'].toString();
    final rows = _rowsOf(g);
    final open = _open.contains(key);
    // counts in the header follow the timing filter (server counts = every timing)
    final Map<String, dynamic> counts = _timing == 'all'
        ? Map<String, dynamic>.from(g['counts'] ?? {})
        : {
            for (final d in _decisions)
              d.key: _rawRows(
                g,
              ).where((x) => _timingOk(x) && x['decision'] == d.key).length,
          };
    final groupTimings =
        {
            for (final x in _rawRows(g)) _timingOf(x),
          }.where((t) => t.isNotEmpty).toList()
          ..sort((a, b) => _startMin(a).compareTo(_startMin(b)));
    final sel = rows.where((x) => _selected.contains(x['id'])).toList();
    final pending = _status == 'pending';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () =>
                setState(() => open ? _open.remove(key) : _open.add(key)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: _navy.withOpacity(0.1),
                    child: const Icon(
                      Icons.co_present_rounded,
                      color: _navy,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${g['trainerName']}',
                          style: GoogleFonts.poppins(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: _text,
                          ),
                        ),
                        Text(
                          g['title'].toString(),
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: _secondary,
                          ),
                        ),
                        if (groupTimings.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: _blue,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    groupTimings.length <= 2
                                        ? groupTimings.join('  •  ')
                                        : '${groupTimings.length} timings  (${groupTimings.first.split(' - ').first} … ${groupTimings.last.split(' - ').last})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      color: _blue,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final d in _decisions)
                              if ((counts[d.key] ?? 0) > 0)
                                _mini('${d.label} ${counts[d.key]}', d.color),
                          ],
                        ),
                      ],
                    ),
                  ),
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
          if (open) ...[
            const Divider(height: 1, color: _border),
            if (pending)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() {
                        final ids = rows
                            .where((x) => x['stillInStage'] == true)
                            .map((x) => x['id'].toString());
                        final all = ids.every(_selected.contains);
                        if (all) {
                          _selected.removeAll(ids);
                        } else {
                          _selected.addAll(ids);
                        }
                      }),
                      icon: const Icon(Icons.select_all_rounded, size: 18),
                      label: Text(
                        sel.isEmpty ? 'Select many' : '${sel.length} selected',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (sel.isNotEmpty) ...[
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _approve(
                          g,
                          sel.where((x) => x['decision'] != 'talk').toList(),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          'Approve ${sel.where((x) => x['decision'] != 'talk').length}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          side: const BorderSide(color: _red),
                        ),
                        onPressed: () => _reject(sel),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: Text(
                          'Say no',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (pending && sel.any((x) => x['decision'] == 'talk'))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  '"Need to talk" students are decided one by one after the call (tap them).',
                  style: GoogleFonts.poppins(fontSize: 11, color: _amber),
                ),
              ),
            for (final x in rows) _row(g, x),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _mini(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: c.withOpacity(0.1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      t,
      style: GoogleFonts.poppins(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: c,
      ),
    ),
  );

  Widget _row(Map<String, dynamic> g, Map<String, dynamic> x) {
    final d = _dOf(x['decision']);
    final st = Map<String, dynamic>.from(x['student'] ?? {});
    final att = Map<String, dynamic>.from(x['attendance'] ?? {});
    final stillIn = x['stillInStage'] == true;
    final pending = _status == 'pending';
    final id = x['id'].toString();
    final done = (st['stagesDoneCount'] ?? 0) as num;
    final months = (st['monthsPending'] ?? 0) as num;
    final fee = st['feeStatus'] == 'paid'
        ? 'Fee paid'
        : (months > 0
              ? '$months month${months == 1 ? '' : 's'} fee pending'
              : 'Fee unpaid');
    final feeColor = st['feeStatus'] == 'paid' ? _green : _red;
    final talkNotes = List.from(x['talkNotes'] ?? []);
    final result = _status == 'approved'
        ? 'Done: ${_dOf(x['finalDecision'] ?? x['decision']).label}'
              '${(x['toStage'] ?? '').toString().isNotEmpty ? ' → ${x['toStage'] == 'completed' ? 'Course completed 🎓' : _stageLabel(x['toStage'])}${_stream(x['toSection']).isNotEmpty ? ' • ${_stream(x['toSection'])}' : ''}' : ''}'
              '${(x['decidedByName'] ?? '').toString().isNotEmpty ? ' • by ${x['decidedByName']}' : ''}'
        : _status == 'rejected'
        ? 'Said no${(x['adminNote'] ?? '').toString().isNotEmpty ? ': ${x['adminNote']}' : ''}'
        : null;

    return InkWell(
      onTap: x['decision'] == 'talk' ? () => _talkSheet(g, x) : null,
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: _selected.contains(id) ? d.color.withOpacity(0.06) : _bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _selected.contains(id) ? d.color : _border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pending)
              Checkbox(
                value: _selected.contains(id),
                activeColor: d.color,
                onChanged: stillIn
                    ? (v) => setState(
                        () => v == true
                            ? _selected.add(id)
                            : _selected.remove(id),
                      )
                    : null,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          x['studentName'].toString(),
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _mini(d.label, d.color),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      _stageLabel(x['stage']),
                      if (x['decision'] == 'promote')
                        x['next'] == null
                            ? '→ Course completed'
                            : '→ ${_stageLabel(x['next'])}',
                      if (_stream(st['section']).isNotEmpty)
                        _stream(st['section']),
                      (st['mode'] ?? '').toString(),
                      (x['batchTime'] ?? '').toString(),
                    ].where((e) => e.toString().isNotEmpty).join('  •  '),
                    style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _mini('$done stage${done == 1 ? '' : 's'} done', _navy),
                      _mini(
                        'Attendance ${att['percent'] ?? 0}%',
                        (att['percent'] ?? 0) >= 75 ? _green : _amber,
                      ),
                      _mini(fee, feeColor),
                      if (talkNotes.isNotEmpty)
                        _mini(
                          '${talkNotes.length} call note${talkNotes.length == 1 ? '' : 's'}',
                          _amber,
                        ),
                    ],
                  ),
                  if ((x['reason'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Reason: ${x['reason']}',
                      style: GoogleFonts.poppins(fontSize: 11.5, color: _red),
                    ),
                  ],
                  if ((x['note'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Trainer: ${x['note']}',
                      style: GoogleFonts.poppins(fontSize: 11.5, color: _text),
                    ),
                  ],
                  if (pending && !stillIn)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '⚠️ Already moved / dropped since the trainer sent this — say no to clear it.',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: _amber,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (result != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        result,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _status == 'approved' ? _green : _red,
                        ),
                      ),
                    ),
                  if (x['decision'] == 'talk' && pending && stillIn)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _amber,
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _talkSheet(g, x),
                        icon: const Icon(Icons.phone_in_talk_rounded, size: 16),
                        label: Text(
                          'Call & decide',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  // ✅ one tap per student (no need to tick boxes)
                  if (x['decision'] != 'talk' && pending && stillIn)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: d.color,
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _busy ? null : () => _approve(g, [x]),
                            icon: const Icon(Icons.check_rounded, size: 16),
                            label: Text(
                              x['decision'] == 'promote'
                                  ? (x['next'] == null
                                        ? 'Approve • course completed'
                                        : 'Approve • ${_stageLabel(x['next'])}')
                                  : 'Approve ${d.label.toLowerCase()}',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _red,
                              side: const BorderSide(color: _red),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _busy ? null : () => _reject([x]),
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: Text(
                              'Say no',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if ((st['phone'] ?? '').toString().isNotEmpty)
              IconButton(
                tooltip: 'Call',
                onPressed: () => _dial(st['phone'].toString()),
                icon: const Icon(Icons.call_rounded, color: _green, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// 🧭 STREAM PICKER — promote to the next stage: which stream for whom?
// =========================================================================
class _StreamPickerSheet extends StatefulWidget {
  final String language, nextStage;
  final List<Map<String, dynamic>> rows, needs;
  final Map<String, dynamic> load;
  const _StreamPickerSheet({
    required this.language,
    required this.nextStage,
    required this.rows,
    required this.needs,
    required this.load,
  });

  @override
  State<_StreamPickerSheet> createState() => _StreamPickerSheetState();
}

class _StreamPickerSheetState extends State<_StreamPickerSheet> {
  /// request id → section
  final Map<String, String> _to = {};

  List<Map<String, dynamic>> get _all => List<Map<String, dynamic>>.from(
    (widget.load['streams'] ?? []).map((s) => Map<String, dynamic>.from(s)),
  );

  /// only streams that exist in the next stage (a trainer or students) —
  /// e.g. Stage 7 shows E1 + E2, not E3 … E5
  List<Map<String, dynamic>> get _streams {
    final real = _all
        .where(
          (s) =>
              List.from(s['trainers'] ?? []).isNotEmpty ||
              ((s['students'] ?? 0) as int) > 0,
        )
        .toList();
    return real.isEmpty ? _all : real;
  }

  List<String> get _secs =>
      _streams.map((s) => s['section'].toString()).toList();

  int _now(String sec) =>
      ((_all.firstWhere(
                (s) => s['section'] == sec,
                orElse: () => {},
              )['students']) ??
              0)
          as int;

  @override
  void initState() {
    super.initState();
    // start: everyone keeps their current stream (E2 → Stage 2 E2) when the
    // next stage has it — else the stream with the fewest students
    final now = {
      for (final s in _streams)
        s['section'].toString(): (s['students'] ?? 0) as int,
    };
    for (final x in widget.needs) {
      final sec =
          (Map<String, dynamic>.from(x['student'] ?? {})['section'] ?? '')
              .toString()
              .toUpperCase();
      final pick = now.containsKey(sec)
          ? sec
          : now.entries.reduce((a, b) => a.value <= b.value ? a : b).key;
      _to[x['id'].toString()] = pick;
      now[pick] = (now[pick] ?? 0) + 1;
    }
  }

  int _adding(String sec) => _to.values.where((v) => v == sec).length;

  void _allTo(String sec) => setState(() {
    for (final k in _to.keys) {
      _to[k] = sec;
    }
  });

  /// split evenly into the streams with the fewest students
  void _balance() {
    final now = {
      for (final s in _streams)
        s['section'].toString(): (s['students'] ?? 0) as int,
    };
    setState(() {
      for (final k in _to.keys) {
        final least = now.entries
            .reduce((a, b) => a.value <= b.value ? a : b)
            .key;
        _to[k] = least;
        now[least] = now[least]! + 1;
      }
    });
  }

  Widget _streamCard(Map<String, dynamic> st, double w, int maxN) {
    final sec = st['section'].toString();
    final now = _now(sec);
    final add = _adding(sec);
    final trainers = List<String>.from((st['trainers'] ?? []).map((t) => '$t'));
    final on = add > 0;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _allTo(sec),
      child: Container(
        width: w,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: on ? _green.withOpacity(.06) : _bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? _green : _border, width: on ? 1.5 : 1),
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
                    color: _blue,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    st['name'].toString().toUpperCase(),
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                if (on)
                  Text(
                    '+$add',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _green,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(
                  trainers.isEmpty
                      ? Icons.person_off_rounded
                      : Icons.co_present_rounded,
                  size: 15,
                  color: trainers.isEmpty ? _red : _navy,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    trainers.isEmpty ? 'No trainer yet' : trainers.join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: trainers.isEmpty ? _red : _text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Container(height: 7, color: _border.withOpacity(.6)),
                  FractionallySizedBox(
                    widthFactor: ((now + add) / maxN)
                        .clamp(0.0, 1.0)
                        .toDouble(),
                    child: Container(height: 7, color: _green.withOpacity(.45)),
                  ),
                  FractionallySizedBox(
                    widthFactor: (now / maxN).clamp(0.0, 1.0).toDouble(),
                    child: Container(height: 7, color: _blue),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              on ? '$now now → ${now + add} after' : '$now students now',
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: on ? _green : _secondary,
              ),
            ),
            Text(
              'Tap = all here',
              style: GoogleFonts.poppins(fontSize: 9.5, color: _blue),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * 0.9),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            MediaQuery.of(context).viewInsets.bottom + 12,
          ),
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
              Text(
                'Promote to ${widget.language} ${_stageLabel(widget.nextStage)}',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _text,
                ),
              ),
              Text(
                'Which stream (trainer)? Fewer students = more attention. Tap a card to send everyone there, or pick per student below.',
                style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary),
              ),
              const SizedBox(height: 12),
              // how full each stream is (now + adding) — tap a card = everyone there
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth >= 700 ? 3 : 2;
                  final w = (c.maxWidth - (cols - 1) * 8) / cols;
                  final maxN = _streams
                      .map(
                        (s) =>
                            _now(s['section'].toString()) +
                            _adding(s['section'].toString()),
                      )
                      .fold<int>(1, (a, b) => b > a ? b : a);
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final st in _streams) _streamCard(st, w, maxN),
                    ],
                  );
                },
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _balance,
                  icon: const Icon(Icons.balance_rounded, size: 18),
                  label: Text(
                    'Split evenly (fill the emptiest streams first)',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const Divider(color: _border),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final x in widget.needs)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                x['studentName'].toString(),
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _text,
                                ),
                              ),
                            ),
                            for (final sec in _secs)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => setState(
                                    () => _to[x['id'].toString()] = sec,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _to[x['id'].toString()] == sec
                                          ? _green
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _to[x['id'].toString()] == sec
                                            ? _green
                                            : _border,
                                      ),
                                    ),
                                    child: Text(
                                      _stream(sec),
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: _to[x['id'].toString()] == sec
                                            ? Colors.white
                                            : _text,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (widget.rows.length > widget.needs.length)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '${widget.rows.length - widget.needs.length} other student(s) (offline / Hindi / Stage 7) need no stream.',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: _secondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.pop<Map<String, String?>>(
                    context,
                    Map<String, String?>.from(_to),
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded),
                  label: Text(
                    'Promote ${widget.rows.length}',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// 📞 NEED TO TALK — call, write notes, then decide
// =========================================================================
class _TalkSheet extends StatefulWidget {
  final Map<String, dynamic> row;
  final bool pending;
  const _TalkSheet({required this.row, required this.pending});

  @override
  State<_TalkSheet> createState() => _TalkSheetState();
}

class _TalkSheetState extends State<_TalkSheet> {
  late List<Map<String, dynamic>> _notes;
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _notes = List<Map<String, dynamic>>.from(
      (widget.row['talkNotes'] ?? []).map((n) => Map<String, dynamic>.from(n)),
    );
  }

  Future<void> _save() async {
    final t = _note.text.trim();
    if (t.isEmpty) return;
    setState(() => _saving = true);
    final r = await _api(
      'POST',
      '/admin/promotion-requests/note',
      body: {'id': widget.row['id'], 'text': t},
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok) {
        _notes = List<Map<String, dynamic>>.from(
          (r.data['talkNotes'] ?? []).map((n) => Map<String, dynamic>.from(n)),
        );
        _note.clear();
      }
    });
    if (!r.ok) _snack('Not saved', r.message, _red);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.row;
    final st = Map<String, dynamic>.from(x['student'] ?? {});
    final phone = (st['phone'] ?? '').toString();
    final att = Map<String, dynamic>.from(x['attendance'] ?? {});
    final months = (st['monthsPending'] ?? 0) as num;
    final h = MediaQuery.of(context).size.height;
    Widget decideBtn(String key, String label, Color c) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: c,
            side: BorderSide(color: c),
            padding: const EdgeInsets.symmetric(vertical: 10),
          ),
          onPressed: () => Navigator.pop(context, key),
          child: FittedBox(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * 0.9),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            MediaQuery.of(context).viewInsets.bottom + 12,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '📞 Need to talk — ${x['studentName']}',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${x['language']} ${_stageLabel(x['stage'])} • trainer ${x['trainerName']}'
                  '${_stream(st['section']).isNotEmpty ? ' • ${_stream(st['section'])}' : ''} • ${x['batchTime'] ?? ''}',
                  style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary),
                ),
                const SizedBox(height: 8),
                Text(
                  'Stages done: ${(st['stagesDone'] as List?)?.map((s) => _stageLabel(s.toString())).join(', ') ?? '—'}\n'
                  'Attendance in this stage: ${att['percent'] ?? 0}% (${att['came'] ?? 0}/${att['total'] ?? 0})\n'
                  'Fees: ${st['feeStatus'] == 'paid' ? 'paid' : '$months month(s) pending'}',
                  style: GoogleFonts.poppins(fontSize: 12.5, color: _text),
                ),
                if ((x['note'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Trainer says: ${x['note']}',
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: _amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (phone.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _dial(phone),
                          icon: const Icon(Icons.call_rounded),
                          label: const Text('Call'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _dial(phone, whatsapp: true),
                          icon: const Icon(Icons.chat_rounded, color: _green),
                          label: const Text('WhatsApp'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Call notes',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    color: _text,
                  ),
                ),
                for (final n in _notes)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '• ${n['text']}  — ${n['byName'] ?? ''}',
                      style: GoogleFonts.poppins(fontSize: 12, color: _text),
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _note,
                        decoration: InputDecoration(
                          hintText:
                              'e.g. Talked to mother — will continue next month',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.send_rounded, color: _navy),
                    ),
                  ],
                ),
                if (widget.pending) ...[
                  const SizedBox(height: 14),
                  Text(
                    'After the call, decide:',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      color: _text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      decideBtn('promote', 'Promote', _green),
                      decideBtn('stay', 'Stay back', _blue),
                      decideBtn('dropout', 'Dropout', _red),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.pop(context, 'close'),
                      child: Text(
                        'Talked — no change, close it',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: _secondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}