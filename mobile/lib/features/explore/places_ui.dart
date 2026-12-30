import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Explore's colour: a warm saffron that stands apart from the money colours.
const exploreColor = Color(0xFFFF7A1A);
Color get exploreSoft => C.lt(0xFFFFEEDD);
const exploreGradient = LinearGradient(
  colors: [Color(0xFFFF9A3D), Color(0xFFFF5E7E)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// A photo from Google Maps through our server ("/api/explore/photo?..."), or a tinted icon when there is none.
class PlacePhoto extends StatelessWidget {
  const PlacePhoto(this.path, {super.key, this.icon = Icons.place_rounded, this.radius = 14, this.fit = BoxFit.cover});
  final String? path;
  final IconData icon;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: BoxDecoration(color: exploreSoft, borderRadius: BorderRadius.circular(radius)),
      alignment: Alignment.center,
      child: Icon(icon, color: exploreColor, size: 30),
    );
    if (path == null || path!.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        path!.startsWith('http') ? path! : '$apiBase$path',
        fit: fit,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (c, child, p) => p == null ? child : Container(color: C.neutralBg),
      ),
    );
  }
}

/// ★ 4.6 (2.1K)
class Stars extends StatelessWidget {
  const Stars(this.rating, this.count, {super.key, this.size = 14});
  final num? rating;
  final num? count;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (rating == null) return Text('No ratings yet', style: T.cap.copyWith(fontSize: size - 1));
    final r = rating!.toDouble();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(r.toStringAsFixed(1), style: T.cap.copyWith(fontSize: size, color: C.text, fontWeight: FontWeight.w800)),
      const SizedBox(width: 3),
      for (var i = 1; i <= 5; i++)
        Icon(
          r >= i ? Icons.star_rounded : r >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded,
          size: size + 1,
          color: const Color(0xFFFBBC04),
        ),
      if (count != null) ...[
        const SizedBox(width: 4),
        Text('(${compactCount(count!.toInt())})', style: T.cap.copyWith(fontSize: size - 1)),
      ],
    ]);
  }
}

String compactCount(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n < 10000 ? 1 : 0)}K' : '$n';

String? distanceLabel(dynamic km) {
  if (km is! num) return null;
  return km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
}

/// An icon for a Google place type.
IconData placeIcon(String? typeKey, [String? type]) {
  final t = '${typeKey ?? ''} ${type ?? ''}'.toLowerCase();
  if (t.contains('atm') || t.contains('bank')) return Icons.local_atm_rounded;
  if (t.contains('cafe') || t.contains('coffee') || t.contains('bakery')) return Icons.local_cafe_rounded;
  if (t.contains('hospital') || t.contains('clinic') || t.contains('doctor')) return Icons.local_hospital_rounded;
  if (t.contains('pharmac') || t.contains('drugstore')) return Icons.medication_rounded;
  if (t.contains('gas') || t.contains('petrol') || t.contains('fuel')) return Icons.local_gas_station_rounded;
  if (t.contains('hotel') || t.contains('lodging') || t.contains('guest')) return Icons.hotel_rounded;
  if (t.contains('gym') || t.contains('fitness')) return Icons.fitness_center_rounded;
  if (t.contains('salon') || t.contains('hair') || t.contains('beauty')) return Icons.content_cut_rounded;
  if (t.contains('market') || t.contains('store') || t.contains('shop')) return Icons.local_mall_rounded;
  if (t.contains('bar') || t.contains('pub')) return Icons.local_bar_rounded;
  if (t.contains('restaurant') || t.contains('food') || t.contains('meal')) return Icons.restaurant_rounded;
  if (t.contains('park') || t.contains('tourist') || t.contains('temple') || t.contains('museum')) return Icons.landscape_rounded;
  return Icons.place_rounded;
}

/// Open now / Closed tag, or nothing when Google doesn't know.
Widget? openTag(Map p) {
  final o = p['openNow'];
  if (o is! bool) return null;
  return Tag(o ? 'Open now' : 'Closed', tone: o ? Tone.ok : Tone.err);
}

Future<void> openDirections(BuildContext context, Map p) async {
  final url = (p['directionsUrl'] ?? p['mapsUrl'])?.toString();
  if (url == null) return;
  if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication) && context.mounted) {
    toast(context, 'Couldn\'t open Google Maps.');
  }
}

Future<void> sharePlace(Map p) async {
  final name = p['name'] ?? 'A place';
  final link = p['mapsUrl'] ?? p['directionsUrl'] ?? '';
  final rating = p['rating'] is num ? ' ★ ${(p['rating'] as num).toStringAsFixed(1)}' : '';
  await SharePlus.instance.share(ShareParams(text: '$name$rating\n$link\n\nFound with Jhamgat Explore'));
}

/// Save or unsave; returns the new state, or the old one if it failed.
Future<bool> toggleSaved(BuildContext context, Map p) async {
  final api = apiOf(context);
  final was = p['saved'] == true;
  try {
    if (was) {
      await api.delete('/api/explore/saved/${p['id']}');
    } else {
      await api.post('/api/explore/saved', {'placeId': p['id'], 'name': p['name'], 'type': p['type']});
    }
    if (context.mounted) toast(context, was ? 'Removed from saved places' : 'Saved. Find it under Saved in Explore.');
    return !was;
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return was;
  }
}

