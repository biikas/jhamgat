import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// G03 · Invite: share sheet, copy link, join QR and short code, with expiry, regenerate and revoke.
/// The join QR is round-framed and labelled so it can't be mistaken for a payment QR.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.groupId, this.fromCreate = false});
  final int groupId;
  final bool fromCreate;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  final key = GlobalKey<LoaderState<Map>>();

  Future<void> _action(String path, String done) async {
    try {
      await apiOf(context).post('/api/groups/${widget.groupId}/invite/$path');
      key.currentState?.reload();
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invite friends')),
      body: Loader<Map>(
        key: key,
        load: () async => await apiOf(context).get('/api/groups/${widget.groupId}/invite') as Map,
        builder: (context, inv, reload) {
          final has = inv['code'] != null;
          final canManage = inv['canManage'] == true;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('Invite to ${inv['groupName']}', style: T.t2),
            const Gap(12),
            if (!has)
              Note(
                tone: Tone.wait,
                text: canManage ? 'There is no active invite link. Create a new one to invite people.' : 'There is no active invite. Ask an admin to create one.',
              )
            else
              AppCard(children: [
                const Center(child: Tag('Group invitation · not for payments', icon: Icons.group_add_outlined)),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.accent, width: 3), color: Colors.white),
                    child: ClipOval(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: QrImageView(
                          data: inv['appLink'],
                          size: 150,
                          eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: C.accentInk),
                          dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: C.accentInk),
                          semanticsLabel: 'Join QR for ${inv['groupName']}',
                        ),
                      ),
                    ),
                  ),
                ),
                Center(child: Text('Friends scan this with their camera to join', style: T.cap)),
                const Hr(),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('SHORT CODE', style: T.lab),
                      Text(inv['code'], style: T.amt.copyWith(fontSize: 22, letterSpacing: 1)),
                    ]),
                  ),
                  SizedBox(
                    width: 110,
                    child: Btn('Copy', kind: BtnKind.secondary, onPressed: () {
                      Clipboard.setData(ClipboardData(text: inv['code']));
                      toast(context, 'Code copied');
                    }),
                  ),
                ]),
                Text('Link and code expire ${fmtDate(inv['expiresAt'])}.', style: T.cap),
                if (canManage)
                  Wrap(spacing: 4, children: [
                    TextButton(onPressed: () => _action('regenerate', 'New link created. The old one no longer works.'), child: const Text('Regenerate')),
                    TextButton(
                      onPressed: () async {
                        if (await confirmDialog(context, title: 'Turn off invite link?', body: 'Nobody can join with the current link or code until you create a new one.', confirm: 'Turn off', destructive: true)) {
                          _action('revoke', 'Invite turned off.');
                        }
                      },
                      child: const Text('Revoke', style: TextStyle(color: C.errInk)),
                    ),
                  ]),
              ]),
            const Gap(12),
            AppCard(children: [
              Row(children: [
                const Icon(Icons.how_to_reg_outlined, color: C.text2),
                const SizedBox(width: 10),
                Expanded(child: Text(inv['requireApproval'] == true ? 'Admins approve each join request' : 'Anyone with the link joins directly', style: T.body)),
              ]),
              if (canManage) TextButton(onPressed: () => context.push('/groups/${widget.groupId}/edit').then((_) => reload()), child: const Text('Change in group settings')),
            ]),
            const Gap(12),
            Text("People who join later don't see older bills and never inherit debts from before they joined.", style: T.cap),
          ]);
        },
      ),
      bottomNavigationBar: Builder(builder: (context) {
        return Footer(children: [
          Btn('Share invite link', icon: Icons.share, onPressed: () async {
            final inv = key.currentState?.data;
            if (inv?['link'] == null) return;
            await SharePlus.instance.share(ShareParams(
                text: 'Join ${inv!['groupName']} on Jhamgat: ${inv['link']}\nOr open the app and enter code ${inv['code']}',
                subject: 'Join ${inv['groupName']}'));
          }),
          if (widget.fromCreate)
            Btn('Skip, plan first outing', kind: BtnKind.text, onPressed: () => context.pushReplacement('/groups/${widget.groupId}/outings/new')),
        ]);
      }),
    );
  }
}
