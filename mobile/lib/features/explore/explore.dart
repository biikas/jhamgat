import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../home/today.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/api.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/top_bar.dart';
import '../../core/widgets.dart';
import '../../core/ads.dart';
import '../../core/device.dart';
import '../auth/primer.dart';
import 'destinations.dart';
import 'places_ui.dart';
import 'weather_sky.dart';
import 'weekend.dart';

/// Explore: find any place by asking in plain words ("best thakali near me", "ATM open now") or by tapping a
/// category. Claude searches Google Maps and explains its pick; categories and filters search Google directly.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.initialQuery, this.isTab = false});
  final String? initialQuery;

  /// The Explore tab (photo and bell in the bar) rather than a pushed page.
  final bool isTab;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

enum _Mode { home, chat, browse }

class _Msg {
  _Msg.user(this.text) : role = 'user', title = null, places = const [], suggestions = const [], failed = false, retry = false;
  _Msg.guide(this.text, {this.title, this.places = const [], this.suggestions = const []}) : role = 'assistant', failed = false, retry = false;
  _Msg.error(this.text, {this.retry = true}) : role = 'error', title = null, places = const [], suggestions = const [], failed = true;
  final String role;
  final String text;
  final String? title;
  final List<Map> places;
  final List<String> suggestions;
  final bool failed;

  /// Whether "Try again" can help (not after the daily limit: that only resets tomorrow).
  final bool retry;
}

class _Cat {
  const _Cat(this.label, this.query, this.icon, this.color, {this.radiusKm});
  final String label;
  final String query;
  final IconData icon;
  final Color color;

  /// Wider search for named sights (a viewpoint 20 km away); null = the usual few km.
  final double? radiusKm;
}

/// "Plan something": one tap asks the guide with a ready-made question (or browses, when asking is off).
class _Plan {
  const _Plan(this.title, this.icon, this.colors, this.ask, this.browse, this.photo, this.sub);
  final String title;

  /// One line under the title: what the plan gives you.
  final String sub;

  /// Wikipedia topic for the card's (free) photo.
  final String photo;
  final IconData icon;
  final List<Color> colors;
  final String ask;
  final String browse;
}

const _plans = [
  _Plan('Activities near me', Icons.local_activity_rounded, [Color(0xFFFF9F43), Color(0xFFFF5E62)],
      'Fun activities I can do near me today with friends: games, adventure, workshops or anything open now', 'things to do', 'Paragliding Sarangkot', 'Adventure, games and workshops'),
  _Plan('Romantic date', Icons.favorite_rounded, [Color(0xFFFF5E9C), Color(0xFFB5179E)],
      'Plan a romantic date for 2 near me tonight: a cosy dinner place and somewhere nice to go after, around NPR 3,000', 'romantic restaurant', 'Phewa Lake', 'Dinner for two, then somewhere nice'),
  _Plan('Movie night', Icons.movie_rounded, [Color(0xFF7A5AF8), Color(0xFF2F6BFF)],
      'Plan a movie night: the nearest cinema halls to me, and a good place to eat close to the cinema', 'movie theater', 'Projection screen', 'Cinemas and a bite nearby'),
  _Plan('Day trip', Icons.hiking_rounded, [Color(0xFF14C79A), Color(0xFF0A8F78)],
      'Plan a day trip within 2 hours of me: a viewpoint or short hike, and where to eat on the way', 'viewpoint hiking', 'Poon Hill', 'Viewpoints and hikes, 2 hours away'),
  _Plan('Birthday party', Icons.cake_rounded, [Color(0xFFF5A300), Color(0xFFFF7A1A)],
      'A restaurant near me for a birthday dinner for 10 people, with space for a cake, mid-range budget', 'restaurant for party', 'Balloon', 'Restaurants with room for 10'),
  _Plan('Friends hangout', Icons.groups_rounded, [Color(0xFF2F6BFF), Color(0xFF14C7E0)],
      'A place near me for 6 friends to hang out tonight: good food, board games or live music', 'cafe board games', 'Momo (food)', 'Food, board games, live music'),
  _Plan('Family outing', Icons.family_restroom_rounded, [Color(0xFF12B76A), Color(0xFF8BD346)],
      'A family-friendly place near me for the weekend, good for kids and grandparents, with parking', 'family park', 'Bhaktapur Durbar Square', 'Kid-friendly places with parking'),
  _Plan('Work café', Icons.laptop_mac_rounded, [Color(0xFF8B5E3C), Color(0xFFC08552)],
      'A quiet café near me with good Wi-Fi and power sockets to work from', 'cafe wifi', 'Latte art', 'Quiet, Wi-Fi and power sockets'),
];

/// Ask Jhamgat templates: tap to put the question in the box, change the details, send.
const _templates = [
  ('Dinner', Icons.ramen_dining_rounded, Color(0xFFFF7A1A), 'Dinner for 4 people under NPR 800 each near me, open now', 'Thakali cuisine'),
  ('Date', Icons.favorite_rounded, Color(0xFFE6399B), 'A romantic place for a date tonight, quiet, with good desserts', 'Phewa Lake'),
  ('Celebrate', Icons.cake_rounded, Color(0xFFF5A300), 'A restaurant for a birthday party of 10 with a private area', 'Balloon'),
  ('Work', Icons.laptop_mac_rounded, Color(0xFF8B5E3C), 'A quiet café with Wi-Fi and power sockets to work from', 'Latte art'),
  ('Family', Icons.family_restroom_rounded, Color(0xFF12B76A), 'A family restaurant with parking and space for kids', 'Bhaktapur Durbar Square'),
  ('Weekend', Icons.landscape_rounded, Color(0xFF0A8F78), 'A weekend getaway within 3 hours, with a nice hotel under NPR 5,000 a night', 'Rara Lake'),
  ('Movie', Icons.movie_rounded, Color(0xFF7A5AF8), 'Cinema halls near me and somewhere to eat after the show', 'Projection screen'),
  ('Fitness', Icons.sports_soccer_rounded, Color(0xFF2F6BFF), 'A futsal court or gym near me that opens early in the morning', 'Futsal'),
  ('Errands', Icons.medication_rounded, Color(0xFFE5174B), 'Pharmacy open now near me', 'Pharmacy (shop)'),
  ('Money', Icons.local_atm_rounded, Color(0xFF12B76A), 'ATM near me that accepts foreign cards', 'Credit card'),
];

/// "Open now near you" tabs.
const _openCats = [
  _Cat('Food', 'restaurant', Icons.restaurant_rounded, Color(0xFFFF7A1A)),
  _Cat('Cafés', 'cafe', Icons.local_cafe_rounded, Color(0xFF8B5E3C)),
  _Cat('Momo', 'momo', Icons.ramen_dining_rounded, Color(0xFFE6399B)),
  _Cat('Pharmacy', 'pharmacy', Icons.medication_rounded, Color(0xFF0A8F78)),
  _Cat('ATM', 'ATM', Icons.local_atm_rounded, Color(0xFF12B76A)),
  _Cat('Petrol', 'petrol pump', Icons.local_gas_station_rounded, Color(0xFF2F6BFF)),
  _Cat('Bakery', 'bakery', Icons.bakery_dining_rounded, Color(0xFFF5A300)),
];