/// "Plan with friends": pick a group, then a new outing pre-filled with this place.
Future<void> planHere(BuildContext context, Map p) async {
  List groups;
  try {
    groups = (await apiOf(context).get('/api/groups') as List).where((g) => g['kind'] != 'DIRECT' && g['archived'] != true).toList();
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return;
  }
  if (!context.mounted) return;
  final trip = '${p['typeKey'] ?? ''}'.contains('tourist');
  // Always offer a new group for it: someone new to Jhamgat, or planning with different people, starts here.
  final picked = await showModalBottomSheet<Map>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Plan it with who?', style: T.t2)),
          ListTile(
            leading: CircleAvatar(backgroundColor: C.accentSoft, child: Icon(Icons.group_add_rounded, color: C.accentInk)),
            title: Text(trip ? 'New group for this trip' : 'New group for this'),
            subtitle: const Text('Add people now or later'),
            onTap: () => Navigator.pop(c, const {'new': true}),
          ),
          for (final g in groups)
            ListTile(
              leading: Avatar(g['name'].toString().substring(0, 1).toUpperCase(), label: g['name']),
              title: Text(g['name']),
              onTap: () => Navigator.pop(c, g as Map),
            ),
        ]),
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  Map g = picked;
  if (picked['new'] == true) {
    try {
      g = await apiOf(context).post('/api/groups', {'name': p['name'].toString(), 'groupType': trip ? 'TRIP' : 'FRIENDS'}) as Map;
    } catch (e) {
      if (context.mounted) showErr(context, e);
      return;
    }
  }
  if (!context.mounted) return;
  final key = '${p['typeKey'] ?? ''} ${p['type'] ?? ''}'.toLowerCase();
  final type = key.contains('restaurant') || key.contains('food') || key.contains('cafe') ? 'DINNER'
      : key.contains('cinema') || key.contains('movie') ? 'MOVIE'
      : key.contains('hotel') || key.contains('lodging') || key.contains('tourist') ? 'TRIP'
      : key.contains('gym') || key.contains('stadium') || key.contains('sport') ? 'SPORTS'
      : key.contains('bar') || key.contains('night') ? 'PARTY'
      : 'OTHER';
  context.push(Uri(path: '/groups/${g['id']}/outings/new', queryParameters: {
    'title': p['name'].toString(),
    'location': (p['address'] ?? p['area'] ?? p['name']).toString(),
    'map': ?(p['mapsUrl'] ?? p['directionsUrl'])?.toString(),
    'notes': 'Found with Jhamgat Explore',
    'type': type,
  }).toString());
}

/// A place as a card: photo, name, rating, type, distance, open now, and quick actions.
class PlaceCard extends StatefulWidget {
  const PlaceCard(this.place, {super.key, this.rank, this.compact = false});
  final Map place;
  final int? rank;

  /// Narrow card for horizontal lists in chat.
  final bool compact;

  @override
  State<PlaceCard> createState() => _PlaceCardState();
}

class _PlaceCardState extends State<PlaceCard> {
  late Map p = Map.of(widget.place);

  @override
  void didUpdateWidget(PlaceCard old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) p = Map.of(widget.place);
  }

  void _open() async {
    final changed = await context.push<bool>('/explore/place/${p['id']}', extra: p);
    if (changed != null && mounted) setState(() => p['saved'] = changed);
  }

  @override
  Widget build(BuildContext context) {
    final dist = distanceLabel(p['distanceKm']);
    final meta = [p['type'], p['priceSymbols'], dist].whereType<String>().join(' · ');
    final tag = openTag(p);
    final icon = placeIcon(p['typeKey'], p['type']);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        if (widget.rank != null) ...[
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: exploreGradient, shape: BoxShape.circle),
            child: Text('${widget.rank}', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(child: Text(p['name'] ?? '', style: T.t2.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
      const SizedBox(height: 3),
      Stars(p['rating'] as num?, p['ratingCount'] as num?),
      if (meta.isNotEmpty) ...[
        const SizedBox(height: 3),
        Text(meta, style: T.cap, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
      if (p['area'] != null && !widget.compact) ...[
        const SizedBox(height: 2),
        Text(p['area'], style: T.cap.copyWith(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    ]);
    final actions = Row(children: [
      ?tag,
      const Spacer(),
      _RoundAction(
        icon: p['saved'] == true ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        tooltip: p['saved'] == true ? 'Saved' : 'Save',
        onTap: () async {
          final now = await toggleSaved(context, p);
          if (mounted) setState(() => p['saved'] = now);
        },
      ),
      const SizedBox(width: 6),
      _RoundAction(icon: Icons.directions_rounded, tooltip: 'Directions', filled: true, onTap: () => openDirections(context, p)),
    ]);

    if (widget.compact) {
      return SizedBox(
        width: 250,
        child: Pressable(
          child: Material(
            color: C.surface,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _open,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: 120, child: PlacePhoto(p['photo'], icon: icon, radius: 0)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: 8), actions]),
                ),
              ]),
            ),
          ),
        ),
      );
    }
    return Pressable(
      child: Material(
        color: C.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 92, height: 92, child: PlacePhoto(p['photo'], icon: icon)),
                const SizedBox(width: 12),
                Expanded(child: info),
              ]),
              const SizedBox(height: 8),
              actions,
            ]),
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.tooltip, required this.onTap, this.filled = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: filled ? exploreColor : exploreSoft,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 20, color: filled ? Colors.white : exploreColor)),
          ),
        ),
      );
}

/// Google's terms: results from Google Maps must say so.
class GoogleCredit extends StatelessWidget {
  const GoogleCredit({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Places, photos and reviews from ', style: T.cap.copyWith(fontSize: 11)),
          Text('Google Maps', style: T.cap.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: C.text3)),
        ]),
      );
}
