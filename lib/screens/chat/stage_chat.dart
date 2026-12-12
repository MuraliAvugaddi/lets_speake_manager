import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/stream_names.dart'; // 🧩 A → Stream E1

// =====================================================================
// 💬 STAGE CHAT — student ↔ trainer ↔ manager (replaces the request forms)
//
//   student  : one chat per current stage (+ old stage chats, read-only)
//   trainer  : chats of my students → reply / "Send to manager"
//   manager  : every chat → reply (student + trainer see it),
//              "Note" (only the trainer sees it), "Mark solved"
//   The student never sees notes or "solved". Old stage = read-only.
//
//   Same file in all three apps — only the two imports above differ.
// =====================================================================

/// which app is this?  student | teacher | staff
enum ChatSide { student, teacher, staff }

/// 🌙 student app has dark mode; trainer + admin apps are always light
const bool _kDarkMode = false;

class _C {
  static const navy = Color(0xFF155A88);
  static const deepNavy = Color(0xFF0E466D);
  static const teal = Color(0xFF28C2C2);
  static const green = Color(0xFF16A66A);
  static const amber = Color(0xFFD97706);
  static const red = Color(0xFFE45757);
  static const purple = Color(0xFF7A5AF8);
  static const noteBg = Color(0xFFFFF6D6);
  static const noteBorder = Color(0xFFF1C93B);

  static bool dark(BuildContext c) =>
      _kDarkMode && Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) =>
      dark(c) ? const Color(0xFF08141D) : const Color(0xFFE8F2F8);
  static Color surface(BuildContext c) =>
      dark(c) ? const Color(0xFF102330) : Colors.white;
  static Color soft(BuildContext c) =>
      dark(c) ? const Color(0xFF153247) : const Color(0xFFF4F9FC);
  static Color border(BuildContext c) =>
      dark(c) ? const Color(0xFF24465D) : const Color(0xFFD5E5EE);
  static Color text(BuildContext c) =>
      dark(c) ? const Color(0xFFF5FAFD) : const Color(0xFF173A52);
  static Color muted(BuildContext c) =>
      dark(c) ? const Color(0xFFAEC1CE) : const Color(0xFF678196);
}

// =====================================================================
// SERVICE
// =====================================================================
class StageChat {
  StageChat._();

  static String get _base => '${ApiEndpoints.baseUrl}/chat';

  /// 🔴 badge for the menu / nav (RxInt for Obx, ValueNotifier for AnimatedBuilder)
  static final RxInt unread = 0.obs;
  static final ValueNotifier<int> unreadVN = ValueNotifier<int>(0);

  /// changes when something new arrives (open screens reload)
  static final RxInt tick = 0.obs;

  static Timer? _poll;
  static Timer? _debounce;