const _cats = [
  _Cat('Food', 'restaurant', Icons.restaurant_rounded, Color(0xFFFF7A1A)),
  _Cat('Momo', 'momo', Icons.ramen_dining_rounded, Color(0xFFE6399B)),
  _Cat('Cafés', 'cafe', Icons.local_cafe_rounded, Color(0xFF8B5E3C)),
  _Cat('ATM', 'ATM', Icons.local_atm_rounded, Color(0xFF12B76A)),
  _Cat('Hospital', 'hospital', Icons.local_hospital_rounded, Color(0xFFE5174B)),
  _Cat('Pharmacy', 'pharmacy', Icons.medication_rounded, Color(0xFF0A8F78)),
  _Cat('Petrol', 'petrol pump', Icons.local_gas_station_rounded, Color(0xFF2F6BFF)),
  _Cat('Hotels', 'hotel', Icons.hotel_rounded, Color(0xFF7A5AF8)),
  _Cat('Things to do', 'tourist attraction', Icons.landscape_rounded, Color(0xFF14C79A)),
  _Cat('Shopping', 'supermarket', Icons.local_mall_rounded, Color(0xFFF5A300)),
  _Cat('Salon', 'salon', Icons.content_cut_rounded, Color(0xFFDB2777)),
  _Cat('Gym', 'gym', Icons.fitness_center_rounded, Color(0xFF3A4255)),
];


class _ExploreScreenState extends State<ExploreScreen> {
  final input = TextEditingController();
  final focus = FocusNode();
  final chatScroll = ScrollController();

  Map? status;
  Object? statusError;
  Position? pos;
  /// The weather where you are (MET Norway via our server); null without location or when unavailable.
  Map? weather;
  bool locating = false;
  String? locProblem;
  List<String> recent = [];

  /// The next plan in any of your groups ("Continue your plan"), from the home summary.
  Map? nextPlan;

  /// A few places open now near you per category, fetched once per app session (Google charges per search).
  static final Map<String, List<Map>> _nearCache = {};
  List<Map>? near;
  int nearCat = 0;
  bool nearLoading = false;

  _Mode mode = _Mode.home;
  final msgs = <_Msg>[];
  bool asking = false;
  int? questionsLeft;

