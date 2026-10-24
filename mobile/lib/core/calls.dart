import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' hide AndroidAudioMode;
import 'package:permission_handler/permission_handler.dart';

import 'api.dart';
import 'chat_notifications.dart';

/// Ringing for incoming voice calls: a full-screen, ringtone notification with Answer and Decline, shown by the
/// Firebase handler even when the app is closed. Like [ChatNotifications], it only uses plugins and the saved token.
class CallRinger {
  // "calls2" since 0.1.8: the first channel pointed at the phone's ringtone setting, which stayed silent on some
  // phones. Android never changes a channel's sound, so the bundled ringtone needs a new id.
  static const channel = AndroidNotificationChannel(
    'calls2',
    'Incoming calls',
    description: 'Rings for incoming voice calls',
    importance: Importance.max,
    sound: RawResourceAndroidNotificationSound('jhamgat_ring'),
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
  );

  /// While the app is open it plays the phone's own ringtone itself, so its notification only vibrates.
  static const silentChannel = AndroidNotificationChannel(
    'calls_silent',
    'Incoming calls (app open)',
    description: 'Shown while Jhamgat is open and already ringing',
    importance: Importance.max,
    playSound: false,
  );
  static const oldChannels = ['calls'];
  static const ongoingChannel = AndroidNotificationChannel(
    'call_ongoing',
    'Call in progress',
    description: 'Shown while you are on a call',
    importance: Importance.low,
    playSound: false,
    enableVibration: false,
  );

  static int notificationId(int callId) => 700000 + callId % 100000;
  static const ongoingId = 699999;

  /// An incoming call push: {callId, callerName, groupId, ...}. [silent] when the app is open and rings itself.
  static Future<void> ring(Map<String, dynamic> d, {bool silent = false}) async {
    final id = int.tryParse('${d['callId']}');
    if (id == null) return;
    await ChatNotifications.ensureReady();
    final plugin = ChatNotifications.plugin;
    final ch = silent ? silentChannel : channel;
    await plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(ch);
    final name = '${d['callerName'] ?? 'Someone'}';
    await plugin.show(
      id: notificationId(id),
      title: name,
      body: 'Incoming voice call · Jhamgat',
      payload: jsonEncode({...d, 'kind': 'call'}),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          ch.id,
          ch.name,
          channelDescription: ch.description,
          importance: Importance.max,
          playSound: !silent,
          sound: silent ? null : channel.sound,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: false,
          timeoutAfter: 45000,
          audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
          additionalFlags: silent ? null : Int32List.fromList([4]), // FLAG_INSISTENT: keep ringing until answered
          icon: 'ic_notification',
          color: const Color(0xFF0A8F78),
          colorized: true,
          visibility: NotificationVisibility.public,
          actions: const [
            AndroidNotificationAction('decline', 'Decline', titleColor: Color(0xFFE5174B), cancelNotification: true),
            AndroidNotificationAction('answer', 'Answer', titleColor: Color(0xFF12B76A), showsUserInterface: true, cancelNotification: true),
          ],
        ),
      ),
    );
  }

  static Future<void> stop(int callId) async {
    await ChatNotifications.ensureReady();
    await ChatNotifications.plugin.cancel(id: notificationId(callId));
  }

  /// "Decline" tapped on the notification, possibly with the app closed.
  static Future<void> declineInBackground(NotificationResponse r) async {
    try {
      final d = Map<String, dynamic>.from(jsonDecode(r.payload ?? '{}'));
      final id = int.tryParse('${d['callId']}');
      if (id == null) return;
      await stop(id);
      final token = await const FlutterSecureStorage().read(key: 'token');
      if (token == null) return;
      await Dio(BaseOptions(baseUrl: apiBase, headers: {'Authorization': 'Bearer $token'})).post('/api/calls/$id/decline');
    } catch (_) {}
  }
}

