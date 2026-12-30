import 'dart:async';

import 'package:dio/dio.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, kDebugMode, kIsWeb;
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import 'http_setup_io.dart' if (dart.library.js_interop) 'http_setup_web.dart';

/// Backend base URL. The Android emulator reaches the host machine at 10.0.2.2.
/// Override with: flutter run --dart-define=API_BASE=http://192.168.1.10:8080
/// Jhamgat Web (the app in a browser) talks to its own site, which adds the session cookie and forwards to the API.
const _primaryBase = kIsWeb ? '' : String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:18080');

/// A second way in, used only while the primary can't be reached (release builds: the server's direct address).
const _fallbackBase = kIsWeb ? '' : String.fromEnvironment('API_FALLBACK', defaultValue: '');

/// The production API, through Cloudflare (HTTPS). Release builds pass it as API_BASE.
const productionApi = 'https://api.jhamgat.com';

/// Which address the app is using right now. When the primary stops answering, the app moves to the fallback, checks
/// the primary again every minute (two quick answers in a row bring it back), returns at once if the fallback fails
/// too, and starts on the primary again every time the app comes back to the screen.
class ApiRoute {
  static String current = _primaryBase;
  static DateTime _checked = DateTime.now();
  static bool _probing = false;

  static bool get onFallback => _fallbackBase.isNotEmpty && current == _fallbackBase;

  /// The request to [base] failed to connect or got no answer: try the other route next time. Never stays stuck on a
  /// route that fails too: a failure on the fallback goes straight back to the primary.
  static void failed(String base) {
    if (_fallbackBase.isEmpty) return;
    // Just after the phone wakes, failures are the phone's own network reconnecting, not our server being down.
    if (Api.justWoke) return;
    if (base == _primaryBase && !onFallback) {
      current = _fallbackBase;
      _checked = DateTime.now();
    } else if (base == _fallbackBase && onFallback) {
      current = _primaryBase;
      _checked = DateTime.now();
    }
  }

  /// The app came back to the screen: start again on the primary, exactly as a fresh launch does.
  static void reset() {
    current = _primaryBase;
    _checked = DateTime.now();
  }

  /// While on the fallback, at most once a minute, see whether the primary answers again.
  static void maybeRecover() {
    if (!onFallback || _probing || DateTime.now().difference(_checked) < const Duration(minutes: 1)) return;
    _probing = true;
    _checked = DateTime.now();
    () async {
      final probe = Dio(BaseOptions(baseUrl: _primaryBase, connectTimeout: const Duration(seconds: 4), receiveTimeout: const Duration(seconds: 4)));
      try {
        for (var i = 0; i < 2; i++) {
          await probe.get('/api/games/me', options: Options(validateStatus: (s) => s != null && s < 500));
          await Future.delayed(const Duration(seconds: 2));
        }
        current = _primaryBase;
      } catch (_) {
        // Still down or flaky: try again in a minute.
      } finally {
        _probing = false;
        probe.close();
      }
    }();
  }
}

/// The address in use (images and files are loaded from it too).
String get apiBase => ApiRoute.current;

/// A failure the UI can explain: what happened, what was kept, the next safe step.
class ApiError implements Exception {
  final int status;
  final String code;
  final String message;
  final Map<String, dynamic> details;

  /// True when the request may or may not have reached the server (timeout after sending).
  final bool uncertain;

  ApiError(this.status, this.code, this.message, [this.details = const {}, this.uncertain = false]);

  bool get isNetwork => code == 'NETWORK';

  @override
  String toString() => message;
}

class Api {
  Api(this._tokenProvider, this._onSessionExpired) {
    // When the phone sleeps, Android freezes the app and the network drops its connections, but the app still holds
    // them. On wake, requests then go out on dead connections and hang until they time out: that was the "offline,
    // no new messages" after unlocking. So: on the way out, cancel held requests (live chat); on the way back, throw
    // every pooled connection away, cancel anything still held, and give the radio a few seconds of extra retries.
    if (!kIsWeb) {
      _life = AppLifecycleListener(
        onHide: () {
          foreground = false;
          _cancelHeld();
        },
        onPause: () {
          foreground = false;
          _cancelHeld();
        },
        onResume: () {
          foreground = true;
          _resumedAt = DateTime.now();
          ApiRoute.reset();
          _cancelHeld();
          _freshConnections();
          resumed.value++;
        },
      );
    }
  }

  /// False while the app is in the background (screen off, another app open): screens stop polling then, so the phone
  /// isn't kept busy failing requests it can't make, and nothing stale is waiting on screen when it wakes.
  static bool foreground = true;

  /// False while the server can't be reached at all (no internet, or our server is down). Turns true again by itself:
  /// while offline the app checks every few seconds. Drives the "You're offline" bar and the Offline screen.
  static final online = ValueNotifier(true);
  static Timer? _probe;

  static void _markOnline() {
    if (online.value) return;
    online.value = true;
    _probe?.cancel();
    _probe = null;
  }

