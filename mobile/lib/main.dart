import 'core/chat_lock.dart';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:app_links/app_links.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/app_update.dart';
import 'core/calls.dart';
import 'core/push.dart';
import 'core/usage.dart';
import 'core/review_prompt.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'core/buddies.dart';
import 'core/theme_pref.dart';
import 'features/calls/call_bar.dart';
import 'desktop.dart';
import 'router.dart';
import 'features/share/share_in.dart';
import 'core/patro_notification.dart';
import 'splash.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait everywhere; the Bhanchha kitchen asks for landscape while it's open.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Open Android's photo picker (Photos and albums) instead of the Files app for photos and videos.
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;
  SystemChrome.setSystemUIOverlayStyle(Brand.splashSystemUi);
  // Decode the splash symbol while the native splash is still showing, so Flutter's first frame already has it.
  final symbol = await Brand.loadSymbol();
  // Jhamgat Web has no phone notifications or call ringing; the open tab updates itself instead.
  if (!kIsWeb) FirebaseMessaging.onBackgroundMessage(firebaseBackgroundMessage);
  await ChatLock.load();
  await ThemePref.init();
  await Buddies.load();
  final session = Session();
  final push = Push(session);
  if (!kIsWeb) unawaited(push.init()); // phone notifications; quietly off without Firebase config
  runApp(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: session), Provider.value(value: push)],
    child: GroupExpensesApp(session: session, push: push, splashSymbol: symbol),
  ));
}

class GroupExpensesApp extends StatefulWidget {
  const GroupExpensesApp({super.key, required this.session, required this.push, required this.splashSymbol});
  final Session session;
  final Push push;
  final ui.Image splashSymbol;

  @override
  State<GroupExpensesApp> createState() => _GroupExpensesAppState();
}

class _GroupExpensesAppState extends State<GroupExpensesApp> {
  late final router = buildRouter(widget.session);
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<Uri>? _links;
  AppLifecycleListener? _life;
  late final _usage = UsageReporter(widget.session, router);
  static const _mainTabs = {'/explore', '/groups', '/home', '/money'};

  String get _path => router.routerDelegate.currentConfiguration.uri.path;

  /// Calm = signed in, on a main tab (not paying, signing in or typing in a chat), and no call on screen.
  bool get _calm => widget.session.signedIn && _mainTabs.contains(_path) && CallSession.screens.value == 0;

  void _maybeReview() {
    if (_calm) {
      final at = _path;
      ReviewPrompt.maybeAsk(() => _calm && _path == at);
    } else {
      ReviewPrompt.cancel();
      ReviewPrompt.later(); // leaving the main tabs hides the rating card
    }
  }
  bool _ready = false;
  Map? _heldShare;

  /// Something shared into Jhamgat, or an app-icon shortcut.
  void _openShared(Map share) {
    final route = share['route'];
    route is String ? router.push(route) : router.push('/share-in', extra: share);
  }
  bool _splashGone = false;

  @override
  void initState() {
    super.initState();
    ThemePref.dark.addListener(_themeChanged);
    // Initialise (restore session) behind the splash; the app appears as soon as this finishes.
    widget.session.load().whenComplete(() {
      if (mounted) setState(() => _ready = true);
      // The Nepali date in the notification bar, if turned on: refresh today and the next two weeks.
      PatroNotification.start();
      // Share to Jhamgat from other apps. Signed out: it waits until sign-in.
      ShareIn.start((share) {
        if (widget.session.signedIn) {
          // After the first frame, so the home screen is underneath and Back lands there.
          WidgetsBinding.instance.addPostFrameCallback((_) => _openShared(share));
        } else {
          _heldShare = share;
        }
      });
    });
    widget.session.addListener(() {
      final held = _heldShare;
      if (held != null && widget.session.signedIn && !widget.session.needsProfile) {
        _heldShare = null;
        WidgetsBinding.instance.addPostFrameCallback((_) => _openShared(held));
      }
    });
    // Google Play review: count the days the app is used, and only ask on a main tab after a quiet moment.
    ReviewPrompt.noteOpen();
    _life = AppLifecycleListener(onResume: () {
      ReviewPrompt.noteOpen();
      _maybeReview();
    });
    router.routerDelegate.addListener(_maybeReview);
    _usage.start(); // screen use for the admin Insights page
    // Invite links: groupexpenses://join/FRI-4829 or https://groupexpenses.app/join/FRI-4829
    if (!kIsWeb) _links = AppLinks().uriLinkStream.listen((uri) {
      // ignore: avoid_print
      if (kDebugMode) print('[link] $uri');
      final segs = uri.pathSegments.isNotEmpty ? uri.pathSegments : [uri.host];
      final i = segs.indexOf('join');
      final code = i >= 0 && i + 1 < segs.length ? segs[i + 1] : (uri.host == 'join' && segs.isNotEmpty ? segs.last : null);
      if (code != null && code.isNotEmpty) router.go('/join/$code');
    });
    widget.session.incoming.addListener(_showIncoming);
    if (!kIsWeb) widget.session.ringingCall.addListener(_showRinging);
  }

