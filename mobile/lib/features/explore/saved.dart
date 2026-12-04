import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'places_ui.dart';

/// Places you saved in Explore. Only Google's place ID and the name are kept; tapping one loads it fresh.
class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  final key = GlobalKey<LoaderState<List>>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(title: Text('Saved places', style: T.screen)),
      body: Loader<List>(
        key: key,
        load: () async => await apiOf(context).get('/api/explore/saved') as List,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.bookmark_border_rounded,
              color: exploreColor,
              title: 'No saved places yet',
              body: 'Tap the bookmark on any place in Explore to keep it here: favourite restaurants, your bank\'s ATM, the clinic you trust.',
            );
          }
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Gap(8),
              itemBuilder: (context, i) {
                final p = Map.of(list[i] as Map)..['saved'] = true;
                return Dismissible(
                  key: ValueKey(p['id']),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(color: C.errBg, borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.delete_outline_rounded, color: C.err),
                  ),
                  onDismissed: (_) async {
                    final api = apiOf(context);
                    setState(() => list.removeAt(i));
                    try {
                      await api.delete('/api/explore/saved/${p['id']}');
                    } catch (e) {
                      if (context.mounted) showErr(context, e);
                      reload();
                    }
                  },
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(color: exploreSoft, shape: BoxShape.circle),
                        child: Icon(placeIcon(null, p['type']), color: exploreColor),
                      ),
                      title: Text(p['name'] ?? '', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                      subtitle: p['type'] == null ? null : Text(p['type'], style: T.cap),
                      trailing: const Icon(Icons.chevron_right_rounded, color: C.text2),
                      onTap: () async {
                        final still = await context.push<bool>('/explore/place/${p['id']}', extra: p);
                        if (still == false) reload();
                      },
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
