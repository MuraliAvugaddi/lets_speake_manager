// =========================================================================
// 🎧 LIVE ROOM — our own audio classes on LiveKit (replaces Stream Video)
//
// This file gives the SAME names the class screens already use
// (StreamVideo, Call, CallState, CallParticipantState, CallConnectOptions …),
// so the screens and their UI stay exactly as they are. Only the import
// line changes:
//   import 'package:stream_video_flutter/stream_video_flutter.dart';
//   →  import 'package:lets_speake_manager/rtc/live_room.dart';
//
// Under the hood:
//   • join          → our server gives a LiveKit token for that class → connect
//   • mic on/off    → LiveKit microphone (audio only, camera never used)
//   • update(custom)→ trainer's mic lock + practice state → room metadata
//   • kick / mute / end → our server (only trainers and admins may)
// Made for big classes: audio only, silence is not sent (DTX), screen updates
// are batched so 2,000 people in one room don't freeze the phone.
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:lets_speake_manager/Api/ApiendPoints.dart';

// -------------------------------------------------------------------------
// Server calls (login token from storage, same as the rest of the app)
// -------------------------------------------------------------------------
Map<String, String> _headers() {
  final t = (GetStorage().read('token') ?? '').toString();
  return {
    'Content-Type': 'application/json',
    if (t.isNotEmpty) 'Authorization': 'Bearer $t',
  };
}

Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
  final res = await http
      .post(Uri.parse('${ApiEndpoints.baseUrl}$path'), headers: _headers(), body: jsonEncode(body))
      .timeout(const Duration(seconds: 20));
  Map<String, dynamic> data = {};
  try {
    final d = jsonDecode(res.body);
    if (d is Map) data = Map<String, dynamic>.from(d);
  } catch (_) {}
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw Exception((data['error'] ?? data['message'] ?? 'Server error ${res.statusCode}').toString());
  }
  return data;
}

// -------------------------------------------------------------------------
// Small types with the old names
// -------------------------------------------------------------------------
enum Priority { verbose, debug, info, warning, error }

enum TrackType { audio, video, screenShare }

// -------------------------------------------------------------------------
// 🛟 Phone (Android): class keeps running with the screen off / other app open,
// and pauses by itself during a phone or WhatsApp call (MainActivity.kt)
// -------------------------------------------------------------------------
bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class _Native {
  static const MethodChannel _ch = MethodChannel('letsspeak/class_service');
  static bool _on = false;

  static Future<void> keepAlive(bool on) async {
    if (!_isAndroid || on == _on) return;
    _on = on;
    try {
      if (on) {
        await _ch.invokeMethod('start', {
          'title': "Let's Speak • Live class",
          'text': 'The class is running. Tap to go back.',
        });
      } else {
        await _ch.invokeMethod('stop');
      }
    } catch (e) {
      debugPrint('Class background service: $e');
    }
  }

  static Future<({bool inCall, int mode})> callState({required bool myMicOn}) async {
    if (!_isAndroid) return (inCall: false, mode: -1);
    try {
      final m = await _ch.invokeMethod<Map<dynamic, dynamic>>('callState', {'micOn': myMicOn});
      return (inCall: m?['phoneCall'] == true || m?['voipCall'] == true, mode: (m?['mode'] as int?) ?? -1);
    } catch (_) {
      return (inCall: false, mode: -1);
    }
  }

  static Future<void> restoreMode() async {
    if (!_isAndroid) return;
    try {
      await _ch.invokeMethod('restoreMode');
    } catch (_) {}
  }
}

class StreamVideoOptions {
  final Priority? logPriority;
  const StreamVideoOptions({this.logPriority});
}

class User {
  final String id;
  final String name;
  const User._(this.id, this.name);
  factory User.regular({required String userId, String? name, String? role, String? image}) =>
      User._(userId, name ?? '');
}

