import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'bill_parse.dart';
import 'receipt.dart';

/// What the scan hands back to Add a bill: an exact split that adds up to the bill total.
class ScanResult {
  const ScanResult({required this.total, required this.shares, required this.photoPath, required this.bill, this.merchant});
  final int total;
  final Map<int, int> shares;
  final String photoPath;
  final ScannedBill bill;
  final String? merchant;

  /// The items that were counted, for a note: "Buff Momo 360, Coke 180".
  String get itemsNote => bill.items.where((i) => i.people.isNotEmpty).map((i) => '${i.name} ${rupeesInput(i.amount)}').join(', ');
}

/// Scan a bill: the photo is read on this phone (ML Kit, offline, nothing uploaded for reading), then people
/// check the items and tap who had what. Service charge, VAT and discounts are shared in proportion.
/// [personal] (My Money): no faces, just untick what wasn't yours; the result is what you spent.
class BillScanScreen extends StatefulWidget {
  const BillScanScreen({super.key, this.members = const [], required this.camera, this.personal = false});
  final List members;
  final bool camera;
  final bool personal;

  @override
  State<BillScanScreen> createState() => _BillScanScreenState();
}

class _BillScanScreenState extends State<BillScanScreen> {
  String? photo;
  ScannedBill? bill;
  bool reading = false;
  String? error;

