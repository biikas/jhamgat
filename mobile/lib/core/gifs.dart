import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

/// GIFs in chat. Jhamgat's own library (Google's animated Noto emoji, CC BY 4.0) is served by our server.
/// Online GIFs (Klipy, or GIPHY) are searched from this app straight to the provider, as Klipy requires; our server
/// only hands out the public client key (/api/gifs/config). A GIF message carries `noto/<codepoint>` or the image URL,
/// and the server accepts only Klipy/GIPHY/Tenor image URLs.
class Gifs {
  static Map<String, dynamic>? _catalog;
  static Future<Map<String, dynamic>>? _loading;

  static String animated(String gif) =>
      gif.startsWith('noto/') ? '$apiBase/jhamgat-media/gifs/noto/a/${gif.substring(5)}.webp' : gif;
  static String thumb(String code) => '$apiBase/jhamgat-media/gifs/noto/t/$code.webp';

  static Future<Map<String, dynamic>> catalog(Api api) {
    if (_catalog != null) return Future.value(_catalog);
    return _loading ??= api.get('/jhamgat-media/gifs/catalog.json').then((v) {
      _catalog = Map<String, dynamic>.from(v as Map);
      return _catalog!;
    }).whenComplete(() => _loading = null);
  }
}

/// A GIF in a chat bubble: library GIFs are square, Tenor GIFs keep their shape.
class GifView extends StatelessWidget {
  const GifView(this.gif, {super.key, this.size = 150, this.opacity = 1});
  final String gif;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final noto = gif.startsWith('noto/');
    final img = Image.network(
      Gifs.animated(gif),
      width: noto ? size : size * 1.4,
      height: noto ? size : null,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      semanticLabel: 'GIF',
      loadingBuilder: (c, child, p) => p == null
          ? child
          : SizedBox(width: size, height: size, child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
      errorBuilder: (c, e, s) => SizedBox(
        width: size,
        height: size * 0.6,
        child: Center(child: Text('GIF', style: TextStyle(color: C.text3, fontWeight: FontWeight.w800))),
      ),
    );
    final framed = noto ? img : ClipRRect(borderRadius: BorderRadius.circular(12), child: img);
    return opacity == 1 ? framed : Opacity(opacity: opacity, child: framed);
  }
}

// The same rules the server checks (GifController.valid): only these image hosts are ever shown or sent.
final _tenorRe = RegExp(r'^https://media\.tenor\.com/[A-Za-z0-9_\-]{4,80}/[A-Za-z0-9_\-.]{1,120}\.gif$');
final _klipyRe = RegExp(r'^https://static[0-9]?\.klipy\.(com|co)/[A-Za-z0-9_\-./]{4,300}\.(gif|webp)$');
final _giphyRe = RegExp(r'^https://(media[0-9]?|i)\.giphy\.com/[A-Za-z0-9_\-./]{4,300}\.(gif|webp)(\?[A-Za-z0-9_\-=&.]{0,200})?$');
bool onlineGifOk(String u) => u.length <= 512 && !u.contains('..') && (_tenorRe.hasMatch(u) || _klipyRe.hasMatch(u) || _giphyRe.hasMatch(u));

class GifItem {
  GifItem(this.gif, this.preview, this.w, this.h);
  final String gif, preview;
  final double w, h;
  Map<String, dynamic> toJson() => {'g': gif, 'p': preview, 'w': w, 'h': h};
  static GifItem? fromJson(Map m) {
    final g = '${m['g']}', p = '${m['p']}';
    if (!onlineGifOk(g) || !onlineGifOk(p)) return null;
    return GifItem(g, p, (m['w'] as num?)?.toDouble() ?? 1, (m['h'] as num?)?.toDouble() ?? 1);
  }
}

