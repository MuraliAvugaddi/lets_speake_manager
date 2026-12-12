import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/stream_names.dart';
import 'package:lets_speake_manager/screens/fee_message_sheet.dart';
import 'package:lets_speake_manager/screens/fee_tools.dart';

/// 🧩 FEE MONTH REPORT — per month → course → stage → stream
///
///   📅 Dec 2026 (this month, live) · Nov 2026 · Oct 2026 … (saved on the 1st)
///   English Stage 1 • Stream E1 → 80 students: ✅ 52 paid · 💰 4 half · ⏳ 6 to check · ❌ 18 not uploaded
///
/// Tap a box → the students: "Not uploaded / Not paid", "Half paid", "Paid", "All".
/// Every student: 📞 call · 💬 chat in the app · ⋮ fee message / fee history.
/// "Message all" → one message to everyone in that list.
class FeeStreamStatusView extends StatefulWidget {
  const FeeStreamStatusView({super.key});

  @override
  State<FeeStreamStatusView> createState() => _FeeStreamStatusViewState();
}

class _FeeStreamStatusViewState extends State<FeeStreamStatusView> {
  static const Color primary = Color(0xFF2563EB);
  static const Color navy = Color(0xFF155A88);
  static const Color textPrimary = Color(0xFF172033);
  static const Color textSecondary = Color(0xFF667085);
  static const Color border = Color(0xFFE4EAF2);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
  static const Color partial = Color(0xFF7C3AED);

  bool loading = true;
  String error = '';
  List<Map<String, dynamic>> students = [];

  // 📅 month
  String month = ''; // '' = this month (live)
  String monthLabel = '';
  bool isCurrent = true;
  List<Map<String, dynamic>> months = [];