/// Call sounds inside the app: the phone's ringtone for an incoming call, and the ring-ring tone the caller hears
/// while the other phone rings.
class CallTones {
  /// MainActivity plays the phone's ringtone (and vibrates) natively, following the ringer switch.
  static const _ringtone = MethodChannel('jhamgat/ringtone');
  static AudioPlayer? _ringback;
  static String? _playing;

  static Future<void> ringtone() async {
    if (_playing == 'ringtone') return;
    await stop();
    _playing = 'ringtone';
    try {
      await _ringtone.invokeMethod('play');
    } catch (e) {
      debugPrint('[call] ringtone: $e');
    }
  }

  static Future<void> ringback() async {
    if (_playing == 'ringback') return;
    await stop();
    _playing = 'ringback';
    try {
      final p = _ringback ??= AudioPlayer(playerId: 'ringback');
      // Earpiece, at call volume, like a normal phone call.
      await p.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            usageType: AndroidUsageType.voiceCommunication,
            contentType: AndroidContentType.speech,
            audioMode: AndroidAudioMode.inCommunication,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      await p.setReleaseMode(ReleaseMode.loop);
      if (_playing == 'ringback') await p.play(AssetSource('sounds/ringback.wav'), volume: 0.6);
    } catch (e) {
      debugPrint('[call] ringback: $e');
    }
  }

  static Future<void> stop() async {
    final was = _playing;
    _playing = null;
    try {
      if (was == 'ringtone') await _ringtone.invokeMethod('stop');
      if (was == 'ringback') await _ringback?.stop();
    } catch (_) {}
  }
}

enum CallPhase { starting, ringing, incoming, connecting, connected, ended }

/// The one call in progress: WebRTC audio between the two phones, set up through the server.
///
/// To keep signalling simple, each side waits for its network candidates to be gathered and sends one complete
/// description (no trickle ICE): the caller's offer goes with "start", the callee's answer with "answer".
class CallSession extends ChangeNotifier {
  CallSession._(this.api);
  final Api api;

  static CallSession? current;

  /// The call in progress, for the "Tap to return to call" bar (null when there's none).
  static final live = ValueNotifier<CallSession?>(null);

  /// How many call screens are showing (the bar hides while one is).
  static final screens = ValueNotifier<int>(0);

  CallPhase phase = CallPhase.starting;
  int? callId;
  Map? peer;
  bool outgoing = true;
  bool muted = false;
  bool speaker = false;
  DateTime? connectedAt;
  String? endReason;

  RTCPeerConnection? _pc;
  MediaStream? _mic;
  Timer? _poll;
  Timer? _connectTimeout;
  bool _answerApplied = false;
  bool _closed = false;

  /// Calls the other person in a direct chat.
  static CallSession call(Api api, int groupId, Map peer) {
    final s = CallSession._(api)
      ..peer = peer
      ..outgoing = true;
    current = s;
    live.value = s;
    s._startOutgoing(groupId);
    return s;
  }

  /// An incoming call, shown with Answer and Decline.
  static CallSession incoming(Api api, int callId, {Map? peer}) {
    if (current != null && current!.callId == callId && current!.phase != CallPhase.ended) return current!;
    final s = CallSession._(api)
      ..callId = callId
      ..peer = peer
      ..outgoing = false
      ..phase = CallPhase.incoming;
    current = s;
    live.value = s;
    // The call screen is up and rings itself: quieten the notification but keep it as a way back to the call.
    CallRinger.ring({'callId': callId, 'callerName': peer?['name'] ?? 'Incoming call'}, silent: true);
    s._sounds();
    s._watchIncoming();
    return s;
  }

  String get statusText => switch (phase) {
    CallPhase.starting => 'Calling…',
    CallPhase.ringing => 'Ringing…',
    CallPhase.incoming => 'Incoming voice call',
    CallPhase.connecting => 'Connecting…',
    CallPhase.connected => 'On call',
    CallPhase.ended => endReason ?? 'Call ended',
  };

