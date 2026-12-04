import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import 'places_ui.dart';

/// The Explore pill in the Home header.
class ExploreButton extends StatelessWidget {
  const ExploreButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Explore places near you',
        child: Material(
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(gradient: exploreGradient, shape: BoxShape.circle),
            child: InkWell(
              onTap: onTap,
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 22)),
            ),
          ),
        ),
      );
}

/// A tappable "ask anything" bar at the top of the Home feed.
class ExploreBanner extends StatelessWidget {
  const ExploreBanner({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/explore'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(gradient: exploreGradient, shape: BoxShape.circle),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Where to today?', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                    Text('Best thakali, ATM open now, a café to work from…', style: T.cap.copyWith(fontSize: 12),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const Icon(Icons.arrow_forward_rounded, color: exploreColor),
              ]),
            ),
          ),
        ),
      );
}
