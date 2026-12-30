import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'places_ui.dart';

/// One place from Google Maps: photos, rating, hours, reviews, and what to do next: directions, call, save,
/// share, or plan it with a group. Pops with the saved state so the card that opened it can update.
class PlaceScreen extends StatefulWidget {
  const PlaceScreen({super.key, required this.placeId, this.preview});
  final String placeId;

  /// The card's data, shown at once while details load.
  final Map? preview;

  @override
  State<PlaceScreen> createState() => _PlaceScreenState();
}

class _PlaceScreenState extends State<PlaceScreen> {
  Map? p;
  Object? error;
  bool hoursOpen = false;
  int photo = 0;

  @override
  void initState() {
    super.initState();
    p = widget.preview == null ? null : Map.of(widget.preview!);
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    final here = await Here.get(ask: false);
    try {
      final d = await api.get('/api/explore/places/${widget.placeId}', {'lat': ?here?.latitude, 'lng': ?here?.longitude}) as Map;
      if (mounted) setState(() => p = Map.of(d)..['loaded'] = true);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _launch(String url) async {
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication) && mounted) toast(context, 'Couldn\'t open that.');
  }

  @override
  Widget build(BuildContext context) {
    final d = p;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.pop(d?['saved'] == true);
      },
      child: Scaffold(
        backgroundColor: C.bg,
        body: d == null
            ? (error != null
                ? SafeArea(child: ListView(children: [const BackButton(), ErrorPanel(error: error!, onRetry: _load)]))
                : const SafeArea(child: Skeleton(count: 4)))
            : _body(d),
        bottomNavigationBar: d == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => planHere(context, d),
                        icon: const Icon(Icons.groups_rounded),
                        label: const Text('Plan with friends'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), foregroundColor: exploreColor,
                            backgroundColor: C.surface, side: const BorderSide(color: exploreColor)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => openDirections(context, d),
                        icon: const Icon(Icons.directions_rounded),
                        label: const Text('Directions'),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: exploreColor),
                      ),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }

  Widget _body(Map d) {
    final photos = [for (final x in (d['photos'] as List? ?? [])) x as Map];
    final hero = photos.isNotEmpty ? null : d['photo'] as String?;
    final reviews = [for (final x in (d['reviews'] as List? ?? [])) x as Map];
    final hours = [for (final x in (d['hours'] as List? ?? [])) x.toString()];
    final features = [for (final x in (d['features'] as List? ?? [])) x.toString()];
    final meta = [d['type'], d['priceSymbols'], distanceLabel(d['distanceKm'])].whereType<String>().join(' · ');
    final tag = openTag(d);
    final today = DateTime.now().weekday - 1; // Google lists Monday first.

    return CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true,
        expandedHeight: 260,
        backgroundColor: C.surface,
        leading: Padding(
          padding: const EdgeInsets.all(6),
          child: CircleAvatar(backgroundColor: C.raised, foregroundColor: C.text, child: BackButton(color: C.text, onPressed: () => context.pop(d['saved'] == true))),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: CircleAvatar(
              backgroundColor: C.raised,
              child: IconButton(tooltip: 'Share', icon: Icon(Icons.ios_share_rounded, color: C.text), onPressed: () => sharePlace(d)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10, top: 6, bottom: 6),
            child: CircleAvatar(
              backgroundColor: C.raised,
              child: IconButton(
                tooltip: d['saved'] == true ? 'Saved' : 'Save',
                icon: Icon(d['saved'] == true ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: exploreColor),
                onPressed: () async {
                  final now = await toggleSaved(context, d);
                  if (mounted) setState(() => d['saved'] = now);
                },
              ),
            ),
          ),
        ],
        flexibleSpace: FlexibleSpaceBar(
          background: photos.isEmpty
              ? PlacePhoto(hero, icon: placeIcon(d['typeKey'], d['type']), radius: 0)
              : Stack(fit: StackFit.expand, children: [
                  PageView.builder(
                    itemCount: photos.length,
                    onPageChanged: (i) => setState(() => photo = i),
                    itemBuilder: (_, i) => PlacePhoto(photos[i]['url'], radius: 0),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: Row(children: [
                      if (photos[photo]['credit'] != null)
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
                            child: Text('Photo: ${photos[photo]['credit']}',
                                style: T.cap.copyWith(color: Colors.white, fontSize: 11), overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
                        child: Text('${photo + 1}/${photos.length}', style: T.cap.copyWith(color: Colors.white, fontSize: 11)),
                      ),
                    ]),
                  ),
                ]),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        sliver: SliverList.list(children: [
          Text(d['name'] ?? '', style: T.t1),
          const Gap(6),
          Stars(d['rating'] as num?, d['ratingCount'] as num?, size: 15),
          if (meta.isNotEmpty) ...[const Gap(4), Text(meta, style: T.cap.copyWith(fontSize: 14))],
          if (tag != null) ...[const Gap(8), Align(alignment: Alignment.centerLeft, child: tag)],
          if (d['loaded'] != true && error == null) const Padding(padding: EdgeInsets.only(top: 14), child: LinearProgressIndicator(minHeight: 2, color: exploreColor)),
          if (error != null && d['loaded'] != true) ...[const Gap(12), ErrorPanel(error: error!, onRetry: _load)],
          const Gap(16),
          Row(children: [
            if (d['phone'] != null)
              _Quick(Icons.call_rounded, 'Call', () => _launch('tel:${(d['phone'] as String).replaceAll(' ', '')}')),
            if (d['website'] != null) _Quick(Icons.language_rounded, 'Website', () => _launch(d['website'])),
            _Quick(Icons.map_rounded, 'Google Maps', () => _launch((d['mapsUrl'] ?? d['directionsUrl']).toString())),
            _Quick(Icons.ios_share_rounded, 'Share', () => sharePlace(d)),
          ]),
          if (d['summary'] != null) ...[const Gap(16), Text(d['summary'], style: T.body)],
          if (d['address'] != null) ...[
            const Gap(16),
            _Line(Icons.place_outlined, d['address']),
          ],
          if (d['phone'] != null) _Line(Icons.call_outlined, d['phone']),
          if (hours.isNotEmpty)
            InkWell(
              onTap: () => setState(() => hoursOpen = !hoursOpen),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.schedule_rounded, size: 20, color: C.text2),
                  const SizedBox(width: 12),
                  Expanded(
                    child: hoursOpen
                        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            for (var i = 0; i < hours.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(hours[i], style: T.body.copyWith(fontSize: 14, fontWeight: i == today ? FontWeight.w800 : FontWeight.w400)),
                              ),
                          ])
                        : Text(today < hours.length ? 'Today: ${hours[today].split(': ').skip(1).join(': ')}' : 'Opening hours',
                            style: T.body.copyWith(fontSize: 14)),
                  ),
                  Icon(hoursOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: C.text2),
                ]),
              ),
            ),
          if (features.isNotEmpty) ...[
            const Gap(10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in features) Tag(f, icon: Icons.check_rounded, tone: Tone.ok),
            ]),
          ],
          if (reviews.isNotEmpty) ...[
            const Gap(22),
            SectionLabel('REVIEWS ON GOOGLE'),
            const Gap(8),
            for (final r in reviews) _Review(r),
          ],
          const Gap(10),
          const GoogleCredit(),
        ]),
      ),
    ]);
  }
}