  _Cat? cat;
  String? browseQuery;
  bool openNow = false;
  double? minRating;
  String sort = 'relevance';
  final prices = <String>{};
  List<Map>? results;
  Object? browseError;
  bool browsing = false;
  int _browseSeq = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    chatScroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final api = apiOf(context);
    // Location starts straight away, while the status loads. The very first time, a short explanation comes
    // before the phone's own permission dialog.
    final located = _mayAsk().then((ask) => _locate(ask: ask));
    try {
      final s = await api.get('/api/explore/status') as Map;
      if (!mounted) return;
      setState(() {
        status = s;
        questionsLeft = (s['questionsLeft'] as num?)?.toInt();
      });
    } catch (e) {
      if (mounted) setState(() => statusError = e);
      return;
    }
    located.then((_) => _loadNear());
    api.get('/api/home').then((h) {
      final plans = ((h as Map)['plans'] as List? ?? []);
      if (!mounted || plans.isEmpty) return;
      final now = DateTime.now();
      final upcoming = plans.cast<Map>().where((p) => DateTime.tryParse('${p['startAt']}')?.isAfter(now.subtract(const Duration(hours: 3))) ?? false);
      setState(() => nextPlan = Map.of(upcoming.isNotEmpty ? upcoming.first : plans.last as Map));
    }).catchError((_) {});
    api.get('/api/explore/recent').then((r) {
      if (mounted) setState(() => recent = (r as List).map((e) => e.toString()).toList());
    }).catchError((_) {});
    final q = widget.initialQuery?.trim();
    if (q != null && q.isNotEmpty) _ask(q);
  }

  Future<void> _loadNear() async {
    final c = _openCats[nearCat];
    final hit = _nearCache[c.query];
    if (hit != null) {
      if (mounted) setState(() => near = hit);
      return;
    }
    final p = pos;
    if (p == null || !_enabled) return;
    setState(() => nearLoading = true);
    try {
      final r = await apiOf(context).get('/api/explore/nearby',
          {'q': c.query, 'lat': p.latitude, 'lng': p.longitude, 'openNow': true, 'sort': c.query == 'restaurant' || c.query == 'cafe' || c.query == 'momo' ? 'rating' : 'distance', 'radiusKm': 3}) as Map;
      final list = [for (final x in (r['places'] as List).take(3)) Map.of(x as Map)];
      _nearCache[c.query] = list;
      if (mounted && _openCats[nearCat] == c) setState(() => near = list);
    } catch (_) {
      if (mounted) setState(() => near = const []);
    } finally {
      if (mounted) setState(() => nearLoading = false);
    }
  }

  void _pickNear(int i) {
    if (i == nearCat) return;
    HapticFeedback.selectionClick();
    setState(() {
      nearCat = i;
      near = null;
    });
    _loadNear();
  }

  Area? get _area => areaNear(pos?.latitude, pos?.longitude);

  void _plan(_Plan p) {
    if (_ai && questionsLeft != 0) {
      _ask(p.ask);
    } else {
      _openCat(_Cat(p.title, p.browse, p.icon, p.colors.first, radiusKm: 10));
    }
  }

  void _useTemplate(String t) {
    input.text = t;
    input.selection = TextSelection(baseOffset: 0, extentOffset: t.length);
    focus.requestFocus();
  }

  /// The first time after sign-in, the explanation screens come before any phone dialog; afterwards location
  /// is only asked for when the person taps "Use my location".
  Future<bool> _mayAsk() async {
    try {
      if (!mounted) return false;
      return await runPrimers(context);
    } catch (_) {
      return false;
    }
  }

  Future<void> _locate({bool ask = false}) async {
    setState(() => locating = true);
    final p = await Here.get(ask: ask);
    if (!mounted) return;
    setState(() {
      pos = p;
      locating = false;
      locProblem = p == null ? Here.problem : null;
      if (p == null) weather = null;
    });
    if (p != null) _loadWeather(p);
  }

  Future<void> _loadWeather(Position p) async {
    try {
      final r = await apiOf(context).get('/api/explore/weather', {'lat': p.latitude.toStringAsFixed(2), 'lng': p.longitude.toStringAsFixed(2)}) as Map;
      if (mounted) setState(() => weather = r['weather'] as Map?);
    } catch (_) {
      // Older server or no network: the painting without weather.
    }
  }

  bool get _enabled => status?['enabled'] == true;
  bool get _ai => status?['ai'] == true;

  // ---- Asking (Claude) ----

  /// Out of questions: an optional short ad for one more (up to 3 a day, only when ads are on).
  Widget _extraQuestion() {
    final left = (status?['adRewardsLeft'] as num?)?.toInt() ?? 0;
    if (left <= 0 || !Ads.supported) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
        label: Text('Watch a short ad for 1 more question'),
        onPressed: () async {
          final r = await Ads.extraQuestion(context);
          if (!mounted) return;
          if (r == null) {
            toast(context, 'No ad right now. Try again in a little while.');
            return;
          }
          setState(() {
            status = r;
            questionsLeft = (r['questionsLeft'] as num?)?.toInt() ?? questionsLeft;
          });
          toast(context, 'You have 1 more question today.');
        },
      ),
    );
  }

  Future<void> _ask(String text) async {
    final q = text.trim();
    if (q.isEmpty || asking) return;
    if (!_ai) {
      toast(context, 'Asking in your own words isn\'t switched on yet. Use the categories for now.');
      return;
    }
    final api = apiOf(context);
    input.clear();
    focus.unfocus();
    final history = [
      for (final m in msgs)
        if (m.role == 'user' || m.role == 'assistant') {'role': m.role, 'text': m.text},
    ];
    setState(() {
      mode = _Mode.chat;
      msgs.add(_Msg.user(q));
      asking = true;
      recent.remove(q);
      recent.insert(0, q);
    });
    _scrollDown();
    final p = pos ?? await Here.get(ask: false);
    try {
      final r = await api.longPost('/api/explore/ask', {
        'question': q,
        'lat': p?.latitude,
        'lng': p?.longitude,
        'history': history,
      }) as Map;
      if (!mounted) return;
      setState(() {
        msgs.add(_Msg.guide(
          (r['reply'] ?? '').toString(),
          title: r['title'] as String?,
          places: [for (final x in (r['places'] as List? ?? [])) Map.of(x as Map)],
          suggestions: [for (final x in (r['suggestions'] as List? ?? [])) x.toString()],
        ));
        questionsLeft = (r['questionsLeft'] as num?)?.toInt() ?? questionsLeft;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => msgs.add(_Msg.error(e is ApiError ? e.message : 'Something went wrong. Try again.', retry: !(e is ApiError && e.code == 'EXPLORE_LIMIT'))));
    } finally {
      if (mounted) setState(() => asking = false);
      _scrollDown();
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (chatScroll.hasClients) {
        chatScroll.animateTo(chatScroll.position.maxScrollExtent + 400, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      }
    });
  }

  // ---- Browsing (Google, no AI) ----

  void _openCat(_Cat c, {bool openNowFirst = false}) {
    setState(() {
      cat = c;
      browseQuery = c.query;
      mode = _Mode.browse;
      results = null;
      openNow = openNowFirst;
      minRating = null;
      sort = c.query == 'ATM' || c.query == 'petrol pump' || c.query == 'pharmacy' ? 'distance' : 'relevance';
      prices.clear();
    });
    _browse();
  }

  Future<void> _browse() async {
    final seq = ++_browseSeq;
    final api = apiOf(context);
    setState(() {
      browsing = true;
      browseError = null;
    });
    final p = pos ?? await Here.get(ask: false);
    try {
      final r = await api.get('/api/explore/nearby', {
        'q': browseQuery,
        'lat': ?p?.latitude,
        'lng': ?p?.longitude,
        if (openNow) 'openNow': true,
        'minRating': ?minRating,
        'sort': sort,
        'radiusKm': ?cat?.radiusKm,
        if (prices.isNotEmpty) 'price': prices.toList(),
      }) as Map;
      if (!mounted || seq != _browseSeq) return;
      setState(() => results = [for (final x in (r['places'] as List)) Map.of(x as Map)]);
    } catch (e) {
      if (mounted && seq == _browseSeq) setState(() => browseError = e);
    } finally {
      if (mounted && seq == _browseSeq) setState(() => browsing = false);
    }
  }

  void _home() => setState(() {
        mode = _Mode.home;
        msgs.clear();
        cat = null;
        results = null;
      });

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: mode == _Mode.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home();
      },
      child: Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(
          title: mode == _Mode.home && widget.isTab
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Explore', style: T.screen),
                  GestureDetector(
                    onTap: () => _locate(ask: true).then((_) => _loadNear()),
                    child: Text(
                      locating ? 'Finding where you are…' : pos != null ? 'Near you · places around your location' : 'Location off · tap to use it',
                      style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: pos == null && !locating ? exploreColor : C.text2),
                    ),
                  ),
                ])
              : Row(mainAxisSize: MainAxisSize.min, children: [
            ShaderMask(
              shaderCallback: (r) => exploreGradient.createShader(r),
              child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                mode == _Mode.browse ? cat?.label ?? 'Explore' : 'Explore',
                style: T.screen,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
          leadingWidth: mode == _Mode.home && widget.isTab ? 56 : null,
          titleSpacing: mode == _Mode.home && widget.isTab ? 6 : (mode == _Mode.home ? null : 0),
          leading: mode == _Mode.home
              ? (widget.isTab ? const MeButton() : null)
              : IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: _home),
          actions: [
            if (mode == _Mode.chat)
              IconButton(tooltip: 'New search', icon: const Icon(Icons.add_comment_outlined), onPressed: _home),
            if (mode != _Mode.home)
            IconButton(
              tooltip: 'Saved places',
              icon: const Icon(Icons.bookmarks_outlined),
              onPressed: () => context.push('/explore/saved'),
            ),
            if (widget.isTab) const BellButton() else const SizedBox(width: 4),
          ],
        ),
        body: statusError != null
            ? ListView(children: [ErrorPanel(error: statusError!, onRetry: () => setState(() { statusError = null; _start(); }))])
            : status == null
                ? const Skeleton(count: 3)
                : !_enabled
                    // Place search is off (no keys, or turned off in Admin): the tab still has today's things to do.
                    ? ListView(padding: const EdgeInsets.only(bottom: 24), children: const [TodayOnJhamgat(showFriends: true)])
                    : SafeArea(
                        top: false,
                        child: Column(children: [
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child: switch (mode) {
                                _Mode.home => _homeView(),
                                _Mode.chat => _chatView(),
                                _Mode.browse => _browseView(),
                              },
                            ),
                          ),
                          if (mode != _Mode.home) _inputBar(),
                        ]),
                      ),
      ),
    );
  }

  Widget _locationNote() {
    if (pos != null || locating) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(Icons.near_me_rounded, size: 15, color: pos != null ? C.accent : C.text2),
          const SizedBox(width: 6),
          Text(locating ? 'Finding your location…' : 'Searching near you', style: T.cap.copyWith(fontSize: 12)),
        ]),
      );
    }
    // Like ride apps: a small map, one clear sentence, and one button that brings up the phone's own
    // "Turn on location" dialog (or asks for permission), instead of a warning strip.
    final settings = (locProblem ?? '').contains('Settings');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 120, child: LocationArt()),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Here.serviceOff ? 'Turn on location' : 'We couldn\'t find you yet',
                style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              Here.serviceOff
                  ? 'Jhamgat needs your phone\'s location to show places near you. You can also name an area, like "momo in Baneshwor".'
                  : locProblem ?? 'Allow location to find places near you, or name an area.',
              style: T.cap.copyWith(fontSize: 13.5, height: 1.4),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (settings) TextButton(onPressed: Here.openSettings, style: TextButton.styleFrom(foregroundColor: C.text2), child: const Text('Open Settings')),
            TextButton(
              onPressed: () => _locate(ask: true),
              style: TextButton.styleFrom(foregroundColor: exploreColor, textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              child: Text(Here.serviceOff ? 'Turn on' : 'Try again'),
            ),
          ]),
        ),
      ]),
    );
  }

  /// The first upcoming plan, or the most recent one still being settled.
  Map? get _continuePlan => nextPlan;


  /// Voice: the phone's speech recogniser, then the question is sent as if typed.
  Future<void> _voice(void Function() send) async {
    if (asking) return;
    HapticFeedback.selectionClick();
    final t = await Device.listen(prompt: _ai ? 'Ask Jhamgat' : 'What are you looking for?');
    if (t == null || !mounted) return;
    input.text = t;
    send();
  }

  Widget _mic(void Function() send, {Color color = const Color(0xFF8A93A6)}) => Tooltip(
        message: 'Speak',
        child: _PulseMic(onTap: asking ? null : () => _voice(send)),
      );

  void _submit() {
    final t = input.text.trim();
    if (t.isEmpty) {
      focus.requestFocus();
      return;
    }
    if (!_ai) {
      _openCat(_Cat(t, t, Icons.search_rounded, exploreColor));
      input.clear();
      focus.unfocus();
      return;
    }
    _ask(t);
  }

  /// Discover / Ask Jhamgat, as in the mock.
  Widget _segment() => Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: C.lt(0xFFE9ECF4), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          for (final (i, label) in [(0, 'Discover'), (1, 'Ask Jhamgat')])
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final ask = i == 1;
                  if (ask == (mode == _Mode.chat)) return;
                  HapticFeedback.selectionClick();
                  if (ask) {
                    setState(() => mode = _Mode.chat);
                    WidgetsBinding.instance.addPostFrameCallback((_) => focus.requestFocus());
                  } else {
                    _home();
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: (i == 1) == (mode == _Mode.chat) ? C.raised : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: (i == 1) == (mode == _Mode.chat) ? const [BoxShadow(color: Color(0x1A101828), blurRadius: 3, offset: Offset(0, 1))] : null,
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (i == 1) ...[const Icon(Icons.auto_awesome_rounded, size: 16, color: exploreColor), const SizedBox(width: 5)],
                    Text(label,
                        style: T.body.copyWith(
                            fontSize: 13.5, fontWeight: FontWeight.w800, color: (i == 1) == (mode == _Mode.chat) ? C.text : C.text2)),
                  ]),
                ),
              ),
            ),
        ]),
      );

  Widget _homeView() {
    final plan = _continuePlan;
    return ListView(
      key: const ValueKey('home'),
      padding: const EdgeInsets.only(bottom: 16),
      children: staggered([
        if (_ai) _segment(),
        // Where shall we go? A painted scene for the time of day, the question, and the search box sitting on its edge.
        WhereHero(
          name: sessionOf(context).firstName,
          area: _area?.name,
          locating: locating,
          located: pos != null,
          weather: pos == null ? null : weather,
          search: TextField(
            controller: input,
            focusNode: focus,
            enabled: !asking,
            minLines: 1,
            maxLines: 3,
            maxLength: 500,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submit(),
            // A hardware Enter (tablet keyboards, Chromebooks) searches instead of starting a new line.
            onChanged: (v) {
              if (!v.contains('\n')) return;
              input.value = TextEditingValue(text: v.replaceAll('\n', ' ').trim(), selection: TextSelection.collapsed(offset: v.replaceAll('\n', ' ').trim().length));
              if (input.text.isNotEmpty) _submit();
            },
            style: T.body.copyWith(fontSize: 15.5),
            decoration: InputDecoration(
              // The hint types itself out, one idea after another, like someone asking.
              hint: TypingHint(
                key: ValueKey(_ai),
                focus: focus,
                prompts: _ai ? _aiPrompts : _searchPrompts,
                style: T.body.copyWith(color: const Color(0xFF9097A6), fontSize: 15.5),
              ),
              counterText: '',
              filled: true,
              fillColor: C.raised,
              prefixIcon: Icon(Icons.search_rounded, color: C.text, size: 22),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: input,
                builder: (_, v, _) => v.text.trim().isEmpty
                    ? (Device.supported
                        ? IconButton(tooltip: 'Speak', onPressed: asking ? null : () => _voice(_submit), icon: Icon(Icons.mic_none_rounded, color: C.text2))
                        : const SizedBox.shrink())
                    : Padding(
                        padding: const EdgeInsets.all(7),
                        child: Material(
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          color: C.text,
                          child: InkWell(
                            onTap: asking ? null : _submit,
                            child: SizedBox.square(
                              dimension: 34,
                              child: Icon(_ai ? Icons.arrow_upward_rounded : Icons.search_rounded, color: C.onText, size: 19),
                            ),
                          ),
                        ),
                      ),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
            ),
          ),
        ),
        // Ideas: one tap fills the box.
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Material(
                  color: C.surface,
                  shape: StadiumBorder(side: BorderSide(color: C.lt(0xFFE4E1DA))),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => context.push('/explore/saved'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.bookmark_rounded, size: 17, color: exploreColor),
                        const SizedBox(width: 6),
                        Text('Saved', style: T.cap.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: C.text)),
                      ]),
                    ),
                  ),
                ),
              ),
              for (final (icon, label, q) in _ai
                  ? const [
                      (Icons.ramen_dining_outlined, 'Momo under 300', 'momo under NPR 300'),
                      (Icons.deck_outlined, 'Rooftop dinner', 'rooftop dinner for 6'),
                      (Icons.local_cafe_outlined, 'Quiet café', 'quiet café to work from'),
                      (Icons.terrain_outlined, 'Day hike', 'day hike this Saturday'),
                      (Icons.cake_outlined, 'Birthday spot', 'birthday dinner for 10'),
                    ]
                  : const [
                      (Icons.ramen_dining_outlined, 'Momo', 'momo'),
                      (Icons.local_cafe_outlined, 'Café', 'café'),
                      (Icons.deck_outlined, 'Rooftop', 'rooftop'),
                      (Icons.terrain_outlined, 'Hiking', 'hiking'),
                    ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: C.surface,
                    shape: StadiumBorder(side: BorderSide(color: C.lt(0xFFE4E1DA))),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () {
                        input.text = q;
                        input.selection = TextSelection.collapsed(offset: q.length);
                        focus.requestFocus();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, size: 17, color: C.text2),
                          const SizedBox(width: 6),
                          Text(label, style: T.cap.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: C.text)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Only worth mentioning when it's about to run out.
        if (_ai && questionsLeft != null && questionsLeft! <= 3)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Text(questionsLeft == 0 ? 'No answers left today. Browsing still works.' : 'Only $questionsLeft ${questionsLeft == 1 ? 'answer' : 'answers'} left today',
                style: T.cap.copyWith(fontSize: 12, color: C.text3)),
          ),
        const Gap(8),
        if (pos == null && !locating) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: _locationNote()),
        if (plan != null) _ContinuePlan(plan, onTap: () => context.push('/outings/${plan['id']}')),
        const TodayOnJhamgat(),
        // Sponsored card high on the page, where people see it without scrolling far.
        const NativeAdCard(place: 'explore'),
        WeekendIdeas(onAsk: (q) {
          input.text = q;
          _ask(q);
        }),
        _Lbl('Plan something', trailing: _ai ? 'Uses 1 answer' : null),
        _Card(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (var r = 0; r < _plans.length; r += 2) ...[
              if (r > 0) Divider(height: 1, color: C.border),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _PlanTile(_plans[r], onTap: () => _plan(_plans[r]))),
                  VerticalDivider(width: 1, color: C.border),
                  Expanded(child: r + 1 < _plans.length ? _PlanTile(_plans[r + 1], onTap: () => _plan(_plans[r + 1])) : const SizedBox()),
                ]),
              ),
            ],
          ]),
        ),
        const _Lbl('Browse nearby'),
        SizedBox(
          height: 92,
          child: _Marquee(
            count: _cats.length,
            itemExtent: 74,
            builder: (i) => _CatTile(_cats[i], index: i, onTap: () => _openCat(_cats[i])),
          ),
        ),
        _Lbl(_area == null ? 'Places worth the trip' : 'Explore ${_area!.name}', trailing: _area == null ? 'Near you' : 'Famous · Fun · Nature'),
        _AutoSlider(
          spots: _area?.spots ?? anywhere,
          onTap: (sp) => _openCat(_Cat(sp.title, sp.query, sp.icon, sp.color, radiusKm: _area == null ? 15 : 40)),
        ),
        if (pos != null && _enabled) ...[
          _Lbl('Open now near you', action: 'See all', onAction: () => _openCat(_openCats[nearCat], openNowFirst: true)),
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              itemCount: _openCats.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _OpenTab(_openCats[i], on: i == nearCat, onTap: () => _pickNear(i)),
            ),
          ),
          const Gap(10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: near == null || nearLoading
                ? const Padding(key: ValueKey('l'), padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: exploreColor)))
                : near!.isEmpty
                    ? Padding(
                        key: ValueKey('e$nearCat'),
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                        child: Text('Nothing open right now within 3 km. Try another category.', style: T.cap),
                      )
                    : Column(key: ValueKey('n$nearCat'), children: [
                        for (final p in near!.take(3)) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: PlaceCard(p)),
                      ]),
          ),
        ],
        const GamesCorner(),
        const Gap(8),
        const GoogleCredit(),
      ]),
    );
  }

  /// Ask Jhamgat before the first question: ideas to try and your recent questions.
  Widget _askIntro() => ListView(
        key: const ValueKey('ask'),
        padding: const EdgeInsets.only(bottom: 16),
        children: staggered([
          _segment(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ask it like you\'d ask a friend', style: T.t1.copyWith(fontSize: 22, letterSpacing: -0.4, height: 1.2)),
              const SizedBox(height: 6),
              Text('Say who\'s coming, when, and roughly what you want to spend. Jhamgat finds places that fit and tells you why.',
                  style: T.cap.copyWith(fontSize: 14, height: 1.45, color: C.text2)),
            ]),
          ),
          const _Lbl('Questions people ask', trailing: 'Tap to ask · ✎ to change'),
          _Card(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final (i, (title, icon, color, text, _)) in _templates.indexed) ...[
                if (i > 0) Divider(height: 1, indent: 62, color: C.border),
                InkWell(
                  onTap: () => _ask(text),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                        child: Icon(icon, size: 18, color: Color.lerp(color, Colors.black, 0.2)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(title.toUpperCase(), style: T.lab.copyWith(fontSize: 10.5, letterSpacing: 1, color: Color.lerp(color, Colors.black, 0.25))),
                          const SizedBox(height: 2),
                          Text(text, style: T.body.copyWith(fontSize: 14.5, height: 1.35)),
                        ]),
                      ),
                      IconButton(
                        tooltip: 'Change it first',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _useTemplate(text),
                        icon: Icon(Icons.edit_outlined, size: 18, color: C.text3),
                      ),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
          if (recent.isNotEmpty) ...[
            _Lbl('Your recent questions', action: 'Clear', onAction: () async {
              final api = apiOf(context);
              setState(() => recent = []);
              await api.delete('/api/explore/recent').catchError((_) => null);
            }),
            _Card(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Column(children: [
                for (final r in recent.take(5))
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.history_rounded, color: C.text2),
                    title: Text(r, style: T.body),
                    trailing: Icon(Icons.north_west_rounded, size: 18, color: C.text2),
                    onTap: () => _ask(r),
                  ),
              ]),
            ),
          ],
        ]),
      );

  Widget _chatView() {
    if (msgs.isEmpty && !asking) return _askIntro();
    return ListView.builder(
      key: const ValueKey('chat'),
      controller: chatScroll,
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
      itemCount: msgs.length + (asking ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == msgs.length) return const _Thinking();
        final m = msgs[i];
        final last = i == msgs.length - 1;
        if (m.role == 'user') {
          return Align(
            alignment: Alignment.centerRight,
            child: Container(
              margin: const EdgeInsets.fromLTRB(60, 6, 16, 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: exploreGradient,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(4)),
              ),
              child: Text(m.text, style: T.body.copyWith(color: Colors.white)),
            ),
          );
        }
        if (m.failed) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Note(
              tone: Tone.err,
              icon: Icons.error_outline_rounded,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.text, style: T.cap.copyWith(color: C.errNote)),
                if (last && !m.retry && questionsLeft == 0) _extraQuestion(),
                if (last && m.retry)
                  TextButton(
                    onPressed: () {
                      final q = msgs.lastWhere((x) => x.role == 'user').text;
                      setState(() {
                        msgs.removeLast();
                        msgs.removeLast();
                      });
                      _ask(q);
                    },
                    child: const Text('Try again'),
                  ),
              ]),
            ),
          );
        }
        return Appear(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 40, 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const _GuideAvatar(),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: C.surface,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(4), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18)),
                    ),
                    child: Text(m.text, style: T.body),
                  ),
                ),
              ]),
            ),
            if (m.places.isNotEmpty) ...[
              if (m.title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(m.title!, style: T.section),
                ),
              SizedBox(
                height: 268,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: m.places.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, j) => PlaceCard(m.places[j], rank: j + 1, compact: true),
                ),
              ),
              const GoogleCredit(),
            ],
            if (last && m.suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in m.suggestions) _SuggestChip(s, onTap: () => _ask(s)),
                ]),
              ),
          ]),
        );
      },
    );
  }

  Widget _browseView() {
    final list = results;
    return Column(key: const ValueKey('browse'), children: [
      SizedBox(
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          children: [
            _Filter('Open now', openNow, () { setState(() => openNow = !openNow); _browse(); }, icon: Icons.schedule_rounded),
            _Filter('4.0+ ★', minRating == 4.0, () { setState(() => minRating = minRating == 4.0 ? null : 4.0); _browse(); }),
            _Filter('4.5+ ★', minRating == 4.5, () { setState(() => minRating = minRating == 4.5 ? null : 4.5); _browse(); }),
            _Filter('Nearest', sort == 'distance', () { setState(() => sort = sort == 'distance' ? 'relevance' : 'distance'); _browse(); },
                icon: Icons.near_me_rounded),
            _Filter('Top rated', sort == 'rating', () { setState(() => sort = sort == 'rating' ? 'relevance' : 'rating'); _browse(); },
                icon: Icons.emoji_events_rounded),
            for (final (v, l) in const [('INEXPENSIVE', 'Rs'), ('MODERATE', 'Rs Rs'), ('EXPENSIVE', 'Rs Rs Rs')])
              _Filter(l, prices.contains(v), () {
                setState(() => prices.contains(v) ? prices.remove(v) : prices.add(v));
                _browse();
              }),
          ],
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _browse,
          child: browseError != null
              ? ListView(children: [ErrorPanel(error: browseError!, onRetry: _browse)])
              : list == null
                  ? const Skeleton(count: 4)
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: [
                        if (pos == null) _locationNote(),
                        if (browsing) const LinearProgressIndicator(minHeight: 2, color: exploreColor),
                        if (list.isEmpty)
                          EmptyState(
                            icon: cat?.icon ?? Icons.search_off_rounded,
                            color: exploreColor,
                            title: 'Nothing found',
                            body: openNow || minRating != null || prices.isNotEmpty
                                ? 'Try removing a filter.'
                                : 'Nothing like that nearby on Google Maps.',
                          ),
                        for (var i = 0; i < list.length; i++) ...[
                          PlaceCard(list[i], rank: sort == 'rating' ? i + 1 : null),
                          const Gap(10),
                        ],
                        if (list.isNotEmpty) const GoogleCredit(),
                      ],
                    ),
        ),
      ),
    ]);
  }

  Widget _inputBar() {
    final hint = !_ai
        ? 'Search, e.g. "momo in Baneshwor"'
        : mode == _Mode.browse
            ? 'Ask about these places…'
            : mode == _Mode.chat && msgs.isNotEmpty
                ? 'Ask a follow-up…'
                : 'Ask anything nearby…';
    void submit() {
      final t = input.text.trim();
      if (t.isEmpty) return;
      if (!_ai) {
        // Without the guide, typed text is a direct Google search.
        setState(() {
          cat = _Cat(t, t, Icons.search_rounded, exploreColor);
          browseQuery = t;
          mode = _Mode.browse;
          results = null;
        });
        input.clear();
        focus.unfocus();
        _browse();
        return;
      }
      _ask(mode == _Mode.browse && cat != null ? '${cat!.label} near me: $t' : t);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: C.surface,
        boxShadow: [BoxShadow(color: Color(0x14101828), blurRadius: 18, offset: Offset(0, -4))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_ai && questionsLeft != null && questionsLeft! <= 5)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              questionsLeft == 0 ? 'No questions left today. Categories still work.' : '$questionsLeft questions left today',
              style: T.cap.copyWith(fontSize: 12),
            ),
          ),
        if (_ai && questionsLeft == 0) _extraQuestion(),
        Row(children: [
          Expanded(
            child: TextField(
              controller: input,
              focusNode: focus,
              enabled: !asking,
              minLines: 1,
              maxLines: 4,
              maxLength: 500,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                hintText: hint,
                hintMaxLines: 1,
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: C.bg,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: Device.supported ? _mic(submit, color: C.text2) : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: const BoxDecoration(gradient: exploreGradient, shape: BoxShape.circle),
              child: InkWell(
                onTap: asking ? null : submit,
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: asking
                      ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : Icon(_ai ? Icons.arrow_upward_rounded : Icons.search_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// A row that drifts slowly sideways on its own and loops, like a ticker. Touching it stops the drift so the
/// person can swipe and tap; it starts again a moment after they let go.
class _Marquee extends StatefulWidget {
  const _Marquee({required this.count, required this.itemExtent, required this.builder});
  final int count;
  final double itemExtent;
  final Widget Function(int) builder;

  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> with SingleTickerProviderStateMixin {
  final sc = ScrollController();
  late final Ticker ticker = createTicker(_tick);
  Duration? last;
  bool held = false;
  Timer? resume;

  static const _speed = 22.0; // pixels a second: noticeable, never distracting

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!MediaQuery.of(context).disableAnimations) ticker.start();
    });
  }

  void _tick(Duration t) {
    final dt = last == null ? 0.0 : (t - last!).inMicroseconds / 1e6;
    last = t;
    if (held || !sc.hasClients) return;
    final loop = widget.count * widget.itemExtent;
    var next = sc.offset + _speed * dt;
    // The list is the same items over and over; jumping back one full loop is invisible.
    if (next >= loop * 2) next -= loop;
    sc.jumpTo(next);
  }

  void _hold() {
    resume?.cancel();
    held = true;
  }

  void _release() {
    resume?.cancel();
    resume = Timer(const Duration(milliseconds: 2500), () {
      if (!mounted || !sc.hasClients) return;
      final loop = widget.count * widget.itemExtent;
      // Keep well inside the repeated list so there is always room to drift.
      if (sc.offset > loop * 2) sc.jumpTo(sc.offset - loop);
      held = false;
    });
  }

  @override
  void dispose() {
    resume?.cancel();
    ticker.dispose();
    sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _hold(),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: ListView.builder(
          controller: sc,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          scrollDirection: Axis.horizontal,
          itemExtent: widget.itemExtent,
          itemCount: widget.count * 40,
          itemBuilder: (_, i) => Center(child: widget.builder(i % widget.count)),
        ),
      );
}

class _CatTile extends StatelessWidget {
  const _CatTile(this.c, {required this.onTap, this.index = 0});
  final _Cat c;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) => Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 68,
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: C.raised,
                  shape: BoxShape.circle,
                  border: Border.all(color: C.border),
                  boxShadow: const [BoxShadow(color: Color(0x0A101828), blurRadius: 8, offset: Offset(0, 3))],
                ),
                child: Icon(c.icon, color: C.text3, size: 24),
              ),
              const SizedBox(height: 7),
              Text(c.label, style: T.cap.copyWith(fontSize: 12, color: C.text, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      );
}

class _SuggestChip extends StatelessWidget {
  const _SuggestChip(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
        label: Text(text),
        labelStyle: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w600),
        backgroundColor: C.surface,
        side: BorderSide(color: C.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        onPressed: onTap,
      );
}

class _Filter extends StatelessWidget {
  const _Filter(this.label, this.on, this.onTap, {this.icon});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          avatar: icon == null ? null : Icon(icon, size: 16, color: on ? Colors.white : exploreColor),
          showCheckmark: false,
          label: Text(label),
          selected: on,
          labelStyle: T.cap.copyWith(color: on ? Colors.white : C.text, fontWeight: FontWeight.w700),
          selectedColor: exploreColor,
          backgroundColor: C.surface,
          side: BorderSide(color: on ? exploreColor : C.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          onSelected: (_) => onTap(),
        ),
      );
}

