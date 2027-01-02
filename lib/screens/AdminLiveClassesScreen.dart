// =========================================================================
// 👀 WATCH LIVE CLASSES — admin / principal joins any running class quietly
//
//   AdminLiveClassesScreen → every class running now (English sections,
//                            Hindi stages, offline, special class) + student count
//   _ObserveClassScreen    → listen only: hear the trainer & students,
//                            see who is in the class and who is speaking.
//                            Hidden from trainer and students, no attendance,
//                            no extra account needed.
//                            🎙 "Speak" → trainer & students HEAR you, but your
//                            name / profile is still not shown to them.
// =========================================================================
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:get_storage/get_storage.dart';
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/stream_names.dart'; // 🧩 A → Stream E1
import 'package:lets_speake_manager/Api/admin_live.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:lets_speake_manager/rtc/live_room.dart';
import 'package:lets_speake_manager/screens/batch_roster_panel.dart'; // ⏰ who came / late / not joined

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _blue = Color(0xFF2E86C9);
const Color _teal = Color(0xFF19B8B8);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _offline = Color(0xFFC68B00);
const Color _purple = Color(0xFF7B2FF7);
const Color _club = Color(0xFFE0702A); // 🗣 speaking clubs
const Color _one = Color(0xFF1AA6A6); // 👤 1on1 classes

/// 🗣 speaking club room (not a normal class)
bool _isClub(Map r) =>
    r['kind'] == 'club' ||
    '${r['section'] ?? ''}'.trim().toLowerCase() == 'club';

String _stageLabel(String s) => s.replaceAll('stage', 'Stage ');

String _title(Map r) {
  if (r['kind'] == 'special') return 'Surendra Sir Special Class';
  // 👤 "1on1 • Ramesh with Raju • English Stage 2"
  if (r['kind'] == 'one') {
    return [
      '1on1 • ${r['studentName'] ?? 'Student'}${'${r['trainerName'] ?? ''}'.isNotEmpty ? ' with ${r['trainerName']}' : ''}',
      '${r['language'] ?? ''} ${_stageLabel('${r['stage'] ?? ''}')}'.trim(),
    ].where((e) => e.isNotEmpty).join(' • ');
  }
  // 🗣 "English • Stage 2 • Club" (not "Stream CLUB")
  if (_isClub(r)) {
    return '${r['language'] ?? ''} • ${_stageLabel('${r['stage'] ?? ''}')} • Club';
  }
  final parts = <String>[
    (r['language'] ?? '').toString(),
    _stageLabel((r['stage'] ?? '').toString()),
    if ((r['section'] ?? '').toString().isNotEmpty)
      StreamNames.of('${r['section']}'),
  ];
  return parts.where((e) => e.isNotEmpty).join(' • ');
}

bool _isOne(Map r) => r['kind'] == 'one';

/// ⏹ close the room for everyone (students, trainer, other managers). null = ok, else the error
Future<String?> _endRoom(String room) async {
  try {
    final r = await http
        .post(
          Uri.parse('${ApiEndpoints.baseUrl}/rtc/room/end'),
          headers: ApiHeaders.json(),
          body: jsonEncode({'room': room}),
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) return null;
    final d = jsonDecode(r.body);
    return '${(d is Map ? (d['error'] ?? d['message']) : null) ?? 'Could not end the class'}';
  } catch (_) {
    return 'No internet / server not reachable';
  }
}

/// "End this class for everyone?" → true when the manager says yes
Future<bool> _confirmEnd(BuildContext context, String title, int inside) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(
        'End this class?',
        style: GoogleFonts.poppins(fontWeight: FontWeight.w800, color: _text),
      ),
      content: Text(
        '$title\n\n${inside > 0 ? '$inside ${inside == 1 ? 'person is' : 'people are'} inside. ' : ''}Everyone will be taken out and the class closes now.',
        style: GoogleFonts.poppins(fontSize: 13, color: _secondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _red),
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.stop_circle_rounded, size: 18),
          label: const Text('End class'),
        ),
      ],
    ),
  );
  return ok == true;
}

Color _colorOf(Map r) {
  if (r['kind'] == 'special') return _purple;
  if (r['kind'] == 'one') return const Color(0xFF1AA6A6); // 👤 1on1
  if (_isClub(r)) return _club;
  if (r['mode'] == 'offline') return _offline;
  return r['language'] == 'Hindi' ? _teal : _blue;
}

class AdminLiveClassesScreen extends StatefulWidget {
  final bool embedded;
  const AdminLiveClassesScreen({super.key, this.embedded = false});

  @override
  State<AdminLiveClassesScreen> createState() => _AdminLiveClassesScreenState();
}