class StreamCallType {
  const StreamCallType._();
  factory StreamCallType.defaultType() => const StreamCallType._();
}

class TrackOption {
  final bool isOn;
  const TrackOption._(this.isOn);
  factory TrackOption.enabled() => const TrackOption._(true);
  factory TrackOption.disabled() => const TrackOption._(false);
}

class CallConnectOptions {
  final TrackOption camera;
  final TrackOption microphone;
  const CallConnectOptions({
    this.camera = const TrackOption._(false),
    this.microphone = const TrackOption._(false),
  });
}

class Result<T> {
  final T? data;
  final Object? error;
  const Result._(this.data, this.error);
  static Result<R> success<R>([R? data]) => Result<R>._(data, null);
  static Result<R> failure<R>(Object error) => Result<R>._(null, error);
  bool get isSuccess => error == null;
  bool get isFailure => error != null;
  @override
  String toString() => isSuccess ? 'Success' : 'Failure($error)';
}

class CallStatus {
  final String name; // Idle, Connecting, Connected, Reconnecting, Disconnected
  const CallStatus._(this.name);
  static const idle = CallStatus._('Idle');
  static const connecting = CallStatus._('Connecting');
  static const connected = CallStatus._('Connected');
  static const reconnecting = CallStatus._('Reconnecting');
  static const disconnected = CallStatus._('Disconnected');
  bool get isIdle => name == 'Idle';
  bool get isConnecting => name == 'Connecting';
  bool get isConnected => name == 'Connected';
  bool get isJoined => name == 'Connected';
  bool get isReconnecting => name == 'Reconnecting';
  bool get isDisconnected => name == 'Disconnected';
  @override
  String toString() => 'CallStatus$name';
}

class CallParticipantState {
  final String userId;
  final String name;
  final String sessionId;
  final bool isLocal;
  final bool isSpeaking;
  final bool isAudioEnabled;
  final bool isVideoEnabled;
  final List<String> roles; // ['admin'] = trainer / admin
  final String? image;
  const CallParticipantState({
    required this.userId,
    required this.name,
    required this.sessionId,
    required this.isLocal,
    required this.isSpeaking,
    required this.isAudioEnabled,
    required this.roles,
    this.isVideoEnabled = false,
    this.image,
  });
}

class CallState {
  final String callId;
  final CallStatus status;
  final List<CallParticipantState> callParticipants;
  final Map<String, Object> custom;
  final DateTime? endedAt;
  const CallState({
    required this.callId,
    required this.status,
    required this.callParticipants,
    required this.custom,
    this.endedAt,
  });

  CallParticipantState? get localParticipant {
    for (final p in callParticipants) {
      if (p.isLocal) return p;
    }
    return null;
  }

  int get participantCount => callParticipants.length;
}

/// `call.state.value` and `call.state.asStream()` — like before
class CallStateHolder {
  CallStateHolder(this._value);
  CallState _value;
  final StreamController<CallState> _ctrl = StreamController<CallState>.broadcast();

  CallState get value => _value;
  Stream<CallState> asStream() => _ctrl.stream;
  Stream<CallState> get valueStream => _ctrl.stream;

  void _set(CallState v) {
    _value = v;
    if (!_ctrl.isClosed) _ctrl.add(v);
  }
}

/// ✋ A small message inside the class (raise hand, question, trainer reply).
/// Sent with LiveKit data messages — no server call, arrives in ~0.1 s.
class ClassSignal {
  final String from; // user id of the sender
  final String fromName;
  final bool fromStaff;
  final Map<String, dynamic> data;
  const ClassSignal(this.from, this.fromName, this.fromStaff, this.data);
  String get type => (data['t'] ?? '').toString();
}

// -------------------------------------------------------------------------
// StreamVideo (the "client") — keeps who is logged in
// -------------------------------------------------------------------------
class StreamVideo {
  final String apiKey;
  final User user;
  static final Set<Call> _active = <Call>{};