class _GuideAvatar extends StatelessWidget {
  const _GuideAvatar();

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(gradient: exploreGradient, shape: BoxShape.circle),
        child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 16),
      );
}

/// "Searching Google Maps…" while the guide works, with the steps it goes through.
class _Thinking extends StatefulWidget {
  const _Thinking();

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking> {
  static const steps = ['Searching Google Maps…', 'Reading ratings and reviews…', 'Picking the best ones…'];
  int i = 0;
  Timer? t;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      if (mounted && i < steps.length - 1) setState(() => i++);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          const _GuideAvatar(),
          const SizedBox(width: 10),
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: exploreColor)),
          const SizedBox(width: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(steps[i], key: ValueKey(i), style: T.cap.copyWith(color: C.text3, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

/// The white card used across Explore (mock: radius 18, 14 side margins, soft shadow).
class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  static Color get color => C.surface;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
          border: C.dark ? Border.all(color: C.border) : null,
          boxShadow: const [
            BoxShadow(color: Color(0x0D101828), blurRadius: 3, offset: Offset(0, 1)),
            BoxShadow(color: Color(0x0A101828), blurRadius: 18, offset: Offset(0, 6)),
          ],
        ),
        child: child,
      );
}

/// Small grey section label with an optional note or action on the right.
class _Lbl extends StatelessWidget {
  const _Lbl(this.text, {this.trailing, this.action, this.onAction});
  final String text;
  final String? trailing, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: Row(children: [
            Expanded(child: Text(text, style: T.body.copyWith(fontSize: 17, fontWeight: FontWeight.w800, color: C.text, letterSpacing: -0.3))),
            if (trailing != null) Text(trailing!, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: C.text2)),
            if (action != null)
              GestureDetector(
                onTap: onAction,
                child: Text(action!, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: exploreColor)),
              ),
          ]),
        ),
      );
}

