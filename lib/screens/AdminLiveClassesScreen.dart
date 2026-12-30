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

String _stageLabel(String s) => s.replaceAll('stage', 'Stage ');

String _title(Map r) {
  if (r['kind'] == 'special') return 'Surendra Sir Special Class';
  final parts = <String>[
    (r['language'] ?? '').toString(),
    _stageLabel((r['stage'] ?? '').toString()),
    if ((r['section'] ?? '').toString().isNotEmpty)
      StreamNames.of('${r['section']}'),
  ];
  return parts.where((e) => e.isNotEmpty).join(' • ');
}

Color _colorOf(Map r) {
  if (r['kind'] == 'special') return _purple;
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
  String _filter = 'all'; // all | English | Hindi | offline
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
                          '${_rooms.length} ${_rooms.length == 1 ? 'class' : 'classes'} live now',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '$students people inside • you join hidden, mic off',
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
            else
              ...list.map(_card),
          ],
        ),
      ),
    );
  }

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
                      '  •  $n inside${mins != null ? '  •  ${mins}m' : ''}${r['mode'] == 'offline' ? '  •  Offline' : ''}',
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
          ElevatedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _ObserveClassScreen(
                  room: r['name'].toString(),
                  title: _title(r),
                  color: c,
                  info: Map<String, dynamic>.from(r),
                ),
              ),
            ),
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
  const _ObserveClassScreen({
    required this.room,
    required this.title,
    required this.color,
    this.info = const {},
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

  /// 🎙 First tap: ask → become visible + mic ON. Then: mic on / off. "Stop" → hidden again.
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
          'The trainer and students will HEAR your voice.\n\nYour name and profile stay hidden — you are not shown in their list.',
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
        ? _toast('🎙 Mic on — they hear you, your name stays hidden')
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
      onTap: () => Navigator.pop(context),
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