  StreamVideo(this.apiKey, {required this.user, String? userToken, StreamVideoOptions? options});

  /// Leaves every open class (e.g. on logout / user change)
  static Future<void> reset({bool disconnect = false}) async {
    if (!disconnect) return;
    for (final c in _active.toList()) {
      await c.leave();
    }
  }

  Call makeCall({required StreamCallType callType, required String id}) => Call._(id, user);
}

// -------------------------------------------------------------------------
// Call — one class (LiveKit room)
// -------------------------------------------------------------------------
class Call {
  Call._(this.id, this._user)
      : state = CallStateHolder(CallState(
          callId: id,
          status: CallStatus.idle,
          callParticipants: const [],
          custom: const {},
        ));

  final String id;
  final User _user;
  final CallStateHolder state;

  /// 👀 admin / principal listens quietly (hidden, mic can never turn on)
  bool observer = false;

  /// 🎙 observer who is talking: joined with a "may speak" pass
  bool observerSpeak = false;

  /// 👀 my own listener id in this class (observer_<me>_<random>). Each admin
  /// phone / laptop has its own, so 3–5 admins can listen to one class together.
  /// Sent again when re-joining (Speak / mic off) so the server knows it's me.
  String _myIdentity = '';
  String get myIdentity => _myIdentity;

  /// 🔇 sound of the class on THIS phone only (nobody else is told)
  bool soundOn = true;

