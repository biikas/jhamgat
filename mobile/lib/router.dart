import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/session.dart';
import 'features/offline/offline.dart';
import 'features/assistant/assistant.dart';
import 'features/profile/security.dart';
import 'features/profile/business.dart';
import 'features/chats/person.dart';
import 'features/games/hub.dart';
import 'features/games/online.dart';
import 'features/activity/activity.dart';
import 'features/auth/join.dart';
import 'features/auth/login.dart';
import 'features/auth/recovery.dart';
import 'features/auth/setup.dart';
import 'features/auth/welcome.dart';
import 'features/look/guide_screen.dart';
import 'features/look/look_screen.dart';
import 'features/calls/call_screen.dart';
import 'features/chats/contacts.dart';
import 'features/expenses/add_expense.dart';
import 'features/expenses/adjust.dart';
import 'features/expenses/expense.dart';
import 'features/expenses/question.dart';
import 'features/groups/group.dart';
import 'features/groups/group_form.dart';
import 'features/groups/groups_list.dart';
import 'features/groups/invite.dart';
import 'features/groups/members.dart';
import 'features/groups/restricted.dart';
import 'features/groups/settings.dart';
import 'features/home/search.dart';
import 'features/money/accounts.dart';
import 'features/money/diary.dart';
import 'features/money/more.dart';
import 'features/money/place.dart';
import 'features/money/transactions.dart';
import 'features/outings/discussion.dart';
import 'features/outings/outing.dart';
import 'features/outings/outing_form.dart';
import 'features/outings/summary.dart';
import 'features/payments/claim.dart';
import 'features/payments/pay.dart';
import 'features/payments/record.dart';
import 'features/payments/report.dart';
import 'features/community/feed.dart';
import 'features/community/new_post.dart';
import 'features/community/post_detail.dart';
import 'features/profile/avatar_picker.dart';
import 'features/profile/profile.dart';
import 'features/profile/receiving.dart';
import 'features/profile/settings.dart';
import 'features/devices/linked_devices.dart';
import 'features/explore/explore.dart';
import 'features/explore/place.dart';
import 'features/explore/saved.dart';
import 'features/money/money_tab.dart';
import 'shell.dart';
import 'features/visitor/visitor_kit.dart';
import 'features/share/share_in.dart';
import 'features/profile/permissions.dart';

const _public = ['/welcome', '/login', '/join', '/recovery'];

int _id(GoRouterState s, [String name = 'id']) => int.parse(s.pathParameters[name]!);
int? _q(GoRouterState s, String name) => int.tryParse(s.uri.queryParameters[name] ?? '');