  void _set(CallPhase p) {
    if (_closed && p != CallPhase.ended) return;
    phase = p;
    // Answered but the audio path never opens (no route between the two networks): say so instead of hanging.
    if (p == CallPhase.connecting) {
      _connectTimeout ??= Timer(const Duration(seconds: 25), () {
        if (phase == CallPhase.connecting) hangUp(reason: 'Couldn\'t connect the call. Check your internet and try again.');
      });
    } else {
      _connectTimeout?.cancel();
    }
    _sounds();
    notifyListeners();
  }

  void _sounds() => switch (phase) {
    CallPhase.incoming => CallTones.ringtone(),
    CallPhase.ringing => CallTones.ringback(),
    _ => CallTones.stop(),
  };

  Future<bool> _micAllowed() async => (await Permission.microphone.request()).isGranted;

  Future<RTCPeerConnection> _connection() async {
    final ice = await api.get('/api/calls/ice') as Map;
    final pc = await createPeerConnection({'iceServers': ice['iceServers'], 'sdpSemantics': 'unified-plan'});
    _mic = await navigator.mediaDevices.getUserMedia({
      'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
      'video': false,
    });
    for (final t in _mic!.getAudioTracks()) {
      await pc.addTrack(t, _mic!);
    }
    pc.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected && phase != CallPhase.connected) {
        connectedAt = DateTime.now();
        _set(CallPhase.connected);
        Helper.setSpeakerphoneOn(speaker);
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        hangUp(reason: 'Couldn\'t connect. Check your internet and try again.');
      }
    };
    _pc = pc;
    return pc;
  }

  /// Waits until the phone has found its network candidates (or 4 s), then returns the full description.
  Future<String> _completeSdp(RTCPeerConnection pc) async {
    final done = Completer<void>();
    pc.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !done.isCompleted) done.complete();
    };
    if (pc.iceGatheringState == RTCIceGatheringState.RTCIceGatheringStateComplete) return (await pc.getLocalDescription())!.sdp!;
    await done.future.timeout(const Duration(seconds: 4), onTimeout: () {});
    return (await pc.getLocalDescription())!.sdp!;
  }

  Future<void> _startOutgoing(int groupId) async {
    try {
      if (!await _micAllowed()) return _fail('Allow the microphone to make calls.');
      final pc = await _connection();
      final offer = await pc.createOffer({'offerToReceiveAudio': true});
      await pc.setLocalDescription(offer);
      final sdp = await _completeSdp(pc);
      if (_closed) return;
      final c = await api.post('/api/calls', {'groupId': groupId, 'offer': sdp}) as Map;
      callId = (c['id'] as num).toInt();
      peer = c['peer'] as Map? ?? peer;
      if (_closed) {
        // Hung up while the call was being set up.
        await api.post('/api/calls/$callId/end').catchError((_) {});
        return;
      }
      _set(CallPhase.ringing);
      _startForeground();
      _poll = Timer.periodic(const Duration(seconds: 1), (_) => _check());
    } on ApiError catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail('Couldn\'t start the call.');
    }
  }

  void _watchIncoming() {
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check());
    _check();
  }

  /// Follows the call on the server: the answer arriving, or the other person hanging up.
  Future<void> _check() async {
    final id = callId;
    if (id == null || _closed) return;
    try {
      final c = await api.get('/api/calls/$id') as Map;
      if (peer == null && c['peer'] != null) {
        peer = c['peer'] as Map;
        // Opened before we knew who's calling: put their name on the notification.
        if (!outgoing && phase == CallPhase.incoming) CallRinger.ring({'callId': id, 'callerName': peer!['name']}, silent: true);
      }
      final status = c['status'];
      if (status == 'ACCEPTED' && outgoing && !_answerApplied && c['answer'] != null) {
        _answerApplied = true;
        _set(CallPhase.connecting);
        await _pc?.setRemoteDescription(RTCSessionDescription(c['answer'], 'answer'));
      } else if (status == 'ACCEPTED' && !outgoing && phase == CallPhase.incoming) {
        _finish('Answered on another phone');
      } else if (status != 'RINGING' && status != 'ACCEPTED') {
        _finish(switch (status) {
          'DECLINED' => outgoing ? '${_first()} declined the call' : 'Call declined',
          'MISSED' => outgoing ? 'No answer' : 'Missed call',
          'CANCELLED' => outgoing ? 'Call cancelled' : 'Missed call',
          _ => 'Call ended',
        });
      }
      notifyListeners();
    } catch (_) {
      // A dropped request; the next poll tries again.
    }
  }

  String _first() => '${peer?['name'] ?? 'They'}'.split(' ').first;

  Future<void> answer() async {
    final id = callId;
    if (id == null || phase != CallPhase.incoming) return;
    _set(CallPhase.connecting);
    await CallRinger.stop(id);
    try {
      if (!await _micAllowed()) {
        await decline();
        return _fail('Allow the microphone to answer calls.');
      }
      final c = await api.get('/api/calls/$id') as Map;
      if (c['status'] != 'RINGING' || c['offer'] == null) return _finish('This call has ended');
      final pc = await _connection();
      await pc.setRemoteDescription(RTCSessionDescription(c['offer'], 'offer'));
      final ans = await pc.createAnswer();
      await pc.setLocalDescription(ans);
      final sdp = await _completeSdp(pc);
      await api.post('/api/calls/$id/answer', {'answer': sdp});
      _startForeground();
    } on ApiError catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('Couldn\'t answer the call.');
    }
  }

  Future<void> decline() async {
    final id = callId;
    if (id != null) {
      await CallRinger.stop(id);
      api.post('/api/calls/$id/decline').catchError((_) => null);
    }
    _finish('Call declined');
  }

  Future<void> hangUp({String? reason}) async {
    final id = callId;
    if (id != null && !_closed) api.post('/api/calls/$id/end').catchError((_) => null);
    _finish(reason ?? 'Call ended');
  }

  void toggleMute() {
    muted = !muted;
    for (final t in _mic?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
    notifyListeners();
  }

  void toggleSpeaker() {
    speaker = !speaker;
    Helper.setSpeakerphoneOn(speaker);
    notifyListeners();
  }

  void _fail(String why) => _finish(why);

  void _finish(String reason) {
    if (_closed) return;
    _closed = true;
    endReason = reason;
    _poll?.cancel();
    _set(CallPhase.ended);
    final id = callId;
    if (id != null) CallRinger.stop(id);
    _stopForeground();
    () async {
      try {
        for (final t in _mic?.getTracks() ?? <MediaStreamTrack>[]) {
          await t.stop();
        }
        await _mic?.dispose();
        await _pc?.close();
      } catch (_) {}
    }();
    Future.delayed(const Duration(seconds: 2), () {
      if (identical(current, this)) current = null;
      if (identical(live.value, this)) live.value = null;
    });
  }

  /// Android only lets apps use the microphone in the background from a foreground service, so the call keeps
  /// going with the screen off or while you look at another app.
  void _startForeground() {
    final android = ChatNotifications.plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    () async {
      try {
        await android?.createNotificationChannel(CallRinger.ongoingChannel);
        await android?.startForegroundService(
          id: CallRinger.ongoingId,
          title: 'On a call with ${peer?['name'] ?? 'Jhamgat'}',
          body: 'Tap to return to the call',
          payload: jsonEncode({'kind': 'call_open', 'callId': callId}),
          notificationDetails: AndroidNotificationDetails(
            CallRinger.ongoingChannel.id,
            CallRinger.ongoingChannel.name,
            ongoing: true,
            icon: 'ic_notification',
            color: const Color(0xFF0A8F78),
            category: AndroidNotificationCategory.call,
            usesChronometer: true,
          ),
          foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeMicrophone},
        );
      } catch (e) {
        debugPrint('[call] foreground service: $e');
      }
    }();
  }

  void _stopForeground() {
    ChatNotifications.plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.stopForegroundService().catchError((_) {});
  }
}