  String language = 'English'; // English | Hindi
  String mode = 'all'; // online | offline | all
  int stage = 0; // 0 = all stages
  String stream = ''; // '' = all streams, else A … E
  String? openKey; // which box is open
  String listWhich = 'not'; // not | half | pending | paid | all (inside the open box)
  String focus = ''; // tapped number on top: '' | paid | half | pending | not

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final q = month.isEmpty ? '' : '?month=${Uri.encodeComponent(month)}';
      final res = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}/fee/overview$q'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final list = (body['students'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        final ms = (body['months'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        setState(() {
          students = list;
          months = ms;
          isCurrent = body['current'] != false;
          monthLabel = '${body['label'] ?? ''}';
          loading = false;
        });
      } else {
        setState(() {
          loading = false;
          error = res.statusCode == 404
              ? 'Update the server first (fee overview is new).'
              : 'Could not load (${res.statusCode}).';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'Connection error. Pull down to try again.';
      });
    }
  }

  void _pickMonth(Map<String, dynamic> m) {
    final key = m['current'] == true ? '' : '${m['monthYear'] ?? ''}';
    if (key == month) return;
    setState(() {
      month = key;
      openKey = null;
    });
    _load();
  }

  List<int> _stagesOf(Map<String, dynamic> s) {
    final raw = s[language == 'Hindi' ? 'hindiStages' : 'englishStages'];
    if (raw is! List) return const [];
    return raw.map((e) => int.tryParse('$e') ?? 0).where((n) => n > 0).toList();
  }

  bool _modeOk(Map<String, dynamic> s) {
    if (mode == 'all') return true;
    return (s['mode'] ?? 'online').toString() == mode;
  }

  String _streamOf(Map<String, dynamic> s) =>
      language == 'English' ? (s['stream'] ?? '').toString() : '';

  /// groups: key "6|A" → students (one student can be in 2 stages)
  Map<String, List<Map<String, dynamic>>> get _groups {
    final out = <String, List<Map<String, dynamic>>>{};
    for (final s in students) {
      if (!_modeOk(s)) continue;
      final st = _streamOf(s);
      if (stream.isNotEmpty && st != stream) continue;
      for (final stg in _stagesOf(s)) {
        if (stage != 0 && stg != stage) continue;
        out.putIfAbsent('$stg|$st', () => []).add(s);
      }
    }
    final keys = out.keys.toList()
      ..sort((a, b) {
        final pa = a.split('|'), pb = b.split('|');
        final c = int.parse(pa[0]).compareTo(int.parse(pb[0]));
        if (c != 0) return c;
        if (pa[1].isEmpty) return 1; // "no stream" (offline) last
        if (pb[1].isEmpty) return -1;
        return pa[1].compareTo(pb[1]);
      });
    return {for (final k in keys) k: out[k]!};
  }

  String _upload(Map<String, dynamic> s) =>
      (s['upload'] ?? 'not_uploaded').toString();
  bool _isPaid(Map<String, dynamic> s) => _upload(s) == 'paid';
  bool _isHalf(Map<String, dynamic> s) => _upload(s) == 'partial';
  bool _isPending(Map<String, dynamic> s) => _upload(s) == 'pending';

  String get _notWord => isCurrent ? 'Not uploaded' : 'Not paid';

  String _phoneOf(Map<String, dynamic> s) {
    final cc = (s['countryCode'] ?? '91').toString();
    final nat = (s['phoneNational'] ?? '').toString();
    if (cc.isNotEmpty && cc != '91' && nat.isNotEmpty) return '+$cc $nat';
    return (s['phone'] ?? '').toString();
  }

  Future<void> _call(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.replaceAll('+', '').length < 10) return;
    await launchUrl(Uri(scheme: 'tel', path: digits));
  }

  // =====================================================================
  // 🎨 UI
  // =====================================================================
  static const Color muted = Color(0xFF98A2B3);

  // status → colour / name (one place, used everywhere on this screen)
  Color _colorOf(String k) => switch (k) {
    'paid' => success,
    'half' => partial,
    'pending' => warning,
    'not' => danger,
    _ => navy,
  };

  String _nameOfKey(String k) => switch (k) {
    'paid' => 'Paid',
    'half' => 'Half paid',
    'pending' => 'To check',
    'not' => _notWord,
    _ => 'All',
  };

  String _keyOf(Map<String, dynamic> s) {
    if (_isPaid(s)) return 'paid';
    if (_isHalf(s)) return 'half';
    if (_isPending(s)) return 'pending';
    return 'not';
  }

  Map<String, int> _counts(List<Map<String, dynamic>> list) {
    final c = {'paid': 0, 'half': 0, 'pending': 0, 'not': 0};
    for (final s in list) {
      final k = _keyOf(s);
      c[k] = (c[k] ?? 0) + 1;
    }
    return c;
  }

  BoxDecoration _card({Color? borderColor, double width = 1}) => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: borderColor ?? border, width: width),
    boxShadow: const [
      BoxShadow(color: Color(0x0A0F2A44), blurRadius: 12, offset: Offset(0, 4)),
    ],
  );

  // ---------- small controls ----------

  /// one rounded box with 2-3 options (English | Hindi)
  Widget _segmented(
    List<(String, String)> items,
    String value,
    ValueChanged<String> onTap, {
    Color color = navy,
  }) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3F7),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (key, label) in items)
            GestureDetector(
              onTap: () => onTap(key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: value == key ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: value == key
                      ? const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1))]
                      : const [],
                ),
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: value == key ? FontWeight.w700 : FontWeight.w500,
                    color: value == key ? color : textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "Stage: All ▾" — opens a small menu
  Widget _dropPill<T>({
    required IconData icon,
    required String label,
    required String valueText,
    required bool active,
    required List<(T, String)> items,
    required ValueChanged<T> onSelected,
  }) {
    final color = active ? navy : textSecondary;
    return PopupMenuButton<T>(
      tooltip: label,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (_) => [
        for (final (v, text) in items)
          PopupMenuItem<T>(
            value: v,
            height: 38,
            child: Text(text, style: GoogleFonts.poppins(fontSize: 12.5)),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: active ? navy.withOpacity(.07) : Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: active ? navy.withOpacity(.45) : border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              '$label: ',
              style: GoogleFonts.poppins(fontSize: 11.5, color: textSecondary),
            ),
            Text(
              valueText,
              style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: color),
          ],
        ),
      ),
    );
  }

  /// green / purple / amber / red bar (how the group is split)
  Widget _stackedBar(Map<String, int> c, int total, {double height = 8}) {
    if (total == 0) {
      return Container(
        height: height,
        decoration: BoxDecoration(color: const Color(0xFFEFF3F7), borderRadius: BorderRadius.circular(height)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (final k in const ['paid', 'half', 'pending', 'not'])
              if ((c[k] ?? 0) > 0)
                Expanded(
                  flex: c[k]!,
                  child: Container(
                    color: k == 'not' ? danger.withOpacity(.22) : _colorOf(k),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _roundIcon(IconData icon, Color color, String tip, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: Tooltip(
      message: tip,
      child: Material(
        color: color.withOpacity(.10),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    ),
  );

  // ---------- page ----------

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    // each student once in the totals (a student in 2 stages is in 2 boxes)
    final seen = <String>{};
    final unique = <Map<String, dynamic>>[];
    for (final g in groups.values) {
      for (final s in g) {
        final id = '${s['_id'] ?? s['id'] ?? s.hashCode}';
        if (seen.add(id)) unique.add(s);
      }
    }
    // 🎯 tapped a number on top → only the boxes that have such students
    final shownGroups = focus.isEmpty
        ? groups
        : {
            for (final e in groups.entries)
              if ((_counts(e.value)[focus] ?? 0) > 0) e.key: e.value,
          };

    return RefreshIndicator(
      color: primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 12, bottom: 28),
        children: [
          _filtersCard(),
          const SizedBox(height: 12),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(50),
              child: Center(child: CircularProgressIndicator(color: primary)),
            )
          else if (error.isNotEmpty)
            _message(Icons.cloud_off_rounded, error, danger, retry: true)
          else if (groups.isEmpty)
            _message(
              Icons.inbox_rounded,
              isCurrent ? 'No students for these filters' : 'No saved fee records for this month and filter',
              textSecondary,
            )
          else ...[
            _summaryCard(unique),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 8),
              child: Row(
                children: [
                  Text(
                    focus.isEmpty
                        ? 'Classes (${shownGroups.length})'
                        : 'Classes with “${_nameOfKey(focus)}” students (${shownGroups.length})',
                    style: GoogleFonts.poppins(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  if (focus.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => setState(() => focus = ''),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: Text('Show all', style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ),
            for (final e in shownGroups.entries) _groupCard(e.key, e.value),
          ],
        ],
      ),
    );
  }

  Widget _message(IconData icon, String text, Color color, {bool retry = false}) => Container(
    padding: const EdgeInsets.all(30),
    decoration: _card(),
    child: Column(
      children: [
        Icon(icon, size: 38, color: color.withOpacity(.7)),
        const SizedBox(height: 10),
        Text(text, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: color, fontSize: 13)),
        if (retry) ...[
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _load, child: const Text('Try again')),
        ],
      ],
    ),
  );

  // ---------- filters ----------

  Widget _filtersCard() {
    final monthText = monthLabel.isEmpty ? 'This month' : monthLabel;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 📅 month
              PopupMenuButton<Map<String, dynamic>>(
                tooltip: 'Choose month',
                enabled: months.length > 1,
                position: PopupMenuPosition.under,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                onSelected: _pickMonth,
                itemBuilder: (_) => [
                  for (final m in months)
                    PopupMenuItem<Map<String, dynamic>>(
                      value: m,
                      child: Text(
                        m['current'] == true ? '${m['label']}  •  this month' : '${m['label']}',
                        style: GoogleFonts.poppins(fontSize: 12.5),
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF0E466D), navy]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_month_rounded, color: Colors.white, size: 17),
                      const SizedBox(width: 8),
                      Text(
                        monthText,
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      if (months.length > 1) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 18),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (isCurrent ? success : textSecondary).withOpacity(.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: isCurrent ? success : textSecondary, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isCurrent ? 'Live' : 'Saved on the 1st',
                      style: GoogleFonts.poppins(
                        color: isCurrent ? success : textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Refresh',
                onPressed: loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded, color: textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _segmented(
                const [('English', '🇬🇧 English'), ('Hindi', '🇮🇳 Hindi')],
                language,
                (v) => setState(() {
                  language = v;
                  if (v == 'Hindi') stream = '';
                  openKey = null;
                }),
              ),
              _segmented(
                const [('all', 'All'), ('online', 'Online'), ('offline', 'Offline')],
                mode,
                (v) => setState(() {
                  mode = v;
                  openKey = null;
                }),
              ),
              _dropPill<int>(
                icon: Icons.layers_rounded,
                label: 'Stage',
                valueText: stage == 0 ? 'All' : '$stage',
                active: stage != 0,
                items: [(0, 'All stages'), for (var i = 1; i <= 7; i++) (i, 'Stage $i')],
                onSelected: (v) => setState(() {
                  stage = v;
                  openKey = null;
                }),
              ),
              if (language == 'English')
                _dropPill<String>(
                  icon: Icons.groups_rounded,
                  label: 'Stream',
                  valueText: stream.isEmpty ? 'All' : StreamNames.short(stream),
                  active: stream.isNotEmpty,
                  items: [('', 'All streams'), for (final s in const ['A', 'B', 'C', 'D', 'E']) (s, StreamNames.of(s))],
                  onSelected: (v) => setState(() {
                    stream = v;
                    openKey = null;
                  }),
                ),
              if (stage != 0 || stream.isNotEmpty || mode != 'all')
                TextButton(
                  onPressed: () => setState(() {
                    stage = 0;
                    stream = '';
                    mode = 'all';
                    openKey = null;
                  }),
                  child: Text('Clear', style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- summary ----------

  Widget _summaryCard(List<Map<String, dynamic>> unique) {
    final total = unique.length;
    final c = _counts(unique);
    final paid = c['paid'] ?? 0;
    final pct = total == 0 ? 0 : (paid * 100 / total).round();
    final received = unique.fold<int>(0, (sum, s) => sum + feeMoney(s['feeAmountPaid']));

    Widget stat(String k) {
      final n = c[k] ?? 0;
      final color = _colorOf(k);
      final on = focus == k;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            focus = on ? '' : k;
            openKey = null;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: on ? color.withOpacity(.12) : color.withOpacity(.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: on ? color : color.withOpacity(.18), width: on ? 1.6 : 1),
            ),
            child: Column(
              children: [
                Text('$n', style: GoogleFonts.poppins(color: color, fontSize: 20, fontWeight: FontWeight.w800, height: 1.1)),
                const SizedBox(height: 2),
                Text(
                  _nameOfKey(k),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(color: textSecondary, fontSize: 10.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$pct%',
                style: GoogleFonts.poppins(color: success, fontSize: 30, fontWeight: FontWeight.w800, height: 1),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    'paid  •  $paid of $total students',
                    style: GoogleFonts.poppins(color: textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (received > 0)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      feeRupees(received),
                      style: GoogleFonts.poppins(color: textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    Text('received', style: GoogleFonts.poppins(color: textSecondary, fontSize: 10.5)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          _stackedBar(c, total, height: 10),
          const SizedBox(height: 14),
          Row(children: [stat('paid'), stat('half'), stat('pending'), stat('not')]),
          const SizedBox(height: 8),
          Text(
            focus.isEmpty ? 'Tip: tap a number to see only those students.' : 'Showing only “${_nameOfKey(focus)}”. Tap it again to show all.',
            style: GoogleFonts.poppins(color: muted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }

  // ---------- one stage + stream ----------

  List<Map<String, dynamic>> _listFor(List<Map<String, dynamic>> list) {
    final out = list.where((s) => listWhich == 'all' || _keyOf(s) == listWhich).toList()
      ..sort((a, b) => (a['name'] ?? '').toString().toLowerCase().compareTo((b['name'] ?? '').toString().toLowerCase()));
    return out;
  }

  Widget _groupCard(String key, List<Map<String, dynamic>> list) {
    final total = list.length;
    final c = _counts(list);
    final paid = c['paid'] ?? 0;
    final open = openKey == key;
    final shown = open ? _listFor(list) : const <Map<String, dynamic>>[];
    final p = key.split('|');
    final streamName = language == 'English' ? StreamNames.of(p[1]) : '';
    final title = language == 'Hindi'
        ? 'Hindi • Stage ${p[0]}'
        : (streamName.isEmpty ? 'Offline / no stream' : streamName);
    final subtitle = language == 'Hindi' ? '$total students' : 'English • Stage ${p[0]} • $total students';
    final allPaid = total > 0 && paid == total;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: _card(borderColor: open ? primary.withOpacity(.6) : null, width: open ? 1.4 : 1),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() {
              openKey = open ? null : key;
              listWhich = focus.isNotEmpty ? focus : ((c['not'] ?? 0) > 0 ? 'not' : 'all');
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (allPaid ? success : navy).withOpacity(.09),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: allPaid
                            ? const Icon(Icons.verified_rounded, color: success, size: 22)
                            : Text(
                                'S${p[0]}',
                                style: GoogleFonts.poppins(color: navy, fontSize: 13, fontWeight: FontWeight.w800),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: GoogleFonts.poppins(color: textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
                            Text(subtitle, style: GoogleFonts.poppins(color: textSecondary, fontSize: 11)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$paid/$total',
                            style: GoogleFonts.poppins(color: allPaid ? success : textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          Text('paid', style: GoogleFonts.poppins(color: textSecondary, fontSize: 10.5)),
                        ],
                      ),
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: open ? .5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: const Icon(Icons.keyboard_arrow_down_rounded, color: textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _stackedBar(c, total),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final k in const ['paid', 'half', 'pending', 'not']) _legend(k, c[k] ?? 0),
                    ],
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      const Divider(height: 1, color: border),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 10, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: _segmented(
                                  [
                                    ('not', '$_notWord ${c['not']}'),
                                    ('half', 'Half ${c['half']}'),
                                    ('pending', 'To check ${c['pending']}'),
                                    ('paid', 'Paid ${c['paid']}'),
                                    ('all', 'All $total'),
                                  ],
                                  listWhich,
                                  (v) => setState(() => listWhich = v),
                                  color: _colorOf(listWhich),
                                ),
                              ),
                            ),
                            if (shown.isNotEmpty && listWhich != 'paid') ...[
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: () => showFeeMessageSheet(
                                  students: shown,
                                  initialText: listWhich == 'half'
                                      ? 'Please pay the remaining fee and upload that screenshot.'
                                      : "Please pay this month's fee and upload the screenshot in the app.",
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: navy,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: const Icon(Icons.campaign_rounded, size: 16),
                                label: Text(
                                  'Remind ${shown.length}',
                                  style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (shown.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                          child: Row(
                            children: [
                              Icon(
                                listWhich == 'not' ? Icons.celebration_rounded : Icons.inbox_rounded,
                                color: listWhich == 'not' ? success : muted,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                listWhich == 'not' ? 'Everyone ${isCurrent ? 'uploaded' : 'paid'} 🎉' : 'Nobody here',
                                style: GoogleFonts.poppins(color: listWhich == 'not' ? success : textSecondary, fontSize: 12.5),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        for (var i = 0; i < shown.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 60, endIndent: 12, color: Color(0xFFF0F3F7)),
                          _studentRow(shown[i]),
                        ],
                        const SizedBox(height: 6),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _legend(String k, int n) {
    final color = n == 0 ? muted : _colorOf(k);
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(
            '$n ${_nameOfKey(k).toLowerCase()}',
            style: GoogleFonts.poppins(color: n == 0 ? muted : textSecondary, fontSize: 10.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // ---------- one student ----------

  String _shortState(Map<String, dynamic> s) {
    final paid = feeMoney(s['feeAmountPaid']);
    final due = feeMoney(s['feeAmountDue']);
    switch (_upload(s)) {
      case 'paid':
        return paid > 0 ? 'Paid ${feeRupees(paid)}' : 'Paid';
      case 'partial':
        return due > paid ? '${feeRupees(paid)} of ${feeRupees(due)}' : 'Half • ${feeRupees(paid)}';
      case 'pending':
        return 'To check';
      case 'rejected':
        return 'Rejected';
      default:
        return isCurrent ? 'Not uploaded' : 'Not paid';
    }
  }

  Widget _studentRow(Map<String, dynamic> s) {
    final phone = _phoneOf(s);
    final rejected = _upload(s) == 'rejected';
    final k = _keyOf(s);
    final color = _colorOf(k);
    final name = (s['name'] ?? 'Student').toString().trim();
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final message = rejected
        ? 'Your payment screenshot is not clear. Please upload it again.'
        : (_isHalf(s)
              ? 'Please pay the remaining fee and upload that screenshot.'
              : "Please pay this month's fee and upload the screenshot in the app.");

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(20)),
      child: Text(
        _shortState(s),
        style: GoogleFonts.poppins(color: color, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: color.withOpacity(.12),
            child: Text(
              name.isEmpty ? 'S' : name[0].toUpperCase(),
              style: GoogleFonts.poppins(color: color, fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Student' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                if (phone.isNotEmpty)
                  Text(phone, style: GoogleFonts.poppins(color: textSecondary, fontSize: 11)),
                if (narrow) ...[const SizedBox(height: 3), pill],
              ],
            ),
          ),
          if (!narrow) pill,
          if (phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 10)
            _roundIcon(Icons.call_rounded, success, 'Call', () => _call(phone)),
          _roundIcon(
            Icons.forum_rounded,
            primary,
            'Chat in the app',
            () => openStudentChat(s, draft: _isPaid(s) ? '' : message),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded, color: textSecondary, size: 19),
            onSelected: (v) {
              if (v == 'notice') showFeeMessageSheet(students: [s], initialText: message);
              if (v == 'months') showFeeMonthHistory(s);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'months',
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, size: 18, color: primary),
                    SizedBox(width: 8),
                    Text('Fee history (all months)'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'notice',
                child: Row(
                  children: [
                    Icon(Icons.notifications_active_rounded, size: 18, color: primary),
                    SizedBox(width: 8),
                    Text('Send fee reminder (notification)'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 📊 the month report as its own page (button on the Fees screen)
class FeeMonthReportScreen extends StatelessWidget {
  const FeeMonthReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Get.back(),
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF172033)),
        ),
        title: Text(
          'Fee report by month',
          style: GoogleFonts.poppins(
            color: const Color(0xFF172033),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: FeeStreamStatusView(),
          ),
        ),
      ),
    );
  }
}
