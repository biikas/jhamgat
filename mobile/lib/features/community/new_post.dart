
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;
import 'package:provider/provider.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chats/contacts.dart';
import '../expenses/receipt.dart' show pickAndCropImage;

/// Write a post for your contacts, like a WhatsApp status: everyone in your contacts who's on Jhamgat, or only
/// the people you choose. Contacts are matched on the server and never stored; the post keeps its audience list.
class NewPostScreen extends StatefulWidget {
  const NewPostScreen({super.key, this.groupId, this.kind});
  final int? groupId; // older links; posts are no longer for one group

  /// 'tip' (a place tip), 'ask' (a question to friends), 'photo' (opens the photo picker) or null.
  final String? kind;

  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen> {
  final body = TextEditingController();
  final place = TextEditingController();
  late String kind = widget.kind == 'tip' || widget.kind == 'ask' ? widget.kind! : 'post';

  String get _topic => switch (kind) { 'tip' => 'PLAN_IDEA', 'ask' => 'QUESTION', _ => 'OTHER' };
  String audience = 'CONTACTS';
  List<PhoneContact>? contacts; // on Jhamgat
  final chosen = <int>{};
  bool contactsDenied = false;
  String? photoPath;
  int? photoId;
  double? progress;
  bool busy = false;

  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    _loadContacts();
    if (widget.kind == 'photo') WidgetsBinding.instance.addPostFrameCallback((_) => _photo());
  }

