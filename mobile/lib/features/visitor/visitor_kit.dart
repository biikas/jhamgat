import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Visitor kit: what someone visiting Nepal needs in their first days. Rupees in their own money (both ways, at
/// Nepal Rastra Bank's rate), phrases to show a driver or shopkeeper, customs worth knowing, and emergency numbers.
class VisitorKitScreen extends StatefulWidget {
  const VisitorKitScreen({super.key});

  @override
  State<VisitorKitScreen> createState() => _VisitorKitScreenState();
}

const phrases = [
  ('नमस्ते', 'Namaste', 'Hello (and goodbye)'),
  ('धन्यवाद', 'Dhanyabad', 'Thank you'),
  ('कति हो?', 'Kati ho?', 'How much is it?'),
  ('अलि सस्तो गर्नुस् न', 'Ali sasto garnus na', 'A little cheaper, please'),
  ('यहाँ रोक्नुस्', 'Yaha roknus', 'Stop here, please'),
  ('पानी', 'Paani', 'Water'),
  ('पिरो नहाल्नुस्', 'Piro nahalnus', 'Not spicy, please'),
  ('मीठो छ', 'Mitho chha', 'It\'s delicious'),
  ('बिल दिनुस्', 'Bill dinus', 'The bill, please'),
  ('शौचालय कहाँ छ?', 'Shauchalaya kaha chha?', 'Where is the toilet?'),
  ('मलाई बुझिएन', 'Malai bujhiyena', 'I don\'t understand'),
  ('बिस्तारै बोल्नुस्', 'Bistarai bolnus', 'Please speak slowly'),
  ('मलाई सहयोग चाहियो', 'Malai sahayog chahiyo', 'I need help'),
  ('पुग्यो', 'Pugyo', 'That\'s enough'),
  ('हुन्छ', 'Huncha', 'OK'),
];

const customs = [
  (Icons.receipt_long_rounded, 'Restaurant bills often add a 10% service charge and 13% VAT.'),
  (Icons.water_drop_rounded, 'Tap water isn\'t safe to drink. Use filtered, boiled or bottled water.'),
  (Icons.rotate_right_rounded, 'Walk clockwise around stupas and prayer wheels.'),
  (Icons.do_not_step_rounded, 'Take off your shoes before going into temples and homes.'),
  (Icons.front_hand_rounded, 'Give and take things, and eat, with your right hand.'),
  (Icons.photo_camera_rounded, 'Ask before photographing people, and at some temples.'),
  (Icons.storefront_rounded, 'Bargaining is normal in markets, not in shops with marked prices.'),
];

const emergency = [
  ('Tourist Police', '1144', Icons.local_police_rounded),
  ('Police', '100', Icons.shield_rounded),
  ('Ambulance', '102', Icons.emergency_rounded),
  ('Fire', '101', Icons.local_fire_department_rounded),
];

const _flags = {
  'USD': '🇺🇸', 'INR': '🇮🇳', 'QAR': '🇶🇦', 'SAR': '🇸🇦', 'AED': '🇦🇪', 'MYR': '🇲🇾', 'KRW': '🇰🇷', 'JPY': '🇯🇵',
  'AUD': '🇦🇺', 'GBP': '🇬🇧', 'EUR': '🇪🇺', 'KWD': '🇰🇼', 'CAD': '🇨🇦', 'CNY': '🇨🇳',
};

class _VisitorKitScreenState extends State<VisitorKitScreen> {
  List<Map>? rates;
  String? date;
  String code = 'USD';
  final npr = TextEditingController(text: '1000');
  final foreign = TextEditingController();
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    npr.dispose();
    foreign.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    code = prefs.getString('visitor.currency') ?? 'USD';
    try {
      if (!mounted) return;
      final r = await apiOf(context).get('/api/today/rates') as Map;
      if (!mounted) return;
      setState(() {
        rates = (r['rates'] as List).cast<Map>();
        date = r['date'];
        if (!rates!.any((x) => x['code'] == code) && rates!.isNotEmpty) code = rates!.first['code'];
      });
      _fromNpr();
    } catch (_) {
      if (mounted) setState(() => rates = const []);
    }
  }

  Map? get _rate => rates?.firstWhere((r) => r['code'] == code, orElse: () => rates!.first);

  /// Rupees for one unit of the visitor's currency (NRB buying rate: what a changer gives for it).
  double get _perUnit => _rate == null ? 0 : (_rate!['buy'] as num).toDouble() / (_rate!['unit'] as num).toDouble();

  static double _num(String s) => double.tryParse(s.replaceAll(',', '')) ?? 0;
  static String _fmt(double v) => NumberFormat(v >= 100 ? '#,##0' : '#,##0.00').format(v);

  void _fromNpr() {
    if (_syncing || _perUnit == 0) return;
    _syncing = true;
    foreign.text = _fmt(_num(npr.text) / _perUnit);
    _syncing = false;
    setState(() {});
  }

  void _fromForeign() {
    if (_syncing || _perUnit == 0) return;
    _syncing = true;
    npr.text = _fmt(_num(foreign.text) * _perUnit);
    _syncing = false;
    setState(() {});
  }

  Future<void> _pickCurrency() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final r in rates!)
            ListTile(
              leading: Text(_flags[r['code']] ?? '💱', style: const TextStyle(fontSize: 22)),
              title: Text('${r['name']}'),
              trailing: r['code'] == code ? const Icon(Icons.check_rounded, color: C.accent) : null,
              onTap: () => Navigator.pop(c, r['code'] as String),
            ),
        ]),
      ),
    );
    if (picked == null) return;
    (await SharedPreferences.getInstance()).setString('visitor.currency', picked);
    setState(() => code = picked);
    _fromNpr();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Visitor kit')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Text('Namaste 🙏', style: T.t1.copyWith(fontSize: 28)),
        const SizedBox(height: 4),
        Text('Welcome to Nepal. The basics for your first days, in one place.', style: T.body.copyWith(color: C.text2)),
        const Gap(18),
        _money(),
        const Gap(22),
        _title('Say it in Nepali', 'Tap a phrase to show it in big letters.'),
        AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
          for (var i = 0; i < phrases.length; i++) ...[
            if (i > 0) const Hr(),
            _phrase(phrases[i]),
          ],
        ]),
        const Gap(22),
        _title('Good to know', null),
        AppCard(gap: 12, children: [
          for (final (icon, text) in customs)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 20, color: C.accent),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: T.body)),
            ]),
        ]),
        const Gap(22),
        _title('In an emergency', 'Calls go straight from your phone.'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.3,
          children: [
            for (final (name, number, icon) in emergency)
              Material(
                color: name == 'Tourist Police' ? C.lt(0xFFFFEDEA) : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: C.border)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => launchUrl(Uri(scheme: 'tel', path: number)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(children: [
                      Icon(icon, color: const Color(0xFFC8102E)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(number, style: T.t2.copyWith(fontSize: 18)),
                          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
          ],
        ),
        const Gap(10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.local_hospital_rounded),
          label: const Text('Hospitals near me'),
          onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/hospital'), mode: LaunchMode.externalApplication),
        ),
      ]),
    );
  }

  Widget _title(String t, String? sub) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: T.t2.copyWith(fontSize: 18)),
          if (sub != null) Text(sub, style: T.cap),
        ]),
      );

  Widget _money() {
    if (rates == null) return const AppCard(children: [Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(strokeWidth: 2)))]);
    if (rates!.isEmpty) return AppCard(children: [Text('Exchange rates aren\'t available right now. Try again later.', style: T.cap)]);
    Widget field(TextEditingController c, String label, Widget prefix, VoidCallback onChanged) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: (_) => onChanged(),
          onTap: () => c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length),
          style: T.t1.copyWith(fontSize: 22),
          decoration: InputDecoration(labelText: label, prefixIcon: prefix),
        );
    return AppCard(gap: 12, children: [
      Row(children: [
        Expanded(child: Text('RUPEES IN YOUR MONEY', style: T.lab)),
        TextButton(
          onPressed: _pickCurrency,
          child: Text('${_flags[code] ?? ''} $code ▾', style: T.body.copyWith(fontWeight: FontWeight.w800, color: C.accent)),
        ),
      ]),
      field(npr, 'Price in rupees', const Padding(padding: EdgeInsets.all(14), child: Text('रु', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))), _fromNpr),
      Center(child: Icon(Icons.swap_vert_rounded, color: C.text2)),
      field(foreign, 'In $code', Padding(padding: const EdgeInsets.all(12), child: Text(_flags[code] ?? '💱', style: const TextStyle(fontSize: 20))), _fromForeign),
      // Quick reference for common notes.
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in const [100, 500, 1000, 5000])
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(10)),
            child: Text('रु ${NumberFormat('#,##0').format(n)} ≈ ${_fmt(n / _perUnit)} $code', style: T.cap.copyWith(fontWeight: FontWeight.w700, color: C.text3)),
          ),
      ]),
      Text(
        'Nepal Rastra Bank rate${date == null ? '' : ' for ${DateFormat('d MMM').format(DateTime.parse(date!))}'}. Money changers and cards give a little less.',
        style: T.cap.copyWith(fontSize: 11.5),
      ),
    ]);
  }

  Widget _phrase((String, String, String) p) {
    final (np, say, en) = p;
    return InkWell(
      onTap: () => _show(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(en, style: T.body.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('$say  ·  $np', style: T.cap.copyWith(fontSize: 13)),
            ]),
          ),
          Icon(Icons.open_in_full_rounded, size: 18, color: C.text2),
        ]),
      ),
    );
  }

  /// Full screen, big letters: hold the phone up to a driver or shopkeeper. Swipe for the next phrase.
  void _show((String, String, String) p) {
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (c) => PhraseCards(start: phrases.indexOf(p)),
    ));
  }
}