  /// A request couldn't reach the server: show offline (not in the first seconds after waking, when the radio is
  /// still coming back) and start checking for the way back.
  static void _markOffline() {
    if (justWoke || !online.value) return;
    online.value = false;
    _probe?.cancel();
    _probe = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (!foreground) return;
      final d = Dio(BaseOptions(connectTimeout: const Duration(seconds: 4), receiveTimeout: const Duration(seconds: 4)));
      try {
        await d.get('${ApiRoute.current}/api/app/version', queryParameters: {'build': 0}, options: Options(validateStatus: (s) => s != null && s < 500));
        _markOnline();
      } catch (_) {
      } finally {
        d.close();
      }
    });
  }

  /// Ticks each time the app comes back to the screen: screens that failed while away reload.
  static final resumed = ValueNotifier(0);

  // ignore: unused_field
  AppLifecycleListener? _life;
  static DateTime _resumedAt = DateTime.fromMillisecondsSinceEpoch(0);
  final _held = <CancelToken>{};

  void _cancelHeld() {
    for (final t in _held.toList()) {
      t.cancel('app paused');
    }
    _held.clear();
  }

  void _freshConnections() {
    if (!_configured) return;
    try {
      // Not force: a request already under way keeps its connection. Coming back from the photo picker or cropper,
      // the upload starts before Android reports "resumed", and force-closing killed it after the server had it
      // (0.1.39: QR uploads always showed "Can't reach Jhamgat"). Idle (possibly dead) connections still go.
      dio.httpClientAdapter.close();
    } catch (_) {}
    configureHttp(dio);
  }

  /// Right after the phone wakes, the network can take a few seconds to come back.
  bool get _justWoke => justWoke;

  /// True for 20 s after the app comes back: network errors then are the radio reconnecting, not "offline".
  static bool get justWoke => DateTime.now().difference(_resumedAt) < const Duration(seconds: 20);

  final String? Function() _tokenProvider;
  final void Function(String message) _onSessionExpired;

  late final Dio dio = Dio(BaseOptions(
    baseUrl: _primaryBase,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 60),
    headers: {'Accept': 'application/json'},
  ))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      ApiRoute.maybeRecover();
      o.baseUrl = ApiRoute.current;
      final t = _tokenProvider();
      if (t != null && !kIsWeb) o.headers['Authorization'] = 'Bearer $t';
      h.next(o);
    }));

  bool _configured = false;

  Dio get _dio {
    if (!_configured) {
      _configured = true;
      configureHttp(dio);
    }
    return dio;
  }

  Map<String, String> get authHeaders {
    final t = _tokenProvider();
    return t == null || kIsWeb ? {} : {'Authorization': 'Bearer $t'};
  }

  String fileUrl(dynamic id) => '$apiBase/api/files/$id';

  /// Reads are safe to repeat, so a dropped connection is retried quietly before anyone is told "offline".
  Future<dynamic> get(String path, [Map<String, dynamic>? query]) => _run(() => _dio.get(path, queryParameters: query), retries: 2);

  /// A GET the server may hold open (live chat): waits up to [timeout] for the answer.
  Future<dynamic> longGet(String path, Map<String, dynamic>? query, {Duration timeout = const Duration(seconds: 40)}) async {
    final token = CancelToken();
    _held.add(token);
    try {
      return await _run(() => _dio.get(path, queryParameters: query, cancelToken: token, options: Options(receiveTimeout: timeout)), held: true);
    } finally {
      _held.remove(token);
    }
  }

  Future<dynamic> post(String path, [Object? body]) => _run(() => _dio.post(path, data: body ?? {}));

  /// A POST that may take a while to answer (Explore searching Google Maps): waits up to [timeout].
  Future<dynamic> longPost(String path, Object? body, {Duration timeout = const Duration(seconds: 75)}) =>
      _run(() => _dio.post(path, data: body ?? {}, options: Options(receiveTimeout: timeout)), held: true);

  Future<dynamic> put(String path, [Object? body]) => _run(() => _dio.put(path, data: body ?? {}));

  Future<dynamic> patch(String path, [Object? body]) => _run(() => _dio.patch(path, data: body ?? {}));

  Future<dynamic> delete(String path, [Object? body]) => _run(() => _dio.delete(path, data: body));

  Future<String> getText(String path, [Map<String, dynamic>? query]) async {
    final r = await _run(() => _dio.get(path, queryParameters: query, options: Options(responseType: ResponseType.plain)), retries: 2);
    return r.toString();
  }

  Future<Map<String, dynamic>> upload(String path, String filePath, Map<String, dynamic> fields,
      {void Function(double)? onProgress, String? contentType}) async {
    final webBytes = kIsWeb ? await XFile(filePath).readAsBytes() : null;
    if (webBytes != null) contentType = _sniff(webBytes) ?? contentType;
    final form = FormData.fromMap({
      ...fields,
      'file': webBytes != null
          // A browser has no file paths: the "path" is a blob: URL from the picker or platform.writeTemp.
          ? MultipartFile.fromBytes(webBytes,
              filename: 'upload${_ext(contentType)}', contentType: contentType == null ? null : DioMediaType.parse(contentType))
          : await MultipartFile.fromFile(filePath, contentType: contentType == null ? null : DioMediaType.parse(contentType)),
    });
    final r = await _run(() => _dio.post(path, data: form, onSendProgress: (s, t) {
          if (t > 0 && onProgress != null) onProgress(s / t);
        }));
    return Map<String, dynamic>.from(r as Map);
  }

  /// The real type from the first bytes (blob: URLs carry no file extension).
  static String? _sniff(List<int> b) {
    bool at(int i, List<int> sig) => b.length >= i + sig.length && List.generate(sig.length, (k) => b[i + k] == sig[k]).every((x) => x);
    if (at(0, [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (at(0, [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50])) return 'image/webp';
    if (at(0, [0x25, 0x50, 0x44, 0x46])) return 'application/pdf';
    if (at(4, [0x66, 0x74, 0x79, 0x70])) return 'video/mp4';
    return null;
  }

  static String _ext(String? type) => switch (type) {
        'image/png' => '.png',
        'image/webp' => '.webp',
        'application/pdf' => '.pdf',
        'video/mp4' => '.mp4',
        _ => '.jpg',
      };

  /// A connection that failed before the server could have seen the request: always safe to try again.
  static bool _neverSent(DioException e) => e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.connectionError;

  /// A dropped connection with no answer (often a stale connection): safe to retry only for reads.
  static bool _dropped(DioException e) =>
      e.response == null && (_neverSent(e) || e.type == DioExceptionType.unknown || e.type == DioExceptionType.receiveTimeout);

  /// Cloudflare's own "the server behind me didn't answer" statuses.
  static bool _edgeDown(DioException e) {
    final s = e.response?.statusCode;
    return s != null && (s == 502 || s == 504 || (s >= 520 && s <= 530)) && e.response?.data is! Map;
  }

  /// Cloudflare couldn't reach our server at all, so a write can't have been applied (not 504/524: those may have).
  static bool _unreached(DioException e) {
    final s = e.response?.statusCode;
    return _edgeDown(e) && s != 504 && s != 524;
  }

  /// [held]: the server may hold this request open on purpose (live chat, AI answers), so a slow answer is no sign
  /// that the route is down.
  Future<dynamic> _run(Future<Response> Function() call, {int retries = 0, bool held = false}) async {
    try {
      Response r;
      for (var attempt = 0;; attempt++) {
        final base = ApiRoute.current;
        try {
          r = await call();
          break;
        } on DioException catch (e) {
          final routeDown = _neverSent(e) || _edgeDown(e) || (!held && e.type == DioExceptionType.receiveTimeout);
          if (routeDown) ApiRoute.failed(base);
          final switched = ApiRoute.current != base;
          // Writes are retried once only when the request never left the phone (or never reached our server);
          // reads a couple of times. A switch to the other route gets one extra try.
          if (e.type == DioExceptionType.cancel) rethrow;
          final woke = _justWoke;
          final reads = retries + (switched ? 1 : 0) + (woke ? 4 : 0);
          final again = retries > 0
              ? attempt < reads && (_dropped(e) || _edgeDown(e))
              : attempt < (woke ? 3 : 1) && (_neverSent(e) || _unreached(e));
          if (!again) rethrow;
          if (!switched) await Future.delayed(Duration(milliseconds: woke ? 800 * (attempt + 1) : 350 * (attempt + 1) * (attempt + 1)));
        }
      }
      _markOnline();
      return r.data;
    } on DioException catch (e) {
      if (e.response != null) _markOnline();
      if (e.response == null && (_neverSent(e) || e.type == DioExceptionType.unknown)) _markOffline();
      if (e.type == DioExceptionType.cancel) throw ApiError(0, 'CANCELLED', 'Stopped while the app was in the background.');
      final res = e.response;
      // ignore: avoid_print
      if (kDebugMode) print('[api] ${e.requestOptions.method} ${e.requestOptions.path} -> ${res?.statusCode} ${res?.data} ${e.type} ${e.error}');
      if (res != null) {
        final data = res.data;
        if (data is Map) {
          final code = (data['code'] ?? 'ERROR').toString();
          final err = ApiError(res.statusCode ?? 0, code, (data['message'] ?? 'Something went wrong.').toString(),
              Map<String, dynamic>.from((data['details'] as Map?) ?? {}));
          if (res.statusCode == 401) _onSessionExpired(err.message);
          throw err;
        }
        throw ApiError(res.statusCode ?? 0, 'ERROR', 'Something went wrong (${res.statusCode}). Nothing was changed; try again.');
      }
      final sent = e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout;
      throw ApiError(0, 'NETWORK',
          sent
              ? "We couldn't confirm whether that went through. Refresh to check before trying again."
              : "Can't reach Jhamgat. Check your connection; nothing you entered was lost.",
          const {}, sent);
    }
  }
}