class _ContinuePlan extends StatelessWidget {
  const _ContinuePlan(this.plan, {required this.onTap});
  final Map plan;
  final VoidCallback onTap;

  static String _initials(String s) {
    final w = s.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    if (w.isEmpty) return '?';
    return (w.length == 1 ? w[0].substring(0, w[0].length.clamp(0, 2)) : '${w[0][0]}${w[1][0]}').toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final start = DateTime.tryParse('${plan['startAt']}')?.toLocal();
    final going = (plan['goingCount'] as num?)?.toInt() ?? 0;
    final where = (plan['location'] as String?)?.trim();
    final line = [
      if (start != null) DateFormat(start.difference(DateTime.now()).inDays.abs() < 6 ? 'EEE h:mm a' : 'd MMM, h:mm a').format(start),
      if (where != null && where.isNotEmpty) where,
      if (going > 0) '$going going' else if (plan['groupName'] != null) '${plan['groupName']}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
      child: Material(
        color: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: C.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 48,
                height: 52,
                decoration: BoxDecoration(color: C.lt(0xFFFFF1E8), borderRadius: BorderRadius.circular(12)),
                child: start == null
                    ? Center(child: Text(_initials('${plan['groupName'] ?? plan['title']}'),
                        style: T.body.copyWith(color: const Color(0xFFC2560B), fontWeight: FontWeight.w800)))
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(DateFormat('MMM').format(start).toUpperCase(),
                            style: const TextStyle(color: Color(0xFFC2560B), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                        Text('${start.day}', style: TextStyle(color: C.text, fontSize: 19, fontWeight: FontWeight.w800, height: 1.1)),
                      ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('UP NEXT', style: TextStyle(color: C.text2, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  const SizedBox(height: 2),
                  Text('${plan['title']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: T.body.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                  Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: C.text2),
            ]),
          ),
        ),
      ),
    );
  }
}


/// A gentle float-and-tilt, phase-shifted so a row of icons ripples instead of moving in step.
class Bob extends StatefulWidget {
  const Bob({super.key, required this.child, this.phase = 0, this.amount = 3});
  final Widget child;
  final double phase;
  final double amount;

