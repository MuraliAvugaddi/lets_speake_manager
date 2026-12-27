// =========================================================================
// 🏠 DASHBOARD — the first screen for the owner / manager
//
//   Top:    "Good morning, Venkat" + my attendance today (tap → mark)
//   Row 1:  Students • Class attendance today • Trainers today • Live now
//   Row 2:  Student chats • Speaking clubs • Tests today • Office team
//   Right:  "Needs you" list (fee screenshots, access, trainer tests, promotions, merges)
//   Every card opens its full screen. Refreshes by itself every 60 s.
//
//   Uses: GET /api/admin/home   (one call, numbers cached 20 s on the server)
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:get_storage/get_storage.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF2F7FB);
const Color _navy = Color(0xFF0E4F7E);
const Color _blue = Color(0xFF2C6F9F);
const Color _teal = Color(0xFF0FA3A3);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);
const Color _purple = Color(0xFF7A5AF8);
const Color _pink = Color(0xFFDB2777);

// page numbers in Homescreen
const int _pStudents = 0, _pTests = 1, _pAttendance = 2, _pTrainerAtt = 3, _pFeeVerify = 7;
const int _pMerge = 6, _pChats = 21, _pClubs = 23, _pLive = 16, _pMyAtt = 28, _pTrainerPromo = 24;

class AdminHomeDashboardScreen extends StatefulWidget {
  const AdminHomeDashboardScreen({super.key});

  @override
  State<AdminHomeDashboardScreen> createState() => _AdminHomeDashboardScreenState();
}

