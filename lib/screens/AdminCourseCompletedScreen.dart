// =========================================================================
// 🎓 COURSE COMPLETED — students who finished English / Hindi
//   • finished Stage 7 (promoted out of it) or marked in Student Control
//   • they keep EVERY stage's study material, no live class / attendance
//   • shows when they finished, how long it took, attendance, fees,
//     and what they do in the other course
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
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
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _day(dynamic iso) {
  final d = DateTime.tryParse((iso ?? '').toString())?.toLocal();
  return d == null ? '—' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

class AdminCourseCompletedScreen extends StatefulWidget {
  final bool embedded;
  const AdminCourseCompletedScreen({super.key, this.embedded = false});

  @override
  State<AdminCourseCompletedScreen> createState() => _AdminCourseCompletedScreenState();
}

class _AdminCourseCompletedScreenState extends State<AdminCourseCompletedScreen> {
  String _language = 'English';
  String _q = '';
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _rows = [];

  // 🔄 auto-refresh: a student finished / changed → list updates by itself
  Timer? _poll;
  void Function()? _stopLive;

  @override
  void initState() {
    super.initState();
    _load();
    _stopLive = AdminLive.on(['student_update', 'promotion_request'], () => _load(silent: true),
        debounce: const Duration(seconds: 1));
    _poll = Timer.periodic(const Duration(seconds: 45), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _stopLive?.call();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final uri = Uri.parse(
          '${ApiEndpoints.baseUrl}/admin/course-completed?language=$_language&q=${Uri.encodeQueryComponent(_q)}');
      final r = await http.get(uri, headers: ApiHeaders.auth()).timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200) throw (d is Map ? d['message'] : null) ?? 'Could not load';
      _summary = Map<String, dynamic>.from(d['summary'] ?? {});
      _rows = List<Map<String, dynamic>>.from((d['students'] ?? []).map((s) => Map<String, dynamic>.from(s)));
      _error = null;
    } catch (e) {
      if (!silent) _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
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
        leading: widget.embedded && AdminShellNavigation.shouldShowMenuButton(context)
            ? IconButton(icon: AdminMenuIcon(Icons.menu_rounded), onPressed: AdminShellNavigation.openDrawer)
            : null,
        titleSpacing: widget.embedded && !AdminShellNavigation.shouldShowMenuButton(context) ? 20.0 : null,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Course Completed 🎓', style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 17, color: _text)),
          Text('All stages material open • no classes',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary)),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(children: [
              Container(width: 8, height: 8, decoration: const BoxDecoration(color: _green, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('Live', style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary, fontWeight: FontWeight.w600)),
            ]),
          ),
        ],
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1, color: _border)),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(wide ? 22 : 12, 14, wide ? 22 : 12, 40),
          children: [
            Row(children: [
              for (final l in ['English', 'Hindi']) ...[
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      if (_language == l) return;
                      setState(() => _language = l);
                      _load();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _language == l ? _navy : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _language == l ? _navy : _border),
                      ),
                      child: Column(children: [
                        Text('${_summary[l] ?? 0}',
                            style: GoogleFonts.poppins(
                                fontSize: 20, fontWeight: FontWeight.w800, color: _language == l ? Colors.white : _text)),
                        Text('$l completed',
                            style: GoogleFonts.poppins(
                                fontSize: 11.5, color: _language == l ? Colors.white70 : _secondary)),
                      ]),
                    ),
                  ),
                ),
                if (l == 'English') const SizedBox(width: 10),
              ],
            ]),
            const SizedBox(height: 10),
            TextField(
              onSubmitted: (v) {
                _q = v.trim();
                _load();
              },
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Search name or phone',
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _border)),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Text(_error!, style: GoogleFonts.poppins(color: _red))
            else if (_rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 50),
                child: Text('No student has completed $_language yet.',
                    textAlign: TextAlign.center, style: GoogleFonts.poppins(color: _secondary)),
              )
            else
              for (final s in _rows) _card(s),
          ],
        ),
      ),
    );
  }

  Widget _pill(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: GoogleFonts.poppins(fontSize: 10.5, fontWeight: FontWeight.w700, color: c)),
      );

  Widget _card(Map<String, dynamic> s) {
    final att = Map<String, dynamic>.from(s['attendance'] ?? {});
    final other = Map<String, dynamic>.from(s['otherCourse'] ?? {});
    final cur = List.from(other['current'] ?? []);
    final months = (s['monthsPending'] ?? 0) as num;
    final phone = (s['phone'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CircleAvatar(backgroundColor: Color(0xFFE7F6EF), child: Text('🎓')),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s['name'].toString(), style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: _text)),
            Text(
              s['completedAt'] == null
                  ? 'Completed (date not saved — finished before this update)'
                  : 'Completed ${_day(s['completedAt'])}${s['daysTaken'] != null ? '  •  ${s['daysTaken']} days' : ''}',
              style: GoogleFonts.poppins(fontSize: 11.5, color: _green, fontWeight: FontWeight.w600),
            ),
            Text('Joined ${_day(s['joinedAt'])}  •  ${s['mode'] ?? ''}',
                style: GoogleFonts.poppins(fontSize: 11, color: _secondary)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              _pill('Attendance ${att['percent'] ?? 0}% (${att['came'] ?? 0}/${att['total'] ?? 0})',
                  (att['percent'] ?? 0) >= 75 ? _green : _amber),
              _pill(s['feeStatus'] == 'paid' ? 'Fee paid' : '$months month(s) fee pending',
                  s['feeStatus'] == 'paid' ? _green : _red),
              if (other['completed'] == true)
                _pill('${other['language']} also completed 🎓', _green)
              else if (cur.isNotEmpty)
                _pill('Now in ${other['language']} ${cur.map((x) => x.toString().replaceAll('stage', 'Stage ')).join(', ')}', _navy),
            ]),
          ]),
        ),
        if (phone.isNotEmpty)
          IconButton(
            tooltip: 'Call',
            onPressed: () {
              final d = phone.replaceAll(RegExp(r'\D'), '');
              launchUrl(Uri.parse('tel:+91${d.length > 10 ? d.substring(d.length - 10) : d}'),
                  mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.call_rounded, color: _green),
          ),
      ]),
    );
  }
}