  @override
  State<Bob> createState() => _BobState();
}

class _BobState extends State<Bob> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      c.stop();
    } else if (!c.isAnimating) {
      c.repeat();
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        child: widget.child,
        builder: (_, child) {
          final w = (c.value + widget.phase) * 2 * math.pi;
          return Transform.translate(
            offset: Offset(0, -widget.amount * math.sin(w)),
            child: Transform.rotate(angle: 0.06 * math.sin(w * 0.5), child: child),
          );
        },
      );
}

/// The top of Explore: a small painted Nepal (hills, prayer flags, sun or moon) whose sky follows the time of day,
/// a greeting, the question, where you are, and the search box resting on the scene's lower edge.
class WhereHero extends StatelessWidget {
  const WhereHero({super.key, required this.name, required this.area, required this.locating, required this.located, required this.search, this.phase, this.weather});
  /// {condition, day, tempC, label, credit} or null (location off): then the painting follows the clock.
  final Map? weather;
  /// 0 morning, 1 day, 2 evening, 3 night; from the clock when null.
  final int? phase;
  final String name;
  final String? area;
  final bool locating, located;
  final Widget search;

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final phase = this.phase ?? (h >= 5 && h < 11 ? 0 : h < 16 ? 1 : h < 20 ? 2 : 3);
    final cond = weather?['condition'] as String?, isDay = weather?['day'] as bool?;
    final dark = WeatherSky.darkSky(cond, isDay, phase);
    final ink = dark ? Colors.white : const Color(0xFF1B2233);
    var (hello, question) = switch (phase) {
      0 => ('Good morning', 'Where to this morning?'),
      1 => ('Good afternoon', 'Where shall we go?'),
      2 => ('Good evening', 'Where to tonight?'),
      _ => (h >= 20 ? 'Good evening' : 'Hello', 'Where to tonight?'),
    };
    if (cond == 'RAIN' || cond == 'THUNDER') question = 'Somewhere cosy?';
    if (cond == 'SNOW') question = 'Somewhere warm?';
    final where = locating ? 'Finding you…' : area ?? (located ? 'Near you' : 'Location off');
    final temp = weather?['tempC'];
    final sky = [if (temp != null) '$temp°', if (weather?['label'] != null) '${weather!['label']}'].join(' ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: SizedBox(
        height: 232,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 204,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(fit: StackFit.expand, children: [
                // A painted Kathmandu valley (art/explore), toned for the time of day.
                WeatherSky(image: Image.asset('assets/explore/valley.jpg', fit: BoxFit.cover, alignment: const Alignment(0, 0.25)), condition: cond, day: isDay, phase: phase),
                // A soft veil behind the words so they read on any part of the sky.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: const Alignment(0.6, 0.6),
                      colors: dark
                          ? [const Color(0x99101530), const Color(0x00101530)]
                          : [Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0)],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 4),
                      child: Text(name.isEmpty ? hello : '$hello, $name',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 13.5, color: ink.withValues(alpha: 0.8), fontWeight: FontWeight.w600)),
                    ),
                    Text(question, style: T.screen.copyWith(fontSize: 27, color: ink, letterSpacing: -0.8, height: 1.1)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
                      decoration: BoxDecoration(color: (dark ? Colors.white : Colors.black).withValues(alpha: dark ? 0.16 : 0.06), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(located || area != null ? Icons.near_me_rounded : Icons.location_off_outlined, size: 14, color: ink),
                        const SizedBox(width: 5),
                        Flexible(child: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink))),
                        if (sky.isNotEmpty) ...[
                          Container(width: 3, height: 3, margin: const EdgeInsets.symmetric(horizontal: 7), decoration: BoxDecoration(color: ink.withValues(alpha: 0.6), shape: BoxShape.circle)),
                          Flexible(child: Text(sky, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink))),
                        ],
                      ]),
                    ),

                  ]),
                ),
              ]),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            top: 172,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(color: Color(0x1F101828), blurRadius: 24, offset: Offset(0, 10)),
                  BoxShadow(color: Color(0x0F101828), blurRadius: 4, offset: Offset(0, 1)),
                ],
              ),
              child: search,
            ),
          ),
        ]),
      ),
    );
  }
}

