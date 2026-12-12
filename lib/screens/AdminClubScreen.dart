import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/screens/club_access_sheet.dart';
import 'package:url_launcher/url_launcher.dart'; // 📞 call a student
import 'package:lets_speake_manager/Api/stream_names.dart'; // 🧩 A → Stream E1

/// 🗣 SPEAKING CLUBS — English Club Stage 1–5 + Hindi Club Stage 1–5.
///  • Only students GIVEN ACCESS (by a trainer / admin) see a club.
///    Give access from Students → open a student → "Club access".
///  • Top: every club for the chosen day — trainer, LIVE now, students, minutes.
///  • Tap a club → that club's attendance (name, phone, online / offline +
///    section, first join, minutes).
class AdminClubScreen extends StatefulWidget {
  const AdminClubScreen({super.key});

  @override
  State<AdminClubScreen> createState() => _AdminClubScreenState();
}

class _AdminClubScreenState extends State<AdminClubScreen> {
  static const Color navy = Color(0xFF155A88);
  static const Color deepNavy = Color(0xFF0E466D);
  static const Color green = Color(0xFF12B76A);
  static const Color hindi = Color(0xFFE07A1F);
  static const Color background = Color(0xFFF2F7FA);
  static const Color border = Color(0xFFD7E7F0);
  static const Color textColor = Color(0xFF173A52);
  static const Color muted = Color(0xFF678196);
  static const Color warning = Color(0xFFD97706);

  DateTime _date = DateTime.now();
  String _language = 'English';
  String? _stage; // null = overview only

  bool _loading = false;
  String _hours = '';
  List<Map<String, dynamic>> _clubs = [];

  bool _rowsLoading = false;
  List<Map<String, dynamic>> _rows = [];
  int _tabIdx =
      0; // club detail: 0 Members | 1 Attendance | 2 History (why removed)
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _history = [];
  int _totalMinutes = 0;

  Timer? _poll;

  String get _dateKey => DateFormat('dd-MM-yyyy').format(_date);
  bool get _isToday => DateUtils.isSameDay(_date, DateTime.now());

