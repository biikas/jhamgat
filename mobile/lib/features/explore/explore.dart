import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/top_bar.dart';
import '../../core/widgets.dart';
import 'places_ui.dart';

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
  _Msg.user(this.text) : role = 'user', title = null, places = const [], suggestions = const [], failed = false;
  _Msg.guide(this.text, {this.title, this.places = const [], this.suggestions = const []}) : role = 'assistant', failed = false;
  _Msg.error(this.text) : role = 'error', title = null, places = const [], suggestions = const [], failed = true;
  final String role;
  final String text;
  final String? title;
  final List<Map> places;
  final List<String> suggestions;
  final bool failed;
}

class _Cat {
  const _Cat(this.label, this.query, this.icon, this.color);
  final String label;
  final String query;
  final IconData icon;
  final Color color;
}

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

const _ideas = [
  'Best thakali near me',
  'A quiet café to work from',
  'ATM open now',
  'Restaurant for 8 friends, not too expensive',
  'Pharmacy open late',
  'Momo places with parking',
];

class _ExploreScreenState extends State<ExploreScreen> {
  final input = TextEditingController();
  final focus = FocusNode();
  final chatScroll = ScrollController();

  Map? status;
  Object? statusError;
  Position? pos;
  bool locating = false;
  String? locProblem;
  List<String> recent = [];

  /// The next plan in any of your groups ("Continue your plan"), from the home summary.
  Map? nextPlan;