  Future<void> _loadContacts({bool ask = true}) async {
    try {
      var ok = await ContactBook.hasPermission();
      if (!ok && ask) ok = await ContactBook.requestPermission();
      if (!ok) {
        if (mounted) setState(() => contactsDenied = true);
        return;
      }
      final (on, _) = await ContactBook.load(api);
      if (mounted) {
        setState(() {
          contacts = on;
          contactsDenied = false;
        });
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  List<int> get _audienceIds => audience == 'CONTACTS'
      ? [for (final c in contacts ?? <PhoneContact>[]) (c.user!['id'] as num).toInt()]
      : chosen.toList();

  Future<void> _photo() async {
    final path = await pickAndCropImage(context, camera: false, title: 'Crop photo');
    if (path == null || !mounted) return;
    setState(() {
      photoPath = path;
      photoId = null;
      progress = 0;
    });
    try {
      final f = await api.upload('/api/files', path, {'purpose': 'POST_IMAGE'},
          contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg', onProgress: (v) => setState(() => progress = v));
      setState(() => photoId = f['id']);
    } catch (e) {
      if (mounted) showErr(context, e);
      setState(() => photoPath = null);
    } finally {
      if (mounted) setState(() => progress = null);
    }
  }

  Future<void> _chooseAudience() async {
    final r = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text('Who can see this post?', style: T.t2)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Only people saved in your phone\'s contacts who use Jhamgat.', style: T.cap),
          ),
          _AudienceOption(
            icon: Icons.contacts_rounded,
            color: C.accent,
            title: 'My contacts',
            subtitle: contacts == null ? 'Everyone in your contacts on Jhamgat' : '${contacts!.length} ${contacts!.length == 1 ? 'person' : 'people'} on Jhamgat',
            selected: audience == 'CONTACTS',
            onTap: () => Navigator.pop(c, 'CONTACTS'),
          ),
          _AudienceOption(
            icon: Icons.people_alt_rounded,
            color: C.community,
            title: 'Only share with…',
            subtitle: chosen.isEmpty ? 'Pick people from your contacts' : '${chosen.length} chosen',
            selected: audience == 'SELECTED',
            onTap: () => Navigator.pop(c, 'SELECTED'),
          ),
          const Gap(12),
        ]),
      ),
    );
    if (r == null || !mounted) return;
    if (r == 'SELECTED') {
      final picked = await _pickPeople();
      if (picked == null || !mounted) return;
      setState(() {
        chosen
          ..clear()
          ..addAll(picked);
        audience = picked.isEmpty ? 'CONTACTS' : 'SELECTED';
      });
    } else {
      setState(() => audience = 'CONTACTS');
    }
  }

  Future<Set<int>?> _pickPeople() => Navigator.of(context, rootNavigator: true).push<Set<int>>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PeoplePicker(contacts: contacts ?? const [], initial: chosen),
      ));

  Future<void> _post() async {
    if (_audienceIds.isEmpty) {
      toast(context, audience == 'SELECTED' ? 'Choose at least one person.' : 'None of your contacts are on Jhamgat yet.');
      return;
    }
    setState(() => busy = true);
    try {
      final r = await api.post('/api/posts', {
        'body': body.text,
        'visibility': audience,
        'audienceIds': _audienceIds,
        'imageFileId': photoId,
        'topic': _topic,
        if (kind == 'tip' && place.text.trim().isNotEmpty) 'place': place.text.trim(),
      });
      if (!mounted) return;
      toast(context, audience == 'CONTACTS' ? 'Shared with your contacts' : 'Shared with ${chosen.length} ${chosen.length == 1 ? 'person' : 'people'}');
      context.pop(r);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    final ready = contacts != null;
    final canPost = ready && (body.text.trim().isNotEmpty || photoId != null) && (kind != 'tip' || place.text.trim().isNotEmpty) && progress == null && !busy;
    final audienceLabel = audience == 'CONTACTS' ? 'My contacts' : '${chosen.length} ${chosen.length == 1 ? 'person' : 'people'}';
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leading: const CloseButton(),
        title: Text(switch (kind) { 'tip' => 'Place tip', 'ask' => 'Ask friends', _ => 'Create post' }),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: canPost ? _post : null,
              style: FilledButton.styleFrom(minimumSize: const Size(84, 40), backgroundColor: C.community),
              child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Post'),
            ),
          ),
        ],
      ),
      body: contactsDenied
          ? _ContactsNeeded(onAllow: () => _loadContacts(), onSettings: openAppSettings)
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              Row(children: [
                Avatar((me['initials'] ?? '?').toString(), size: 46, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt()),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(me['displayName']?.toString() ?? '', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Material(
                      color: C.tint(audience == 'CONTACTS' ? C.accent : C.community, 0.12),
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: ready ? _chooseAudience : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(audience == 'CONTACTS' ? Icons.contacts_rounded : Icons.people_alt_rounded, size: 15,
                                color: audience == 'CONTACTS' ? C.accentInk : C.community),
                            const SizedBox(width: 6),
                            Text(ready ? audienceLabel : 'Finding your contacts…',
                                style: T.cap.copyWith(fontWeight: FontWeight.w800, color: audience == 'CONTACTS' ? C.accentInk : C.community)),
                            const Icon(Icons.arrow_drop_down_rounded, size: 20, color: C.text2),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]),
              const Gap(14),
              // What kind of post: changes the prompt, and a place tip names the place.
              Wrap(spacing: 8, children: [
                for (final (k, i, l) in [('post', Icons.edit_rounded, 'Post'), ('tip', Icons.location_on_rounded, 'Place tip'), ('ask', Icons.help_rounded, 'Ask')])
                  ChoiceChip(
                    avatar: Icon(i, size: 16, color: kind == k ? Colors.white : const Color(0xFFB0106E)),
                    label: Text(l),
                    selected: kind == k,
                    showCheckmark: false,
                    selectedColor: C.community,
                    backgroundColor: const Color(0xFFFDE6F2),
                    side: BorderSide.none,
                    labelStyle: T.cap.copyWith(fontWeight: FontWeight.w800, color: kind == k ? Colors.white : const Color(0xFFB0106E)),
                    onSelected: (_) => setState(() => kind = k),
                  ),
              ]),
              if (kind == 'tip') ...[
                const Gap(12),
                TextField(
                  controller: place,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Which place?',
                    hintText: 'e.g. Thakali Bhanchha, Jhamsikhel',
                    prefixIcon: Icon(Icons.location_on_rounded, color: C.community),
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const Gap(6),
              TextField(
                controller: body,
                minLines: 5,
                maxLines: null,
                maxLength: 2000,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                style: T.body.copyWith(fontSize: body.text.length < 90 && photoPath == null ? 20 : 16, height: 1.45),
                decoration: InputDecoration(
                  hintText: switch (kind) {
                    'tip' => 'What\'s good there? What should friends order?',
                    'ask' => 'What do you want to know? e.g. Good morning bus to Pokhara?',
                    _ => 'What\'s on your mind?',
                  },
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (photoPath != null)
                Stack(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(16), child: platform.localImage(photoPath!, width: double.infinity, fit: BoxFit.cover)),
                  if (progress != null)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(16)),
                        child: Center(child: CircularProgressIndicator(value: progress == 0 ? null : progress, color: Colors.white)),
                      ),
                    ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: IconButton.filled(
                      tooltip: 'Remove photo',
                      style: IconButton.styleFrom(backgroundColor: Colors.black54),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => setState(() {
                        photoPath = null;
                        photoId = null;
                      }),
                    ),
                  ),
                ]),
              if (ready && contacts!.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Note(
                    tone: Tone.wait,
                    icon: Icons.person_search_rounded,
                    text: 'None of your contacts are on Jhamgat yet, so nobody would see this. Invite friends from Chats → New chat.',
                  ),
                ),
            ]),
      bottomNavigationBar: contactsDenied
          ? null
          : SafeArea(
              child: Container(
                padding: EdgeInsets.fromLTRB(12, 6, 12, 6 + MediaQuery.viewInsetsOf(context).bottom),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
                child: Row(children: [
                  TextButton.icon(
                    onPressed: progress == null ? _photo : null,
                    icon: const Icon(Icons.photo_library_rounded, color: C.owed),
                    label: Text(photoPath == null ? 'Photo' : 'Change photo', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  const Spacer(),
                  Text('${body.text.length}/2000', style: T.cap.copyWith(fontSize: 12)),
                ]),
              ),
            ),
    );
  }
}

