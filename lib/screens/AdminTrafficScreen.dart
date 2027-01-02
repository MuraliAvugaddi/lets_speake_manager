// =========================================================================
// 🚦 TRAFFIC — owner / manager: how busy is the app right now?
//
//   tiles    Online now (students • trainers • staff) • In live classes •
//            Requests per second • Server (CPU load, memory)
//   chart    requests per second, last ~5 minutes (one point every 15 s)
//   table    busiest API calls: count • average time • slowest • errors
//            (this counting window, or the last full 5-minute window)
//
//   Uses: GET /api/admin/traffic  (refreshes every 15 s while the screen is open)
//   Requests are counted per backend worker; Linux shares requests evenly between
//   workers, so the screen shows this worker × number of workers (≈ whole server).
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart'; // AdminMenuIcon
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';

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

class AdminTrafficScreen extends StatefulWidget {
  final bool embedded;
  const AdminTrafficScreen({super.key, this.embedded = false});

  @override
  State<AdminTrafficScreen> createState() => _AdminTrafficScreenState();
}

class _AdminTrafficScreenState extends State<AdminTrafficScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _loading = true;
  bool _showLast = false; // false = counting now • true = last full window
  final List<double> _history = []; // requests / second, newest last
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) setState(() => _loading = true);
    try {
      final r = await http
          .get(Uri.parse('${ApiEndpoints.baseUrl}/admin/traffic'), headers: ApiHeaders.auth())
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 404) throw 'The Traffic screen needs the latest server update.';
      if (r.statusCode != 200) throw 'Could not load (${r.statusCode})';
      final d = Map<String, dynamic>.from(jsonDecode(r.body));
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
        _loading = false;
        _history.add(_perSecWhole(d));
        if (_history.length > 20) _history.removeAt(0);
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

  int _n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  double _f(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  int get _workers => _n(_m(_d?['server'])['workers']).clamp(1, 64);

  /// this worker's requests / second × workers ≈ the whole server
  double _perSecWhole(Map<String, dynamic> d) {
    final req = _m(d['requests']);
    final now = _m(req['now']);
    final w = _n(_m(d['server'])['workers']).clamp(1, 64);
    return _f(now['perSec']) * w;
  }

  String _num(num v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}k' : '${v.round()}';

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
        child: child,
      );

  Widget _chip(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
        child: Text(t, style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: c)),
      );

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
          Text('Traffic', style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 17, color: _text)),
          Text('Who is online • how busy the server is • updates every 15 s',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
        ]),
        actions: [IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1, color: _border)),
      ),
      body: _loading && _d == null
          ? const Center(child: CircularProgressIndicator(color: _navy))
          : ListView(
              padding: EdgeInsets.fromLTRB(wide ? 22 : 14, 16, wide ? 22 : 14, 40),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _card(
                            child: Row(children: [
                              const Icon(Icons.cloud_off_rounded, color: _red),
                              const SizedBox(width: 10),
                              Expanded(child: Text(_error!, style: GoogleFonts.poppins(fontSize: 12.5, color: _text))),
                              TextButton(onPressed: _load, child: const Text('Try again')),
                            ]),
                          ),
                        ),
                      if (_d != null) ...[
                        _tiles(wide),
                        const SizedBox(height: 14),
                        _chart(),
                        const SizedBox(height: 14),
                        _queueCard(),
                        _routes(wide),
                      ],
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _tiles(bool wide) {
    final on = _m(_d!['online']);
    final cls = _m(_d!['classes']);
    final srv = _m(_d!['server']);
    final perSec = _perSecWhole(_d!);
    final load = _f(srv['load1']);
    final cores = _n(srv['cores']).clamp(1, 256);
    final loadPct = (load / cores * 100).round();
    final usedMem = _n(srv['totalMemMB']) - _n(srv['freeMemMB']);
    final memPct = _n(srv['totalMemMB']) == 0 ? 0 : (usedMem * 100 / _n(srv['totalMemMB'])).round();
    Color level(int pct) => pct >= 85 ? _red : (pct >= 60 ? _amber : _green);

    Widget tile(IconData icon, String value, String label, String sub, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: c, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(value, style: GoogleFonts.poppins(fontSize: 21, fontWeight: FontWeight.w800, color: _text, height: 1.1)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: _text)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
                ]),
              ),
            ]),
          ),
        );

    final tiles = [
      tile(
        Icons.people_alt_rounded,
        _d!['online'] == null ? '—' : _num(_n(on['total'])),
        'Online now',
        _d!['online'] == null ? 'not available' : '${on['students']} students • ${on['trainers']} trainers • ${on['staff']} staff',
        _navy,
      ),
      tile(
        Icons.headphones_rounded,
        _d!['classes'] == null ? '—' : _num(_n(cls['inside'])),
        'In live classes',
        _d!['classes'] == null ? 'audio server not reachable' : '${cls['rooms']} rooms running',
        _teal,
      ),
      tile(Icons.speed_rounded, perSec.toStringAsFixed(perSec < 10 ? 1 : 0), 'Requests / second',
          '$_workers worker${_workers == 1 ? '' : 's'} • up ${_n(srv['uptimeMin'])} min', _purple),
      tile(Icons.memory_rounded, '$loadPct%', 'Server CPU', 'memory $memPct% used • $cores cores', level(loadPct)),
    ];
    return wide
        ? Row(children: [for (var i = 0; i < 4; i++) ...[if (i > 0) const SizedBox(width: 10), tiles[i]]])
        : Column(children: [
            Row(children: [tiles[0], const SizedBox(width: 8), tiles[1]]),
            const SizedBox(height: 8),
            Row(children: [tiles[2], const SizedBox(width: 8), tiles[3]]),
          ]);
  }

  /// small bar chart: requests / second, one bar every 15 s
  Widget _chart() {
    final maxV = _history.fold<double>(1, (m, v) => v > m ? v : m);
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.show_chart_rounded, color: _navy, size: 20),
          const SizedBox(width: 8),
          Text('Requests per second', style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w800, color: _text)),
          const Spacer(),
          Text('last ${(_history.length * 15 / 60).toStringAsFixed(1)} min',
              style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: _history.isEmpty
              ? Center(child: Text('Collecting…', style: GoogleFonts.poppins(fontSize: 12, color: _secondary)))
              : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final v in _history)
                    Expanded(
                      child: Tooltip(
                        message: '${v.toStringAsFixed(1)} req/s',
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          height: (v / maxV * 100).clamp(3, 100).toDouble(),
                          decoration: BoxDecoration(
                            color: _purple.withValues(alpha: v == _history.last ? 0.9 : 0.45),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                ]),
        ),
        const SizedBox(height: 6),
        Text('Keep this screen open during a busy class time to watch the load.',
            style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
      ]),
    );
  }

  /// 📬 background jobs (message queue): waiting • running • failed
  Widget _queueCard() {
    if (_d?['queue'] is! Map) return const SizedBox.shrink();
    final q = _m(_d!['queue']);
    final failed = ((q['lastFailed'] as List?) ?? const []).whereType<Map>().toList();
    Widget box(String v, String l, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(v, style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w800, color: c)),
              Text(l, style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.outbox_rounded, color: _navy, size: 20),
            const SizedBox(width: 8),
            Text('Background jobs', style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w800, color: _text)),
            const SizedBox(width: 8),
            Flexible(
              child: Text('notifications are sent here, retried if they fail',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            box('${_n(q['pending'])}', 'Waiting', _n(q['pending']) > 100 ? _amber : _navy),
            const SizedBox(width: 8),
            box('${_n(q['running'])}', 'Running', _teal),
            const SizedBox(width: 8),
            box('${_n(q['done'])}', 'Done (3 days)', _green),
            const SizedBox(width: 8),
            box('${_n(q['failed'])}', 'Failed', _n(q['failed']) > 0 ? _red : _secondary),
          ]),
          for (final f in failed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('• ${f['type']}: ${f['lastError']}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 11, color: _red)),
            ),
        ]),
      ),
    );
  }

  /// busiest API calls
  Widget _routes(bool wide) {
    final req = _m(_d!['requests']);
    final win = _m(_showLast ? req['last'] : req['now']);
    final rows = ((win['rows'] as List?) ?? const []).whereType<Map>().toList();
    final mins = (_n(win['seconds']) / 60).toStringAsFixed(1);
    Widget seg(bool last, String label) {
      final on = _showLast == last;
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _showLast = last),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: on ? _navy : Colors.transparent, borderRadius: BorderRadius.circular(9)),
          child: Text(label, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: on ? Colors.white : _text)),
        ),
      );
    }

    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          spacing: 8,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.dns_rounded, color: _navy, size: 20),
              const SizedBox(width: 8),
              Text('Busiest API calls', style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w800, color: _text)),
            ]),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(11), border: Border.all(color: _border)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                seg(false, 'Now'),
                seg(true, 'Last ${_n(req['everyMin']) == 0 ? 5 : _n(req['everyMin'])} min'),
              ]),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          win.isEmpty
              ? 'No full window yet — check again in a few minutes.'
              : 'One worker • ${_n(win['total'])} requests in $mins min • sorted by total server time',
          style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          Text('Nothing counted yet.', style: GoogleFonts.poppins(fontSize: 12, color: _secondary))
        else ...[
          if (wide)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(children: [
                Expanded(flex: 5, child: _head('API call')),
                Expanded(flex: 1, child: _head('Count', right: true)),
                Expanded(flex: 1, child: _head('Avg', right: true)),
                Expanded(flex: 1, child: _head('Slowest', right: true)),
                Expanded(flex: 1, child: _head('Errors', right: true)),
              ]),
            ),
          for (final r in rows)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(10)),
              child: wide
                  ? Row(children: [
                      Expanded(flex: 5, child: _routeName('${r['route']}')),
                      Expanded(flex: 1, child: _cell('${r['count']}')),
                      Expanded(flex: 1, child: _cell('${r['avgMs']} ms', c: _speed(_n(r['avgMs'])))),
                      Expanded(flex: 1, child: _cell('${r['maxMs']} ms', c: _speed(_n(r['maxMs']) ~/ 3))),
                      Expanded(flex: 1, child: _cell('${r['errors']}', c: _n(r['errors']) > 0 ? _red : _secondary)),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _routeName('${r['route']}'),
                      const SizedBox(height: 4),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        _chip('${r['count']}×', _navy),
                        _chip('avg ${r['avgMs']} ms', _speed(_n(r['avgMs']))),
                        _chip('max ${r['maxMs']} ms', _speed(_n(r['maxMs']) ~/ 3)),
                        if (_n(r['errors']) > 0) _chip('${r['errors']} errors', _red),
                      ]),
                    ]),
            ),
          const SizedBox(height: 4),
          Wrap(spacing: 14, children: [
            _legend('fast (< 200 ms)', _green),
            _legend('slow (200–800 ms)', _amber),
            _legend('very slow (> 800 ms)', _red),
          ]),
        ],
      ]),
    );
  }

  Color _speed(int ms) => ms > 800 ? _red : (ms > 200 ? _amber : _green);

  Widget _head(String t, {bool right = false}) => Text(t.toUpperCase(),
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w700, color: _secondary, letterSpacing: .5));

  Widget _cell(String t, {Color c = _text}) =>
      Text(t, textAlign: TextAlign.right, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: c));

  Widget _routeName(String route) {
    final parts = route.split(' ');
    final method = parts.isNotEmpty ? parts.first : '';
    final path = parts.length > 1 ? parts.sublist(1).join(' ') : route;
    final c = method == 'GET' ? _teal : (method == 'DELETE' ? _red : _purple);
    return Row(children: [
      Container(
        width: 52,
        padding: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
        child: Text(method, textAlign: TextAlign.center, style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w800, color: c)),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(path,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 12, color: _text, fontWeight: FontWeight.w600)),
      ),
    ]);
  }

  Widget _legend(String l, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(l, style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
      ]);
}