class _AdminLiveClassesScreenState extends State<AdminLiveClassesScreen>
    with WidgetsBindingObserver {
  List<Map<String, dynamic>> _rooms = [];
  bool _loading = true;
  String? _error;
  String _filter =
      'all'; // all | classes | one | clubs | English | Hindi | offline
  Timer? _poll;
  void Function()? _stopLive;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    // ⚡ a trainer starts / ends a class → the list changes at once
    _stopLive = AdminLive.on(
      [
        'live_rooms_changed',
        'class_started',
        'assembly_live',
        'assembly_ended',
      ],
      () => _load(quiet: true),
      debounce: const Duration(
        milliseconds: 1500,
      ), // give LiveKit a moment to list the new room
    );
    // student counts + classes that end when everyone leaves
    _poll = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _load(quiet: true),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _stopLive?.call();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(quiet: true);
  }

  bool _starting = false;

  void _snack(String t, Color c) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: c,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// ⏹ End button on a card
  Future<void> _endFromList(Map<String, dynamic> r) async {
    final n = ((r['participants'] ?? 0) as num).toInt();
    if (!await _confirmEnd(context, _title(r), n)) return;
    final err = await _endRoom('${r['name']}');
    if (err != null) return _snack(err, _red);
    setState(
      () => _rooms.removeWhere((x) => x['name'] == r['name']),
    ); // gone at once
    _snack('Class ended ✅', _green);
    _load(quiet: true);
  }

  /// back from a class → refresh now, and again once LiveKit has updated its list
  void _afterLeave() {
    _load(quiet: true);
    Future.delayed(const Duration(seconds: 3), () => _load(quiet: true));
  }

  /// ▶ pick language / stage / stream → open today's class → go in with the mic ON
  Future<void> _startClass() async {
    String language = 'English';
    String stage = 'stage1';
    String section = 'A';
    String classMode = 'online'; // 🏫 online stream class | offline class
    String type = 'class'; // class | one | club
    String? oneId; // 👤 the 1on1 student
    List<Map<String, dynamic>>? ones; // loaded when "1on1" is picked
    String oneErr = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: ThemeData.light(useMaterial3: true),
        child: StatefulBuilder(
          builder: (ctx, setD) {
            // our navy chips (no Material pink/purple): selected = navy fill, others = white with a border
            Widget pills(
              List<String> values,
              String sel,
              String Function(String) label,
              void Function(String) set, {
              double minWidth = 0,
            }) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in values)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setD(() => set(v)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      constraints: BoxConstraints(minWidth: minWidth),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: sel == v ? _navy : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: sel == v ? _navy : _border),
                      ),
                      child: Text(
                        label(v),
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: sel == v ? Colors.white : _text,
                        ),
                      ),
                    ),
                  ),
              ],
            );
            Widget groupLabel(String t) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                t.toUpperCase(),
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: _secondary,
                  letterSpacing: .6,
                ),
              ),
            );
            // 👤 load today's 1on1 students once
            Future<void> loadOnes() async {
              try {
                final r = await http
                    .get(
                      Uri.parse('${ApiEndpoints.baseUrl}/admin/one-to-one'),
                      headers: ApiHeaders.auth(),
                    )
                    .timeout(const Duration(seconds: 20));
                final d = jsonDecode(r.body);
                final list = <Map<String, dynamic>>[];
                for (final t
                    in ((d['trainers'] as List?) ?? []).whereType<Map>()) {
                  for (final st
                      in ((t['students'] as List?) ?? []).whereType<Map>()) {
                    list.add({
                      ...Map<String, dynamic>.from(st),
                      'trainerName': t['name'],
                    });
                  }
                }
                list.sort((a, b) => '${a['start']}'.compareTo('${b['start']}'));
                ones = list;
                oneErr = list.isEmpty
                    ? 'No 1on1 students yet. Add them in One-by-one classes.'
                    : '';
              } catch (_) {
                ones = [];
                oneErr = 'Could not load 1on1 students';
              }
              if (ctx.mounted) setD(() {});
            }

            Widget typeBtn(String key, String label, IconData icon) {
              final on = type == key;
              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setD(() => type = key);
                    if (key == 'one' && ones == null) loadOnes();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: on ? _navy : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 17, color: on ? Colors.white : _text),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: on ? Colors.white : _text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            Widget oneList() {
              if (ones == null) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (ones!.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    oneErr,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: _secondary,
                    ),
                  ),
                );
              }
              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: ones!.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final o = ones![i];
                    final sel = oneId == '${o['_id']}';
                    final live = _rooms.any(
                      (r) =>
                          _isOne(r) &&
                          '${r['studentId'] ?? ''}' == '${o['_id']}',
                    );
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setD(() => oneId = '${o['_id']}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: sel ? _one.withOpacity(.08) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel ? _one : _border,
                            width: sel ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              sel
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 20,
                              color: sel ? _one : _secondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${o['name']}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: _text,
                                    ),
                                  ),
                                  Text(
                                    '${o['language']} ${o['stageLabel'] ?? ''} • with ${o['trainerName']} • ${o['slot'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      color: _secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (live)
                              Text(
                                'LIVE',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: _red,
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

            return AlertDialog(
              backgroundColor: Colors.white,
              title: Text(
                'Start a class',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800,
                  color: _text,
                ),
              ),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trainer not there yet? Start it — students join now, and the trainer joins this same class when he comes.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: _secondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: _bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        children: [
                          typeBtn('class', 'Stage class', Icons.groups_rounded),
                          typeBtn('one', '1on1 class', Icons.person_pin_rounded),
                          typeBtn('club', 'Club', Icons.forum_rounded),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (type == 'one')
                      oneList()
                    else ...[
                      groupLabel('Language'),
                      pills(
                        const ['English', 'Hindi'],
                        language,
                        (v) => v,
                        (v) => language = v,
                        minWidth: 90,
                      ),
                      // 🏫 online (a stream E1–E5) or the offline class
                      if (type == 'class') ...[
                        const SizedBox(height: 14),
                        groupLabel('Class'),
                        pills(
                          const ['online', 'offline'],
                          classMode,
                          (v) => v == 'online' ? 'Online' : 'Offline',
                          (v) => classMode = v,
                          minWidth: 90,
                        ),
                      ],
                      const SizedBox(height: 14),
                      groupLabel('Stage'),
                      pills(
                        const [
                          'stage1',
                          'stage2',
                          'stage3',
                          'stage4',
                          'stage5',
                          'stage6',
                          'stage7',
                        ],
                        stage,
                        (v) => v.replaceAll('stage', ''),
                        (v) => stage = v,
                        minWidth: 44,
                      ),
                      if (language == 'English' && type == 'class' && classMode == 'online') ...[
                        const SizedBox(height: 14),
                        groupLabel('Stream'),
                        pills(
                          const ['A', 'B', 'C', 'D', 'E'],
                          section,
                          (v) => StreamNames.short(v),
                          (v) => section = v,
                          minWidth: 52,
                        ),
                      ],
                      const SizedBox(height: 16),
                      // what will start
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _green.withOpacity(.07),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _green.withOpacity(.25)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.play_circle_fill_rounded,
                              color: _green,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$language • ${stage.replaceAll('stage', 'Stage ')}'
                                '${type == 'club' ? ' • Speaking club' : classMode == 'offline' ? ' • Offline class' : (language == 'English' ? ' • ${StreamNames.of(section)}' : ' • Online')}',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _text,
                                ),
                              ),
                            ),
                            Text(
                              'your mic starts ON',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: _secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _green),
                  onPressed: type == 'one' && oneId == null
                      ? null
                      : () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _starting = true);
    try {
      final r = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}/rtc/admin-start'),
            headers: ApiHeaders.json(),
            body: jsonEncode(
              type == 'one'
                  ? {'oneStudentId': oneId}
                  : type == 'club'
                  ? {'type': 'club', 'language': language, 'stage': stage}
                  : {
                      'language': language,
                      'stage': stage,
                      'mode': classMode, // 🏫 offline → the room offline students join
                      if (language == 'English' && classMode == 'online') 'section': section,
                    },
            ),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['error'] : null) ?? 'Could not start';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${d['message']}',
            style: GoogleFonts.poppins(color: Colors.white),
          ),
          backgroundColor: _green,
          behavior: SnackBarBehavior.floating,
        ),
      );
      final info = <String, dynamic>{
        'name': d['room'],
        'language': d['language'],
        'stage': d['stage'],
        'section': d['section'] ?? '',
        'mode': d['mode'] ?? 'online',
        'kind': d['kind'] ?? 'class',
        if (d['kind'] == 'one') ...{
          'studentName': d['studentName'],
          'trainerName': d['trainerName'],
          'slot': d['slot'],
        },
      };
      _load(quiet: true);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _ObserveClassScreen(
            room: '${d['room']}',
            title: _title(info),
            color: _colorOf(info),
            info: info,
            speakNow: true, // 🎙 the manager teaches until the trainer comes
          ),
        ),
      );
      _afterLeave();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString(),
              style: GoogleFonts.poppins(color: Colors.white),
            ),
            backgroundColor: const Color(0xFFE45757),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _load({bool quiet = false}) async {
    if (!mounted) return;
    if (!quiet) setState(() => _loading = true);
    try {
      final res = await http
          .get(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/rtc/live-rooms?_t=${DateTime.now().millisecondsSinceEpoch}',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(res.body);
      if (res.statusCode == 200) {
        _rooms = ((data['rooms'] ?? []) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _error = null;
      } else if (!quiet || _rooms.isEmpty) {
        _error = (data['error'] ?? data['message'] ?? 'Could not load classes')
            .toString();
      }
    } catch (_) {
      if (!quiet || _rooms.isEmpty)
        _error = 'No internet / server not reachable';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> get _shown => _rooms.where((r) {
    switch (_filter) {
      case 'classes':
        return !_isClub(r) && !_isOne(r);
      case 'one':
        return _isOne(r);
      case 'clubs':
        return _isClub(r);
      case 'English':
        return r['language'] == 'English' && r['mode'] != 'offline';
      case 'Hindi':
        return r['language'] == 'Hindi' && r['mode'] != 'offline';
      case 'offline':
        return r['mode'] == 'offline';
      default:
        return true;
    }
  }).toList();

  Widget _chip(String label, String key, Color color) {
    final sel = _filter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: sel,
        showCheckmark: false,
        label: Text(label),
        labelStyle: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: sel ? Colors.white : _text,
        ),
        selectedColor: color,
        backgroundColor: Colors.white,
        side: BorderSide(color: sel ? color : _border),
        onSelected: (_) => setState(() => _filter = key),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _shown;
    final students = _rooms.fold<int>(
      0,
      (a, r) => a + ((r['participants'] ?? 0) as num).toInt(),
    );
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        // the app theme makes AppBar icons + title WHITE → force dark here (☰ menu, refresh, title)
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
        title: Text(
          'Watch live classes',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: _text,
          ),
        ),
        actions: [
          // ▶ trainer not there? the manager starts the class, students join,
          //    the trainer joins the same class when he comes
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: _starting ? null : _startClass,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(
                'Start a class',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_navy, Color(0xFF0E6BA8)],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.headphones_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          () {
                            final clubs = _rooms.where(_isClub).length;
                            final ones = _rooms.where(_isOne).length;
                            final classes = _rooms.length - clubs - ones;
                            return '$classes ${classes == 1 ? 'class' : 'classes'}'
                                '${ones > 0 ? ' + $ones 1on1' : ''}'
                                '${clubs > 0 ? ' + $clubs ${clubs == 1 ? 'club' : 'clubs'}' : ''} live now';
                          }(),
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '$students people inside • students see your name, mic off',
                          style: GoogleFonts.poppins(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('All', 'all', _navy),
                  _chip(
                    'Classes ${_rooms.where((r) => !_isClub(r) && !_isOne(r)).length}',
                    'classes',
                    _navy,
                  ),
                  _chip('1on1 ${_rooms.where(_isOne).length}', 'one', _one),
                  _chip(
                    'Clubs ${_rooms.where(_isClub).length}',
                    'clubs',
                    _club,
                  ),
                  Container(
                    width: 1,
                    height: 24,
                    color: _border,
                    margin: const EdgeInsets.only(right: 8),
                  ),
                  _chip('English', 'English', _blue),
                  _chip('Hindi', 'Hindi', _teal),
                  _chip('Offline', 'offline', _offline),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(30),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(color: _red),
                ),
              )
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  children: [
                    const Icon(
                      Icons.nights_stay_outlined,
                      size: 44,
                      color: Colors.black26,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No class is running right now.\nThis list updates by itself.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: _secondary),
                    ),
                  ],
                ),
              )
            else ...[
              // 📚 classes first, then 🗣 clubs — each with its own heading
              if (list.any((r) => !_isClub(r) && !_isOne(r))) ...[
                _sectionHead(
                  Icons.school_rounded,
                  'Classes',
                  list.where((r) => !_isClub(r) && !_isOne(r)).length,
                  _navy,
                ),
                ...list.where((r) => !_isClub(r) && !_isOne(r)).map(_card),
              ],
              if (list.any(_isOne)) ...[
                const SizedBox(height: 8),
                _sectionHead(
                  Icons.person_pin_rounded,
                  '1on1 classes',
                  list.where(_isOne).length,
                  _one,
                ),
                ...list.where(_isOne).map(_card),
              ],
              if (list.any(_isClub)) ...[
                const SizedBox(height: 8),
                _sectionHead(
                  Icons.forum_rounded,
                  'Speaking clubs',
                  list.where(_isClub).length,
                  _club,
                ),
                ...list.where(_isClub).map(_card),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionHead(IconData icon, String t, int n, Color c) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: c.withOpacity(.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 17, color: c),
        ),
        const SizedBox(width: 8),
        Text(
          t,
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: _text,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(
            color: c.withOpacity(.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$n LIVE',
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: _border)),
      ],
    ),
  );

  Widget _card(Map<String, dynamic> r) {
    final c = _colorOf(r);
    final n = ((r['participants'] ?? 0) as num).toInt();
    final started = DateTime.tryParse(
      (r['startedAt'] ?? '').toString(),
    )?.toLocal();
    final mins = started == null
        ? null
        : DateTime.now().difference(started).inMinutes;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: c.withOpacity(.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              r['kind'] == 'special'
                  ? Icons.campaign_rounded
                  : r['kind'] == 'one'
                  ? Icons.person_pin_rounded
                  : _isClub(r)
                  ? Icons.forum_rounded
                  : Icons.record_voice_over_rounded,
              color: c,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title(r),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: _text,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: _red,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'LIVE',
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _red,
                      ),
                    ),
                    Text(
                      '  •  ${n == 0 ? 'empty' : '$n inside'}${mins != null ? '  •  ${mins}m' : ''}${r['mode'] == 'offline' ? '  •  Offline' : ''}${_isOne(r) && '${r['slot'] ?? ''}'.isNotEmpty ? '  •  ${r['slot']}' : ''}',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: _secondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // ⏹ End: close a class that is still open (e.g. the manager started it and left)
          IconButton(
            tooltip: 'End class for everyone',
            onPressed: () => _endFromList(r),
            style: IconButton.styleFrom(
              backgroundColor: n == 0
                  ? _red.withOpacity(.10)
                  : Colors.transparent,
              side: BorderSide(color: _red.withOpacity(.35)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.stop_rounded, color: _red),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => _ObserveClassScreen(
                    room: r['name'].toString(),
                    title: _title(r),
                    color: c,
                    info: Map<String, dynamic>.from(r),
                  ),
                ),
              );
              _afterLeave();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: c,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.headphones_rounded, size: 18),
            label: Text(
              'Listen',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// LISTEN TO ONE CLASS
// =========================================================================
class _ObserveClassScreen extends StatefulWidget {
  final String room;
  final String title;
  final Color color;
  final Map<String, dynamic>
  info; // language / stage / section / mode / kind of the class
  final bool speakNow; // ▶ manager started this class → mic on straight away
  const _ObserveClassScreen({
    required this.room,
    required this.title,
    required this.color,
    this.info = const {},
    this.speakNow = false,
  });

  @override
  State<_ObserveClassScreen> createState() => _ObserveClassScreenState();
}

class _ObserveClassScreenState extends State<_ObserveClassScreen> {
  Call? _call;
  StreamSubscription<CallState>? _sub;
  CallState? _state;
  String? _error;
  bool _connecting = true;
  bool _ended = false;
  bool _soundOn = true; // class sound on this phone
  bool _speaking = false; // 🎙 visible + mic allowed
  bool _micOn = false; // my mic right now (while speaking)
  bool _micBusy = false;
  // 💬 class chat (messages typed in this class while you watch)
  StreamSubscription<ClassSignal>? _sigSub;
  final List<Map<String, dynamic>> _chat = [];

  @override
  void initState() {
    super.initState();
    _join();
  }

  void _onSignal(ClassSignal s) {
    if (s.type != 'msg' || !mounted) return;
    final text = '${s.data['text'] ?? ''}'.trim();
    if (text.isEmpty) return;
    setState(() {
      _chat.add({
        'name': s.fromName.isEmpty ? 'Someone' : s.fromName,
        'staff': s.fromStaff,
        'text': text,
        'private': s.data['private'] == true,
        'at': DateTime.now(),
      });
      if (_chat.length > 200) _chat.removeAt(0);
    });
  }

  @override
  void dispose() {
    _sigSub?.cancel();
    _sub?.cancel();
    _call?.leave(); // leaving = gone for everyone (mic off too)
    super.dispose();
  }

  List<CallParticipantState> get _others =>
      (_state?.callParticipants ?? const <CallParticipantState>[])
          .where((p) => !p.isLocal)
          .toList();

  /// ⏹ close the class for everyone, then go back
  Future<void> _endClass() async {
    if (!await _confirmEnd(context, widget.title, _others.length)) return;
    final err = await _endRoom(widget.room);
    if (err != null) return _toast(err, error: true);
    if (mounted) Navigator.pop(context, true);
  }

  /// 🚪 Leave. No trainer inside (e.g. the manager started it)? Ask: end the class or keep it open.
  ///    Before: the room stayed in the list ~5 min after everyone left (LiveKit waits for a reconnect).
  Future<void> _leave() async {
    final trainers = _others.where((p) => p.roles.contains('admin')).length;
    if (_call == null || _ended || trainers > 0) {
      Navigator.pop(context);
      return;
    }
    final students = _others.length;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          'No trainer in this class',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w800, color: _text),
        ),
        content: Text(
          students == 0
              ? 'Nobody else is inside. End the class so it is not shown as live?'
              : '$students ${students == 1 ? 'student is' : 'students are'} still inside.\n'
                    'Keep it open if the trainer is coming, or end it now.',
          style: GoogleFonts.poppins(fontSize: 13, color: _secondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Stay'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'leave'),
            child: const Text('Leave, keep open'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.pop(ctx, 'end'),
            icon: const Icon(Icons.stop_circle_rounded, size: 18),
            label: const Text('End class'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'end') {
      final err = await _endRoom(widget.room);
      if (err != null) return _toast(err, error: true);
    }
    if (mounted) Navigator.pop(context, choice == 'end');
  }

  void _toast(String t, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t),
        backgroundColor: error ? _red : _green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// 🎙 First tap: ask → mic ON. Then: mic on / off. "Stop" → listening again.
  Future<void> _startSpeaking() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Speak in this class?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Text(
          'The trainer and students will HEAR your voice.',
          style: GoogleFonts.poppins(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _green,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            icon: const Icon(Icons.mic_rounded, size: 18),
            label: const Text('Speak'),
          ),
        ],
      ),
    );
    if (ok != true || _call == null) return;
    setState(() => _micBusy = true);
    final err = await _call!.setObserverSpeaking(true);
    if (!mounted) return;
    setState(() {
      _micBusy = false;
      if (err == null) {
        _speaking = true;
        _micOn = true;
      }
    });
    err == null
        ? _toast('🎙 Mic on — they hear you')
        : _toast(err, error: true);
  }

  Future<void> _stopSpeaking() async {
    if (_call == null) return;
    setState(() => _micBusy = true);
    final err = await _call!.setObserverSpeaking(false);
    if (!mounted) return;
    setState(() {
      _micBusy = false;
      if (err == null) {
        _speaking = false;
        _micOn = false;
      }
    });
    err == null
        ? _toast('Mic off • listening quietly')
        : _toast(err, error: true);
  }

  /// 🔍 "Check": what the server sees (is my voice really going out?)
  Future<void> _check() async {
    final c = _call;
    if (c == null) return;
    try {
      final people = await c.roomCheck();
      if (!mounted) return;
      // 👀 several admins may be listening → find MY listener id
      final myId = c.myIdentity;
      final me = people
          .where(
            (p) => myId.isNotEmpty
                ? (p['identity'] ?? '').toString() == myId
                : (p['identity'] ?? '').toString().startsWith('observer_'),
          )
          .toList();
      final mine = me.isEmpty ? null : me.first;
      final sending =
          mine != null &&
          ((mine['audio'] as List?) ?? []).any(
            (a) => a is Map && a['muted'] != true,
          );
      final others = people
          .where(
            (p) => !(p['identity'] ?? '').toString().startsWith('observer_'),
          )
          .length;
      final h = c.micHealth;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            'Mic check',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _checkRow('Server allows your mic', mine?['canPublish'] == true),
              _checkRow(
                'This app has mic permission + is sending',
                h.sending && !h.muted,
              ),
              _checkRow('Server receives your voice', sending),
              _checkRow('Hidden from trainer & students list', true),
              const SizedBox(height: 8),
              Text(
                '$others other people in the class',
                style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
              ),
              if (!sending) ...[
                const SizedBox(height: 10),
                Text(
                  mine?['canPublish'] != true
                      ? 'Fix: update the BACKEND files and restart npm start.'
                      : 'Fix: allow the microphone for this app / browser, then tap Stop and Speak again.',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: _red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      _toast('Check failed: $e', error: true);
    }
  }

  Widget _checkRow(String t, bool ok) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
          color: ok ? _green : _red,
          size: 19,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: GoogleFonts.poppins(fontSize: 12.5, color: _text),
          ),
        ),
      ],
    ),
  );

  /// 🎤 pick the right microphone (Windows often picks a silent one)
  Future<void> _pickMic() async {
    final c = _call;
    if (c == null) return;
    final mics = await c.micDevices();
    if (!mounted) return;
    if (mics.isEmpty) {
      _toast(
        'No microphone found. Plug in / allow the mic and try again.',
        error: true,
      );
      return;
    }
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
              child: Text(
                'Choose microphone',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: _text,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                'Talk after choosing — the green "They hear you" light must turn on.',
                style: GoogleFonts.poppins(fontSize: 11.5, color: _secondary),
              ),
            ),
            for (final m in mics)
              ListTile(
                leading: Icon(
                  Icons.mic_rounded,
                  color: m.id == c.usedMicId ? _green : _secondary,
                ),
                title: Text(
                  m.label,
                  style: GoogleFonts.poppins(fontSize: 13, color: _text),
                ),
                trailing: m.id == c.usedMicId
                    ? const Icon(Icons.check_rounded, color: _green)
                    : null,
                onTap: () => Navigator.pop(ctx, m.id),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (pick == null) return;
    await c.useMic(pick);
    _toast('Microphone changed — say something');
  }

  Future<void> _toggleMic() async {
    if (_call == null) return;
    final on = !_micOn;
    setState(() => _micOn = on);
    await _call!.setMyMic(on);
  }

  Future<void> _join() async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final box = GetStorage();
      final u = box.read('user');
      final id =
          (u is Map ? (u['_id'] ?? u['id']) : null)?.toString() ?? 'admin';
      final name = (u is Map ? u['name'] : null)?.toString() ?? 'Admin';
      final client = StreamVideo(
        'livekit',
        user: User.regular(userId: id, name: name),
      );
      final c = client.makeCall(
        callType: StreamCallType.defaultType(),
        id: widget.room,
      )..observer = true;
      final r = await c.join(
        connectOptions: CallConnectOptions(
          camera: TrackOption.disabled(),
          microphone: TrackOption.disabled(),
        ),
      );
      if (r.isFailure) throw Exception('$r');
      _call = c;
      _sigSub = c.signals.listen(_onSignal); // 💬 class chat
      _sub = c.state.asStream().listen((s) {
        if (!mounted) return;
        setState(() {
          _state = s;
          if (s.status == CallStatus.disconnected) _ended = true;
        });
      });
      setState(() {
        _state = c.state.value;
        _connecting = false;
      });
      // ▶ the manager started this class: mic on at once (no question)
      if (widget.speakNow) {
        setState(() => _micBusy = true);
        final err = await c.setObserverSpeaking(true);
        if (mounted) {
          setState(() {
            _micBusy = false;
            if (err == null) {
              _speaking = true;
              _micOn = true;
            }
          });
          _toast(
            err == null
                ? '🎙 You are teaching — students hear you. The trainer joins this class when he comes.'
                : err,
            error: err != null,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _connecting = false;
          _error = 'Could not open this class. It may have ended.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = (_state?.callParticipants ?? const <CallParticipantState>[])
        .where((p) => !p.isLocal)
        .toList();
    final trainers = people.where((p) => p.roles.contains('admin')).toList();
    final students = people.where((p) => !p.roles.contains('admin')).toList()
      ..sort((a, b) {
        if (a.isSpeaking != b.isSpeaking) return a.isSpeaking ? -1 : 1;
        if (a.isAudioEnabled != b.isAudioEnabled)
          return a.isAudioEnabled ? -1 : 1;
        return a.name.compareTo(b.name);
      });
    final talking = people.where((p) => p.isAudioEnabled).length;

    final wide = MediaQuery.of(context).size.width >= 1000;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: widget.color,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 4,
        title: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w800,
                      fontSize: 15.5,
                      color: Colors.white,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        _speaking
                            ? (_micOn
                                  ? Icons.mic_rounded
                                  : Icons.mic_off_rounded)
                            : (_soundOn
                                  ? Icons.headphones_rounded
                                  : Icons.volume_off_rounded),
                        size: 13,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          _speaking
                              ? (_micOn
                                    ? 'Speaking • they hear you, nobody sees you'
                                    : 'Mic paused • nobody sees you')
                              : (_soundOn
                                    ? 'Listening quietly • nobody can see you'
                                    : 'Sound off • nobody can see you'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_call != null && !_ended && !_connecting)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: _red.withOpacity(.85),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: _endClass,
                icon: const Icon(Icons.stop_circle_rounded, size: 18),
                label: Text(
                  'End class',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (_call != null && !_ended && !_connecting)
            Container(
              margin: const EdgeInsets.only(right: 14),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF5A5A),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'LIVE • ${people.length}',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: _connecting || _error != null || _ended
          ? null
          : _controls(wide),
      body: _connecting
          ? const Center(child: CircularProgressIndicator())
          : _error != null || _ended
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _ended
                          ? Icons.check_circle_outline_rounded
                          : Icons.error_outline_rounded,
                      size: 48,
                      color: _ended ? _green : _red,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _ended ? 'The class has ended.' : _error!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: _text, fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    if (!_ended)
                      OutlinedButton(
                        onPressed: _join,
                        child: const Text('Try again'),
                      )
                    else
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Back'),
                      ),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1400),
                child: wide
                    // 🖥 laptop: class on the left, attendance on the right
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 420,
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(18, 16, 8, 20),
                              children: _liveColumn(
                                people,
                                trainers,
                                students,
                                talking,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(8, 16, 18, 20),
                              children: _attendanceSection(people),
                            ),
                          ),
                        ],
                      )
                    // 📱 phone: one column
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
                        children: [
                          ..._liveColumn(
                            people,
                            trainers,
                            students,
                            talking,
                            withStudents: false,
                          ),
                          ..._attendanceSection(people),
                          const SizedBox(height: 14),
                          _studentsCard(students),
                        ],
                      ),
              ),
            ),
    );
  }

  // ───────── left column: sound banner, numbers, trainer, chat, students ─────────
  List<Widget> _liveColumn(
    List<CallParticipantState> people,
    List<CallParticipantState> trainers,
    List<CallParticipantState> students,
    int talking, {
    bool withStudents = true,
  }) {
    return [
      // 🌐 Chrome blocked the class sound → one tap starts it
      if (_call?.soundBlocked == true)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ElevatedButton.icon(
            onPressed: () async {
              await _call?.unlockSound();
              if (mounted) setState(() {});
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _red,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.volume_up_rounded),
            label: Text(
              'Tap to hear the class',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      // numbers in ONE compact strip
      _box(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: IntrinsicHeight(
          child: Row(
            children: [
              _stat(
                '${people.length}',
                'In class',
                Icons.groups_rounded,
                _navy,
              ),
              const VerticalDivider(width: 1, color: _border),
              _stat(
                '${students.length}',
                'Students',
                Icons.school_rounded,
                _blue,
              ),
              const VerticalDivider(width: 1, color: _border),
              _stat('$talking', 'Mic on', Icons.mic_rounded, _green),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      // trainer(s)
      _box(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _head(
              Icons.co_present_rounded,
              trainers.length == 1 ? 'Trainer' : 'Trainers',
              trainers.length,
            ),
            if (trainers.isEmpty)
              _empty('The trainer is not in the class right now')
            else
              ...trainers.map((p) => _person(p, trainer: true)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _chatBox(),
      if (withStudents) ...[
        const SizedBox(height: 12),
        _studentsCard(students),
      ],
      const SizedBox(height: 12),
    ];
  }

  // ───────── right column: attendance by timing ─────────
  List<Widget> _attendanceSection(List<CallParticipantState> people) {
    if (!(widget.info['kind'] == 'class' &&
        '${widget.info['stage'] ?? ''}'.isNotEmpty))
      return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 2),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _navy.withOpacity(.10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.fact_check_rounded,
                size: 17,
                color: _navy,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Attendance by timing',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _text,
              ),
            ),
            const Spacer(),
            Text(
              'call • WhatsApp • chat',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
      ),
      BatchRosterPanel(
        embedded: true,
        language: '${widget.info['language'] ?? 'English'}',
        stage: '${widget.info['stage']}',
        section: '${widget.info['section'] ?? ''}',
        mode: '${widget.info['mode'] ?? 'online'}',
        inClassNow: people.map((p) => p.userId).toSet(),
      ),
    ];
  }

  Widget _studentsCard(List<CallParticipantState> students) => _box(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _head(Icons.school_rounded, 'Students in class', students.length),
        if (students.isEmpty)
          _empty('No students yet')
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: students.map(_studentChip).toList(),
          ),
      ],
    ),
  );

  Widget _box({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(14),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _border),
    ),
    child: child,
  );

  // ───────── bottom controls: speak • sound • leave ─────────
  Widget _controls(bool wide) {
    final heard = _call?.iAmHeard == true;
    Widget btn({
      required IconData icon,
      required String label,
      required Color bg,
      required Color fg,
      Color? side,
      VoidCallback? onTap,
      bool busy = false,
    }) => SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: 0,
          side: side == null ? null : BorderSide(color: side, width: 1.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        icon: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            : Icon(icon, size: 20),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ),
    );

    final speak = !_speaking
        ? btn(
            icon: Icons.mic_rounded,
            label: 'Speak to the class',
            bg: _green,
            fg: Colors.white,
            busy: _micBusy,
            onTap: _micBusy || _call == null ? null : _startSpeaking,
          )
        : Row(
            children: [
              Expanded(
                child: btn(
                  icon: _micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                  label: _micOn ? 'Mic ON' : 'Mic OFF',
                  bg: _micOn ? _green : Colors.white,
                  fg: _micOn ? Colors.white : _green,
                  side: _green,
                  onTap: _micBusy ? null : _toggleMic,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: btn(
                  icon: Icons.visibility_off_rounded,
                  label: 'Stop speaking',
                  bg: Colors.white,
                  fg: _text,
                  side: _border,
                  onTap: _micBusy ? null : _stopSpeaking,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 48,
                width: 48,
                child: IconButton.outlined(
                  tooltip: 'Mic check',
                  onPressed: _check,
                  icon: const Icon(Icons.troubleshoot_rounded, color: _navy),
                ),
              ),
            ],
          );

    final sound = btn(
      icon: _soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
      label: _soundOn ? 'Sound off' : 'Sound on',
      bg: _soundOn ? Colors.white : _navy,
      fg: _soundOn ? _navy : Colors.white,
      side: _navy,
      onTap: _call == null
          ? null
          : () async {
              final on = !_soundOn;
              setState(() => _soundOn = on);
              await _call!.setSoundOn(on);
            },
    );
    final leave = btn(
      icon: Icons.logout_rounded,
      label: 'Leave',
      bg: _red,
      fg: Colors.white,
      onTap: _leave,
    );

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 🎤 live light: is the SERVER hearing my voice? (silent = wrong mic)
                  if (_speaking && _micOn && _call != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                        decoration: BoxDecoration(
                          color: (heard ? _green : _secondary).withOpacity(.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: heard ? _green : _border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              heard
                                  ? Icons.graphic_eq_rounded
                                  : Icons.mic_none_rounded,
                              color: heard ? _green : _secondary,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                heard
                                    ? 'They hear you ✅'
                                    : 'Say something… (no light while talking = wrong mic → Change mic)',
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: heard ? _green : _secondary,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _pickMic,
                              icon: const Icon(
                                Icons.settings_voice_rounded,
                                size: 17,
                              ),
                              label: Text(
                                'Change mic',
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (wide)
                    // 🖥 one row: [ speak ……… ] [ sound ] [ leave ]
                    Row(
                      children: [
                        Expanded(flex: 3, child: speak),
                        const SizedBox(width: 10),
                        Expanded(flex: 1, child: sound),
                        const SizedBox(width: 10),
                        Expanded(flex: 1, child: leave),
                      ],
                    )
                  else ...[
                    speak,
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: sound),
                        const SizedBox(width: 8),
                        Expanded(child: leave),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 💬 messages typed in the class (newest at the bottom)
  Widget _chatBox() {
    String hm(DateTime t) =>
        '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
    final last = _chat.length > 40 ? _chat.sublist(_chat.length - 40) : _chat;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.forum_rounded, size: 18, color: _navy),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Class chat (${_chat.length})',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: _text,
                  ),
                ),
              ),
              Text(
                'since you joined',
                style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (last.isEmpty)
            Text(
              'No messages yet. Messages typed in this class show here.',
              style: GoogleFonts.poppins(fontSize: 12, color: _secondary),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView(
                shrinkWrap: true,
                reverse: true,
                children: [
                  for (final m in last.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            m['staff'] == true
                                ? Icons.school_rounded
                                : Icons.person_rounded,
                            size: 15,
                            color: m['staff'] == true ? _navy : _blue,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text:
                                        '${m['name']}${m['staff'] == true ? ' (trainer)' : ''}${m['private'] == true ? ' • private' : ''}: ',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _text,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '${m['text']}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: _text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            hm(m['at'] as DateTime),
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: _secondary,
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
    );
  }

  /// one number inside the compact strip
  Widget _stat(String n, String label, IconData icon, Color c) => Expanded(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: c.withOpacity(.10),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: c, size: 17),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
                height: 1.1,
              ),
            ),
            Text(
              label,
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _head(IconData icon, String t, int n) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Icon(icon, size: 17, color: _navy),
        const SizedBox(width: 6),
        Text(
          t,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
            color: _text,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: _navy.withOpacity(.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$n',
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _navy,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _empty(String t) =>
      Text(t, style: GoogleFonts.poppins(fontSize: 12, color: _secondary));

  Widget _person(CallParticipantState p, {bool trainer = false}) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: p.isSpeaking ? _green.withOpacity(.06) : _bg,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(
        color: p.isSpeaking ? _green : _border,
        width: p.isSpeaking ? 2 : 1,
      ),
    ),
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: _navy.withOpacity(.1),
          child: Text(
            p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
            style: GoogleFonts.poppins(
              color: _navy,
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
                p.name,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  color: _text,
                ),
              ),
              Text(
                p.isSpeaking
                    ? 'Speaking now…'
                    : (trainer ? 'Trainer' : 'Student'),
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: p.isSpeaking ? _green : _secondary,
                ),
              ),
            ],
          ),
        ),
        Icon(
          p.isAudioEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
          color: p.isAudioEnabled ? _green : Colors.black26,
        ),
      ],
    ),
  );

  Widget _studentChip(CallParticipantState p) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: p.isSpeaking ? _green.withOpacity(.12) : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: p.isSpeaking ? _green : _border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          p.isAudioEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
          size: 14,
          color: p.isAudioEnabled ? _green : Colors.black26,
        ),
        const SizedBox(width: 5),
        Text(
          p.name,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _text,
          ),
        ),
      ],
    ),
  );
}