class _AdminHomeDashboardScreenState extends State<AdminHomeDashboardScreen> {
  Map<String, dynamic> _d = {};
  bool _loading = true;
  String? _error;
  DateTime? _at;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = _d.isEmpty);
    try {
      final r = await http
          .get(Uri.parse('${ApiEndpoints.baseUrl}/admin/home?_t=${DateTime.now().millisecondsSinceEpoch}'),
              headers: ApiHeaders.auth())
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200) throw (d is Map ? d['message'] : null) ?? 'Could not load (${r.statusCode})';
      _d = Map<String, dynamic>.from(d);
      _error = null;
      _at = DateTime.now();
    } catch (e) {
      if (_d.isEmpty) _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic> _m(String k) => _d[k] is Map ? Map<String, dynamic>.from(_d[k]) : <String, dynamic>{};
  int _n(Map<String, dynamic> m, String k) => m[k] is num ? (m[k] as num).round() : int.tryParse('${m[k]}') ?? 0;
  void _go(int page) => AdminShellNavigation.selectModule(page);

  String get _name {
    try {
      final s = GetStorage();
      final u = s.read('user');
      final n = (u is Map ? u['name'] : null) ?? s.read('name') ?? '';
      return '$n'.trim().split(' ').first;
    } catch (_) {
      return '';
    }
  }

  String get _hello {
    final h = DateTime.now().hour;
    final w = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    return _name.isEmpty ? w : '$w, $_name';
  }

  String get _today {
    const d = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final n = DateTime.now();
    return '${d[n.weekday - 1]}, ${n.day} ${m[n.month - 1]} ${n.year}';
  }

  // =====================================================================
  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: AdminShellNavigation.shouldShowMenuButton(context)
            ? IconButton(icon: AdminMenuIcon(Icons.menu_rounded), onPressed: AdminShellNavigation.openDrawer)
            : null,
        titleSpacing: AdminShellNavigation.shouldShowMenuButton(context) ? 0 : 20,
        title: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF0B3F66), _blue]),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.space_dashboard_rounded, color: Colors.white, size: 19),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dashboard', style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 17, color: _text)),
            Text(
                _at == null
                    ? 'Today at a glance'
                    : 'Updated ${_at!.hour % 12 == 0 ? 12 : _at!.hour % 12}:${_at!.minute.toString().padLeft(2, '0')} ${_at!.hour < 12 ? 'AM' : 'PM'} • refreshes every minute',
                style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
          ]),
        ]),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded, color: _text)),
          const SizedBox(width: 6),
        ],
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1, color: _border)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _navy))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.cloud_off_rounded, size: 44, color: _secondary),
                    const SizedBox(height: 8),
                    Text(_error!, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: _secondary)),
                    if (_error!.contains('404'))
                      Text('Install the latest server update to see the dashboard.',
                          style: GoogleFonts.poppins(color: _secondary, fontSize: 12)),
                    TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('Try again')),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(w >= 700 ? 24 : 12, 16, w >= 700 ? 24 : 12, 40),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1320),
                          child: LayoutBuilder(builder: (context, c) {
                            final wide = c.maxWidth >= 1100;
                            final main = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              _welcome(),
                              const SizedBox(height: 14),
                              _grid(c.maxWidth - (wide ? 356 : 0)),
                            ]);
                            if (!wide) {
                              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                main,
                                const SizedBox(height: 14),
                                _todo(),
                              ]);
                            }
                            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: main),
                              const SizedBox(width: 16),
                              SizedBox(width: 340, child: _todo()),
                            ]);
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  // ───────── 👋 welcome + my attendance ─────────
  Widget _welcome() {
    final me = _d['me'] is Map ? Map<String, dynamic>.from(_d['me']) : null;
    final live = _m('live');
    final st = me?['status']?.toString();
    final markedAt = DateTime.tryParse('${me?['markedAt'] ?? ''}')?.toLocal();
    final time = markedAt == null
        ? ''
        : '${markedAt.hour % 12 == 0 ? 12 : markedAt.hour % 12}:${markedAt.minute.toString().padLeft(2, '0')} ${markedAt.hour < 12 ? 'AM' : 'PM'}';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF0B3F66), Color(0xFF1772A8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 14,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_hello, style: GoogleFonts.poppins(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            Text(_today, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12.5)),
            const SizedBox(height: 8),
            if (_n(live, 'classes') > 0)
              _glassTag(Icons.podcasts_rounded,
                  '${_n(live, 'classes')} class${_n(live, 'classes') == 1 ? '' : 'es'} live • ${_n(live, 'people')} inside${live['special'] == true ? ' • ⭐ Special class' : ''}'),
          ]),
          // 🗂 my attendance
          Material(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _go(_pMyAtt),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    st == null ? Icons.fingerprint_rounded : (st == 'Late' ? Icons.schedule_rounded : Icons.check_circle_rounded),
                    color: st == null ? Colors.white : (st == 'Late' ? const Color(0xFFFFD27A) : const Color(0xFF7CF0B5)),
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('My attendance', style: GoogleFonts.poppins(color: Colors.white70, fontSize: 11)),
                    Text(st == null ? 'Tap to mark' : '$st • $time',
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white70),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassTag(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF7CF0B5), shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Icon(i, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(t, style: GoogleFonts.poppins(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ]),
      );

  // ───────── 📊 cards grid ─────────
  Widget _grid(double width) {
    final s = _m('students'), a = _m('attendance'), t = _m('trainers'), live = _m('live');
    final ch = _m('chats'), cl = _m('clubs'), te = _m('tests'), team = _m('team');
    final cols = width >= 900 ? 4 : (width >= 560 ? 2 : 1);
    final cw = (width - (cols - 1) * 12) / cols;
    final tPresent = _n(t, 'present') + _n(t, 'late');

    final cards = <Widget>[
      _card(
        page: _pStudents,
        icon: Icons.people_alt_rounded,
        color: _navy,
        title: 'Students',
        value: '${_n(s, 'total')}',
        sub: '${_n(s, 'newToday')} new today',
        bars: [
          _Bar('Online', _n(s, 'online'), _teal),
          _Bar('Offline', _n(s, 'offline'), _amber),
        ],
      ),
      _card(
        page: _pAttendance,
        icon: Icons.fact_check_rounded,
        color: _green,
        title: 'Class attendance',
        value: '${_n(a, 'came')}',
        unit: a['percent'] == null ? null : '${a['percent']}%',
        sub: '${_n(a, 'late')} late • ${_n(a, 'inClassNow')} in class now',
        bars: [
          _Bar('Online', _n(a, 'online'), _teal),
          _Bar('Offline', _n(a, 'offline'), _amber),
        ],
      ),
      _card(
        page: _pTrainerAtt,
        icon: Icons.co_present_rounded,
        color: _blue,
        title: 'Trainers today',
        value: '$tPresent',
        unit: '/ ${_n(t, 'total')}',
        sub: t['holiday'] == true ? '🎉 Holiday' : '${_n(t, 'late')} late • ${_n(t, 'absent')} absent',
        progress: _n(t, 'total') == 0 ? null : tPresent / _n(t, 'total'),
        progressColor: _n(t, 'absent') > 0 ? _amber : _green,
      ),
      _card(
        page: _pLive,
        icon: Icons.headset_mic_rounded,
        color: _red,
        title: 'Live now',
        value: '${_n(live, 'classes')}',
        unit: _n(live, 'classes') == 1 ? 'class' : 'classes',
        sub: live['available'] == false ? 'Audio not set up' : '${_n(live, 'people')} people listening',
        pulse: _n(live, 'classes') > 0,
      ),
      _card(
        page: _pChats,
        icon: Icons.forum_rounded,
        color: _purple,
        title: 'Student chats',
        value: '${_n(ch, 'waiting')}',
        unit: 'waiting',
        sub: '${_n(ch, 'today')} chats active today',
        alert: _n(ch, 'waiting') > 0,
      ),
      _card(
        page: _pClubs,
        icon: Icons.record_voice_over_rounded,
        color: _pink,
        title: 'Speaking clubs',
        value: '${_n(cl, 'today')}',
        unit: 'joined',
        sub: '${_n(cl, 'now')} in a club right now',
      ),
      _card(
        page: _pTests,
        icon: Icons.quiz_rounded,
        color: _teal,
        title: 'Stage tests today',
        value: '${_n(te, 'today')}',
        unit: te['average'] == null ? 'done' : 'avg ${te['average']}%',
        sub: '${_n(te, 'passed')} passed • ${_n(te, 'trainerTestsWaiting')} trainer tests waiting',
        progress: _n(te, 'today') == 0 ? null : _n(te, 'passed') / _n(te, 'today'),
        progressColor: _green,
      ),
      _card(
        page: _pMyAtt,
        icon: Icons.badge_rounded,
        color: const Color(0xFF475569),
        title: 'Office team',
        value: '${_n(team, 'present') + _n(team, 'late')}',
        unit: '/ ${_n(team, 'total')}',
        sub: '${_n(team, 'late')} late today',
        progress: _n(team, 'total') == 0 ? null : (_n(team, 'present') + _n(team, 'late')) / _n(team, 'total'),
        progressColor: _blue,
      ),
    ];
    return Wrap(spacing: 12, runSpacing: 12, children: [for (final c in cards) SizedBox(width: cw, child: c)]);
  }

  Widget _card({
    required int page,
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    String? unit,
    required String sub,
    List<_Bar>? bars,
    double? progress,
    Color? progressColor,
    bool pulse = false,
    bool alert = false,
  }) {
    final barTotal = (bars ?? const <_Bar>[]).fold<int>(0, (n, b) => n + b.value);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _go(page),
        child: Container(
          height: 158,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: alert ? color.withValues(alpha: 0.5) : _border),
            boxShadow: [BoxShadow(color: _navy.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: _secondary)),
              ),
              if (pulse)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(6)),
                  child: Text('LIVE', style: GoogleFonts.poppins(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white)),
                )
              else
                const Icon(Icons.arrow_outward_rounded, size: 16, color: _border),
            ]),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(value, style: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.w800, color: _text, height: 1.1)),
              if (unit != null) ...[
                const SizedBox(width: 6),
                Text(unit, style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
              ],
            ]),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary)),
            const SizedBox(height: 10),
            if (bars != null && barTotal > 0)
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 7,
                    child: Row(children: [
                      for (final b in bars)
                        if (b.value > 0) Expanded(flex: b.value, child: Container(color: b.color)),
                    ]),
                  ),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  for (final b in bars) ...[
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: b.color, shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                    Text('${b.label} ${b.value}', style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
                    const SizedBox(width: 10),
                  ],
                ]),
              ])
            else if (progress != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress.clamp(0, 1).toDouble(),
                  minHeight: 7,
                  backgroundColor: const Color(0xFFE7EEF3),
                  valueColor: AlwaysStoppedAnimation(progressColor ?? color),
                ),
              )
            else
              const SizedBox(height: 7),
          ]),
        ),
      ),
    );
  }

  // ───────── 🔴 needs you ─────────
  Widget _todo() {
    final t = _m('todo');
    final items = <(IconData, String, int, Color, int)>[
      (Icons.verified_rounded, 'Fee screenshots to check', _n(t, 'feeVerification'), _green, _pFeeVerify),
      (Icons.forum_rounded, 'Chats waiting for the manager', _n(t, 'chats'), _purple, _pChats),
      (Icons.lock_open_rounded, 'New students without stage access', _n(t, 'needsAccess'), _navy, _pStudents),
      (Icons.rate_review_rounded, 'Trainer tests to approve', _n(t, 'trainerTests'), _teal, _pTests),
      (Icons.trending_up_rounded, 'Trainer promotion requests', _n(t, 'promotions'), _amber, _pTrainerPromo),
      (Icons.merge_type_rounded, 'Merges active right now', _n(t, 'merges'), _blue, _pMerge),
    ];
    final open = items.where((i) => i.$3 > 0).length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.notifications_active_rounded, color: _red, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('Needs you', style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w800, color: _text))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: (open > 0 ? _red : _green).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
            child: Text(open > 0 ? '$open open' : 'All clear',
                style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: open > 0 ? _red : _green)),
          ),
        ]),
        const SizedBox(height: 10),
        for (final i in items)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _go(i.$5),
            child: Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: i.$3 > 0 ? i.$4.withValues(alpha: 0.06) : const Color(0xFFF7FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(i.$1, size: 18, color: i.$3 > 0 ? i.$4 : _border),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(i.$2,
                      style: GoogleFonts.poppins(
                          fontSize: 12.5, fontWeight: i.$3 > 0 ? FontWeight.w600 : FontWeight.w400, color: i.$3 > 0 ? _text : _secondary)),
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 28),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: i.$3 > 0 ? i.$4 : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                  child: Text(i.$3 > 0 ? '${i.$3}' : '✓',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w800, color: i.$3 > 0 ? Colors.white : _green)),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Bar {
  final String label;
  final int value;
  final Color color;
  const _Bar(this.label, this.value, this.color);
}