class _Quick extends StatelessWidget {
  const _Quick(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: exploreSoft, shape: BoxShape.circle),
                child: Icon(icon, color: exploreColor),
              ),
              const SizedBox(height: 6),
              Text(label, style: T.cap.copyWith(fontSize: 12, color: C.text, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
            ]),
          ),
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: C.text2),
          const SizedBox(width: 12),
          Expanded(child: SelectableText(text, style: T.body.copyWith(fontSize: 14))),
        ]),
      );
}

class _Review extends StatefulWidget {
  const _Review(this.r);
  final Map r;

  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  bool more = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final text = (r['text'] ?? '').toString();
    final author = (r['author'] ?? 'Google user').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: exploreSoft,
            foregroundImage: r['authorPhoto'] != null ? NetworkImage(r['authorPhoto']) : null,
            child: Text(author.isEmpty ? '?' : author.substring(0, 1).toUpperCase(),
                style: T.cap.copyWith(color: exploreColor, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: r['authorUri'] == null ? null : () => launchUrl(Uri.parse(r['authorUri']), mode: LaunchMode.externalApplication),
              child: Text(author, style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14), overflow: TextOverflow.ellipsis),
            ),
          ),
          if (r['when'] != null) Text(r['when'], style: T.cap.copyWith(fontSize: 12)),
        ]),
        if (r['rating'] is num) ...[const Gap(6), Stars(r['rating'] as num, null, size: 12)],
        if (text.isNotEmpty) ...[
          const Gap(6),
          GestureDetector(
            onTap: () => setState(() => more = !more),
            child: Text(text, style: T.body.copyWith(fontSize: 14), maxLines: more ? null : 4, overflow: more ? null : TextOverflow.ellipsis),
          ),
        ],
      ]),
    );
  }
}