  int get me => sessionOf(context).myId;
  List<int> get order => widget.personal ? [me] : widget.members.map<int>((m) => m['user']['id'] as int).toList();
  Map user(int id) => widget.members.firstWhere((m) => m['user']['id'] == id)['user'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _take(widget.camera));
  }

  Future<void> _take(bool camera) async {
    final path = await pickAndCropImage(context, camera: camera, title: 'Crop to the bill');
    if (!mounted) return;
    if (path == null) {
      if (photo == null) Navigator.pop(context);
      return;
    }
    setState(() {
      photo = path;
      reading = true;
      error = null;
    });
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = await recognizer.processImage(InputImage.fromFilePath(path));
      final lines = [
        for (final b in text.blocks)
          for (final l in b.lines)
            OcrLine(l.text, l.boundingBox.left, l.boundingBox.top, l.boundingBox.right, l.boundingBox.bottom, slope: _slope(l.cornerPoints)),
      ];
      final b = parseBill(lines);
      if (widget.personal) {
        for (final i in b.items) {
          i.people.add(me);
        }
      }
      setState(() => bill = b);
      if (b.items.isEmpty) error = "We couldn't find items on this photo. Retake it flat and in good light, or add the items yourself.";
    } catch (_) {
      setState(() {
        bill = ScannedBill();
        error = "Couldn't read this photo. Retake it, or add the items yourself.";
      });
    } finally {
      await recognizer.close();
      if (mounted) setState(() => reading = false);
    }
  }

  /// Corner points run top-left, top-right, bottom-right, bottom-left.
  static double _slope(List<Point<int>> p) => p.length < 2 || p[1].x == p[0].x ? 0 : (p[1].y - p[0].y) / (p[1].x - p[0].x);

  bool get allAssigned => widget.personal
      ? bill!.items.any((i) => i.people.isNotEmpty) || (bill!.items.isEmpty && bill!.grandTotal > 0)
      : bill!.items.isNotEmpty && bill!.items.every((i) => i.people.isNotEmpty);

  Map<int, int> get shares {
    if (!allAssigned) return {};
    if (widget.personal) return {me: bill!.items.isEmpty ? bill!.grandTotal : personalShare(bill!)};
    return splitScanned(bill!.items, bill!.grandTotal, order);
  }

  Future<void> _editItem([ScanItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final amount = TextEditingController(text: item == null ? '' : rupeesInput(item.amount));
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(item == null ? 'Add an item' : 'Edit item'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: item == null, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Item')),
          const Gap(8),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount (qty × rate)', prefixText: 'NPR '),
          ),
        ]),
        actions: [
          if (item != null) TextButton(onPressed: () => Navigator.pop(c, 'delete'), child: const Text('Delete', style: TextStyle(color: C.errInk))),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('Save')),
        ],
      ),
    );
    if (r == 'delete') setState(() => bill!.items.remove(item));
    final p = parsePaisa(amount.text);
    if (r == 'save' && name.text.trim().isNotEmpty && p != null && p > 0) {
      setState(() {
        if (item == null) {
          bill!.items.add(ScanItem(name.text.trim(), p, people: widget.personal ? {me} : null));
        } else {
          item
            ..name = name.text.trim()
            ..amount = p;
        }
      });
    }
  }

  Future<void> _editCharge(String label, int value, void Function(int) set) async {
    final c = TextEditingController(text: value == 0 ? '' : rupeesInput(value));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: 'NPR ', hintText: '0'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) setState(() => set(c.text.trim().isEmpty ? 0 : parsePaisa(c.text) ?? value));
  }

  void _useResult() {
    final b = bill!;
    Navigator.pop(context, ScanResult(total: b.grandTotal, shares: shares, photoPath: photo!, bill: b, merchant: b.merchant));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan the bill'),
        actions: [if (photo != null && !reading) IconButton(tooltip: 'Retake photo', icon: const Icon(Icons.photo_camera_outlined), onPressed: () => _take(true))],
      ),
      body: photo == null || reading || bill == null
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const Gap(16),
                Text(photo == null ? (widget.camera ? 'Opening the camera…' : 'Opening your photos…') : 'Reading the bill…', style: T.cap),
              ]),
            )
          : _review(),
      bottomNavigationBar: bill == null || reading
          ? null
          : Footer(children: [
              if (widget.personal)
                Btn(allAssigned ? 'Use ${npr(shares[me])}' : 'Tick what was yours', onPressed: allAssigned && (shares[me] ?? 0) > 0 ? _useResult : null)
              else
                Btn(allAssigned ? 'Use this split' : 'Tap who had each item', onPressed: allAssigned && bill!.grandTotal > 0 ? _useResult : null),
            ]),
    );
  }

  Widget _review() {
    final b = bill!;
    final s = shares;
    final unassigned = b.items.where((i) => i.people.isEmpty).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        GestureDetector(
          onTap: () => showDialog(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.file(File(photo!))))),
          child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(photo!), width: 56, height: 72, fit: BoxFit.cover)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.merchant ?? 'Your bill', style: T.t2, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${b.items.length} item${b.items.length == 1 ? '' : 's'} · ${npr(b.grandTotal)}', style: T.cap),
            Text(widget.personal ? 'Check the items. Untick anything that wasn\'t yours.' : 'Check the items, then tap who had each one.', style: T.cap),
          ]),
        ),
      ]),
      const Gap(12),
      if (error != null) ...[Note(tone: Tone.wait, icon: Icons.info_outline, text: error), const Gap(12)],
      for (final item in b.items) ...[_itemCard(item), const Gap(8)],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => _editItem(), icon: const Icon(Icons.add), label: const Text('Add an item')),
      ),
      const Gap(4),
      AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), children: [
        _chargeRow('Items', b.itemsTotal),
        _chargeRow('Service charge', b.serviceCharge, onTap: () => _editCharge('Service charge', b.serviceCharge, (v) => b.serviceCharge = v)),
        _chargeRow(b.chargesIncluded ? 'VAT (already in the prices)' : 'VAT', b.vat, onTap: () => _editCharge('VAT', b.vat, (v) => b.vat = v)),
        if (b.discount != 0 || b.roundOff != 0) _chargeRow('Discount', -b.discount, onTap: () => _editCharge('Discount', b.discount, (v) => b.discount = v)),
        if (b.roundOff != 0) _chargeRow('Rounding', b.roundOff),
        const Divider(),
        _chargeRow('Bill total', b.grandTotal, bold: true, onTap: () => _editCharge('Bill total (as printed)', b.grandTotal, (v) => b.total = v)),
      ]),
      if (b.items.isNotEmpty && b.mismatch != 0) ...[
        const Gap(8),
        Note(
          tone: Tone.err,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              b.mismatch > 0
                  ? 'The items and charges are ${npr(b.mismatch)} less than the bill total. An item may be missing or misread.'
                  : 'The items and charges are ${npr(-b.mismatch)} more than the bill total. An item may be misread.',
              style: T.cap.copyWith(color: C.errNote),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => setState(() => b.total = b.itemsTotal + b.extras),
              child: Text('Use ${npr(b.itemsTotal + b.extras)} as the total'),
            ),
          ]),
        ),
      ],
      const Gap(16),
      if (widget.personal) ...[
        if (s.isNotEmpty)
          AppCard(children: [
            Row(children: [
              Expanded(child: Text('You spent', style: T.body.copyWith(fontWeight: FontWeight.w700))),
              Text(npr(s[me]), style: T.amt.copyWith(fontSize: 18)),
            ]),
            if (b.items.any((i) => i.people.isEmpty)) Text('Only the ticked items, with their part of VAT and service charge.', style: T.cap),
          ]),
      ] else if (unassigned > 0)
        Note(tone: Tone.wait, text: '$unassigned item${unassigned == 1 ? '' : 's'} still need${unassigned == 1 ? 's' : ''} someone. Tap the faces under it.')
      else if (s.isNotEmpty) ...[
        Text('Who pays what', style: T.section),
        const Gap(8),
        AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), children: [
          for (final id in order.where(s.containsKey))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Avatar.of(user(id), size: 30),
                const SizedBox(width: 10),
                Expanded(child: Text(id == me ? 'You' : user(id)['name'], style: T.body)),
                Text(npr(s[id]), style: T.amt),
              ]),
            ),
        ]),
        const Gap(6),
        Text('Service charge, VAT and discounts are shared by what each person had.', style: T.cap),
      ],
      const Gap(24),
    ]);
  }

  Widget _chargeRow(String label, int paisa, {bool bold = false, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Text(label, style: bold ? T.body.copyWith(fontWeight: FontWeight.w700) : T.body)),
            Text(npr(paisa), style: bold ? T.amt.copyWith(fontSize: 16) : T.amt),
            if (onTap != null) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.edit_outlined, size: 16, color: C.text2)),
          ]),
        ),
      );

  Widget _itemCard(ScanItem item) {
    if (widget.personal) {
      final mine = item.people.isNotEmpty;
      return AppCard(gap: 0, padding: const EdgeInsets.fromLTRB(4, 4, 14, 4), accent: mine ? C.accent : C.border, children: [
        Row(children: [
          Checkbox(value: mine, onChanged: (v) => setState(() => v == true ? item.people.add(me) : item.people.clear())),
          Expanded(
            child: InkWell(
              onTap: () => _editItem(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text('${item.qty > 1 ? '${item.qty} × ' : ''}${item.name}',
                    style: T.body.copyWith(fontWeight: FontWeight.w600, color: mine ? C.text : C.text2), maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
          Text(npr(item.amount), style: T.amt.copyWith(color: mine ? C.text : C.text2)),
          IconButton(tooltip: 'Edit item', icon: const Icon(Icons.edit_outlined, size: 16, color: C.text2), onPressed: () => _editItem(item)),
        ]),
      ]);
    }
    final everyone = order.every(item.people.contains);
    return AppCard(gap: 8, padding: const EdgeInsets.fromLTRB(14, 10, 14, 12), accent: item.people.isEmpty ? C.wait : C.accent, children: [
      InkWell(
        onTap: () => _editItem(item),
        child: Row(children: [
          Expanded(
            child: Text('${item.qty > 1 ? '${item.qty} × ' : ''}${item.name}', style: T.body.copyWith(fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          Text(npr(item.amount), style: T.amt),
          const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.edit_outlined, size: 16, color: C.text2)),
        ]),
      ),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final id in order)
          Tooltip(
            message: id == me ? 'You' : user(id)['name'],
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() => item.people.contains(id) ? item.people.remove(id) : item.people.add(id)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: item.people.contains(id) ? C.accent : Colors.transparent, width: 2)),
                child: Opacity(opacity: item.people.contains(id) ? 1 : 0.35, child: Avatar.of(user(id), size: 32)),
              ),
            ),
          ),
        ActionChip(
          label: Text(everyone ? 'Clear' : 'Everyone'),
          onPressed: () => setState(() => everyone ? item.people.clear() : item.people.addAll(order)),
        ),
      ]),
      if (item.people.length > 1) Text('Shared by ${item.people.length}: ${npr(item.amount ~/ item.people.length)} each', style: T.cap),
    ]);
  }
}
