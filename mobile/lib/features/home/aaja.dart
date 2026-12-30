import 'package:flutter/foundation.dart';
import '../../core/patro_notification.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// "Aaja": the top of Today on Jhamgat, laid out like a page of a Nepali patro (wall calendar).
/// Today's Nepali date in big red numerals, the next festival or holiday with a countdown, an ukhan (proverb) of
/// the day to share.
class AajaCard extends StatefulWidget {
  const AajaCard({super.key, this.now});
  /// For tests: pretend it's this moment.
  final DateTime? now;

  @override
  State<AajaCard> createState() => _AajaCardState();
}

const _red = Color(0xFFC8102E);
Color get _paper => C.lt(0xFFFFFCF5);
Color get _line => C.lt(0xFFEDE5D3);
const _ink = Color(0xFF231F1A);
const _muted = Color(0xFF7A7064);

// The card itself: evening blue, a saffron date, soft cream text.
const _sun = Color(0xFFF2C14E);
// fixed: the card is evening blue in both themes
const _cream = Color(0xFFF4EFE6);
const _dim = Color(0xFF9AA3B8);

const _npMonths = ['बैशाख', 'जेठ', 'असार', 'साउन', 'भदौ', 'असोज', 'कात्तिक', 'मंसिर', 'पुस', 'माघ', 'फागुन', 'चैत'];
const _enMonths = ['Baisakh', 'Jestha', 'Asar', 'Shrawan', 'Bhadra', 'Asoj', 'Kartik', 'Mangsir', 'Poush', 'Magh', 'Falgun', 'Chaitra'];
const _npDays = ['आइतबार', 'सोमबार', 'मङ्गलबार', 'बुधबार', 'बिहीबार', 'शुक्रबार', 'शनिबार'];

String npDigits(Object n) => '$n'.split('').map((c) {
      final d = int.tryParse(c);
      return d == null ? c : '०१२३४५६७८९'[d];
    }).join();

/// A day that comes back on the same date every year (BS or AD), so the date is always right.
/// Festivals that follow the moon (Dashain, Tihar, Holi…) move every year and aren't listed until we have a source.
class Occasion {
  const Occasion(this.name, this.np, this.emoji, {this.bsMonth, this.bsDay, this.adMonth, this.adDay});
  final String name, np, emoji;
  final int? bsMonth, bsDay, adMonth, adDay;

  /// The next date on or after [today] (dates only).
  DateTime next(DateTime today) {
    if (adMonth != null) {
      final d = DateTime(today.year, adMonth!, adDay!);
      return d.isBefore(today) ? DateTime(today.year + 1, adMonth!, adDay!) : d;
    }
    final bsYear = today.toNepaliDateTime().year;
    for (final y in [bsYear - 1, bsYear, bsYear + 1]) {
      final d = DateUtils.dateOnly(NepaliDateTime(y, bsMonth!, bsDay!).toDateTime());
      if (!d.isBefore(today)) return d;
    }
    return today.add(const Duration(days: 400));
  }
}

const occasions = [
  Occasion('Christmas', 'क्रिसमस', '🎄', adMonth: 12, adDay: 25),
  Occasion('New Year', 'नयाँ वर्ष', '🎆', adMonth: 1, adDay: 1),
  Occasion('Tamu Lhosar', 'तमु ल्होसार', '🪘', bsMonth: 9, bsDay: 15),
  Occasion('Prithvi Jayanti', 'पृथ्वी जयन्ती', '🇳🇵', bsMonth: 9, bsDay: 27),
  Occasion('Maghe Sankranti', 'माघे सङ्क्रान्ति', '🍠', bsMonth: 10, bsDay: 1),
  Occasion('Martyrs\' Day', 'शहीद दिवस', '🕯️', bsMonth: 10, bsDay: 16),
  Occasion('Democracy Day', 'प्रजातन्त्र दिवस', '🇳🇵', bsMonth: 11, bsDay: 7),
  Occasion('Nepali New Year', 'नयाँ वर्ष', '🎉', bsMonth: 1, bsDay: 1),
  Occasion('Republic Day', 'गणतन्त्र दिवस', '🇳🇵', bsMonth: 2, bsDay: 15),
  Occasion('Constitution Day', 'संविधान दिवस', '🇳🇵', bsMonth: 6, bsDay: 3),
];

/// (occasion, date, days away) for the next one.
(Occasion, DateTime, int) nextOccasion(DateTime today) {
  final all = [for (final o in occasions) (o, o.next(today))]..sort((a, b) => a.$2.compareTo(b.$2));
  final (o, d) = all.first;
  return (o, d, d.difference(today).inDays);
}