/// Online GIF search: Klipy (default) or GIPHY, whichever the server names.
class OnlineGifs {
  static Map? _config;
  static String? _customer;
  static final _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 12)));

  static Future<Map> config(Api api) async {
    if (_config != null) return _config!;
    final c = await api.get('/api/gifs/config') as Map;
    if ('${c['provider'] ?? ''}'.isNotEmpty) _config = c;
    return c;
  }

  /// A random id for this install (never the account): Klipy uses it to personalise trending.
  static Future<String> _customerId() async {
    if (_customer != null) return _customer!;
    final p = await SharedPreferences.getInstance();
    var id = p.getString('gif.customer');
    if (id == null) {
      id = const Uuid().v4();
      await p.setString('gif.customer', id);
    }
    return _customer = id;
  }

  /// One page (0-based) of results for [q], or trending when q is empty. Returns (items, more).
  static Future<(List<GifItem>, bool)> page(Map c, String q, int page) async {
    final provider = '${c['provider']}', key = '${c['key']}', base = '${c['base']}';
    if (provider == 'klipy') {
      final r = await _dio.get('$base/api/v1/${Uri.encodeComponent(key)}/gifs/${q.isEmpty ? 'trending' : 'search'}', queryParameters: {
        'page': page + 1,
        'per_page': 30,
        'customer_id': await _customerId(),
        'locale': 'np',
        'content_filter': 'medium',
        if (q.isNotEmpty) 'q': q,
      });
      final body = r.data is String ? jsonDecode(r.data) : r.data;
      final data = body is Map ? body['data'] : null;
      final list = data is Map ? data['data'] : data;
      final out = <GifItem>[];
      for (final x in (list is List ? list : const [])) {
        if (x is! Map) continue;
        if (x['type'] != null && x['type'] != 'gif') continue;
        final f = x['file'];
        if (f is! Map) continue;
        Map? m(String size, String fmt) => f[size] is Map && f[size][fmt] is Map ? f[size][fmt] as Map : null;
        final prev = m('sm', 'webp') ?? m('sm', 'gif') ?? m('xs', 'webp') ?? m('md', 'webp') ?? m('md', 'gif');
        final full = m('md', 'gif') ?? m('hd', 'gif') ?? m('sm', 'gif') ?? m('md', 'webp');
        final p = '${prev?['url'] ?? ''}', g = '${full?['url'] ?? ''}';
        if (!onlineGifOk(p) || !onlineGifOk(g)) continue;
        out.add(GifItem(g, p, ((prev?['width'] ?? full?['width'] ?? 1) as num).toDouble(), ((prev?['height'] ?? full?['height'] ?? 1) as num).toDouble()));
      }
      return (out, data is Map && data['has_next'] == true);
    }
    // GIPHY
    final r = await _dio.get('$base/v1/gifs/${q.isEmpty ? 'trending' : 'search'}', queryParameters: {
      'api_key': key,
      'limit': 30,
      'offset': page * 30,
      'rating': 'pg-13',
      'bundle': 'messaging_non_clips',
      if (q.isNotEmpty) 'q': q,
    });
    final body = r.data is String ? jsonDecode(r.data) : r.data;
    final out = <GifItem>[];
    for (final x in (body['data'] as List? ?? const [])) {
      final im = x['images'] as Map?;
      final prev = im?['fixed_width_downsampled'] ?? im?['fixed_width'];
      final full = im?['downsized_medium'] ?? im?['downsized'] ?? im?['original'];
      final p = '${prev?['webp'] ?? prev?['url'] ?? ''}', g = '${full?['url'] ?? ''}';
      if (!onlineGifOk(p) || !onlineGifOk(g)) continue;
      out.add(GifItem(g, p, double.tryParse('${prev['width']}') ?? 1, double.tryParse('${prev['height']}') ?? 1));
    }
    final total = (body['pagination']?['total_count'] as num?)?.toInt() ?? 0;
    return (out, (page + 1) * 30 < total);
  }

  static Future<List<GifItem>> recent() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('gif.recent');
      if (raw == null) return [];
      return [for (final m in jsonDecode(raw) as List) ?GifItem.fromJson(m as Map)];
    } catch (_) {
      return [];
    }
  }

  static Future<void> remember(GifItem g) async {
    final list = [g, ...(await recent()).where((x) => x.gif != g.gif)].take(60).toList();
    await (await SharedPreferences.getInstance()).setString('gif.recent', jsonEncode([for (final x in list) x.toJson()]));
  }
}

/// One-tap moods, like Viber's: tapping searches.
const _moods = [
  ('🔥', 'Trending', ''), ('😂', 'Haha', 'haha'), ('❤️', 'Love', 'love'), ('🎉', 'Party', 'party'), ('🙏', 'Thanks', 'thank you'),
  ('👍', 'Yes', 'yes'), ('🙅', 'No', 'no'), ('😮', 'Wow', 'wow'), ('😢', 'Sad', 'sad'), ('😡', 'Angry', 'angry'), ('🤗', 'Hug', 'hug'),
  ('👋', 'Hi', 'hello'), ('💃', 'Dance', 'dance'), ('🥟', 'Hungry', 'hungry'), ('😴', 'Sleepy', 'sleepy'), ('🤦', 'Facepalm', 'facepalm'),
  ('🎂', 'Birthday', 'happy birthday'), ('🎄', 'Christmas', 'merry christmas'), ('🎆', 'New Year', 'happy new year'), ('🇳🇵', 'Nepal', 'nepal'),
  ('💸', 'Money', 'money'), ('🏏', 'Cricket', 'cricket'), ('⚽', 'Football', 'football'), ('🐶', 'Animals', 'cute animals'),
];