  /// A few places open now near you, fetched once per app session (Google charges per search).
  static List<Map>? _nearCache;
  List<Map>? near;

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
    _locate(ask: true).then((_) => _loadNear());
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
    if (_nearCache != null) {
      if (mounted) setState(() => near = _nearCache);
      return;
    }
    final p = pos;
    if (p == null || !_enabled) return;
    try {
      final r = await apiOf(context).get('/api/explore/nearby',
          {'q': 'restaurant', 'lat': p.latitude, 'lng': p.longitude, 'openNow': true, 'sort': 'rating', 'radiusKm': 3}) as Map;
      final list = [for (final x in (r['places'] as List).take(3)) Map.of(x as Map)];
      _nearCache = list;
      if (mounted) setState(() => near = list);
    } catch (_) {}
  }

  Future<void> _locate({bool ask = false}) async {
    setState(() => locating = true);
    final p = await Here.get(ask: ask);
    if (!mounted) return;
    setState(() {
      pos = p;
      locating = false;
      locProblem = p == null ? Here.problem : null;
    });
  }

  bool get _enabled => status?['enabled'] == true;
  bool get _ai => status?['ai'] == true;

  // ---- Asking (Claude) ----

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
      setState(() => msgs.add(_Msg.error(e is ApiError ? e.message : 'Something went wrong. Try again.')));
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
                    ? const EmptyState(
                        icon: Icons.auto_awesome_rounded,
                        color: exploreColor,
                        title: 'Explore is coming soon',
                        body: 'Soon you\'ll be able to find restaurants, ATMs, hospitals and more near you, just by asking.',
                      )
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Note(
        icon: Icons.location_off_rounded,
        tone: Tone.wait,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(locProblem ?? 'Allow location to find places near you.', style: T.cap.copyWith(color: C.waitNote)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            OutlinedButton(onPressed: () => _locate(ask: true), child: const Text('Use my location')),
            if ((locProblem ?? '').contains('Settings')) TextButton(onPressed: Here.openSettings, child: const Text('Open Settings')),
          ]),
        ]),
      ),
    );
  }

  /// The first upcoming plan, or the most recent one still being settled.
  Map? get _continuePlan => nextPlan;

  void _addToQuestion(String t) {
    final cur = input.text.trim();
    input.text = cur.isEmpty ? t : '$cur, ${t.toLowerCase()}';
    input.selection = TextSelection.collapsed(offset: input.text.length);
    focus.requestFocus();
  }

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
        decoration: BoxDecoration(color: const Color(0xFFE9ECF4), borderRadius: BorderRadius.circular(14)),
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
                    color: (i == 1) == (mode == _Mode.chat) ? Colors.white : Colors.transparent,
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
        // Where shall we go? — the question box itself, with chips that add to it.
        _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Where shall we go?', style: T.screen.copyWith(fontSize: 22)),
            const Gap(10),
            TextField(
              controller: input,
              focusNode: focus,
              enabled: !asking,
              minLines: 1,
              maxLines: 3,
              maxLength: 500,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              style: T.body,
              decoration: InputDecoration(
                hintText: _ai ? 'Momo for 4 under NPR 800 near Patan…' : 'Search, e.g. "momo in Baneshwor"',
                hintMaxLines: 1,
                hintStyle: T.body.copyWith(color: const Color(0xFF8A93A6)),
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: C.bg,
                prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF8A93A6)),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: input,
                  builder: (_, v, _) => AnimatedScale(
                    scale: v.text.trim().isEmpty ? 0 : 1,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Material(
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: Ink(
                          decoration: const BoxDecoration(gradient: exploreGradient, shape: BoxShape.circle),
                          child: InkWell(
                            onTap: asking ? null : _submit,
                            child: SizedBox.square(
                              dimension: 34,
                              child: Icon(_ai ? Icons.arrow_upward_rounded : Icons.search_rounded, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const Gap(10),
            Wrap(spacing: 7, runSpacing: 7, children: [
              if (_ai)
                for (final (i, t) in [(Icons.schedule_rounded, 'Tonight'), (Icons.group_rounded, '4 people'), (Icons.payments_rounded, 'Under NPR 800')])
                  _QuickChip(i, t, onTap: () => _addToQuestion(t)),
              _QuickChip(Icons.bookmarks_rounded, 'Saved', accent: true, onTap: () => context.push('/explore/saved')),
            ]),
            if (_ai && questionsLeft != null) ...[
              const Gap(10),
              Row(children: [
                const Icon(Icons.bolt_rounded, size: 16, color: exploreColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(questionsLeft == 0 ? 'No answers left today. Browsing still works.' : '$questionsLeft answers left today',
                      style: T.cap.copyWith(fontSize: 12.5)),
                ),
              ]),
            ],
          ]),
        ),
        if (pos == null && !locating) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: _locationNote()),
        if (plan != null) _ContinuePlan(plan, onTap: () => context.push('/outings/${plan['id']}')),
        const _Lbl('Browse nearby'),
        SizedBox(
          height: 86,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            scrollDirection: Axis.horizontal,
            itemCount: _cats.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _CatTile(_cats[i], onTap: () => _openCat(_cats[i])),
          ),
        ),
        const _Lbl('Ideas for this week', trailing: 'No AI answer used'),
        SizedBox(
          height: 164,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            scrollDirection: Axis.horizontal,
            itemCount: _weekIdeas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _IdeaCard(_weekIdeas[i], onTap: () => _openCat(_weekIdeas[i].cat)),
          ),
        ),
        if (near != null && near!.isNotEmpty) ...[
          _Lbl('Open now near you', action: 'See all', onAction: () => _openCat(const _Cat('Open now', 'restaurant', Icons.restaurant_rounded, exploreColor), openNowFirst: true)),
          for (final p in near!.take(2)) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: PlaceCard(p)),
        ],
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
          _Card(
            color: const Color(0xFFFFF4EA),
            child: Row(children: [
              const _GuideAvatar(),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Tell me who, when and your budget. I\'ll find places that fit and say why.',
                    style: T.body.copyWith(fontSize: 14)),
              ),
            ]),
          ),
          const _Lbl('Try asking'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final i in _ideas) _SuggestChip(i, icon: Icons.auto_awesome_rounded, onTap: () => _ask(i)),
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
                    leading: const Icon(Icons.history_rounded, color: C.text2),
                    title: Text(r, style: T.body),
                    trailing: const Icon(Icons.north_west_rounded, size: 18, color: C.text2),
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
                if (last)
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
                    decoration: const BoxDecoration(
                      color: Colors.white,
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
      decoration: const BoxDecoration(
        color: Colors.white,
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

class _CatTile extends StatelessWidget {
  const _CatTile(this.c, {required this.onTap});
  final _Cat c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 66,
            child: Column(children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(color: C.tint(c.color, 0.12), borderRadius: BorderRadius.circular(17)),
                child: Icon(c.icon, color: c.color, size: 26),
              ),
              const SizedBox(height: 5),
              Text(c.label, style: T.cap.copyWith(fontSize: 12, color: C.text, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      );
}

class _QuickChip extends StatelessWidget {
  const _QuickChip(this.icon, this.text, {required this.onTap, this.accent = false});
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) => Pressable(
        child: Material(
          color: Colors.white,
          shape: const StadiumBorder(side: BorderSide(color: C.border)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: accent ? exploreColor : C.text2),
                const SizedBox(width: 5),
                Text(text, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent ? exploreColor : C.text)),
              ]),
            ),
          ),
        ),
      );
}