  /// start the badge (call once after login)
  static void start() {
    refreshUnread();
    _poll ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => refreshUnread(),
    );
  }

  static void stop() {
    _poll?.cancel();
    _poll = null;
    _attachTimer?.cancel();
    _attachTimer = null;
    unread.value = 0;
    unreadVN.value = 0;
  }

  // ⚡ live: listen to socket "chat_update" (the socket may connect later → retry)
  static dynamic _sock;
  static Timer? _attachTimer;
  static void attach(dynamic Function() getSocket) {
    void tryIt() {
      try {
        final s = getSocket();
        if (s == null || identical(s, _sock)) return;
        try {
          _sock?.off('chat_update');
        } catch (_) {}
        _sock = s;
        s.on('chat_update', (_) => changed());
      } catch (_) {}
    }

    tryIt();
    _attachTimer ??= Timer.periodic(
      const Duration(seconds: 10),
      (_) => tryIt(),
    );
  }

  /// socket "chat_update" / push → call this
  static void changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      tick.value++;
      refreshUnread();
    });
  }

  static Future<void> refreshUnread() async {
    try {
      final r = await http
          .get(
            Uri.parse(
              '$_base/unread?_t=${DateTime.now().millisecondsSinceEpoch}',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 12));
      if (r.statusCode == 200) {
        unread.value =
            int.tryParse('${jsonDecode(r.body)['unread'] ?? 0}') ?? 0;
        unreadVN.value = unread.value;
      }
    } catch (_) {}
  }

  static String _err(http.Response r, String fallback) {
    try {
      final d = jsonDecode(r.body);
      if (d is Map && d['message'] != null) return '${d['message']}';
    } catch (_) {}
    return fallback;
  }

  static Future<Map<String, dynamic>?> _get(String path) async {
    final r = await http
        .get(Uri.parse('$_base$path'), headers: ApiHeaders.auth())
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw _err(r, 'Could not load (${r.statusCode})');
    final d = jsonDecode(r.body);
    return d is Map ? Map<String, dynamic>.from(d) : null;
  }

  static Future<String?> _post(String path, Map<String, dynamic> body) async {
    try {
      final r = await http
          .post(
            Uri.parse('$_base$path'),
            headers: ApiHeaders.json(),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200 || r.statusCode == 201) return null;
      return _err(r, 'Could not send. Try again.');
    } catch (_) {
      return 'No internet. Try again.';
    }
  }

  /// ✉️ students I may write to first (trainer: my class only; staff: everyone)
  static Future<List<Map<String, dynamic>>> people({
    String q = '',
    bool notJoined = false,
    String language = '',
  }) async {
    final query = {
      if (q.isNotEmpty) 'q': q,
      if (notJoined) 'notJoined': '1',
      if (language.isNotEmpty) 'language': language,
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    };
    final d = await _get('/people?${Uri(queryParameters: query).query}');
    final list = (d?['students'] as List?) ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// ✉️ open (or create) the student's chat for that class → chat id
  static Future<String> startChat(Map<String, dynamic> p) async {
    final r = await http
        .post(
          Uri.parse('$_base/start'),
          headers: ApiHeaders.json(),
          body: jsonEncode({
            'studentId': p['studentId'],
            'language': p['language'],
            'stage': p['stage'],
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw _err(r, 'Could not open the chat');
    final d = jsonDecode(r.body);
    return '${d['chat']['id']}';
  }

  static Future<Map<String, dynamic>?> list(
    ChatSide side, {
    Map<String, String> query = const {},
  }) {
    final path = side == ChatSide.student
        ? '/mine'
        : side == ChatSide.teacher
        ? '/trainer'
        : '/manager';
    final q = {...query, '_t': '${DateTime.now().millisecondsSinceEpoch}'};
    return _get('$path?${Uri(queryParameters: q).query}');
  }

  static Future<Map<String, dynamic>?> open(
    String id, {
    String? before,
  }) => _get(
    '/$id?${before != null ? 'before=${Uri.encodeQueryComponent(before)}&' : ''}_t=${DateTime.now().millisecondsSinceEpoch}',
  );

  static Future<String?> send(
    String id,
    String text, {
    bool internal = false,
  }) => _post('/$id/messages', {'text': text, if (internal) 'internal': true});

  static Future<String?> escalate(String id, String note) =>
      _post('/$id/escalate', {'note': note});

  static Future<String?> solve(String id, String note) =>
      _post('/$id/solve', {'note': note});
}

// =====================================================================
// helpers
// =====================================================================
List<Map<String, dynamic>> _maps(dynamic v) => ((v as List?) ?? const [])
    .whereType<Map>()
    .map((e) => Map<String, dynamic>.from(e))
    .toList();

String _when(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  if (DateUtils.isSameDay(d, now)) return DateFormat('h:mm a').format(d);
  if (DateUtils.isSameDay(d, now.subtract(const Duration(days: 1))))
    return 'Yesterday';
  return DateFormat('d MMM').format(d);
}

String _stageNo(dynamic st) => '${st ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');

String _roleLabel(String role) => role == 'teacher'
    ? 'Trainer'
    : role == 'manager'
    ? 'Manager'
    : role == 'admin'
    ? 'Admin'
    : role == 'student'
    ? 'Student'
    : '';

Widget _statusChip(Map<String, dynamic> c) {
  final st = '${c['status'] ?? ''}';
  if (st.isEmpty || st == 'open') return const SizedBox.shrink();
  final solved = st == 'solved';
  final color = solved ? _C.green : _C.purple;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withOpacity(.12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      solved ? 'SOLVED' : 'WITH MANAGER',
      style: GoogleFonts.poppins(
        color: color,
        fontSize: 8.5,
        fontWeight: FontWeight.w800,
        letterSpacing: .3,
      ),
    ),
  );
}

// =====================================================================
// LIST SCREEN
// =====================================================================
class StageChatListScreen extends StatefulWidget {
  final ChatSide side;
  final bool embedded; // inside a tab / admin shell → no back button
  const StageChatListScreen({
    super.key,
    required this.side,
    this.embedded = false,
  });

  @override
  State<StageChatListScreen> createState() => _StageChatListScreenState();
}

class _StageChatListScreenState extends State<StageChatListScreen> {
  List<Map<String, dynamic>> _chats = [];
  List<Map<String, dynamic>> _old = [];
  Map<String, dynamic> _counts = {};
  bool _loading = true;
  String _error = '';
  bool _showOld = false;
  String _filter = 'with_manager'; // staff: with_manager | all | solved
  String _query = '';
  // staff filters ('' = all)
  String _fLang = '';
  String _fMode = '';
  String _fStage = '';
  String _fSection = '';
  List<String> _sections = [];
  Timer? _searchDebounce;
  late final Worker _w;

  @override
  void initState() {
    super.initState();
    if (widget.side != ChatSide.staff) _filter = 'all';
    _load();
    _w = ever(StageChat.tick, (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _w.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = _chats.isEmpty && _old.isEmpty);
    try {
      final q = <String, String>{};
      if (widget.side == ChatSide.staff) {
        if (_filter != 'all') q['status'] = _filter;
        if (_query.trim().isNotEmpty) q['q'] = _query.trim();
        if (_fLang.isNotEmpty) q['language'] = _fLang;
        if (_fMode.isNotEmpty) q['mode'] = _fMode;
        if (_fStage.isNotEmpty) q['stage'] = _fStage;
        if (_fSection.isNotEmpty) q['section'] = _fSection;
      }
      final d = await StageChat.list(widget.side, query: q);
      if (!mounted || d == null) return;
      setState(() {
        _chats = _maps(d['chats']);
        _old = _maps(d['old']);
        _counts = d['counts'] is Map
            ? Map<String, dynamic>.from(d['counts'])
            : {};
        _sections =
            ((d['sections'] as List?) ?? const [])
                .map((e) => '$e')
                .where((e) => e.trim().isNotEmpty)
                .toList()
              ..sort();
        _error = '';
        _loading = false;
      });
      StageChat.refreshUnread();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_chats.isEmpty) _error = '$e';
      });
    }
  }

  Widget _newChatButton(BuildContext context) => Material(
    color: _C.navy,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final res = await showModalBottomSheet<Map<String, String>>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => StageChatNewSheet(side: widget.side),
        );
        if (res == null || !mounted) return;
        await Get.to(
          () => StageChatScreen(
            id: res['id']!,
            side: widget.side,
            draft: res['draft'] ?? '',
          ),
        );
        _load(quiet: true);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.16),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.edit_square,
                color: Colors.white,
                size: 19,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Message a student',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    widget.side == ChatSide.teacher
                        ? 'Didn\'t join today? Ask them why.'
                        : 'Write to any student first.',
                    style: GoogleFonts.poppins(
                      color: Colors.white.withOpacity(.8),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white),
          ],
        ),
      ),
    ),
  );

  void _open(Map<String, dynamic> c) {
    Get.to(
      () => StageChatScreen(id: '${c['id']}', side: widget.side),
    )?.then((_) => _load(quiet: true));
  }

  String get _title => widget.side == ChatSide.student
      ? 'Message my trainer'
      : widget.side == ChatSide.teacher
      ? 'Student chats'
      : 'Student chats';

  @override
  Widget build(BuildContext context) {
    final list = _showOld ? _old : _chats;
    final body = RefreshIndicator(
      color: _C.navy,
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _hint(context),
                  const SizedBox(height: 12),
                  // ✉️ trainer / manager writes first
                  if (widget.side != ChatSide.student && !_showOld) ...[
                    _newChatButton(context),
                    const SizedBox(height: 12),
                  ],
                  if (widget.side == ChatSide.staff) ...[
                    _staffFilters(context),
                    const SizedBox(height: 12),
                  ] else if (_old.isNotEmpty) ...[
                    Row(
                      children: [
                        _tab(
                          context,
                          'Current',
                          !_showOld,
                          () => setState(() => _showOld = false),
                        ),
                        const SizedBox(width: 8),
                        _tab(
                          context,
                          'Old stages • ${_old.length}',
                          _showOld,
                          () => setState(() => _showOld = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(
                        child: CircularProgressIndicator(color: _C.navy),
                      ),
                    )
                  else if (_error.isNotEmpty)
                    _empty(context, Icons.wifi_off_rounded, _error)
                  else if (list.isEmpty)
                    _empty(
                      context,
                      Icons.forum_outlined,
                      widget.side == ChatSide.student
                          ? (_showOld
                                ? 'No old chats.'
                                : 'No class yet. When your stage starts, you can message your trainer here.')
                          : widget.side == ChatSide.teacher
                          ? (_showOld
                                ? 'No old chats.'
                                : 'No messages from your students yet.')
                          : (_filter == 'with_manager'
                                ? 'Nothing is waiting for you 🎉'
                                : 'No chats.'),
                    )
                  else
                    ...list.map((c) => _card(context, c)),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) return Container(color: _C.bg(context), child: body);
    return Scaffold(
      backgroundColor: _C.bg(context),
      appBar: AppBar(
        backgroundColor: _C.bg(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          _title,
          style: GoogleFonts.poppins(
            color: _C.text(context),
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: IconThemeData(color: _C.text(context)),
      ),
      body: body,
    );
  }

  Widget _hint(BuildContext context) {
    final text = widget.side == ChatSide.student
        ? 'Can\'t attend, want another batch, any doubt — write to your trainer here. The manager may also answer.'
        : widget.side == ChatSide.teacher
        ? 'Reply to your students. Can\'t decide? Open the chat and tap "Send to manager".'
        : 'You see every student ↔ trainer chat. "Waiting" = trainers sent it to you.';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_C.deepNavy, _C.navy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.forum_rounded,
              color: Colors.white,
              size: 21,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                color: Colors.white.withOpacity(.9),
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _staffFilters(BuildContext context) {
    final waiting = int.tryParse('${_counts['withManager'] ?? 0}') ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _tab(
              context,
              'Waiting${waiting > 0 ? ' • $waiting' : ''}',
              _filter == 'with_manager',
              () {
                setState(() => _filter = 'with_manager');
                _load();
              },
            ),
            const SizedBox(width: 8),
            _tab(context, 'All', _filter == 'all', () {
              setState(() => _filter = 'all');
              _load();
            }),
            const SizedBox(width: 8),
            _tab(context, 'Solved', _filter == 'solved', () {
              setState(() => _filter = 'solved');
              _load();
            }),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          onChanged: (v) {
            _query = v;
            _searchDebounce?.cancel();
            _searchDebounce = Timer(
              const Duration(milliseconds: 450),
              () => _load(),
            );
          },
          style: GoogleFonts.poppins(fontSize: 12.5, color: _C.text(context)),
          decoration: InputDecoration(
            hintText: 'Search student name',
            hintStyle: GoogleFonts.poppins(
              fontSize: 12,
              color: _C.muted(context),
            ),
            prefixIcon: Icon(Icons.search_rounded, color: _C.muted(context)),
            filled: true,
            fillColor: _C.surface(context),
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        // 🎛 Language • Online/Offline • Stage • Section
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _pick(context, Icons.translate_rounded, 'Language', _fLang, {
                '': 'All languages',
                'English': 'English',
                'Hindi': 'Hindi',
              }, (v) => _fLang = v),
              _pick(
                context,
                Icons.wifi_rounded,
                'Mode',
                _fMode,
                {
                  '': 'Online + offline',
                  'online': 'Online',
                  'offline': 'Offline',
                },
                (v) {
                  _fMode = v;
                  if (v == 'offline') _fSection = '';
                },
              ),
              _pick(context, Icons.layers_rounded, 'Stage', _fStage, {
                '': 'All stages',
                for (var n = 1; n <= 7; n++) 'stage$n': 'Stage $n',
              }, (v) => _fStage = v),
              if (_fMode != 'offline' && _fLang != 'Hindi')
                _pick(context, Icons.groups_rounded, 'Stream', _fSection, {
                  '': 'All streams',
                  for (final s in _sections) s: '${StreamNames.of(s)}',
                }, (v) => _fSection = v),
              if (_fLang.isNotEmpty ||
                  _fMode.isNotEmpty ||
                  _fStage.isNotEmpty ||
                  _fSection.isNotEmpty)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _fLang = '';
                      _fMode = '';
                      _fStage = '';
                      _fSection = '';
                    });
                    _load();
                  },
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _C.red,
                  ),
                  label: Text(
                    'Clear',
                    style: GoogleFonts.poppins(
                      color: _C.red,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// one filter "chip" that opens a small menu
  Widget _pick(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    Map<String, String> options,
    void Function(String) set,
  ) {
    final on = value.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: PopupMenuButton<String>(
        tooltip: label,
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onSelected: (v) {
          setState(() => set(v));
          _load();
        },
        itemBuilder: (_) => options.entries
            .map(
              (e) => PopupMenuItem<String>(
                value: e.key,
                child: Row(
                  children: [
                    Icon(
                      e.key == value
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 17,
                      color: e.key == value ? _C.navy : Colors.grey,
                    ),
                    const SizedBox(width: 9),
                    Text(e.value, style: GoogleFonts.poppins(fontSize: 12.5)),
                  ],
                ),
              ),
            )
            .toList(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: on ? _C.navy : _C.surface(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? _C.navy : _C.border(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: on ? Colors.white : _C.navy),
              const SizedBox(width: 6),
              Text(
                on ? options[value] ?? value : label,
                style: GoogleFonts.poppins(
                  color: on ? Colors.white : _C.text(context),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 17,
                color: on ? Colors.white : _C.muted(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    String label,
    bool sel,
    VoidCallback onTap,
  ) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? _C.navy : _C.surface(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: sel ? _C.navy : _C.border(context)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: sel ? Colors.white : _C.text(context),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );

  Widget _card(BuildContext context, Map<String, dynamic> c) {
    final timing = _shortTiming(c['batchTime']);
    final unread = int.tryParse('${c['unread'] ?? 0}') ?? 0;
    final student = widget.side == ChatSide.student;
    final title = student
        ? '${c['language']} • Stage ${_stageNo(c['stage'])}'
        : '${c['studentName'] ?? 'Student'}';
    final trainers = ((c['trainerNames'] as List?) ?? const []).join(', ');
    final sub = student
        ? (trainers.isNotEmpty
              ? 'Trainer: $trainers'
              : '${c['classLabel'] ?? ''}')
        : '${c['classLabel'] ?? ''}';
    final last = '${c['lastText'] ?? ''}';
    final fromRole = _roleLabel('${c['lastFrom'] ?? ''}');
    final closed = c['closed'] == true;
    // 📞 admin / manager only — trainers never see a student's number
    final phone = widget.side == ChatSide.staff
        ? '${c['studentPhone'] ?? ''}'
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: _C.surface(context),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _open(c),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: unread > 0 ? _C.teal : _C.border(context),
                width: unread > 0 ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: (closed ? _C.muted(context) : _C.teal)
                      .withOpacity(.15),
                  child: student
                      ? Icon(
                          closed ? Icons.history_rounded : Icons.forum_rounded,
                          color: closed ? _C.muted(context) : _C.navy,
                          size: 20,
                        )
                      : Text(
                          title.trim().isEmpty
                              ? 'S'
                              : title.trim()[0].toUpperCase(),
                          style: GoogleFonts.poppins(
                            color: _C.navy,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: _C.text(context),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            _when(c['lastMessageAt']),
                            style: GoogleFonts.poppins(
                              color: _C.muted(context),
                              fontSize: 9.5,
                            ),
                          ),
                          // 📞 tap → phone dialer with the student's number
                          if (phone.replaceAll(RegExp(r'[^0-9]'), '').length >=
                              10) ...[
                            const SizedBox(width: 8),
                            Tooltip(
                              message: 'Call $phone',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => launchUrl(
                                  Uri(
                                    scheme: 'tel',
                                    path: phone.replaceAll(
                                      RegExp(r'[^0-9+]'),
                                      '',
                                    ),
                                  ),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: _C.green.withOpacity(.10),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.call_rounded,
                                    size: 15,
                                    color: _C.green,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        sub,
                        softWrap: true,
                        style: GoogleFonts.poppins(
                          color: _C.muted(context),
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      // 🕐 which class timing this student attends (trainer + admin)
                      if (!student && timing.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        _timingPill(context, timing),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              last.isEmpty
                                  ? (student
                                        ? 'Tap to write to your trainer'
                                        : '—')
                                  : '${fromRole.isNotEmpty ? '$fromRole: ' : ''}$last',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: _C.text(context),
                                fontSize: 11,
                                fontWeight: unread > 0
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                height: 1.35,
                              ),
                            ),
                          ),
                          if (!student) ...[
                            const SizedBox(width: 6),
                            _statusChip(c),
                          ],
                          if (unread > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _C.red,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '$unread',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (closed)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Old stage • read only',
                            style: GoogleFonts.poppins(
                              color: _C.amber,
                              fontSize: 9.5,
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
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 50),
    child: Column(
      children: [
        Icon(icon, size: 44, color: _C.navy.withOpacity(.45)),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: _C.text(context),
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
      ],
    ),
  );
}

// =====================================================================
// ONE CHAT
// =====================================================================
class StageChatScreen extends StatefulWidget {
  final String id;
  final ChatSide side;
  final String draft; // ✉️ ready-made first message (staff can edit it)
  const StageChatScreen({
    super.key,
    required this.id,
    required this.side,
    this.draft = '',
  });

  @override
  State<StageChatScreen> createState() => _StageChatScreenState();
}

class _StageChatScreenState extends State<StageChatScreen> {
  Map<String, dynamic> _chat = {};
  List<Map<String, dynamic>> _msgs = [];
  bool _more = false;
  bool _loading = true;
  bool _sending = false;
  bool _note = false; // staff: note only the trainer sees
  String _error = '';
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  late final Worker _w;

  bool get _staff => widget.side == ChatSide.staff;
  bool get _trainer => widget.side == ChatSide.teacher;

  @override
  void initState() {
    super.initState();
    if (widget.draft.isNotEmpty) _input.text = widget.draft;
    _load(scrollDown: true);
    _w = ever(StageChat.tick, (_) => _load(quiet: true));
    _poll = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _load(quiet: true),
    );
  }

  @override
  void dispose() {
    _w.dispose();
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    StageChat.refreshUnread();
    super.dispose();
  }

  Future<void> _load({bool quiet = false, bool scrollDown = false}) async {
    try {
      final d = await StageChat.open(widget.id);
      if (!mounted || d == null) return;
      final atBottom =
          !_scroll.hasClients ||
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 80;
      final before = _msgs.length;
      setState(() {
        _chat = d['chat'] is Map ? Map<String, dynamic>.from(d['chat']) : {};
        // keep older pages already loaded
        final fresh = _maps(d['messages']);
        final freshIds = fresh.map((m) => m['id']).toSet();
        final older = _msgs.where((m) => !freshIds.contains(m['id'])).toList();
        final firstFresh = fresh.isEmpty
            ? null
            : DateTime.tryParse('${fresh.first['at']}');
        _msgs = [
          ...older.where(
            (m) =>
                firstFresh == null ||
                (DateTime.tryParse('${m['at']}')?.isBefore(firstFresh) ??
                    false),
          ),
          ...fresh,
        ];
        if (before == 0) _more = d['more'] == true;
        _loading = false;
        _error = '';
      });
      if (scrollDown || (atBottom && _msgs.length != before)) _jumpDown();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_msgs.isEmpty) _error = '$e';
      });
    }
  }

  Future<void> _loadOlder() async {
    if (_msgs.isEmpty) return;
    try {
      final d = await StageChat.open(widget.id, before: '${_msgs.first['at']}');
      if (!mounted || d == null) return;
      setState(() {
        _msgs = [..._maps(d['messages']), ..._msgs];
        _more = d['more'] == true;
      });
    } catch (_) {}
  }

  void _jumpDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final err = await StageChat.send(
      widget.id,
      text,
      internal: _staff && _note,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (err != null) {
      _toast(err, error: true);
      return;
    }
    _input.clear();
    await _load(scrollDown: true);
  }

  /// 🧾 nice bottom sheet: icon, title, quick reasons, note, big button
  Future<String?> _askNote({
    required IconData icon,
    required Color color,
    required String title,
    required String info,
    required String hint,
    required String button,
    required List<String> quick,
  }) {
    final ctrl = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                decoration: BoxDecoration(
                  color: _C.surface(ctx),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: _C.border(ctx),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: color.withOpacity(.12),
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: Icon(icon, color: color, size: 25),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: GoogleFonts.poppins(
                                      color: _C.text(ctx),
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${_chat['studentName'] ?? ''} • ${_chat['classLabel'] ?? ''}',
                                    maxLines: 2,
                                    style: GoogleFonts.poppins(
                                      color: _C.muted(ctx),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: color.withOpacity(.08),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 16,
                                color: color,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  info,
                                  style: GoogleFonts.poppins(
                                    color: _C.text(ctx),
                                    fontSize: 11,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Quick reason',
                          style: GoogleFonts.poppins(
                            color: _C.text(ctx),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: quick.map((q) {
                            final sel = ctrl.text == q;
                            return InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => setS(() => ctrl.text = q),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: sel ? color : _C.soft(ctx),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: sel ? color : _C.border(ctx),
                                  ),
                                ),
                                child: Text(
                                  q,
                                  style: GoogleFonts.poppins(
                                    color: sel ? Colors.white : _C.text(ctx),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: ctrl,
                          maxLines: 3,
                          minLines: 2,
                          maxLength: 500,
                          onChanged: (_) => setS(() {}),
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            color: _C.text(ctx),
                          ),
                          decoration: InputDecoration(
                            hintText: hint,
                            hintStyle: GoogleFonts.poppins(
                              fontSize: 11.5,
                              color: _C.muted(ctx),
                            ),
                            filled: true,
                            fillColor: _C.soft(ctx),
                            counterStyle: GoogleFonts.poppins(
                              fontSize: 9,
                              color: _C.muted(ctx),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: OutlinedButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: _C.border(ctx)),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: Text(
                                    'Cancel',
                                    style: GoogleFonts.poppins(
                                      color: _C.text(ctx),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: SizedBox(
                                height: 48,
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      Navigator.pop(ctx, ctrl.text.trim()),
                                  icon: Icon(icon, size: 19),
                                  label: Text(
                                    button,
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: color,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _escalate() async {
    final note = await _askNote(
      icon: Icons.forward_to_inbox_rounded,
      color: _C.purple,
      title: 'Send to manager',
      info:
          'The manager gets a notification and can reply here. You will see the reply. The student is not told it was sent.',
      hint: 'Why? (optional) — e.g. "Wants one week leave"',
      button: 'Send to manager',
      quick: const [
        'Wants leave',
        'Batch change',
        'Fee question',
        'Complaint',
        'I can\'t decide this',
      ],
    );
    if (note == null) return;
    final err = await StageChat.escalate(widget.id, note);
    if (!mounted) return;
    _toast(
      err ?? 'Sent to the manager. You\'ll see their reply here.',
      error: err != null,
    );
    _load(scrollDown: true);
  }

  Future<void> _solve() async {
    final note = await _askNote(
      icon: Icons.check_circle_rounded,
      color: _C.green,
      title: 'Mark as solved',
      info: 'The trainer sees "Solved" and your note. The student is NOT told.',
      hint: 'Note for the trainer (optional) — e.g. "I called him, solved"',
      button: 'Mark solved',
      quick: const [
        'Called the student — solved',
        'Leave approved',
        'Batch changed',
        'Fee issue cleared',
        'No action needed',
      ],
    );
    if (note == null) return;
    final err = await StageChat.solve(widget.id, note);
    if (!mounted) return;
    _toast(
      err ??
          'Marked as solved. The trainer can see it (the student is not told).',
      error: err != null,
    );
    _load(scrollDown: true);
  }

  void _toast(String m, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(m), backgroundColor: error ? _C.red : _C.navy),
    );
  }

  @override
  Widget build(BuildContext context) {
    final student = widget.side == ChatSide.student;
    final title = student
        ? '${_chat['language'] ?? ''} • Stage ${_stageNo(_chat['stage'])}'
        : '${_chat['studentName'] ?? 'Chat'}';
    final trainers = ((_chat['trainerNames'] as List?) ?? const []).join(', ');
    final timing = _shortTiming(_chat['batchTime']);
    final sub = student
        ? (trainers.isNotEmpty ? 'Trainer: $trainers' : '')
        : '${_chat['classLabel'] ?? ''}${timing.isNotEmpty ? ' • 🕐 $timing' : ''}';
    final phone = '${_chat['studentPhone'] ?? ''}';
    final canWrite = _chat['canWrite'] == true;
    final status = '${_chat['status'] ?? ''}';

    return Scaffold(
      backgroundColor: _C.bg(context),
      appBar: AppBar(
        backgroundColor: _C.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: _C.text(context)),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: _C.text(context),
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (sub.isNotEmpty)
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: _C.muted(context),
                  fontSize: 10,
                ),
              ),
          ],
        ),
        actions: [
          if (_staff && phone.isNotEmpty)
            IconButton(
              tooltip: 'Call $phone',
              icon: const Icon(Icons.call_rounded, color: _C.green),
              onPressed: () => launchUrl(Uri.parse('tel:$phone')),
            ),
          if (_trainer && canWrite && status != 'with_manager')
            TextButton.icon(
              onPressed: _escalate,
              icon: const Icon(
                Icons.forward_to_inbox_rounded,
                size: 18,
                color: _C.purple,
              ),
              label: Text(
                'Manager',
                style: GoogleFonts.poppins(
                  color: _C.purple,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (_staff && status != 'solved')
            TextButton.icon(
              onPressed: _solve,
              icon: const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: _C.green,
              ),
              label: Text(
                'Solved',
                style: GoogleFonts.poppins(
                  color: _C.green,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (!student && (status == 'with_manager' || status == 'solved'))
            _statusBanner(context, status),
          if (_chat['closed'] == true)
            Container(
              width: double.infinity,
              color: _C.amber.withOpacity(.12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                student
                    ? 'This is your old stage chat — read only. Write in your current stage chat.'
                    : 'Old stage — the student moved on. Read only.',
                style: GoogleFonts.poppins(
                  color: _C.amber,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: _C.navy))
                : _error.isNotEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(color: _C.text(context)),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: _msgs.length + 2,
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return _more
                            ? Center(
                                child: TextButton(
                                  onPressed: _loadOlder,
                                  child: const Text('Load older messages'),
                                ),
                              )
                            : _intro(context);
                      }
                      if (i == _msgs.length + 1)
                        return const SizedBox(height: 4);
                      return _bubble(context, _msgs[i - 1]);
                    },
                  ),
          ),
          if (canWrite) _composer(context),
        ],
      ),
    );
  }

  Widget _statusBanner(BuildContext context, String status) {
    final solved = status == 'solved';
    final who = solved
        ? '${_chat['solvedByName'] ?? ''}'
        : '${_chat['escalatedByName'] ?? ''}';
    return Container(
      width: double.infinity,
      color: (solved ? _C.green : _C.purple).withOpacity(.12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(
            solved
                ? Icons.check_circle_rounded
                : Icons.forward_to_inbox_rounded,
            size: 16,
            color: solved ? _C.green : _C.purple,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              solved
                  ? 'Solved${who.isNotEmpty ? ' by $who' : ''} • ${_when(_chat['solvedAt'])} (student is not told)'
                  : 'With the manager${who.isNotEmpty ? ' • sent by $who' : ''}',
              style: GoogleFonts.poppins(
                color: solved ? _C.green : _C.purple,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _intro(BuildContext context) {
    if (_msgs.isNotEmpty) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
      child: Column(
        children: [
          Icon(
            Icons.waving_hand_rounded,
            size: 36,
            color: _C.navy.withOpacity(.5),
          ),
          const SizedBox(height: 10),
          Text(
            widget.side == ChatSide.student
                ? 'Write to your trainer — e.g. "I can\'t attend class tomorrow".'
                : 'No messages yet.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: _C.muted(context),
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(BuildContext context, Map<String, dynamic> m) {
    final kind = '${m['kind'] ?? 'text'}';
    final role = '${m['role'] ?? ''}';
    final internal = m['internal'] == true;

    // 📨 sent to manager / ✅ solved → small line in the middle
    if (kind == 'escalated' || kind == 'solved' || role == 'system') {
      final solved = kind == 'solved';
      final c = solved ? _C.green : _C.purple;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: c.withOpacity(.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${solved ? '✅' : '📨'} ${m['text'] ?? ''} — ${m['byName'] ?? ''} • ${_when(m['at'])}',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: c,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ),
      );
    }

    // "mine" = my own side (student: me; trainer: any trainer; staff: any manager/admin)
    final mine = widget.side == ChatSide.student
        ? role == 'student'
        : widget.side == ChatSide.teacher
        ? role == 'teacher'
        : (role == 'manager' || role == 'admin');
    final bubbleColor = internal
        ? _C.noteBg
        : mine
        ? _C.navy
        : role == 'manager' || role == 'admin'
        ? _C.purple.withOpacity(.12)
        : _C.surface(context);
    final textColor = internal
        ? const Color(0xFF5B4300)
        : (mine ? Colors.white : _C.text(context));
    final who = role == 'student'
        ? (widget.side == ChatSide.student
              ? 'You'
              : '${m['byName'] ?? 'Student'}')
        : '${_roleLabel(role)}${(m['byName'] ?? '').toString().isNotEmpty ? ' • ${m['byName']}' : ''}';

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * .78 > 520
              ? 520
              : MediaQuery.of(context).size.width * .78,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          border: internal
              ? Border.all(color: _C.noteBorder)
              : (!mine ? Border.all(color: _C.border(context)) : null),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (internal) ...[
                  const Icon(
                    Icons.lock_rounded,
                    size: 11,
                    color: Color(0xFF8A6A00),
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    internal ? '$who • only trainer & manager see this' : who,
                    style: GoogleFonts.poppins(
                      color: internal
                          ? const Color(0xFF8A6A00)
                          : mine
                          ? Colors.white.withOpacity(.75)
                          : (role == 'manager' || role == 'admin'
                                ? _C.purple
                                : _C.teal),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            SelectableText(
              '${m['text'] ?? ''}',
              style: GoogleFonts.poppins(
                color: textColor,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                _when(m['at']),
                style: GoogleFonts.poppins(
                  color: mine && !internal
                      ? Colors.white.withOpacity(.65)
                      : _C.muted(context),
                  fontSize: 9,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _composer(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: _C.surface(context),
          border: Border(top: BorderSide(color: _C.border(context))),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_staff)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    _modeChip(
                      'Reply to student',
                      !_note,
                      _C.navy,
                      () => setState(() => _note = false),
                    ),
                    const SizedBox(width: 6),
                    _modeChip(
                      '🔒 Note for trainer',
                      _note,
                      _C.amber,
                      () => setState(() => _note = true),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: _C.text(context),
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: _note
                          ? 'Note only the trainer sees…'
                          : widget.side == ChatSide.student
                          ? 'Message your trainer…'
                          : 'Reply…',
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 12.5,
                        color: _C.muted(context),
                      ),
                      filled: true,
                      fillColor: _note ? _C.noteBg : _C.soft(context),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: _note ? _C.amber : _C.navy,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _sending ? null : _send,
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: _sending
                          ? const Padding(
                              padding: EdgeInsets.all(13),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeChip(String label, bool sel, Color color, VoidCallback onTap) =>
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: sel ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sel ? color : _C.border(context)),
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              color: sel ? Colors.white : _C.text(context),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
}

// 🕐 "05:30 AM - 07:00 AM" → "5:30 – 7:00 AM"  ("06:30 PM - 08:00 PM" → "6:30 – 8:00 PM")
String _shortTiming(dynamic raw) {
  final t = '${raw ?? ''}'.trim();
  if (t.isEmpty) return '';
  final m = RegExp(
    r'^0?(\d{1,2}:\d{2})\s*(AM|PM)\s*-\s*0?(\d{1,2}:\d{2})\s*(AM|PM)$',
    caseSensitive: false,
  ).firstMatch(t);
  if (m == null) return t;
  final a = m.group(2)!.toUpperCase(), b = m.group(4)!.toUpperCase();
  return a == b
      ? '${m.group(1)} – ${m.group(3)} $b'
      : '${m.group(1)} $a – ${m.group(3)} $b';
}

Widget _timingPill(BuildContext context, String timing) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
  decoration: BoxDecoration(
    color: _C.teal.withOpacity(.12),
    borderRadius: BorderRadius.circular(20),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.schedule_rounded, size: 11, color: _C.teal),
      const SizedBox(width: 4),
      Text(
        timing,
        style: GoogleFonts.poppins(
          color: _C.teal,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  ),
);

// =====================================================================
// ✉️ PICK A STUDENT  (trainer: own class • manager/admin: everyone)
// =====================================================================
class StageChatNewSheet extends StatefulWidget {
  final ChatSide side;
  const StageChatNewSheet({super.key, required this.side});

  @override
  State<StageChatNewSheet> createState() => _StageChatNewSheetState();
}

class _StageChatNewSheetState extends State<StageChatNewSheet> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _list = [];
  bool _loading = true;
  bool _notJoined = false;
  String _lang = '';
  String _error = '';
  String _opening = '';

  static const _askWhy =
      "Hi, you didn't join today's class. Is everything OK? Please tell me the reason.";

  bool get _staff => widget.side == ChatSide.staff;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final l = await StageChat.people(
        q: _q.text.trim(),
        notJoined: _notJoined,
        language: _lang,
      );
      if (!mounted) return;
      setState(() {
        _list = l;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _pick(Map<String, dynamic> p) async {
    if (_opening.isNotEmpty) return;
    final key = '${p['studentId']}${p['stage']}${p['language']}';
    setState(() => _opening = key);
    try {
      final id = (p['chatId'] ?? '').toString().isNotEmpty
          ? '${p['chatId']}'
          : await StageChat.startChat(p);
      if (!mounted) return;
      Navigator.pop(context, {
        'id': id,
        // not joined today → a ready "why?" message (they can edit it)
        'draft': p['joinedToday'] == true ? '' : _askWhy,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _opening = '');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: _C.red));
    }
  }

  Widget _chip(String label, bool on, VoidCallback tap, {Color? color}) {
    final c = color ?? _C.navy;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? c : _C.soft(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? c : _C.border(context)),
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              color: on ? Colors.white : _C.text(context),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: h * .82,
        decoration: BoxDecoration(
          color: _C.surface(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: _C.border(context),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Message a student',
                          style: GoogleFonts.poppins(
                            color: _C.text(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          _staff
                              ? 'Search any student by name or phone'
                              : 'Students of your class',
                          style: GoogleFonts.poppins(
                            color: _C.muted(context),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: _C.muted(context)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: TextField(
                controller: _q,
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 400), _load);
                },
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  color: _C.text(context),
                ),
                decoration: InputDecoration(
                  hintText: _staff ? 'Name or phone…' : 'Student name…',
                  hintStyle: GoogleFonts.poppins(
                    fontSize: 13,
                    color: _C.muted(context),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: _C.muted(context),
                  ),
                  filled: true,
                  fillColor: _C.soft(context),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: _C.border(context)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: _C.border(context)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _C.navy, width: 1.5),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip('All', !_notJoined, () {
                    setState(() => _notJoined = false);
                    _load();
                  }),
                  _chip('Not joined today', _notJoined, () {
                    setState(() => _notJoined = true);
                    _load();
                  }, color: _C.red),
                  if (_staff) ...[
                    const SizedBox(width: 8),
                    for (final l in const ['', 'English', 'Hindi'])
                      _chip(l.isEmpty ? 'Both languages' : l, _lang == l, () {
                        setState(() => _lang = l);
                        _load();
                      }, color: _C.purple),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: _C.navy),
                    )
                  : _error.isNotEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(color: _C.muted(context)),
                        ),
                      ),
                    )
                  : _list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _notJoined
                              ? 'Everyone joined today 🎉'
                              : 'No students found.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(color: _C.muted(context)),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: _list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _row(_list[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final name = '${p['name'] ?? 'Student'}';
    final joined = p['joinedToday'] == true;
    final timing = _shortTiming(p['batchTime']);
    final phone = '${p['phone'] ?? ''}';
    final busy = _opening == '${p['studentId']}${p['stage']}${p['language']}';
    return Material(
      color: _C.soft(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _pick(p),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _C.border(context)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: _C.teal.withOpacity(.18),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'S',
                  style: GoogleFonts.poppins(
                    color: _C.navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: _C.text(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${p['classLabel'] ?? ''}${_staff && phone.isNotEmpty ? ' • $phone' : ''}',
                      softWrap: true,
                      style: GoogleFonts.poppins(
                        color: _C.muted(context),
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (timing.isNotEmpty) _timingPill(context, timing),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: (joined ? _C.green : _C.red).withOpacity(
                              .12,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            joined ? 'Joined today' : 'Not joined today',
                            style: GoogleFonts.poppins(
                              color: joined ? _C.green : _C.red,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _C.navy,
                      ),
                    )
                  : Icon(
                      (p['chatId'] ?? '').toString().isNotEmpty
                          ? Icons.forum_rounded
                          : Icons.send_rounded,
                      color: _C.navy,
                      size: 20,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
