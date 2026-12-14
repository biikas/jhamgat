import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// The Profile banner: "Own a business? Advertise with us".
class BusinessBanner extends StatelessWidget {
  const BusinessBanner({super.key});

  @override
  Widget build(BuildContext context) => Pressable(
        child: Material(
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFF1B1F3B), Color(0xFF3B2A6B), Color(0xFFB5179E)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: InkWell(
              onTap: () => context.push('/profile/business'),
              child: Stack(children: [
                Positioned(right: -14, bottom: -18, child: Icon(Icons.storefront_rounded, size: 120, color: Colors.white.withValues(alpha: 0.10))),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.campaign_rounded, color: Color(0xFFFFC857), size: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Advertise with Jhamgat', style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 2),
                        Text('Get your café, restaurant or shop in front of groups deciding where to go.',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12.5, height: 1.3)),
                      ]),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 16),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// "Own a business": what advertising on Jhamgat gets you, then a short form. Requests go to the admin portal.
class BusinessScreen extends StatefulWidget {
  const BusinessScreen({super.key});

  @override
  State<BusinessScreen> createState() => _BusinessScreenState();
}

class _BusinessScreenState extends State<BusinessScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final contact = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final location = TextEditingController();
  final message = TextEditingController();
  String category = 'RESTAURANT';
  String budget = 'NOT_SURE';
  final wants = <String>{'FEATURED_PLACE'};
  bool busy = false;
  String? done; // reference after sending
  List<Map>? mine;

  static const categories = [
    ('RESTAURANT', 'Restaurant', Icons.restaurant_rounded),
    ('CAFE', 'Café', Icons.local_cafe_rounded),
    ('TRAVEL', 'Travel & treks', Icons.hiking_rounded),
    ('HOTEL', 'Hotel / stay', Icons.hotel_rounded),
    ('SHOP', 'Shop', Icons.storefront_rounded),
    ('EVENTS', 'Events', Icons.celebration_rounded),
    ('FITNESS', 'Fitness / sports', Icons.sports_soccer_rounded),
    ('OTHER', 'Other', Icons.more_horiz_rounded),
  ];
  static const interests = [
    ('FEATURED_PLACE', 'Featured place in Explore'),
    ('EXPLORE_ADS', 'Ads in search results'),
    ('OFFERS', 'Offers & discounts for groups'),
    ('EVENTS', 'Promote an event'),
    ('GAME_SPONSOR', 'Sponsor a game tournament'),
  ];
  static const budgets = [
    ('UNDER_10K', 'Under NPR 10k'),
    ('10K_50K', 'NPR 10k–50k'),
    ('50K_PLUS', 'NPR 50k+'),
    ('NOT_SURE', 'Not sure yet'),
  ];

  @override
  void initState() {
    super.initState();
    final me = sessionOf(context).me;
    contact.text = (me?['displayName'] ?? '').toString();
    final ph = (me?['phone'] ?? '').toString().replaceFirst('+977', '');
    phone.text = ph;
    apiOf(context).get('/api/business/inquiries').then((r) {
      if (mounted) setState(() => mine = (r as List).cast<Map>());
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [name, contact, phone, email, location, message]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final r = await apiOf(context).post('/api/business/inquiries', {
        'businessName': name.text,
        'category': category,
        'contactName': contact.text,
        'contactPhone': phone.text,
        'email': email.text,
        'location': location.text,
        'interests': wants.toList(),
        'budget': budget,
        'message': message.text,
      });
      HapticFeedback.mediumImpact();
      if (mounted) setState(() => done = '${r['reference']}');
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Own a business')),
      body: AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: done != null ? _thanks() : _form()),
    );
  }