/// Well-known Nepali ukhan with what they mean. One a day, the same for everyone.
const ukhans = [
  ('हुने बिरुवाको चिल्लो पात', 'A plant that will grow shows it in its glossy leaves: talent shows early.'),
  ('एक हातले ताली बज्दैन', 'One hand can\'t clap: it takes two.'),
  ('नाच्न नजान्ने आँगन टेढो', 'The one who can\'t dance blames the crooked yard.'),
  ('थोपा थोपा मिलेर सागर बन्छ', 'Drop by drop, an ocean forms.'),
  ('जस्तो देश, उस्तै भेष', 'Dress like the place you\'re in.'),
  ('आफू भलो त जगत भलो', 'Be good, and the world is good to you.'),
  ('घरको भेदी लङ्का डाह', 'An insider\'s betrayal burned Lanka.'),
  ('दुधले मुख पोलेको बिरालो, मही देख्दा पनि तर्सिन्छ', 'A cat burnt by milk is scared even of buttermilk.'),
  ('मन चङ्गा त कठौतीमा गङ्गा', 'If your heart is pure, the Ganga is in your own basin.'),
  ('भैंसीको अगाडि बीन बजाउनु', 'Playing the flute to a buffalo: wasted on the wrong audience.'),
  ('जुन थालमा खायो, उसैमा प्वाल पार्‍यो', 'Made a hole in the very plate he ate from.'),
  ('काम गर्ने कालु, मकै खाने भालु', 'Kalu does the work, the bear eats the maize.'),
  ('पानीमा बस्ने, गोहीसँग बैर', 'Living in the water and feuding with the crocodile.'),
  ('हात्ती छिर्‍यो, पुच्छर अड्कियो', 'The elephant got through, the tail got stuck: so close to done.'),
  ('कुकुरको पुच्छर बाह्र वर्ष ढुङ्ग्रोमा राखे पनि बाङ्गो', 'Keep a dog\'s tail in a pipe for twelve years and it\'s still crooked.'),
  ('आफ्नो आङको भैंसी नदेख्ने, अर्काको आङको जुम्रा देख्ने', 'Can\'t see the buffalo on his own back, spots the louse on yours.'),
  ('चोरको दाह्रीमा सिन्को', 'A straw in the thief\'s beard: guilt gives itself away.'),
  ('बूढाको बोली र अमलाको स्वाद पछि थाहा हुन्छ', 'An elder\'s words and an amla\'s taste make sense later.'),
  ('खाने मुखलाई जुँगाले छेक्दैन', 'A moustache never stopped a mouth that wants to eat.'),
  ('एक कान, दुई कान, मैदान', 'One ear, two ears, then the whole field: secrets spread.'),
  ('जसको लाठी उसको भैंसी', 'Whoever holds the stick owns the buffalo.'),
  ('बुझ्नेलाई श्रीखण्ड, नबुझ्नेलाई खुर्पाको बिँड', 'Sandalwood to those who understand, a sickle handle to those who don\'t.'),
  ('ढुङ्गाको भर माटो, माटोको भर ढुङ्गा', 'The stone leans on the soil and the soil on the stone.'),
  ('नहुनु मामा भन्दा कानो मामा जाति', 'A one-eyed uncle is better than no uncle.'),
  ('पढेर होइन, परेर जानिन्छ', 'You learn by living it, not by reading it.'),
  ('तातै खाऊँ, जली मरूँ', 'Eat it hot and burn yourself: too impatient.'),
  ('घाउमा नुनचुक', 'Salt and lemon on a wound.'),
  ('सर्प पनि मर्ने, लट्ठी पनि नभाँचिने', 'The snake dies and the stick doesn\'t break: everyone wins.'),
  ('मुखमा राम राम, बगलीमा छुरा', 'Ram Ram on the lips, a knife in the pocket.'),
  ('गर्जने बादल बर्सँदैन', 'Thundering clouds don\'t rain.'),
  ('बिरालोको घाँटीमा घण्टी कसले बाँध्ने?', 'Who will bell the cat?'),
  ('धेरै जोगी मठ उजाड', 'Too many yogis and the monastery falls apart.'),
  ('जहाँ जान्छ बूढी, त्यहीँ जान्छ मुढी', 'Wherever the old woman goes, her troubles follow.'),
];