class PhraseCards extends StatefulWidget {
  const PhraseCards({super.key, required this.start});
  final int start;
  @override
  State<PhraseCards> createState() => _PhraseCardsState();
}

class _PhraseCardsState extends State<PhraseCards> {
  late final pages = PageController(initialPage: widget.start, viewportFraction: 0.86);
  late int at = widget.start;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1C1A17),
      body: SafeArea(
        child: Column(children: [
          Row(children: [
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded, color: Colors.white70),
              onPressed: () => Navigator.pop(context),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Text('${at + 1} / ${phrases.length}', style: const TextStyle(color: Colors.white54, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ]),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: Text('Show this to the person you\'re talking to', style: TextStyle(color: Colors.white54, fontSize: 13)),
          ),
          Expanded(
            child: PageView.builder(
              controller: pages,
              itemCount: phrases.length,
              onPageChanged: (i) {
                HapticFeedback.selectionClick();
                setState(() => at = i);
              },
              itemBuilder: (c, i) {
                final (np, say, en) = phrases[i];
                return AnimatedScale(
                  duration: const Duration(milliseconds: 200),
                  scale: i == at ? 1 : 0.94,
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 28),
                    padding: const EdgeInsets.fromLTRB(26, 28, 26, 28),
                    decoration: BoxDecoration(color: C.lt(0xFFFFFCF5), borderRadius: BorderRadius.circular(28)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(en.toUpperCase(), style: const TextStyle(color: Color(0xFF8A8072), fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
                      const Spacer(),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(np, style: const TextStyle(fontSize: 60, fontWeight: FontWeight.w700, color: Color(0xFF1C1A17), height: 1.25)),
                      ),
                      const Spacer(),
                      Container(height: 1, color: C.lt(0xFFEDE5D3)),
                      const SizedBox(height: 14),
                      const Text('SAY IT', style: TextStyle(color: Color(0xFF8A8072), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
                      const SizedBox(height: 4),
                      Text(say, style: const TextStyle(color: Color(0xFFC8102E), fontSize: 24, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: Text('Swipe for more phrases', style: TextStyle(color: Colors.white38, fontSize: 12.5)),
          ),
        ]),
      ),
    );
  }
}