  Widget _thanks() => ListView(key: const ValueKey('done'), padding: const EdgeInsets.all(24), children: [
        const Gap(30),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: const Center(child: IconBadge(Icons.check_rounded, color: C.owed, size: 84, filled: true)),
        ),
        const Gap(18),
        Text('Thanks! We got your request.', style: T.t1, textAlign: TextAlign.center),
        const Gap(8),
        Text('Reference $done. Our team will call you within two working days to talk about what fits your business.',
            style: T.body.copyWith(color: C.text2), textAlign: TextAlign.center),
        const Gap(24),
        Btn('Done', onPressed: () => context.pop()),
      ]);

  Widget _form() => Form(
        key: form,
        child: ListView(key: const ValueKey('form'), padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [Color(0xFF1B1F3B), Color(0xFF3B2A6B), Color(0xFFB5179E)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Reach people deciding where to go', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, height: 1.2)),
              const SizedBox(height: 12),
              for (final (icon, text) in const [
                (Icons.travel_explore_rounded, 'Show up first when friends search Explore near you'),
                (Icons.groups_rounded, 'Group offers: bring 4 friends, get a deal'),
                (Icons.insights_rounded, 'See how many people viewed and planned a visit'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Icon(icon, color: const Color(0xFFFFC857), size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(text, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5))),
                  ]),
                ),
            ]),
          ),
          if (mine != null && mine!.isNotEmpty) ...[
            const Gap(12),
            Note(
              tone: Tone.ok,
              icon: Icons.inbox_rounded,
              text: 'You already sent ${mine!.length == 1 ? 'a request' : '${mine!.length} requests'}: '
                  '${mine!.map((m) => '${m['reference']} (${'${m['status']}'.toLowerCase().replaceAll('_', ' ')})').join(', ')}.',
            ),
          ],
          const Gap(18),
          const SectionLabel('Your business'),
          TextFormField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Business name', prefixIcon: Icon(Icons.storefront_rounded)),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your business name' : null,
          ),
          const Gap(12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, label, icon) in categories)
              ChoiceChip(
                avatar: Icon(icon, size: 17, color: category == k ? Colors.white : C.explore),
                label: Text(label),
                selected: category == k,
                showCheckmark: false,
                selectedColor: C.explore,
                labelStyle: T.cap.copyWith(fontWeight: FontWeight.w700, color: category == k ? Colors.white : C.text),
                onSelected: (_) => setState(() => category = k),
              ),
          ]),
          const Gap(12),
          TextFormField(
            controller: location,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Location (area, city)', prefixIcon: Icon(Icons.place_rounded)),
          ),
          const Gap(20),
          const SectionLabel('Who should we talk to?'),
          TextFormField(
            controller: contact,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_rounded)),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a contact name' : null,
          ),
          const Gap(12),
          TextFormField(
            controller: phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+977 ', prefixIcon: Icon(Icons.call_rounded)),
            validator: (v) => RegExp(r'^9\d{9}$').hasMatch(v ?? '') ? null : 'Enter a 10-digit mobile number',
          ),
          const Gap(12),
          TextFormField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email (optional)', prefixIcon: Icon(Icons.alternate_email_rounded)),
            validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim()) ? null : 'That email doesn\'t look right',
          ),
          const Gap(20),
          const SectionLabel('What are you interested in?'),
          for (final (k, label) in interests)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: wants.contains(k),
              activeColor: C.explore,
              title: Text(label, style: T.body),
              onChanged: (v) => setState(() => v == true ? wants.add(k) : wants.remove(k)),
            ),
          const Gap(8),
// Monthly budget is hidden for now (the request still sends NOT_SURE). To bring it back, uncomment:
          // const SectionLabel('Monthly budget'),
          // Wrap(spacing: 8, runSpacing: 8, children: [
          // for (final (k, label) in budgets)
          // ChoiceChip(
          // label: Text(label),
          // selected: budget == k,
          // showCheckmark: false,
          // selectedColor: C.explore,
          // labelStyle: T.cap.copyWith(fontWeight: FontWeight.w700, color: budget == k ? Colors.white : C.text),
          // onSelected: (_) => setState(() => budget = k),
          // ),
          // ]),
          // const Gap(16),
          const Gap(8),
          TextFormField(
            controller: message,
            minLines: 3,
            maxLines: 6,
            maxLength: 1500,
            decoration: const InputDecoration(labelText: 'Anything else? (optional)', alignLabelWithHint: true),
          ),
          const Gap(8),
          Btn('Send request', icon: Icons.send_rounded, busy: busy, onPressed: _send),
          const Gap(8),
          Text('Our team calls you back. Nothing is charged until you agree a plan.', style: T.cap, textAlign: TextAlign.center),
        ]),
      );
}