GoRouter buildRouter(Session session) {
  return GoRouter(
    initialLocation: '/explore',
    refreshListenable: session,
    redirect: (context, state) {
      final loc = state.uri.toString();
      final isPublic = _public.any((p) => state.matchedLocation.startsWith(p));
      if (!session.signedIn) {
        if (isPublic) return null;
        // Preserve where the person was going (deep link, or the screen open when the session expired).
        if (loc != '/explore') session.pendingDestination = loc;
        return '/welcome';
      }
      if (session.needsProfile && !state.matchedLocation.startsWith('/setup')) return '/setup/profile';
      // Everyone needs a photo or an avatar (new people after their name; existing people on their next open).
      if (!session.needsProfile && session.me != null && session.me!['avatarFileId'] == null
          && !state.matchedLocation.startsWith('/setup')) {
        return '/setup/avatar';
      }
      if (state.matchedLocation.startsWith('/welcome') || state.matchedLocation.startsWith('/login')) {
        final dest = session.pendingDestination;
        session.pendingDestination = null;
        return dest ?? '/explore';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
      GoRoute(path: '/login/phone', builder: (c, s) => PhoneScreen(intent: s.uri.queryParameters['intent'])),
      GoRoute(path: '/login/otp', builder: (c, s) => OtpScreen(phone: s.uri.queryParameters['phone'] ?? '', devCode: s.uri.queryParameters['dev'], resendsLeft: int.tryParse(s.uri.queryParameters['left'] ?? ''))),
      GoRoute(path: '/recovery', builder: (c, s) => const RecoveryScreen()),
      GoRoute(path: '/setup/profile', builder: (c, s) => const ProfileSetupScreen()),
      GoRoute(path: '/setup/permissions', builder: (c, s) => const PermissionScreen()),
      GoRoute(path: '/setup/avatar', builder: (c, s) => const AvatarPickerScreen(required: true)),
      GoRoute(path: '/profile/avatar', builder: (c, s) => const AvatarPickerScreen()),
      GoRoute(path: '/join', builder: (c, s) => const JoinCodeScreen()),
      GoRoute(path: '/join/:code', builder: (c, s) => InvitePreviewScreen(code: s.pathParameters['code']!)),
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) => AppShell(shell: shell),
        // Four destinations around one loop: find a place, plan and chat, share news, settle money.
        // Profile sits behind your photo and Activity behind the bell, on every tab.
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/explore', builder: (c, s) => ExploreScreen(initialQuery: s.uri.queryParameters['q'], isTab: true))]),
          StatefulShellBranch(routes: [GoRoute(path: '/groups', builder: (c, s) => const GroupsScreen())]),
          // The community feed keeps its old address so existing links and notifications still land here.
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (c, s) => const CommunityScreen())]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/money',
                builder: (c, s) => MoneyTab(view: s.uri.queryParameters['view'] ?? (s.uri.queryParameters['tab'] != null ? 'personal' : null))),
          ]),
        ],
      ),
      // Old tab addresses, still used by notifications and older links.
      GoRoute(path: '/dashboard', redirect: (c, s) => '/money'),
      GoRoute(path: '/activity', builder: (c, s) => const ActivityScreen()),
      GoRoute(path: '/games', builder: (c, s) => const GamesHubScreen()),
      GoRoute(path: '/offline', builder: (c, s) => const OfflineScreen()),
      GoRoute(path: '/games/:id', builder: (c, s) => OnlineGameScreen(gameId: _id(s))),
      GoRoute(path: '/profile', builder: (c, s) => const ProfileScreen()),
      GoRoute(path: '/look', builder: (c, s) => const LookScreen()),
      GoRoute(path: '/guide', builder: (c, s) => const GuideScreen()),
      GoRoute(path: '/premium', redirect: (c, s) => '/look'),
      GoRoute(path: '/community', redirect: (c, s) => '/home'),
      GoRoute(path: '/search', builder: (c, s) => const SearchScreen()),
      GoRoute(path: '/explore/saved', builder: (c, s) => const SavedPlacesScreen()),
      GoRoute(path: '/explore/place/:id', builder: (c, s) => PlaceScreen(placeId: s.pathParameters['id']!, preview: s.extra as Map?)),
      GoRoute(path: '/groups-new', builder: (c, s) => const GroupFormScreen()),
      GoRoute(path: '/chats/new', builder: (c, s) => const NewChatScreen()),
      GoRoute(path: '/assistant', builder: (c, s) => AssistantScreen(draft: s.extra is String ? s.extra as String : s.uri.queryParameters['q'])),
      GoRoute(path: '/visitor', builder: (c, s) => const VisitorKitScreen()),
      GoRoute(path: '/share-in', builder: (c, s) => ShareInScreen(share: (s.extra as Map?) ?? const {})),
      GoRoute(path: '/chats/new-group', builder: (c, s) => const NewGroupScreen()),
      GoRoute(path: '/calls/new', builder: (c, s) => const NewCallScreen()),
      GoRoute(path: '/profile/business', builder: (c, s) => const BusinessScreen()),
      GoRoute(path: '/people/:id', builder: (c, s) => PersonScreen(userId: _id(s))),
      GoRoute(path: '/groups/:id', builder: (c, s) => GroupScreen(groupId: _id(s), initialTab: s.uri.queryParameters['tab'])),
      GoRoute(path: '/groups/:id/edit', builder: (c, s) => GroupFormScreen(groupId: _id(s))),
      GoRoute(path: '/groups/:id/invite', builder: (c, s) => InviteScreen(groupId: _id(s), fromCreate: s.uri.queryParameters['new'] == '1')),
      GoRoute(path: '/groups/:id/members', builder: (c, s) => MembersScreen(groupId: _id(s))),
      GoRoute(path: '/groups/:id/add', builder: (c, s) => AddMembersScreen(groupId: _id(s))),
      GoRoute(
        path: '/call',
        builder: (c, s) => CallScreen(
          groupId: int.tryParse(s.uri.queryParameters['groupId'] ?? ''),
          callId: int.tryParse(s.uri.queryParameters['id'] ?? ''),
          answerNow: s.uri.queryParameters['answer'] == '1',
          peer: s.extra is Map ? s.extra as Map : null,
        ),
      ),
      GoRoute(path: '/groups/:id/settings', builder: (c, s) => GroupSettingsScreen(groupId: _id(s))),
      GoRoute(path: '/groups/:id/restricted', builder: (c, s) => RestrictedRecordsScreen(groupId: _id(s))),
      GoRoute(
          path: '/groups/:id/outings/new',
          builder: (c, s) => OutingFormScreen(
                groupId: _id(s),
                prefillTitle: s.uri.queryParameters['title'],
                prefillLocation: s.uri.queryParameters['location'],
                prefillNotes: s.uri.queryParameters['notes'],
                prefillType: s.uri.queryParameters['type'],
                prefillMapLink: s.uri.queryParameters['map'],
              )),
      GoRoute(path: '/posts/new', builder: (c, s) => NewPostScreen(groupId: _q(s, 'groupId'), kind: s.uri.queryParameters['kind'])),
      GoRoute(path: '/posts/:id', builder: (c, s) => PostScreen(postId: _id(s))),
      GoRoute(path: '/outings/:id', builder: (c, s) => OutingScreen(outingId: _id(s))),
      GoRoute(path: '/outings/:id/edit', builder: (c, s) => OutingFormScreen(outingId: _id(s))),
      GoRoute(path: '/outings/:id/repeat', builder: (c, s) => OutingFormScreen(repeatFromId: _id(s))),
      GoRoute(path: '/outings/:id/discussion', builder: (c, s) => DiscussionScreen(outingId: _id(s))),
      GoRoute(path: '/outings/:id/summary', builder: (c, s) => OutingSummaryScreen(outingId: _id(s))),
      GoRoute(
          path: '/expenses/new',
          builder: (c, s) => AddExpenseScreen(groupId: _q(s, 'groupId'), outingId: _q(s, 'outingId'), draftId: s.uri.queryParameters['draft'])),
      GoRoute(path: '/expenses/:id', builder: (c, s) => ExpenseScreen(expenseId: _id(s))),
      GoRoute(path: '/expenses/:id/question', builder: (c, s) => QuestionScreen(expenseId: _id(s))),
      GoRoute(path: '/expenses/:id/edit', builder: (c, s) => AdjustScreen(expenseId: _id(s), adjust: false)),
      GoRoute(path: '/expenses/:id/adjust', builder: (c, s) => AdjustScreen(expenseId: _id(s), adjust: true, questionId: _q(s, 'question'))),
      GoRoute(path: '/expenses/:id/pay', builder: (c, s) => PayScreen(expenseId: _id(s))),
      GoRoute(path: '/expenses/:id/report', builder: (c, s) => ReportPaymentScreen(expenseId: _id(s), amount: _q(s, 'amount'), shownDestination: s.extra as Map?, method: s.uri.queryParameters['method'])),
      GoRoute(path: '/expenses/:id/record', builder: (c, s) => RecordPaymentScreen(expenseId: _id(s), refund: false, userId: _q(s, 'user'))),
      GoRoute(path: '/expenses/:id/refund', builder: (c, s) => RecordPaymentScreen(expenseId: _id(s), refund: true, userId: _q(s, 'user'))),
      GoRoute(path: '/claims/:id', builder: (c, s) => ClaimScreen(claimId: _id(s), justReported: s.uri.queryParameters['reported'] == '1')),
      GoRoute(path: '/profile/receiving', builder: (c, s) => const ReceivingListScreen()),
      GoRoute(path: '/profile/receiving/new', builder: (c, s) => const ReceivingFormScreen()),
      GoRoute(path: '/profile/receiving/:id/edit', builder: (c, s) => ReceivingFormScreen(replaceId: _id(s))),
      GoRoute(path: '/profile/notifications', builder: (c, s) => const NotificationsScreen()),
      GoRoute(path: '/profile/privacy', builder: (c, s) => const PrivacyScreen()),
      GoRoute(path: '/profile/permissions', builder: (c, s) => const PermissionsScreen()),
      GoRoute(path: '/profile/security', builder: (c, s) => const SecurityScreen()),
      GoRoute(path: '/profile/sessions', builder: (c, s) => const SessionsScreen()),
      GoRoute(path: '/linked-devices', builder: (c, s) => const LinkedDevicesScreen()),
      GoRoute(path: '/linked-devices/scan', builder: (c, s) => const LinkScanScreen()),
      GoRoute(path: '/profile/support', builder: (c, s) => SupportScreen(expenseId: _q(s, 'expense'), claimId: _q(s, 'claim'))),
      GoRoute(path: '/profile/export', builder: (c, s) => const ExportScreen()),
      GoRoute(path: '/profile/delete', builder: (c, s) => const DeleteAccountScreen()),
      GoRoute(path: '/profile/later', builder: (c, s) => const LaterFeaturesScreen()),
      // My Money: private to the signed-in person.
      GoRoute(path: '/money/accounts/new', builder: (c, s) => AccountFormScreen(step: int.tryParse(s.uri.queryParameters['first'] ?? '') ?? 0)),
      GoRoute(path: '/money/accounts/:id', builder: (c, s) => AccountDetailScreen(accountId: _id(s))),
      GoRoute(path: '/money/check/:id', builder: (c, s) => ReconcileScreen(accountId: _id(s))),
      GoRoute(
          path: '/money/add',
          builder: (c, s) => AddMoneyScreen(
              accountId: _q(s, 'account'),
              refundOf: _q(s, 'refundOf'),
              correctId: _q(s, 'correct'),
              kind: s.uri.queryParameters['kind'],
              copyId: _q(s, 'copy'),
              date: s.uri.queryParameters['date'],
              scan: s.uri.queryParameters['scan'] == '1')),
      GoRoute(path: '/money/search', builder: (c, s) => MoneySearchScreen(category: s.uri.queryParameters['category'])),
      GoRoute(path: '/money/tx/:id', builder: (c, s) => MoneyTxScreen(id: _id(s))),
      GoRoute(
          path: '/money/place',
          builder: (c, s) => PlaceMoneyScreen(
              type: s.uri.queryParameters['type'] ?? '', id: _q(s, 'id') ?? 0, role: s.uri.queryParameters['role'] ?? '', taskId: _q(s, 'task'))),
      GoRoute(path: '/money/loans', builder: (c, s) => const LoansScreen()),
      GoRoute(path: '/money/loans/new', builder: (c, s) => const LoanFormScreen()),
      GoRoute(path: '/money/loans/:id', builder: (c, s) => LoanScreen(id: _id(s))),
      GoRoute(path: '/money/owe', builder: (c, s) => ObligationsScreen(owe: s.uri.queryParameters['side'] != 'back')),
      GoRoute(path: '/money/report', builder: (c, s) => const SpendingReportScreen()),
      GoRoute(path: '/money/settings', builder: (c, s) => const MoneySettingsScreen()),
    ],
    errorBuilder: (c, s) => Scaffold(appBar: AppBar(), body: const Center(child: Text('This page isn\'t available.'))),
  );
}

/// Opens the screen for an Activity or Home item. Outings open the same overview from
/// chat, the outings list, notifications and history.
void openRef(BuildContext context, String? refType, dynamic refId) {
  final id = refId?.toString();
  switch (refType) {
    case 'EXPENSE':
      context.push('/expenses/$id');
    case 'CLAIM':
      context.push('/claims/$id');
    case 'OUTING':
      context.push('/outings/$id');
    case 'GROUP':
      context.push('/groups/$id');
    case 'PROFILE':
      context.push('/profile/receiving');
    case 'POST':
      context.push('/posts/$id');
    case 'SESSION':
      context.push('/linked-devices');
  }
}