/// The GIF tab of the chat's sticker panel: Recent · Trending · moods · search, an endless two-column grid that keeps
/// each GIF's shape, and Jhamgat's own animated emoji. Tap sends; long-press previews.
class GifPanel extends StatefulWidget {
  const GifPanel({super.key, required this.onGif, required this.accent});
  final ValueChanged<String> onGif;
  final Color accent;

  @override
  State<GifPanel> createState() => _GifPanelState();
}

class _GifPanelState extends State<GifPanel> {
  final search = TextEditingController();
  final scroll = ScrollController();
  Timer? _debounce;
  Map<String, dynamic>? catalog;
  Map? provider; // null until known; {} when online GIFs are off
  String tab = 'trending'; // recent | trending | mood:<q> | emoji
  String q = '';
  List<GifItem> items = [];
  List<GifItem> recent = [];
  int page = 0;
  bool more = false, loading = false, failed = false;
  int _req = 0;

  bool get online => '${provider?['provider'] ?? ''}'.isNotEmpty;
  String get _term => q.isNotEmpty ? q : tab.startsWith('mood:') ? tab.substring(5) : '';

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 600) _more();
    });
    _start();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final api = apiOf(context);
    Gifs.catalog(api).then((c) => mounted ? setState(() => catalog = c) : null).catchError((_) => <String, dynamic>{});
    recent = await OnlineGifs.recent();
    try {
      provider = await OnlineGifs.config(api);
    } catch (_) {
      provider = {};
    }
    if (!mounted) return;
    setState(() => tab = online ? (recent.isNotEmpty ? 'recent' : 'trending') : 'emoji');
    if (online) _reload();
  }

  Future<void> _reload() async {
    setState(() {
      items = [];
      page = 0;
      more = false;
      failed = false;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    await _fetch();
  }

  Future<void> _more() async {
    if (!more || loading || tab == 'recent' || tab == 'emoji') return;
    page++;
    await _fetch();
  }

  Future<void> _fetch() async {
    if (!online || tab == 'emoji' || (tab == 'recent' && q.isEmpty)) return;
    final id = ++_req;
    setState(() => loading = true);
    try {
      final (list, hasMore) = await OnlineGifs.page(provider!, _term, page);
      if (!mounted || id != _req) return;
      setState(() {
        final seen = items.map((e) => e.gif).toSet();
        items = [...items, ...list.where((e) => seen.add(e.gif))];
        more = hasMore && list.isNotEmpty;
        loading = false;
      });
    } catch (_) {
      if (mounted && id == _req) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      setState(() => q = v.trim());
      if (q.isNotEmpty && tab == 'recent') tab = 'trending';
      if (online) _reload();
    });
  }

  void _pick(String t) {
    if (tab == t) return;
    setState(() => tab = t);
    if (t != 'recent' && t != 'emoji') _reload();
  }

  void _send(GifItem g) {
    OnlineGifs.remember(g).then((_) async => recent = await OnlineGifs.recent());
    widget.onGif(g.gif);
  }

  void _preview(String url, VoidCallback send) => showDialog(
        context: context,
        barrierColor: Colors.black54,
        builder: (c) => GestureDetector(
          onTap: () {
            Navigator.pop(c);
            send();
          },
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300, maxHeight: 360), child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(url, fit: BoxFit.contain))),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(24)),
                child: Text('Tap to send', style: T.body.copyWith(fontWeight: FontWeight.w800, color: widget.accent)),
              ),
            ]),
          ),
        ),
      );

  Widget _chip(String key, String emoji, String label) {
    final on = tab == key && q.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () {
          if (q.isNotEmpty) {
            search.clear();
            q = '';
          }
          _pick(key);
          setState(() {});
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? widget.accent : C.tint(widget.accent, 0.07),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text('$emoji $label', style: T.cap.copyWith(fontWeight: FontWeight.w800, fontSize: 12.5, color: on ? Colors.white : C.text2)),
        ),
      ),
    );
  }

  /// Two columns, each GIF at its own shape (shortest column first), like Viber and WhatsApp.
  Widget _grid(List<GifItem> list) => LayoutBuilder(builder: (c, box) {
        const gap = 6.0;
        final w = (box.maxWidth - 16 - gap) / 2;
        final cols = [<GifItem>[], <GifItem>[]];
        final hs = [0.0, 0.0];
        for (final g in list) {
          final h = (w * (g.h / (g.w <= 0 ? 1 : g.w))).clamp(w * 0.45, w * 1.6);
          final k = hs[0] <= hs[1] ? 0 : 1;
          cols[k].add(g);
          hs[k] += h + gap;
        }
        Widget col(List<GifItem> l) => Column(children: [
              for (final g in l)
                Padding(
                  padding: const EdgeInsets.only(bottom: gap),
                  child: GestureDetector(
                    onTap: () => _send(g),
                    onLongPress: () => _preview(g.gif, () => _send(g)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: w,
                        height: (w * (g.h / (g.w <= 0 ? 1 : g.w))).clamp(w * 0.45, w * 1.6),
                        color: C.tint(widget.accent, 0.08),
                        child: Image.network(g.preview, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: (w * 2).round(), errorBuilder: (c, e, s) => const SizedBox()),
                      ),
                    ),
                  ),
                ),
            ]);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [col(cols[0]), const SizedBox(width: gap), col(cols[1])]),
        );
      });

  Widget _emojiGrid() {
    final c = catalog;
    if (c == null) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    final cats = (c['categories'] as List).cast<Map>();
    final lq = q.toLowerCase();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final cat in cats) ...[
        if ((cat['items'] as List).any((i) => lq.isEmpty || '${i[1]}'.contains(lq))) ...[
          if (lq.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 2), child: Text('${cat['name']}'.toUpperCase(), style: T.lab.copyWith(fontSize: 11))),
          GridView.count(
            crossAxisCount: 5,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final i in (cat['items'] as List).cast<List>().where((i) => lq.isEmpty || '${i[1]}'.contains(lq)))
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => widget.onGif('noto/${i[0]}'),
                  onLongPress: () => _preview(Gifs.animated('noto/${i[0]}'), () => widget.onGif('noto/${i[0]}')),
                  child: Padding(padding: const EdgeInsets.all(6), child: Image.network(Gifs.thumb('${i[0]}'), gaplessPlayback: true)),
                ),
            ],
          ),
        ],
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final showEmoji = tab == 'emoji' || !online;
    final list = tab == 'recent' && q.isEmpty ? recent : items;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        child: SizedBox(
          height: 40,
          child: TextField(
            controller: search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              // Klipy's terms ask for this exact placeholder.
              hintText: online && '${provider!['provider']}' == 'klipy' ? 'Search KLIPY' : 'Search GIFs',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        search.clear();
                        _onSearch('');
                      }),
              contentPadding: EdgeInsets.zero,
              filled: true,
              fillColor: C.tint(widget.accent, 0.06),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
            ),
          ),
        ),
      ),
      SizedBox(
        height: 38,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), children: [
          if (online && recent.isNotEmpty) _chip('recent', '🕘', 'Recent'),
          if (online)
            for (final (e, l, mq) in _moods) _chip(mq.isEmpty ? 'trending' : 'mood:$mq', e, l),
          _chip('emoji', '✨', 'Jhamgat'),
        ]),
      ),
      Expanded(
        child: CustomScrollView(controller: scroll, slivers: [
          if (showEmoji)
            SliverToBoxAdapter(child: _emojiGrid())
          else ...[
            SliverToBoxAdapter(child: _grid(list)),
            if (loading)
              const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(strokeWidth: 2))))
            else if (failed)
              SliverToBoxAdapter(child: Center(child: TextButton(onPressed: _fetch, child: const Text('GIFs didn\'t load. Tap to retry.'))))
            else if (list.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(tab == 'recent' ? 'GIFs you send show up here.' : 'No GIFs for "$_term"', textAlign: TextAlign.center, style: T.cap),
                ),
              ),
          ],
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Text(
                showEmoji ? '${catalog?['credit'] ?? ''}' : '${provider!['provider']}' == 'klipy' ? 'Powered by KLIPY' : 'Powered by GIPHY',
                textAlign: TextAlign.center,
                style: T.cap.copyWith(fontSize: 10),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}