/// What the notification-bar patro says for [day]: (title, line, ukhan).
(String, String, String) patroLines(DateTime day) {
  final today = DateUtils.dateOnly(day);
  final bs = today.toNepaliDateTime();
  final (occ, _, days) = nextOccasion(today);
  final when = switch (days) { 0 => 'is today', 1 => 'tomorrow', _ => 'in $days days' };
  final (ukhan, _) = ukhanOf(today);
  return (
    '${_npMonths[bs.month - 1]} ${npDigits(bs.day)}, ${npDigits(bs.year)} · ${_npDays[today.weekday % 7]}',
    '${_enMonths[bs.month - 1]} ${bs.day} · ${DateFormat('EEE d MMM').format(today)} · ${occ.name} $when',
    ukhan,
  );
}

/// The notification-bar block for [day]: big date number, month and weekday, English date, the next festival, the ukhan.
Map<String, Object> patroBlock(DateTime day) {
  final today = DateUtils.dateOnly(day);
  final bs = today.toNepaliDateTime();
  final (occ, _, days) = nextOccasion(today);
  final when = switch (days) { 0 => 'today', 1 => 'tomorrow', _ => 'in $days days' };
  final (ukhan, meaning) = ukhanOf(today);
  return {
    'start': today.millisecondsSinceEpoch,
    'day': npDigits(bs.day),
    'title': '${_npMonths[bs.month - 1]} ${npDigits(bs.year)} · ${_npDays[today.weekday % 7]}',
    'sub': '${_enMonths[bs.month - 1]} ${bs.day} · ${DateFormat('EEE d MMM').format(today)}',
    'event': days > 30 ? '' : '${occ.name} $when',
    'ukhan': ukhan,
    'meaning': meaning,
    'icon': 'ic_patro_${bs.day.clamp(1, 32)}',
  };
}

(String, String) ukhanOf(DateTime today) => ukhans[DateUtils.dateOnly(today).difference(DateTime(2026)).inDays.abs() % ukhans.length];

const _flags = {
  'USD': '🇺🇸', 'INR': '🇮🇳', 'QAR': '🇶🇦', 'SAR': '🇸🇦', 'AED': '🇦🇪', 'MYR': '🇲🇾', 'KRW': '🇰🇷', 'JPY': '🇯🇵',
  'AUD': '🇦🇺', 'GBP': '🇬🇧', 'EUR': '🇪🇺', 'KWD': '🇰🇼', 'CAD': '🇨🇦', 'CNY': '🇨🇳',
};

class _AajaCardState extends State<AajaCard> {
  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final today = DateUtils.dateOnly(now);
    final bs = today.toNepaliDateTime();
    final (occ, _, days) = nextOccasion(today);
    final (ukhan, meaning) = ukhanOf(today);
    final when = switch (days) { 0 => 'today', 1 => 'tomorrow', _ => 'in $days days' };

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1C2438), Color(0xFF26304A)]),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        // A low moon in the corner, barely there.
        Positioned(
          right: -46,
          top: -46,
          child: Container(
            width: 150,
            height: 150,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [Color(0x26F2C14E), Color(0x00F2C14E)]),
            ),
          ),
        ),
        Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The date, the way a wall patro prints it: the day huge, everything else quiet.
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(npDigits(bs.day), style: const TextStyle(color: _sun, fontSize: 64, fontWeight: FontWeight.w300, height: 0.9, letterSpacing: -2)),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_npMonths[bs.month - 1]} ${npDigits(bs.year)} · ${_npDays[today.weekday % 7]}',
                    style: TextStyle(color: _cream, fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('${_enMonths[bs.month - 1]} ${bs.day}  ·  ${DateFormat('EEE d MMM').format(today)}',
                    style: const TextStyle(color: _dim, fontSize: 12.5, letterSpacing: 0.2)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        // Next festival or holiday, as a sentence.
        Text.rich(
          TextSpan(children: [
            TextSpan(text: occ.name, style: TextStyle(fontWeight: FontWeight.w800, color: _cream)),
            TextSpan(text: days == 0 ? ' is today' : ' $when', style: TextStyle(color: days == 0 ? _sun : _dim, fontWeight: days == 0 ? FontWeight.w700 : FontWeight.w500)),
          ]),
          style: const TextStyle(fontSize: 14),
        ),
        Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 14), color: const Color(0x1FFFFFFF)),
        // Ukhan of the day.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => SharePlus.instance.share(ShareParams(text: 'आजको उखान: $ukhan\n$meaning\n\n(Jhamgat)')),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('“', style: TextStyle(color: Color(0x66F2C14E), fontSize: 46, height: 0.8, fontWeight: FontWeight.w700)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ukhan, style: TextStyle(color: _cream, fontSize: 17, fontWeight: FontWeight.w600, height: 1.35)),
                const SizedBox(height: 4),
                Text(meaning, style: const TextStyle(color: _dim, fontSize: 12.5, height: 1.4)),
              ]),
            ),
          ]),
        ),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
          Container(height: 1, margin: const EdgeInsets.only(top: 10, bottom: 2), color: const Color(0x1FFFFFFF)),
          ValueListenableBuilder<bool>(
            valueListenable: PatroNotification.on,
            builder: (context, isOn, _) => Row(children: [
              Icon(isOn ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 18, color: isOn ? _sun : _dim),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Today\'s date in the notification bar', style: TextStyle(color: _cream, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              Switch(
                value: isOn,
                activeThumbColor: const Color(0xFF1C2438),
                activeTrackColor: _sun,
                inactiveThumbColor: _dim,
                inactiveTrackColor: const Color(0x22FFFFFF),
                trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                onChanged: (v) async {
                  final ok = await PatroNotification.set(v);
                  if (!ok && context.mounted) toast(context, 'Notifications are off for Jhamgat. Turn them on in Settings → Phone permissions.');
                },
              ),
            ]),
          ),
        ],
      ]),
        ),
      ]),
    );
  }
}

