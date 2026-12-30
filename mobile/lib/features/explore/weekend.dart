import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'explore.dart';
import 'places_ui.dart';

/// A place worth a day or a weekend away from Kathmandu. Times are rough road times; roads and seasons change them.
class Getaway {
  const Getaway(this.name, this.photo, this.time, this.line, this.icon, this.colors);
  final String name;
  /// What to look up on Wikipedia for the photo.
  final String photo;
  final String time;
  final String line;
  final IconData icon;
  final List<Color> colors;
}

final getaways = [
  Getaway('Nagarkot', 'Nagarkot', 'About 1½ h by road', 'Sunrise over the Himalaya from the rim of the valley.', Icons.wb_twilight_rounded, [Color(0xFFFFB36B), Color(0xFFE2683C)]),
  Getaway('Dhulikhel', 'Dhulikhel', 'About 1 h by road', 'Old Newar town with mountain views. Namobuddha is a hike away.', Icons.landscape_rounded, [Color(0xFF8EC5FC), Color(0xFF4F7CE0)]),
  Getaway('Bhaktapur', 'Bhaktapur Durbar Square', 'About 45 min by road', 'Durbar Square, the pottery square and juju dhau.', Icons.account_balance_rounded, [Color(0xFFF6A97A), Color(0xFFB4532A)]),
  Getaway('Chandragiri', 'Chandragiri Hills', 'About 1 h, then a cable car', 'Cable car up to the whole valley and the Himalaya.', Icons.terrain_rounded, [Color(0xFF9BE15D), Color(0xFF2E9F6B)]),
  Getaway('Kakani', 'Kakani', 'About 1 h by road', 'Cool hilltop with mountain views and strawberry farms.', Icons.park_rounded, [C.lt(0xFFB5E8A1), Color(0xFF4C9A52)]),
  Getaway('Markhu', 'Indra Sarobar', 'About 2 h by road', 'Kulekhani lake: boating and fresh fish by the water.', Icons.kayaking_rounded, [Color(0xFF7FD6E8), Color(0xFF2B8FB3)]),
  Getaway('Daman', 'Daman, Nepal', 'About 3 h by road', 'One of the widest Himalaya panoramas in Nepal.', Icons.filter_hdr_rounded, [Color(0xFFC3B6F7), Color(0xFF6B53D6)]),
  Getaway('Bandipur', 'Bandipur', 'About 4 h by road', 'Car-free hill town of old Newar houses and views.', Icons.holiday_village_rounded, [Color(0xFFF7C98B), Color(0xFFC9822F)]),
  Getaway('Chitwan', 'Chitwan National Park', 'About 5–6 h, or a short flight', 'Jungle safari, rhinos and Tharu villages.', Icons.forest_rounded, [Color(0xFF8FD694), Color(0xFF2F7D3B)]),
  Getaway('Pokhara', 'Phewa Lake', 'About 6–7 h, or a short flight', 'Lakeside, paragliding and the Annapurna range.', Icons.paragliding_rounded, [Color(0xFF86C5FF), Color(0xFF2F6FD6)]),
  Getaway('Lumbini', 'Lumbini', 'About 8 h, or fly to Bhairahawa', 'Birthplace of the Buddha, with monasteries from many countries.', Icons.temple_buddhist_rounded, [C.lt(0xFFFFD27A), Color(0xFFD9932A)]),
];

/// "Weekend from Kathmandu": getaways as photo cards. Tap one to plan a trip with a group or ask where to stay.
class WeekendIdeas extends StatelessWidget {
  const WeekendIdeas({super.key, required this.onAsk});
  /// Asks Jhamgat a question in Explore (uses one answer).
  final void Function(String question) onAsk;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 2),
        child: Text('Weekend from Kathmandu', style: T.t2.copyWith(fontSize: 18)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
        child: Text('Day trips and short getaways. Plan one with friends and split it as you go.', style: T.cap),
      ),
      SizedBox(
        height: 214,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          itemCount: getaways.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (c, i) => _card(c, getaways[i]),
        ),
      ),
    ]);
  }

  Widget _card(BuildContext context, Getaway g) => GestureDetector(
        onTap: () => _open(context, g),
        child: SizedBox(
          width: 168,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 132,
                width: 168,
                child: Stack(fit: StackFit.expand, children: [
                  SpotPhoto(g.photo, colors: g.colors, icon: g.icon),
                  Positioned(left: 0, right: 0, bottom: 0, child: SpotCredit(g.photo)),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Text(g.name, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(g.time, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12)),
            Text(g.line, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 11.5, color: C.text3, height: 1.25)),
          ]),
        ),
      );

  void _open(BuildContext context, Getaway g) => showModalBottomSheet(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 180,
                  child: Stack(fit: StackFit.expand, children: [
                    SpotPhoto(g.photo, colors: g.colors, icon: g.icon),
                    Positioned(left: 0, right: 0, bottom: 2, child: SpotCredit(g.photo)),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Text(g.name, style: T.t1.copyWith(fontSize: 24)),
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.directions_bus_rounded, size: 16, color: C.text2),
                const SizedBox(width: 6),
                Text('${g.time} from Kathmandu', style: T.cap),
              ]),
              const SizedBox(height: 8),
              Text(g.line, style: T.body),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: C.plans),
                icon: const Icon(Icons.luggage_rounded),
                label: const Text('Plan a trip with friends'),
                onPressed: () {
                  Navigator.pop(c);
                  planHere(context, {'name': '${g.name} trip', 'address': '${g.name}, Nepal', 'typeKey': 'tourist'});
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text('Where to stay and eat in ${g.name}'),
                onPressed: () {
                  Navigator.pop(c);
                  onAsk('Where to stay and eat in ${g.name} for a weekend trip from Kathmandu, mid-range budget');
                },
              ),
            ]),
          ),
        ),
      );
}