class _AudienceOption extends StatelessWidget {
  const _AudienceOption({required this.icon, required this.color, required this.title, required this.subtitle, required this.selected, required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        leading: IconBadge(icon, color: color, size: 42, filled: selected),
        title: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: T.cap),
        trailing: Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? color : C.text2),
        onTap: onTap,
      );
}

/// Posts are for contacts, so the composer needs them.
class _ContactsNeeded extends StatelessWidget {
  const _ContactsNeeded({required this.onAllow, required this.onSettings});
  final VoidCallback onAllow;
  final Future<bool> Function() onSettings;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        EmptyState(
          icon: Icons.contacts_rounded,
          color: C.community,
          title: 'Share with your contacts',
          body: 'Posts go to people saved in your phone who use Jhamgat, like a WhatsApp status. '
              'Allow contacts so Jhamgat can find them. Numbers are only compared, never stored.',
          actionLabel: 'Allow contacts',
          onAction: onAllow,
        ),
        const Gap(8),
        Center(child: TextButton(onPressed: onSettings, child: const Text('Open phone settings'))),
      ]);
}

/// "Only share with…": tick people from your contacts on Jhamgat.
class PeoplePicker extends StatefulWidget {
  const PeoplePicker({super.key, required this.contacts, required this.initial, this.title = 'Only share with', this.color = C.community, this.allowEmpty = false});
  final List<PhoneContact> contacts;
  final Set<int> initial;
  final String title;
  final Color color;

  /// Close friends: an empty list is a valid answer.
  final bool allowEmpty;

  @override
  State<PeoplePicker> createState() => PeoplePickerState();
}

class PeoplePickerState extends State<PeoplePicker> {
  late final picked = {...widget.initial};
  String q = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.contacts.where((c) => c.name.toLowerCase().contains(q.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title),
          Text(picked.isEmpty ? 'Choose people' : '${picked.length} chosen', style: T.cap.copyWith(fontSize: 12.5)),
        ]),
        actions: [
          TextButton(
            onPressed: () => setState(() => picked.length == widget.contacts.length
                ? picked.clear()
                : picked.addAll(widget.contacts.map((c) => (c.user!['id'] as num).toInt()))),
            child: Text(picked.length == widget.contacts.length ? 'Clear' : 'All'),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: const InputDecoration(hintText: 'Search contacts', prefixIcon: Icon(Icons.search_rounded)),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        if (picked.isNotEmpty)
          SizedBox(
            height: 84,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final c in widget.contacts.where((c) => picked.contains((c.user!['id'] as num).toInt())))
                GestureDetector(
                  onTap: () => setState(() => picked.remove((c.user!['id'] as num).toInt())),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(children: [
                      Stack(clipBehavior: Clip.none, children: [
                        Avatar.of(c.user, size: 48),
                        const Positioned(
                          right: -2,
                          bottom: -2,
                          child: CircleAvatar(radius: 10, backgroundColor: C.text2, child: Icon(Icons.close_rounded, size: 13, color: Colors.white)),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      SizedBox(width: 56, child: Text(c.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 12))),
                    ]),
                  ),
                ),
            ]),
          ),
        Expanded(
          child: widget.contacts.isEmpty
              ? ListView(padding: const EdgeInsets.all(16), children: const [
                  EmptyState(icon: Icons.person_search_rounded, color: C.community, title: 'No contacts on Jhamgat yet', body: 'Invite friends from Chats → New chat.'),
                ])
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final p = list[i];
                    final id = (p.user!['id'] as num).toInt();
                    final on = picked.contains(id);
                    return CheckboxListTile(
                      value: on,
                      activeColor: widget.color,
                      controlAffinity: ListTileControlAffinity.trailing,
                      secondary: Avatar.of(p.user, size: 44),
                      title: Text(p.name, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                      subtitle: Text(p.user!['name'] == p.name ? p.phone : '${p.user!['name']} on Jhamgat', style: T.cap),
                      onChanged: (v) => setState(() => v == true ? picked.add(id) : picked.remove(id)),
                    );
                  },
                ),
        ),
      ]),
      bottomNavigationBar: Footer(children: [
        Btn(picked.isEmpty && !widget.allowEmpty ? 'Choose people' : 'Done · ${picked.length}',
            onPressed: picked.isEmpty && !widget.allowEmpty ? null : () => Navigator.pop(context, picked)),
      ]),
    );
  }
}