String _money(Object? v) {
  final d = (v as num?)?.toDouble() ?? 0;
  return NumberFormat('#,##0.00').format(d);
}

/// All of today's NRB rates, with a converter: type an amount in a currency, see it in rupees.
Future<void> showRates(BuildContext context, Map rates) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _RatesSheet(rates: rates),
    );

class _RatesSheet extends StatefulWidget {
  const _RatesSheet({required this.rates});
  final Map rates;
  @override
  State<_RatesSheet> createState() => _RatesSheetState();
}

class _RatesSheetState extends State<_RatesSheet> {
  late final list = (widget.rates['rates'] as List).cast<Map>();
  late Map pick = list.first;
  final amount = TextEditingController(text: '100');

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = double.tryParse(amount.text.replaceAll(',', '')) ?? 0;
    final unit = (pick['unit'] as num).toDouble();
    final npr = a / unit * (pick['buy'] as num).toDouble();
    final date = DateTime.tryParse('${widget.rates['date']}');
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(18, 10, 18, 24), children: [
          const Text('Today\'s rates', style: TextStyle(color: _ink, fontSize: 20, fontWeight: FontWeight.w800)),
          Text('Nepal Rastra Bank${date == null ? '' : ', ${DateFormat('d MMM y').format(date)}'}', style: const TextStyle(color: _muted, fontSize: 12.5)),
          const SizedBox(height: 14),
          // Converter.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('${_flags[pick['code']] ?? ''} ${pick['code']}', style: const TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    onChanged: (_) => setState(() {}),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _ink),
                    decoration: const InputDecoration(isDense: true, border: InputBorder.none, hintText: '0'),
                  ),
                ),
              ]),
              Divider(color: _line, height: 18),
              Row(children: [
                const Text('🇳🇵 NPR', style: TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w800)),
                const Spacer(),
                Text('रु ${_money(npr)}', style: const TextStyle(color: _red, fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 4),
              const Text('At the bank\'s buying rate, what you\'d get for money sent home.', style: TextStyle(color: _muted, fontSize: 11.5)),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: const [
            Expanded(child: Text('Currency', style: TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600))),
            SizedBox(width: 80, child: Text('Buy', textAlign: TextAlign.right, style: TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600))),
            SizedBox(width: 80, child: Text('Sell', textAlign: TextAlign.right, style: TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600))),
          ]),
          for (final r in list)
            InkWell(
              onTap: () => setState(() => pick = r),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
                child: Row(children: [
                  Expanded(
                    child: Row(children: [
                      Text('${_flags[r['code']] ?? ''}  ', style: const TextStyle(fontSize: 16)),
                      Flexible(
                        child: Text('${r['unit'] == 1 ? '' : '${r['unit']} '}${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: _ink, fontSize: 14, fontWeight: r == pick ? FontWeight.w800 : FontWeight.w500)),
                      ),
                    ]),
                  ),
                  SizedBox(width: 80, child: Text(_money(r['buy']), textAlign: TextAlign.right, style: const TextStyle(color: _ink, fontSize: 14))),
                  SizedBox(width: 80, child: Text(_money(r['sell']), textAlign: TextAlign.right, style: const TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w700))),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
