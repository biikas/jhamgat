import 'package:flutter/material.dart';

import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../router.dart';

/// N01 · Activity. Works whether or not push notifications are allowed.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String filter = 'ALL';
  final key = GlobalKey<LoaderState<Map>>();

  Future<void> _open(Map a) async {
    final api = apiOf(context);
    if (a['unread'] == true) {
      api.post('/api/activity/${a['id']}/read').then((_) => sessionOf(context).refreshBadges()).catchError((_) {});
    }
    if (a['refType'] == 'GROUP' && a['category'] == 'MESSAGES') {
      openRef(context, 'GROUP', a['groupId']);
    } else {
      openRef(context, a['refType'], a['refId']);
    }
    await Future.delayed(const Duration(milliseconds: 400));
    key.currentState?.reload(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Activity', style: T.screen),
        actions: [
          TextButton(
            onPressed: () async {
              await apiOf(context).post('/api/activity/read-all');
              key.currentState?.reload(silent: true);
              if (context.mounted) sessionOf(context).refreshBadges();
            },
            style: TextButton.styleFrom(foregroundColor: C.activity),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 2, 0, 12),
          child: Pills<String>(
            options: const [
              ('ALL', 'All', Icons.auto_awesome_rounded, C.activity),
              ('PAYMENTS', 'Money', Icons.payments_rounded, C.owed),
              ('PLANS', 'Plans', Icons.celebration_rounded, C.plans),
              ('MESSAGES', 'Chat', Icons.chat_bubble_rounded, C.chat),
              ('COMMUNITY', 'Posts', Icons.forum_rounded, C.community),
            ],
            value: filter,
            onChanged: (v) {
              setState(() => filter = v);
              key.currentState?.reload();
            },
          ),
        ),
        Expanded(
          child: Loader<Map>(
            key: key,
            poll: const Duration(seconds: 20),
            load: () async => await apiOf(context).get('/api/activity', {'filter': filter}) as Map,
            builder: (context, a, reload) {
              final waiting = a['waiting'] as List;
              final earlier = a['earlier'] as List;
              return RefreshIndicator(
                onRefresh: reload,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
                  if (waiting.isEmpty && earlier.isEmpty)
                    const EmptyState(
                        icon: Icons.notifications_rounded,
                        color: C.activity,
                        title: 'All quiet',
                        body: 'Payments, plans and messages from your groups show up here.'),
                  if (waiting.isNotEmpty) ...[
                    SectionLabel('Waiting on you · ${waiting.length}', color: C.activity),
                    const Gap(6),
                    for (final (i, w) in waiting.indexed)
                      Appear(
                        index: i,
                        child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(accent: _color(w), onTap: () => _open(w), children: [
                          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            w['actor'] != null ? Avatar.of(w['actor'], size: 40) : IconBadge(_icon(w), color: _color(w), size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(w['title'], style: T.body.copyWith(fontWeight: FontWeight.w600)),
                                if (w['body'] != null) Text(w['body'], style: T.cap),
                                Text(fmtAgo(w['createdAt']), style: T.cap.copyWith(fontSize: 12)),
                              ]),
                            ),
                            if (w['unread'] == true) const _Dot(),
                          ]),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Pressable(
                              child: FilledButton.icon(
                                onPressed: () => _open(w),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _color(w),
                                  minimumSize: const Size(0, 42),
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                                label: Text(_cta(w)),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      ),
                  ],
                  if (earlier.isNotEmpty) ...[
                    const Gap(8),
                    const SectionLabel('Earlier', color: Color(0xFF98A2B3)),
                    const Gap(6),
                    AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                      for (var i = 0; i < earlier.length; i++) ...[
                        if (i > 0) const Hr(),
                        InkWell(
                          onTap: () => _open(earlier[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              earlier[i]['actor'] != null ? Avatar.of(earlier[i]['actor']) : IconBadge(_icon(earlier[i]), color: _color(earlier[i]), size: 36),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(earlier[i]['title'], style: T.body.copyWith(fontWeight: earlier[i]['unread'] == true ? FontWeight.w600 : FontWeight.w400)),
                                  if (earlier[i]['body'] != null) Text(earlier[i]['body'], style: T.cap, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  Text(fmtAgo(earlier[i]['createdAt']), style: T.cap.copyWith(fontSize: 12)),
                                ]),
                              ),
                              if (earlier[i]['category'] == 'MESSAGES' && (earlier[i]['count'] as num? ?? 0) > 0)
                                _Count((earlier[i]['count'] as num).toInt())
                              else if (earlier[i]['unread'] == true)
                                const _Dot(),
                            ]),
                          ),
                        ),
                      ],
                    ]),
                  ],
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }

  static IconData _icon(Map a) => switch (a['category']) {
        'PAYMENTS' || 'EXPENSES' => Icons.payments_rounded,
        'PLANS' => Icons.celebration_rounded,
        'MESSAGES' => Icons.chat_bubble_rounded,
        'COMMUNITY' => Icons.forum_rounded,
        'NEWS' => Icons.campaign_rounded,
        _ => Icons.notifications_rounded,
      };

  static Color _color(Map a) => switch (a['category']) {
        'PAYMENTS' || 'EXPENSES' => C.owed,
        'PLANS' => C.plans,
        'MESSAGES' => C.chat,
        'COMMUNITY' => C.community,
        'NEWS' => C.accent,
        _ => C.activity,
      };

  String _cta(Map w) => switch (w['type']) {
        'CONFIRM_CLAIM' => 'Review and confirm',
        'SHARE_DUE' => 'Review share',
        'RSVP' => 'Answer RSVP',
        'PAYER_APPROVAL' => 'Review bill',
        'ADJUSTMENT_ACK' => 'Review change',
        'SPLIT_QUESTION' => 'Reply',
        'CLAIM_RETURNED' => 'Check what happened',
        'CLAIM_FLAGGED' => 'Review flag',
        'REFUND_DUE' => 'Record refund',
        'JOIN_REQUEST' => 'Review requests',
        'FRESH_INVITE_REQUEST' => 'Share a new link',
        _ => 'Open',
      };
}

/// Small pill with how many new messages a chat entry stands for.
class _Count extends StatelessWidget {
  const _Count(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$n new ${n == 1 ? 'message' : 'messages'}',
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.only(top: 2, left: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: C.chat, borderRadius: BorderRadius.circular(20), boxShadow: S.glow(C.chat)),
          child: Text(n > 99 ? '99+' : '$n', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
      );
}

class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Unread',
        child: Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 6, left: 8),
          decoration: BoxDecoration(color: C.activity, shape: BoxShape.circle, boxShadow: S.glow(C.activity)),
        ),
      );
}