  @override
  void initState() {
    super.initState();
    _loadOverview();
    // today: refresh every 30 s so LIVE / "in club now" stay fresh
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_isToday || !mounted) return;
      _loadOverview(silent: true);
      if (_stage != null) _loadRows(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _loadOverview({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final res = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}/clubs/overview?date=$_dateKey'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        setState(() {
          _hours = '${data['hours'] ?? ''}';
          _clubs = (data['clubs'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      } else if (!silent) {
        _toast('Could not load clubs (${res.statusCode}).');
      }
    } catch (_) {
      if (mounted && !silent) _toast('Unable to connect to the server.');
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _loadRows({bool silent = false}) async {
    final stage = _stage;
    if (stage == null) return;
    if (!silent) setState(() => _rowsLoading = true);
    _loadMembers();
    try {
      final res = await http
          .get(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/clubs/attendance?date=$_dateKey'
              '&language=${Uri.encodeQueryComponent(_language)}&stage=$stage',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        setState(() {
          _rows = (data['rows'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          _totalMinutes = int.tryParse('${data['totalMinutes'] ?? 0}') ?? 0;
        });
      } else if (!silent) {
        _toast('Could not load attendance (${res.statusCode}).');
      }
    } catch (_) {
      if (mounted && !silent) _toast('Unable to connect to the server.');
    } finally {
      if (mounted && !silent) setState(() => _rowsLoading = false);
    }
  }

  /// students who have access to the open club (+ history: given / moved / removed + why)
  Future<void> _loadMembers() async {
    final stage = _stage;
    if (stage == null) return;
    _loadHistory(stage);
    try {
      final res = await http
          .get(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/clubs/access?language=${Uri.encodeQueryComponent(_language)}&stage=$stage',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted || res.statusCode != 200 || stage != _stage) return;
      final data = jsonDecode(res.body);
      setState(() {
        _members = (data['rows'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (_) {}
  }

  Future<void> _loadHistory(String stage) async {
    try {
      final res = await http
          .get(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/clubs/history?language=${Uri.encodeQueryComponent(_language)}&stage=$stage',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted || res.statusCode != 200 || stage != _stage) return;
      final data = jsonDecode(res.body);
      setState(() {
        _history = (data['rows'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (_) {}
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// 📞 Open the phone dialer with this number
  Future<void> _call(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.replaceAll('+', '').length < 10) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: digits));
    if (!ok && mounted) _toast('Could not call. Please dial $phone manually.');
  }

  /// Green phone button (hidden when there is no number)
  Widget _callButton(dynamic phoneRaw) {
    final phone = '${phoneRaw ?? ''}';
    if (phone.replaceAll(RegExp(r'[^0-9]'), '').length < 10)
      return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Call $phone',
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.call_rounded, color: green, size: 19),
      onPressed: () => _call(phone),
    );
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime.now(),
    );
    if (d == null) return;
    setState(() => _date = d);
    await _loadOverview();
    if (_stage != null) await _loadRows();
  }

  Color get _langColor => _language == 'Hindi' ? hindi : navy;

  @override
  Widget build(BuildContext context) {
    final clubs = _clubs.where((c) => c['language'] == _language).toList();
    final live = _clubs.where((c) => c['live'] == true).length;
    final students = _clubs.fold<int>(
      0,
      (a, c) => a + (int.tryParse('${c['studentsToday'] ?? 0}') ?? 0),
    );

    return Container(
      color: background,
      child: RefreshIndicator(
        onRefresh: () async {
          await _loadOverview();
          if (_stage != null) await _loadRows();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          children: [
            _hero(live, students),
            const SizedBox(height: 14),
            _filters(),
            const SizedBox(height: 14),
            if (_loading && _clubs.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(color: navy)),
              )
            else
              LayoutBuilder(
                builder: (ctx, c) {
                  final cols = c.maxWidth >= 900
                      ? 4
                      : (c.maxWidth >= 560 ? 3 : 2);
                  final w = (c.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: clubs
                        .map(
                          (club) => SizedBox(width: w, child: _clubTile(club)),
                        )
                        .toList(),
                  );
                },
              ),
            if (_stage != null) ...[const SizedBox(height: 18), _attendance()],
          ],
        ),
      ),
    );
  }

  Widget _hero(int live, int students) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [deepNavy, navy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.15),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(Icons.forum_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Speaking Clubs',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '10 clubs • only students given access can see & join'
                  '${_hours.isNotEmpty ? '\nClub hours: $_hours' : ''}',
                  style: GoogleFonts.poppins(
                    color: Colors.white.withOpacity(.78),
                    fontSize: 10.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _heroStat('$live', 'live now'),
              const SizedBox(height: 6),
              _heroStat('$students', _isToday ? 'students today' : 'students'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStat(String v, String l) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(
        v,
        style: GoogleFonts.poppins(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      Text(
        l,
        style: GoogleFonts.poppins(
          color: Colors.white.withOpacity(.7),
          fontSize: 9,
        ),
      ),
    ],
  );

  Widget _filters() {
    return Row(
      children: [
        ...['English', 'Hindi'].map((l) {
          final sel = l == _language;
          final color = l == 'Hindi' ? hindi : navy;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(l),
              selected: sel,
              showCheckmark: false,
              selectedColor: color,
              backgroundColor: Colors.white,
              side: BorderSide(color: sel ? color : border),
              labelStyle: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: sel ? Colors.white : textColor,
              ),
              onSelected: (_) => setState(() {
                _language = l;
                _stage = null;
                _rows = [];
                _members = [];
                _history = [];
              }),
            ),
          );
        }),
        const Spacer(),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today_rounded, size: 16),
          label: Text(
            _isToday ? 'Today' : DateFormat('d MMM yyyy').format(_date),
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: navy,
            side: const BorderSide(color: border),
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _clubTile(Map<String, dynamic> c) {
    final stage = '${c['stage']}';
    final sel = stage == _stage;
    final live = c['live'] == true;
    final trainer = '${c['trainer'] ?? ''}';
    final students = int.tryParse('${c['studentsToday'] ?? 0}') ?? 0;
    final now = int.tryParse('${c['inRoomNow'] ?? 0}') ?? 0;
    final minutes = int.tryParse('${c['minutes'] ?? 0}') ?? 0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          setState(() {
            _stage = sel ? null : stage;
            _rows = [];
            _members = [];
            _history = [];
          });
          if (!sel) _loadRows();
        },
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: sel ? _langColor : (live ? green.withOpacity(.6) : border),
              width: sel ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Stage ${stage.replaceAll('stage', '')}',
                      style: GoogleFonts.poppins(
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: live ? green : muted.withOpacity(.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      live ? '● LIVE' : 'Closed',
                      style: GoogleFonts.poppins(
                        color: live ? Colors.white : muted,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                trainer.isEmpty ? 'No club trainer yet' : trainer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: trainer.isEmpty ? warning : muted,
                  fontSize: 10.5,
                  fontWeight: trainer.isEmpty
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _mini(Icons.how_to_reg_rounded, '${c['members'] ?? 0}'),
                  const SizedBox(width: 8),
                  _mini(Icons.people_alt_rounded, '$students'),
                  if (_isToday && live) ...[
                    const SizedBox(width: 8),
                    _mini(Icons.headset_mic_rounded, '$now now', color: green),
                  ],
                  const Spacer(),
                  _mini(Icons.timer_outlined, '${minutes}m'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mini(IconData i, String t, {Color color = navy}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(i, size: 13, color: color),
      const SizedBox(width: 3),
      Text(
        t,
        style: GoogleFonts.poppins(
          color: textColor,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );

  String _time(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}');
    if (d == null) return '-';
    return DateFormat('h:mm a').format(d.toLocal());
  }

  Widget _attendance() {
    final stageNo = (_stage ?? '').replaceAll('stage', '');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.forum_rounded, color: _langColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$_language Club • Stage $stageNo',
                  style: GoogleFonts.poppins(
                    color: textColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _tab(
                'Members • ${_members.length}',
                _tabIdx == 0,
                () => setState(() => _tabIdx = 0),
              ),
              const SizedBox(width: 8),
              _tab(
                'Attendance • ${_rows.length}',
                _tabIdx == 1,
                () => setState(() => _tabIdx = 1),
              ),
              const SizedBox(width: 8),
              _tab('History', _tabIdx == 2, () => setState(() => _tabIdx = 2)),
            ],
          ),
          const SizedBox(height: 12),
          if (_tabIdx == 0)
            ..._memberList()
          else if (_tabIdx == 1)
            ..._attendanceList()
          else
            ..._historyList(),
        ],
      ),
    );
  }

  Widget _tab(String label, bool sel, VoidCallback onTap) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? _langColor : background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            color: sel ? Colors.white : textColor,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );

  List<Widget> _memberList() {
    if (_members.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text(
            'No student has access to this club yet.\nGive access from Students → open a student → Club access, '
            'or the student\'s trainer can give it from the trainer app.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: muted,
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
        ),
      ];
    }
    return _members.map((m) {
      final name = '${m['name'] ?? 'Student'}';
      final by = '${m['grantedBy'] ?? ''}';
      final role = '${m['grantedByRole'] ?? ''}';
      final note = '${m['note'] ?? ''}';
      final at = DateTime.tryParse('${m['grantedAt'] ?? ''}');
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: _langColor.withOpacity(.12),
              child: Text(
                name.trim().isEmpty ? 'S' : name.trim()[0].toUpperCase(),
                style: GoogleFonts.poppins(
                  color: _langColor,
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
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: textColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${m['phone'] ?? ''}${(m['phone'] ?? '').toString().isNotEmpty ? ' • ' : ''}'
                    '${_classText(m)}\n'
                    'by ${by.isEmpty ? '-' : by}${role == 'teacher' ? ' (trainer)' : ''}'
                    '${at != null ? ' • ${DateFormat('d MMM').format(at.toLocal())}' : ''}'
                    '${note.isNotEmpty ? '\n"$note"' : ''}',
                    maxLines: 4,
                    style: GoogleFonts.poppins(
                      color: muted,
                      fontSize: 10,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            _callButton(m['phone']), // 📞 tap → phone dialer
            IconButton(
              tooltip: 'Change / remove',
              icon: Icon(Icons.edit_rounded, color: _langColor, size: 19),
              onPressed: () async {
                final changed = await showClubAccessSheet(
                  context,
                  userId: '${m['userId']}',
                  name: name,
                  languages: [_language],
                );
                if (changed) {
                  _loadMembers();
                  _loadOverview(silent: true);
                }
              },
            ),
          ],
        ),
      );
    }).toList();
  }

  /// "Class Stage 3 • Online Sec A"
  String _classText(Map<String, dynamic> m) {
    final st = '${m['classStage'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
    final offline = '${m['mode']}' == 'offline';
    final sec = '${m['section'] ?? ''}';
    return '${st.isEmpty ? '' : 'Class Stage $st • '}${offline ? 'Offline' : (sec.isEmpty ? 'Online' : 'Online ${StreamNames.of(sec)}')}';
  }

  /// 📜 who was added / moved / removed — and WHY (the club trainer must write a reason)
  List<Widget> _historyList() {
    if (_history.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: Text(
              'No changes in this club yet.',
              style: GoogleFonts.poppins(color: muted, fontSize: 12),
            ),
          ),
        ),
      ];
    }
    return _history.map((h) {
      final action = '${h['action']}';
      final color = action == 'removed'
          ? const Color(0xFFE45757)
          : (action == 'moved' ? warning : green);
      final from = '${h['fromStage'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
      final to = '${h['stage'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
      final what = action == 'removed'
          ? 'Removed'
          : action == 'moved'
          ? 'Moved Club $from → Club $to'
          : 'Added';
      final reason = '${h['reason'] ?? ''}';
      final at = DateTime.tryParse('${h['at'] ?? ''}');
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withOpacity(.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                what,
                style: GoogleFonts.poppins(
                  color: color,
                  fontSize: 9.5,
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
                    '${h['name'] ?? 'Student'}',
                    style: GoogleFonts.poppins(
                      color: textColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (reason.isNotEmpty)
                    Text(
                      'Why: $reason',
                      style: GoogleFonts.poppins(
                        color: textColor,
                        fontSize: 10.5,
                        height: 1.35,
                      ),
                    ),
                  Text(
                    'by ${h['by'] ?? '-'}${'${h['byRole'] ?? ''}'.isNotEmpty ? ' (${h['byRole']})' : ''}'
                    '${at != null ? ' • ${DateFormat('d MMM, h:mm a').format(at.toLocal())}' : ''}',
                    style: GoogleFonts.poppins(color: muted, fontSize: 9.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _attendanceList() {
    if (_rowsLoading && _rows.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator(color: navy)),
        ),
      ];
    }
    if (_rows.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: Text(
              'No student joined this club on this day.',
              style: GoogleFonts.poppins(color: muted, fontSize: 12),
            ),
          ),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          '${_rows.length} students • ${_totalMinutes} min in total',
          style: GoogleFonts.poppins(
            color: muted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      ..._rows.map(_row),
    ];
  }

  Widget _row(Map<String, dynamic> r) {
    final offline = '${r['mode'] ?? ''}'.toLowerCase() == 'offline';
    final section = '${r['section'] ?? ''}';
    final where = offline
        ? 'Offline'
        : (section.isEmpty || section.toLowerCase() == 'none'
              ? 'Online'
              : 'Online • ${StreamNames.of(section)}');
    final now = r['inClubNow'] == true;
    final name = '${r['name'] ?? 'Student'}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: _langColor.withOpacity(.12),
            child: Text(
              name.trim().isEmpty ? 'S' : name.trim()[0].toUpperCase(),
              style: GoogleFonts.poppins(
                color: _langColor,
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
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${r['phone'] ?? ''}${(r['phone'] ?? '').toString().isNotEmpty ? ' • ' : ''}$where • joined ${_time(r['firstJoinAt'])}'
                  '${(int.tryParse('${r['joinCount'] ?? 0}') ?? 0) > 1 ? ' • ${r['joinCount']}×' : ''}',
                  maxLines: 2,
                  style: GoogleFonts.poppins(color: muted, fontSize: 10),
                ),
              ],
            ),
          ),
          _callButton(r['phone']), // 📞 tap → phone dialer
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${r['minutes'] ?? 0} min',
                style: GoogleFonts.poppins(
                  color: textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (now)
                Text(
                  '● in club',
                  style: GoogleFonts.poppins(
                    color: green,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else
                Text(
                  'left ${_time(r['lastLeaveAt'])}',
                  style: GoogleFonts.poppins(color: muted, fontSize: 9.5),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