/// One plan in the "Plan something" card: a tinted icon, the title and what it gives you.
class _PlanTile extends StatelessWidget {
  const _PlanTile(this.p, {required this.onTap});
  final _Plan p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tint = p.colors.first;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Icon(p.icon, size: 16, color: Color.lerp(tint, C.dark ? Colors.white : Colors.black, 0.2)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: C.text, fontWeight: FontWeight.w700, fontSize: 14, letterSpacing: -0.2)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(p.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.text2, fontSize: 12, height: 1.3)),
        ]),
      ),
    );
  }
}

/// Free photos of named places (Wikipedia / Wikimedia Commons, via our server), shared by every card.
class SpotPhotos {
  static final Map<String, Map?> _got = {};
  static final Set<String> _queue = {}, _asked = {};
  static final changes = ValueNotifier(0);
  static Timer? _t;

  static Map? of(String q) => _got[q];

  static void want(Api api, String q) {
    if (_got.containsKey(q) || _asked.contains(q)) return;
    _queue.add(q);
    _t ??= Timer(const Duration(milliseconds: 60), () => _flush(api));
  }

  static Future<void> _flush(Api api) async {
    _t = null;
    while (_queue.isNotEmpty) {
      final batch = _queue.take(12).toList();
      _queue.removeAll(batch);
      _asked.addAll(batch);
      try {
        final r = await api.get('/api/explore/spot-photos', {'q': batch.join('|')});
        final m = (r['photos'] as Map?) ?? {};
        for (final q in batch) {
          _got[q] = m[q] is Map ? m[q] as Map : null;
        }
        changes.value++;
      } catch (_) {
        _asked.removeAll(batch); // older server or offline: keep the coloured cards, try again later
        return;
      }
    }
  }
}

/// The photographer and licence for a free photo, as the Commons licences ask. Nothing until the photo is in.
class SpotCredit extends StatelessWidget {
  const SpotCredit(this.query, {super.key});
  final String query;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: SpotPhotos.changes,
        builder: (_, _, _) {
          final credit = SpotPhotos.of(query)?['credit'] as String?;
          if (credit == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
            child: Text('📷 $credit',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 8.5)),
          );
        },
      );
}

/// A place photo filling its box, with the coloured gradient and icon until (or unless) it arrives.
class SpotPhoto extends StatelessWidget {
  const SpotPhoto(this.query, {super.key, required this.colors, required this.icon, this.showCredit = false});
  final String query;
  final bool showCredit;
  final List<Color> colors;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    SpotPhotos.want(apiOf(context), query);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Align(alignment: const Alignment(0.9, -0.2), child: Icon(icon, size: 90, color: Colors.white.withValues(alpha: 0.22))),
    );
    return ValueListenableBuilder(
      valueListenable: SpotPhotos.changes,
      builder: (_, _, _) {
        final photo = SpotPhotos.of(query);
        final url = photo?['url'] as String?;
        if (url == null) return fallback;
        final img = Image.network(
          url.startsWith('http') ? url : '$apiBase$url',
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
          frameBuilder: (_, child, frame, sync) => sync
              ? child
              : Stack(fit: StackFit.expand, children: [
                  fallback,
                  AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 400), child: child),
                ]),
        );
        final credit = photo?['credit'] as String?;
        if (!showCredit || credit == null) return img;
        // The Commons licences ask for the photographer and licence to be shown.
        return Stack(fit: StackFit.expand, children: [
          img,
          Positioned(
            right: 8,
            bottom: 1,
            left: 8,
            child: Text('📷 $credit',
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 8.5, shadows: const [Shadow(blurRadius: 3)])),
          ),
        ]);
      },
    );
  }
}