class _SuggestChip extends StatelessWidget {
  const _SuggestChip(this.text, {required this.onTap, this.icon});
  final String text;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ActionChip(
        avatar: icon == null ? null : Icon(icon, size: 16, color: exploreColor),
        label: Text(text),
        labelStyle: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w600),
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFFFD3B0)),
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
          backgroundColor: Colors.white,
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

class _Idea {
  const _Idea(this.title, this.sub, this.icon, this.color, this.cat);
  final String title, sub;
  final IconData icon;
  final Color color;
  final _Cat cat;
}

/// Editorial ideas: each opens a plain Google Maps browse, so none of them uses an AI answer.
const _weekIdeas = [
  _Idea('An afternoon in Patan', 'Durbar Square, courtyards and cafés', Icons.route_rounded, Color(0xFF0A8F78),
      _Cat('Patan', 'things to do in Patan Lalitpur', Icons.route_rounded, Color(0xFF0A8F78))),
  _Idea('Somewhere quiet', 'Cafés where you can talk', Icons.local_cafe_rounded, Color(0xFF6366F1),
      _Cat('Quiet cafés', 'quiet cafe', Icons.local_cafe_rounded, Color(0xFF6366F1))),
  _Idea('Day out under 2 hours', 'Nagarkot, Chandragiri, Shivapuri', Icons.landscape_rounded, Color(0xFFE6399B),
      _Cat('Day out', 'viewpoint hiking day trip near Kathmandu', Icons.landscape_rounded, Color(0xFFE6399B))),
  _Idea('Big table tonight', 'Restaurants good for groups', Icons.groups_rounded, Color(0xFFFF7A1A),
      _Cat('For groups', 'restaurant good for groups', Icons.groups_rounded, Color(0xFFFF7A1A))),
];

/// The white card used across Explore (mock: radius 18, 14 side margins, soft shadow).
class _Card extends StatelessWidget {
  const _Card({required this.child, this.color = Colors.white, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final Color color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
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
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
          child: Row(children: [
            Expanded(child: Text(text, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.text2))),
            if (trailing != null) Text(trailing!, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: C.text3)),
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
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Material(
        color: const Color(0xFFFFF7EF),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0xFFFF6B3D), shape: BoxShape.circle),
                child: Text(_initials('${plan['groupName'] ?? plan['title']}'),
                    style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Continue your plan', style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: const Color(0xFFC2560B))),
                  Text('${plan['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                  Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: C.text2),
            ]),
          ),
        ),
      ),
    );
  }
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard(this.idea, {required this.onTap});
  final _Idea idea;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        child: SizedBox(
          width: 220,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  height: 92,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [idea.color, idea.color.withValues(alpha: 0.6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  ),
                  child: Icon(idea.icon, color: Colors.white, size: 40),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(idea.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                    Text(idea.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}
