import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

/// GIFs in chat. Jhamgat's own library (Google's animated Noto emoji, CC BY 4.0) is served by our server;
/// Tenor search, when switched on, goes through our server too. A GIF message carries either
/// `noto/<codepoint>` or a media.tenor.com URL.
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
        child: const Center(child: Text('GIF', style: TextStyle(color: C.text3, fontWeight: FontWeight.w800))),
      ),
    );
    final framed = noto ? img : ClipRRect(borderRadius: BorderRadius.circular(12), child: img);
    return opacity == 1 ? framed : Opacity(opacity: opacity, child: framed);
  }
}

/// The GIF tab of the chat's sticker panel: search, categories, and a grid that sends on tap.
class GifPanel extends StatefulWidget {
  const GifPanel({super.key, required this.onGif, required this.accent});
  final ValueChanged<String> onGif;
  final Color accent;

  @override
  State<GifPanel> createState() => _GifPanelState();
}

class _GifPanelState extends State<GifPanel> {
  final search = TextEditingController();
  Timer? _debounce;
  Map<String, dynamic>? catalog;
  Object? error;
  int cat = 0;
  String q = '';
  List? tenor; // results from Tenor for q
  bool tenorOn = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await Gifs.catalog(apiOf(context));
      if (mounted) setState(() => catalog = c);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    setState(() => q = v.trim().toLowerCase());
    if (q.isEmpty || !tenorOn) {
      setState(() => tenor = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final term = q;
      try {
        final r = await apiOf(context).get('/api/gifs/search', {'q': term});
        if (!mounted || term != q) return;
        setState(() {
          tenorOn = r['enabled'] == true;
          tenor = tenorOn ? r['results'] as List : null;
        });
      } catch (_) {
        if (mounted) setState(() => tenor = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (catalog == null) {
      return Center(
        child: error == null
            ? const CircularProgressIndicator(strokeWidth: 2)
            : TextButton(onPressed: () { setState(() => error = null); _load(); }, child: const Text('GIFs didn\'t load. Tap to retry.')),
      );
    }
    final cats = (catalog!['categories'] as List).cast<Map>();
    final List<List> lib = q.isEmpty
        ? (cats[cat]['items'] as List).cast<List>()
        : [for (final c in cats) ...(c['items'] as List).cast<List>().where((i) => '${i[1]}'.contains(q))];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
        child: SizedBox(
          height: 40,
          child: TextField(
            controller: search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search GIFs',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              contentPadding: EdgeInsets.zero,
              filled: true,
              fillColor: C.tint(widget.accent, 0.06),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
            ),
          ),
        ),
      ),
      if (q.isEmpty)
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), children: [
            for (var i = 0; i < cats.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  label: Text('${cats[i]['name']}'),
                  labelStyle: T.cap.copyWith(fontWeight: FontWeight.w700, color: cat == i ? Colors.white : C.text3),
                  selectedColor: widget.accent,
                  selected: cat == i,
                  onSelected: (_) => setState(() => cat = i),
                ),
              ),
          ]),
        ),
      Expanded(
        child: CustomScrollView(slivers: [
          if (tenor != null && tenor!.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              sliver: SliverGrid.count(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6, children: [
                for (final g in tenor!)
                  InkWell(
                    onTap: () => widget.onGif('${g['gif']}'),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network('${g['preview']}', fit: BoxFit.cover, gaplessPlayback: true,
                          errorBuilder: (c, e, s) => const SizedBox()),
                    ),
                  ),
              ]),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            sliver: SliverGrid.count(crossAxisCount: 5, children: [
              for (final i in lib)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => widget.onGif('noto/${i[0]}'),
                  onLongPress: () => showDialog(
                    context: context,
                    builder: (c) => GestureDetector(
                      onTap: () { Navigator.pop(c); widget.onGif('noto/${i[0]}'); },
                      child: Center(child: GifView('noto/${i[0]}', size: 200)),
                    ),
                  ),
                  child: Padding(padding: const EdgeInsets.all(6), child: Image.network(Gifs.thumb('${i[0]}'), gaplessPlayback: true)),
                ),
            ]),
          ),
          if (lib.isEmpty && (tenor == null || tenor!.isEmpty))
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(20), child: Text('No GIFs for "$q"', textAlign: TextAlign.center, style: T.cap))),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Text('${catalog!['credit']}${tenor != null ? ' · Search by Tenor' : ''}', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 10)),
            ),
          ),
        ]),
      ),
    ]);
  }
}