/// Destination cards that slide by themselves every few seconds and pause while touched.
class _AutoSlider extends StatefulWidget {
  const _AutoSlider({required this.spots, required this.onTap});
  final List<Spot> spots;
  final ValueChanged<Spot> onTap;

  @override
  State<_AutoSlider> createState() => _AutoSliderState();
}

class _AutoSliderState extends State<_AutoSlider> {
  final pc = PageController(viewportFraction: 0.9);
  Timer? t;
  int page = 0;
  bool held = false;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 4200), (_) {
      if (!mounted || held || !pc.hasClients || widget.spots.length < 2) return;
      if (MediaQuery.of(context).disableAnimations) return;
      pc.animateToPage((page + 1) % widget.spots.length, duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
    });
  }

  @override
  void didUpdateWidget(_AutoSlider old) {
    super.didUpdateWidget(old);
    if (old.spots != widget.spots && pc.hasClients) {
      page = 0;
      pc.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    t?.cancel();
    pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spots = widget.spots;
    return Column(children: [
      SizedBox(
        height: 300,
        child: Listener(
          onPointerDown: (_) => held = true,
          onPointerUp: (_) => Future.delayed(const Duration(seconds: 3), () => held = false),
          child: PageView.builder(
            controller: pc,
            itemCount: spots.length,
            onPageChanged: (i) => setState(() => page = i),
            itemBuilder: (_, i) => AnimatedBuilder(
              animation: pc,
              builder: (_, child) {
                final d = pc.position.haveDimensions ? ((pc.page ?? 0) - i).abs().clamp(0.0, 1.0) : (i == 0 ? 0.0 : 1.0);
                return Transform.scale(scale: 1 - 0.06 * d, child: child);
              },
              child: _SpotCard(spots[i], index: i, onTap: () => widget.onTap(spots[i])),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < spots.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == page ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == page ? C.text : C.text2.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(3)),
          ),
      ]),
      const SizedBox(height: 10),
    ]);
  }
}

class _SpotCard extends StatelessWidget {
  const _SpotCard(this.s, {required this.onTap, required this.index});
  final Spot s;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 10),
        child: Material(
          color: C.surface,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          elevation: 0,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: C.border),
              boxShadow: const [BoxShadow(color: Color(0x0F101828), blurRadius: 16, offset: Offset(0, 6))],
            ),
            child: InkWell(
              onTap: onTap,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    SpotPhoto(s.photoTopic, colors: s.gradient, icon: s.icon),
                    Positioned(left: 0, right: 0, bottom: 0, child: SpotCredit(s.photoTopic)),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.kind.toUpperCase(),
                            style: const TextStyle(color: exploreColor, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                        const SizedBox(height: 3),
                        Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: C.text, fontSize: 17.5, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                        const SizedBox(height: 1),
                        Text(s.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.text2, fontSize: 13)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.border)),
                      child: Icon(Icons.arrow_forward_rounded, size: 18, color: C.text),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _OpenTab extends StatelessWidget {
  const _OpenTab(this.c, {required this.on, required this.onTap});
  final _Cat c;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? C.text : C.raised,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? C.text : C.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(c.icon, size: 16, color: on ? C.onText : C.text2),
            const SizedBox(width: 6),
            Text(c.label, style: T.cap.copyWith(fontWeight: FontWeight.w700, color: on ? C.onText : C.text)),
          ]),
        ),
      );
}

class _PulseMic extends StatefulWidget {
  const _PulseMic({required this.onTap});
  final VoidCallback? onTap;

  @override
  State<_PulseMic> createState() => _PulseMicState();
}

class _PulseMicState extends State<_PulseMic> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Speak',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SizedBox.square(
            dimension: 44,
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => Stack(alignment: Alignment.center, children: [
                for (var i = 0; i < 2; i++)
                  Builder(builder: (_) {
                    final p = (c.value + i / 2) % 1.0;
                    return Container(
                      width: 26 + 18 * p,
                      height: 26 + 18 * p,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: exploreColor.withValues(alpha: 0.22 * (1 - p))),
                    );
                  }),
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: exploreGradient),
                  child: const Icon(Icons.mic_rounded, color: Colors.white, size: 18),
                ),
              ]),
            ),
          ),
        ),
      );
}


const _aiPrompts = [
  'Momo for 4 under NPR 800…',
  'Rooftop café with a view in Thamel',
  'Date night under NPR 2,000',
  'Quiet café to work, good wifi',
  'Birthday dinner for 10 in Jhamsikhel',
  'Sunrise spot near Kathmandu',
  'Thakali khana set, not too far',
  'Somewhere fun when it rains',
];

const _searchPrompts = [
  'Search places, e.g. momo',
  'Search places, e.g. thakali',
  'Search places, e.g. rooftop café',
  'Search places, e.g. futsal',
];

/// A hint that types itself: each prompt appears letter by letter with a blinking caret, rests, then
/// rubs itself out and the next one starts. Stops (shows nothing) while there's text in the box.
class TypingHint extends StatefulWidget {
  const TypingHint({super.key, required this.prompts, required this.style, this.focus});
  final List<String> prompts;
  final TextStyle style;

  /// While the box has focus the real text cursor is there, so the drawn caret hides.
  final FocusNode? focus;

  @override
  State<TypingHint> createState() => _TypingHintState();
}

class _TypingHintState extends State<TypingHint> with SingleTickerProviderStateMixin {
  late final AnimationController _caret = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();
  Timer? _t;
  int _i = 0, _n = 0;
  bool _deleting = false, _resting = false;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 500), _tick);
    widget.focus?.addListener(_refocus);
  }

  void _refocus() => setState(() {});

  void _tick() {
    if (!mounted) return;
    final text = widget.prompts[_i % widget.prompts.length];
    Duration next;
    if (!_deleting) {
      if (_n < text.characters.length) {
        _n++;
        // a human rhythm: quicker inside words, a beat after spaces and commas
        final ch = text.characters.elementAt(_n - 1);
        next = Duration(milliseconds: ch == ' ' ? 90 : ch == ',' ? 220 : 38 + (_n * 7) % 30);
      } else if (!_resting) {
        _resting = true;
        next = const Duration(milliseconds: 1900);
      } else {
        _resting = false;
        _deleting = true;
        next = const Duration(milliseconds: 18);
      }
    } else {
      if (_n > 0) {
        _n--;
        next = const Duration(milliseconds: 18);
      } else {
        _deleting = false;
        _i++;
        next = const Duration(milliseconds: 350);
      }
    }
    setState(() {});
    _t = Timer(next, _tick);
  }

  @override
  void dispose() {
    _t?.cancel();
    widget.focus?.removeListener(_refocus);
    _caret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.prompts[_i % widget.prompts.length].characters.take(_n).toString();
    return Semantics(
      label: widget.prompts.first,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(text, style: widget.style, maxLines: 1, overflow: TextOverflow.clip, softWrap: false)),
        if (widget.focus?.hasFocus != true)
        AnimatedBuilder(
          animation: _caret,
          builder: (_, _) => Opacity(
            // the caret stays solid while typing and blinks while resting
            opacity: !_resting || _caret.value < 0.55 ? 1 : 0,
            child: Container(
              width: 2,
              height: (widget.style.fontSize ?? 15) * 1.2,
              margin: const EdgeInsets.only(left: 1),
              decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(1)),
            ),
          ),
        ),
      ]),
    );
  }
}