  /// A call is ringing for me and its screen isn't showing yet (the push may not have come): ring and show it.
  void _showRinging() {
    final c = widget.session.ringingCall.value;
    final id = (c?['callId'] as num?)?.toInt();
    if (c == null || id == null || id == _shownCall) return;
    final current = CallSession.current;
    if (current != null && current.phase != CallPhase.ended) return;
    _shownCall = id;
    CallRinger.ring(Map<String, dynamic>.from(c), silent: true);
    router.push('/call?id=$id');
  }

  int? _shownCall;

  /// Something new arrived while the app is open: a short banner with a shortcut to it.
  void _showIncoming() {
    final a = widget.session.incoming.value;
    final m = _messenger.currentState;
    if (a == null || m == null) return;
    // With push on, the phone notification (with sound) already announces it; no second banner.
    if (widget.push.registered) return;
    final path = switch (a['refType']) {
      'EXPENSE' => '/expenses/${a['refId']}',
      'CLAIM' => '/claims/${a['refId']}',
      'OUTING' => '/outings/${a['refId']}',
      'GROUP' => '/groups/${a['refId'] ?? a['groupId']}',
      'PROFILE' => '/profile/receiving',
      'POST' => '/posts/${a['refId']}',
      _ => null,
    };
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 6),
      persist: false, // with an action Flutter would otherwise keep it until dismissed
      content: Row(children: [
        Icon(a['actionRequired'] == true ? Icons.notifications_active_outlined : Icons.notifications_none, color: Colors.white),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a['title'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (a['body'] != null) Text(a['body'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
          ]),
        ),
      ]),
      action: path == null
          ? null
          : SnackBarAction(
              label: 'View',
              onPressed: () {
                widget.session.api.post('/api/activity/${a['id']}/read').then((_) => widget.session.refreshBadges()).catchError((_) {});
                router.push(path);
              },
            ),
    ));
  }

  @override
  void dispose() {
    ThemePref.dark.removeListener(_themeChanged);
    _life?.dispose();
    _usage.dispose();
    router.routerDelegate.removeListener(_maybeReview);
    ReviewPrompt.cancel();
    _links?.cancel();
    widget.session.incoming.removeListener(_showIncoming);
    widget.session.ringingCall.removeListener(_showRinging);
    super.dispose();
  }

  /// Dark mode switched: rebuild every screen in place (the colour tokens are read while building), keeping navigation.
  void _themeChanged() {
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }
      (context as Element).visitChildren(rebuild);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = ThemePref.dark.value;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(children: [
        // The app (and its existing navigation) starts once initialisation is done.
        if (_ready)
          MaterialApp.router(
            title: 'Jhamgat',
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: _messenger,
            theme: buildTheme(),
            themeAnimationDuration: Duration.zero,
            routerConfig: router,
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
                value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
                child: UpdateGate(
                api: widget.session.api, child: DesktopFrame(router: router, child: CallBar(router: router, child: child ?? const SizedBox())))),
          ),
        if (!_splashGone)
          SplashOverlay(
            symbol: widget.splashSymbol,
            ready: _ready,
            onFinished: () {
              setState(() => _splashGone = true);
              Brand.enterApp();
              // A notification tapped while the app was closed opens its screen now that navigation is ready.
              widget.push.attach((path) {
                if (widget.session.signedIn) router.push(path);
              });
            },
          ),
      ]),
    );
  }
}