  /// Turns the class sound on / off only for me. The trainer and students
  /// hear nothing different and never see who muted.
  Future<void> setSoundOn(bool on) async {
    soundOn = on;
    final room = _room;
    if (room == null) return;
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.audioTrackPublications) {
        await _applySound(pub);
      }
    }
    _emitNow();
  }

  Future<void> _applySound(lk.RemoteTrackPublication pub) async {
    try {
      if (soundOn && !_inCall) {
        await pub.enable();
      } else {
        await pub.disable();
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------------
  // 🌐 WEB SOUND: Chrome only plays sound after the person taps the page.
  // We start the class sound right after joining, on every new voice, and on
  // the next tap anywhere in the app (if Chrome blocked it before).
  // ---------------------------------------------------------------------
  static bool _tapHooked = false;

  static void _webUnlockOnTap() {
    if (_tapHooked) return;
    _tapHooked = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((PointerEvent e) {
      if (e is! PointerDownEvent) return;
      for (final c in StreamVideo._active.toList()) {
        final r = c._room;
        if (r != null && !r.canPlaybackAudio) _webStartAudio(r);
      }
    });
  }

  static void _webStartAudio(lk.Room room) {
    try {
      room.startAudio().catchError((_) {});
    } catch (_) {}
  }

  /// 🌐 true when Chrome is still blocking the class sound (show "Tap to hear")
  bool get soundBlocked => kIsWeb && _room != null && !_room!.canPlaybackAudio;

  Future<void> unlockSound() async {
    final r = _room;
    if (r != null) _webStartAudio(r);
    _emitNow();
  }

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  CallStatus _status = CallStatus.idle;
  DateTime? _endedAt;
  Map<String, Object> _custom = const {};
  String? _metaText;
  Timer? _emitTimer;
  bool _left = false;

  // ✋ raise hand + class messages
  final StreamController<ClassSignal> _signals = StreamController<ClassSignal>.broadcast();
  Stream<ClassSignal> get signals => _signals.stream;

  static bool _isStaffMeta(String? meta) {
    try {
      final d = jsonDecode(meta ?? '');
      return d is Map && d['role'] == 'admin';
    } catch (_) {
      return false;
    }
  }

  /// Trainers / admins in the class right now (user ids)
  List<String> get staffIds => (_room?.remoteParticipants.values ?? const <lk.RemoteParticipant>[])
      .where((p) => _isStaffMeta(p.metadata))
      .map((p) => p.identity)
      .toList();

  /// Send a small message. to = null → everyone, else only those user ids.
  Future<bool> sendSignal(Map<String, dynamic> data, {List<String>? to}) async {
    final me = _room?.localParticipant;
    if (me == null) return false;
    if (to != null && to.isEmpty) return false;
    try {
      await me.publishData(
        utf8.encode(jsonEncode(data)),
        reliable: true,
        destinationIdentities: to,
        topic: 'class',
      );
      return true;
    } catch (e) {
      debugPrint('Class message error: $e');
      return false;
    }
  }

  void _onData(lk.DataReceivedEvent e) {
    if (e.topic != 'class' || _signals.isClosed) return;
    try {
      final d = jsonDecode(utf8.decode(e.data));
      if (d is! Map) return;
      final p = e.participant;
      _signals.add(ClassSignal(
        p?.identity ?? '',
        (p == null || p.name.isEmpty) ? (p?.identity ?? '') : p.name,
        _isStaffMeta(p?.metadata),
        Map<String, dynamic>.from(d),
      ));
    } catch (_) {}
  }

  String get callCid => 'default:$id';
  String get userId => _user.id;

  /// The server creates the class (trainer "start"); nothing to do here.
  Future<Result<void>> getOrCreate() async => Result.success<void>();

  Future<Result<void>> join({CallConnectOptions? connectOptions}) async {
    try {
      _left = false;
      _endedAt = null;
      _status = CallStatus.connecting;
      _emitNow();

      final data = await _post(
        observer ? '/rtc/observe-token' : '/rtc/room-token',
        {
          'room': id,
          if (observer) 'speak': observerSpeak,
          if (observer && _myIdentity.isNotEmpty) 'identity': _myIdentity,
        },
      );
      final url = (data['url'] ?? '').toString();
      final token = (data['token'] ?? '').toString();
      if (url.isEmpty || token.isEmpty) throw Exception('Class access missing');

      final room = lk.Room(
        roomOptions: const lk.RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          // 🎙 clear voice: echo cancel + noise cancel + auto volume + low-hum filter (fan / AC)
          defaultAudioCaptureOptions: lk.AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
            highPassFilter: true,
            voiceIsolation: true,
            typingNoiseDetection: true,
          ),
          // 🎧 speech: silence is not sent (dtx) + protection against lost packets (red)
          //    🌐 web (Chrome): plain Opus — RED/DTX can make the voice silent in the browser
          defaultAudioPublishOptions: lk.AudioPublishOptions(
            dtx: !kIsWeb,
            red: !kIsWeb,
            // 🗣 speech quality (24 kbps) instead of music (48 kbps): voice sounds the same,
            //    but 2,000 listeners need half the server bandwidth
            encoding: lk.AudioEncoding.presetSpeech,
          ),
        ),
      );
      _room = room;
      final listener = room.createListener();
      _listener = listener;
      listener.listen((event) {
        if (event is lk.DataReceivedEvent) {
          _onData(event);
          return;
        }
        if (event is lk.RoomDisconnectedEvent) {
          if (event.reason == lk.DisconnectReason.roomDeleted) {
            _endedAt = DateTime.now(); // trainer ended the class for everyone
          }
          _status = CallStatus.disconnected;
          _emitNow();
          return;
        }
        // someone new turned the mic on while my sound is off → keep it off
        if (event is lk.TrackSubscribedEvent && (!soundOn || _inCall) && event.track is lk.RemoteAudioTrack) {
          _applySound(event.publication);
        }
        // 🤫 noise gate: a student's voice only plays fully while they really speak
        if (event is lk.TrackSubscribedEvent && event.track is lk.RemoteAudioTrack) {
          unawaited(_gateVolume(event.participant, event.track));
        }
        if (event is lk.ActiveSpeakersChangedEvent) _onSpeakers(event.speakers);
        // 🌐 web: Chrome blocks sound until a tap → try to start it on every new voice
        if (kIsWeb && event is lk.TrackSubscribedEvent) _webStartAudio(room);
        if (event is lk.RoomReconnectingEvent) _status = CallStatus.reconnecting;
        if (event is lk.RoomReconnectedEvent) _status = CallStatus.connected;
        _scheduleEmit();
      });
      room.addListener(_scheduleEmit);

      await room.connect(url, token, connectOptions: const lk.ConnectOptions(autoSubscribe: true));
      _myIdentity = room.localParticipant?.identity ?? _myIdentity;
      if (kIsWeb) {
        _webUnlockOnTap();
        _webStartAudio(room);
      }
      _status = CallStatus.connected;
      StreamVideo._active.add(this);
      try {
        await room.setSpeakerOn(true); // 🔊 class on the loudspeaker (headphones / Bluetooth still win)
      } catch (_) {}

      final micOn = !observer && (connectOptions?.microphone.isOn ?? false);
      if (micOn) {
        try {
          await room.localParticipant?.setMicrophoneEnabled(true);
        } catch (e) {
          debugPrint('Mic start error: $e');
        }
      }
      // 🔆 screen stays on + 🛟 keeps running with screen off + 📞 pauses on calls
      _guardOn();
      _emitNow();
      return Result.success<void>();
    } catch (e) {
      debugPrint('LiveKit join error: $e');
      await _closeRoom();
      _status = CallStatus.disconnected;
      _emitNow();
      return Result.failure<void>(e);
    }
  }

  Future<Result<void>> leave() async {
    _left = true;
    await _closeRoom();
    _guardOff();
    _status = CallStatus.disconnected;
    _emitNow();
    return Result.success<void>();
  }

  // -------------------------------------------------------------------
  // 🛟 guard: screen on, background service, phone / WhatsApp calls
  // -------------------------------------------------------------------
  Timer? _callWatch;
  bool _inCall = false;
  bool _micBeforeCall = false;
  bool _checkingCall = false;

  /// true while this phone is on a phone / WhatsApp call
  bool get inPhoneCall => _inCall;

  void _guardOn() {
    try {
      WakelockPlus.enable();
    } catch (_) {}
    unawaited(_Native.keepAlive(true));
    if (_isAndroid) {
      _callWatch ??= Timer.periodic(const Duration(seconds: 2), (_) => _checkCall());
    }
  }

  // ---------------------------------------------------------------------
  // 🤫 NOISE GATE: an open mic that is not speaking only sends room noise.
  // LiveKit tells us who really speaks → only they play fully, others ~silent.
  // Trainer / admin / Surendra Sir are always heard fully.
  // ---------------------------------------------------------------------
  static const double _gateFloor = 0.08;
  static const Duration _gateHold = Duration(milliseconds: 1500);
  final Set<String> _gateOpen = <String>{};
  final Map<String, Timer> _gateTimers = <String, Timer>{};

  bool _alwaysHeard(lk.Participant p) => p.identity.startsWith('observer_') || _isStaffMeta(p.metadata);

  Future<void> _gateVolume(lk.Participant p, lk.Track track) async {
    if (kIsWeb) return;
    try {
      final v = (_alwaysHeard(p) || _gateOpen.contains(p.identity)) ? 1.0 : _gateFloor;
      await rtc.Helper.setVolume(v, track.mediaStreamTrack);
    } catch (_) {}
  }

  void _regain(String identity) {
    final room = _room;
    if (room == null) return;
    for (final p in room.remoteParticipants.values) {
      if (p.identity != identity) continue;
      for (final pub in p.audioTrackPublications) {
        final t = pub.track;
        if (t != null) unawaited(_gateVolume(p, t));
      }
      return;
    }
  }

  void _onSpeakers(List<lk.Participant> speakers) {
    if (_room == null || kIsWeb) return;
    final now = <String>{
      for (final p in speakers)
        if (p is lk.RemoteParticipant && !_alwaysHeard(p)) p.identity,
    };
    for (final id in now) {
      _gateTimers.remove(id)?.cancel();
      if (_gateOpen.add(id)) _regain(id);
    }
    for (final id in _gateOpen.toList()) {
      if (now.contains(id) || _gateTimers.containsKey(id)) continue;
      _gateTimers[id] = Timer(_gateHold, () {
        _gateTimers.remove(id);
        if (_gateOpen.remove(id)) _regain(id);
      });
    }
  }

  void _clearGate() {
    for (final t in _gateTimers.values) {
      t.cancel();
    }
    _gateTimers.clear();
    _gateOpen.clear();
  }

  void _guardOff() {
    _clearGate();
    _callWatch?.cancel();
    _callWatch = null;
    _inCall = false;
    if (StreamVideo._active.isEmpty) {
      try {
        WakelockPlus.disable();
      } catch (_) {}
      unawaited(_Native.keepAlive(false));
    }
  }

  Future<void> _checkCall() async {
    final room = _room;
    if (room == null || _checkingCall || _left) return;
    _checkingCall = true;
    try {
      final me = room.localParticipant;
      final micOn = me?.isMicrophoneEnabled() ?? false;
      final st = await _Native.callState(myMicOn: micOn);
      if (st.inCall && !_inCall) {
        // 📞 call started → my mic off + class sound off on this phone
        _inCall = true;
        _micBeforeCall = micOn;
        if (micOn) {
          try {
            await me?.setMicrophoneEnabled(false);
          } catch (_) {}
        }
        for (final p in room.remoteParticipants.values) {
          for (final pub in p.audioTrackPublications) {
            try {
              await pub.disable();
            } catch (_) {}
          }
        }
        _emitNow();
      } else if (!st.inCall && _inCall) {
        // 📞 call ended → sound + mic back
        _inCall = false;
        await _Native.restoreMode();
        try {
          await room.setSpeakerOn(true);
        } catch (_) {}
        for (final p in room.remoteParticipants.values) {
          for (final pub in p.audioTrackPublications) {
            await _applySound(pub); // respects "sound off for me"
          }
        }
        if (_micBeforeCall) {
          try {
            await room.localParticipant?.setMicrophoneEnabled(true);
          } catch (_) {}
        }
        _micBeforeCall = false;
        _emitNow();
      } else if (!st.inCall && st.mode == 0) {
        await _Native.restoreMode();
        try {
          await room.setSpeakerOn(true);
        } catch (_) {}
      }
    } finally {
      _checkingCall = false;
    }
  }

  Future<void> _closeRoom() async {
    StreamVideo._active.remove(this);
    _emitTimer?.cancel();
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    try {
      room?.removeListener(_scheduleEmit);
    } catch (_) {}
    try {
      await listener?.dispose();
    } catch (_) {}
    try {
      await room?.disconnect();
    } catch (_) {}
    try {
      await room?.dispose();
    } catch (_) {}
  }

  /// 🎙 Admin listening quietly → talk to the class (or stop and listen again).
  /// LiveKit cannot change a hidden person into a speaker reliably, so we
  /// quickly re-join with a new pass (about 1 second). The trainer & student
  /// apps never show "observer_…" people, so nobody sees the admin.
  bool speaking = false;
  bool get myMicOn => _room?.localParticipant?.isMicrophoneEnabled() ?? false;

  /// 🔍 mic health for the screen: allowed by server / mic track sent / not muted
  ({bool allowed, bool sending, bool muted}) get micHealth {
    final me = _room?.localParticipant;
    if (me == null) return (allowed: false, sending: false, muted: true);
    final pubs = me.audioTrackPublications;
    return (
      allowed: me.permissions.canPublish,
      sending: pubs.isNotEmpty,
      muted: pubs.isEmpty || pubs.every((p) => p.muted),
    );
  }

  /// 🎤 Is the server hearing real sound from me right now? (measured by LiveKit)
  bool get iAmHeard => _room?.localParticipant?.isSpeaking ?? false;

  /// 🎤 Microphones on this computer / phone (laptop mic, headset, …)
  Future<List<({String id, String label})>> micDevices() async {
    try {
      final list = await lk.Hardware.instance.audioInputs();
      return list
          .where((d) => d.deviceId.isNotEmpty)
          .map((d) => (id: d.deviceId, label: d.label.isEmpty ? 'Microphone' : d.label))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  String? usedMicId;

  /// 🎤 Use another microphone (wrong mic picked = silence for everyone)
  Future<void> useMic(String deviceId) async {
    final room = _room;
    if (room == null) return;
    try {
      final list = await lk.Hardware.instance.audioInputs();
      final d = list.firstWhere((x) => x.deviceId == deviceId);
      await room.setAudioInputDevice(d);
      usedMicId = deviceId;
      _emitNow();
    } catch (e) {
      debugPrint('Mic change error: $e');
    }
  }

  /// 🔍 ask the server who is in the room and who is sending sound
  Future<List<Map<String, dynamic>>> roomCheck() async {
    final res = await http
        .get(Uri.parse('${ApiEndpoints.baseUrl}/rtc/room-check?room=$id'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    final d = jsonDecode(res.body);
    if (res.statusCode != 200) throw Exception((d is Map ? d['error'] : null) ?? 'Error ${res.statusCode}');
    return ((d['people'] ?? []) as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<String?> setObserverSpeaking(bool speak) async {
    if (!observer) return 'Not watching a class';
    final keepSound = soundOn;
    try {
      try {
        await _room?.localParticipant?.setMicrophoneEnabled(false);
      } catch (_) {}
      observerSpeak = speak;
      await _closeRoom(); // quiet re-join (the screen keeps showing the class)
      final r = await join(
        connectOptions: CallConnectOptions(camera: TrackOption.disabled(), microphone: TrackOption.disabled()),
      );
      if (r.isFailure) {
        observerSpeak = false;
        speaking = false;
        return 'Could not reconnect to the class. It may have ended.';
      }
      if (!keepSound) await setSoundOn(false);
      if (speak) {
        final me = _room?.localParticipant;
        if (me == null) return 'Not connected to the class';
        await me.setMicrophoneEnabled(true); // asks for mic permission the first time
        if (!me.isMicrophoneEnabled()) {
          return 'Microphone is blocked. Allow the mic for this app (phone Settings / browser) and try again.';
        }
      }
      speaking = speak;
      _emitNow();
      return null;
    } catch (e) {
      debugPrint('Observer speak error: $e');
      return 'Could not turn the mic on. Check internet and mic permission.';
    }
  }

  /// While speaking: just mute / unmute my mic (stay visible)
  Future<void> setMyMic(bool on) async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(on);
    } catch (_) {}
    _emitNow();
  }

  Future<Result<void>> setMicrophoneEnabled({required bool enabled}) async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(enabled);
      _emitNow();
      return Result.success<void>();
    } catch (e) {
      return Result.failure<void>(e);
    }
  }

  /// Audio classes: the camera is never used
  Future<Result<void>> setCameraEnabled({required bool enabled}) async => Result.success<void>();

  /// Trainer: share mic lock + practice state with everyone in the class
  Future<Result<void>> update({Map<String, Object>? custom}) async {
    try {
      final c = custom ?? const <String, Object>{};
      _custom = Map<String, Object>.from(c); // trainer's own screen updates at once
      _emitNow();
      await _post('/rtc/room/state', {'room': id, 'custom': c});
      return Result.success<void>();
    } catch (e) {
      return Result.failure<void>(e);
    }
  }

  Future<Result<void>> kickUser(String userId) async {
    try {
      await _post('/rtc/room/kick', {'room': id, 'userId': userId});
      return Result.success<void>();
    } catch (e) {
      return Result.failure<void>(e);
    }
  }

  Future<Result<void>> muteUsers({required List<String> userIds}) async {
    try {
      if (userIds.isEmpty) return Result.success<void>();
      await _post('/rtc/room/mute', {'room': id, 'userIds': userIds});
      return Result.success<void>();
    } catch (e) {
      return Result.failure<void>(e);
    }
  }

  Future<Result<void>> muteOthers({TrackType track = TrackType.audio}) async {
    try {
      await _post('/rtc/room/mute', {'room': id, 'all': true});
      return Result.success<void>();
    } catch (e) {
      return Result.failure<void>(e);
    }
  }

  /// Ends the class for EVERYONE (students see "The trainer ended the class")
  Future<Result<void>> end() async {
    try {
      await _post('/rtc/room/end', {'room': id});
      _endedAt = DateTime.now();
      _emitNow();
      return Result.success<void>();
    } catch (e) {
      return Result.failure<void>(e);
    }
  }

  // ---------------------------------------------------------------------
  // State → screens (batched: big classes change many times per second)
  // ---------------------------------------------------------------------
  void _scheduleEmit() {
    if (_emitTimer?.isActive ?? false) return;
    final n = _room?.remoteParticipants.length ?? 0;
    final wait = n > 300 ? 500 : (n > 60 ? 250 : 120);
    _emitTimer = Timer(Duration(milliseconds: wait), _emitNow);
  }

  void _emitNow() {
    _emitTimer?.cancel();
    final room = _room;
    if (room != null) {
      switch (room.connectionState) {
        case lk.ConnectionState.connected:
          _status = CallStatus.connected;
          break;
        case lk.ConnectionState.reconnecting:
          _status = CallStatus.reconnecting;
          break;
        case lk.ConnectionState.connecting:
          _status = CallStatus.connecting;
          break;
        case lk.ConnectionState.disconnected:
          if (!_status.isIdle && !_status.isConnecting) _status = CallStatus.disconnected;
          break;
      }
      _readMetadata(room.metadata);
    }
    state._set(CallState(
      callId: id,
      status: _left ? CallStatus.disconnected : _status,
      callParticipants: room == null || _status.isDisconnected ? const [] : _participants(room),
      custom: _custom,
      endedAt: _endedAt,
    ));
  }

  void _readMetadata(String? text) {
    if (text == null || text == _metaText) return;
    _metaText = text;
    try {
      final d = text.isEmpty ? const {} : jsonDecode(text);
      if (d is Map) {
        final m = <String, Object>{};
        d.forEach((k, v) {
          if (v != null) m[k.toString()] = v as Object;
        });
        _custom = m;
      }
    } catch (_) {}
  }

  List<CallParticipantState> _participants(lk.Room room) {
    final out = <CallParticipantState>[];
    final me = room.localParticipant;
    if (me != null) out.add(_toState(me, true));
    for (final p in room.remoteParticipants.values) {
      out.add(_toState(p, false));
    }
    return out;
  }

  static final Map<String, List<String>> _roleCache = {};

  CallParticipantState _toState(lk.Participant p, bool local) {
    final meta = p.metadata ?? '';
    final roles = _roleCache[meta] ??= () {
      try {
        final d = jsonDecode(meta);
        if (d is Map && d['role'] == 'admin') return const ['admin'];
      } catch (_) {}
      return const ['user'];
    }();
    final name = p.name.isNotEmpty ? p.name : p.identity;
    return CallParticipantState(
      userId: p.identity,
      name: name,
      sessionId: p.sid,
      isLocal: local,
      isSpeaking: p.isSpeaking,
      isAudioEnabled: p.isMicrophoneEnabled(),
      roles: roles,
    );
  }

  @override
  String toString() => 'Call($id)';
}
