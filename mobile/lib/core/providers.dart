import 'package:flutter/material.dart';

import 'theme.dart';

/// Known Nepali wallets and payment networks. Their own app icons are bundled so friends recognise
/// where they're paying at a glance; anything else (a bank, a custom label) gets a coloured badge.
class PayProvider {
  const PayProvider(this.label, this.color, {this.asset, this.icon = Icons.account_balance_rounded});
  final String label;
  final Color color;
  final String? asset;
  final IconData icon;

  static const esewa = PayProvider('eSewa', Color(0xFF60BB46), asset: 'assets/providers/esewa.png');
  static const khalti = PayProvider('Khalti', Color(0xFFDB2128), asset: 'assets/providers/khalti.png');
  static const imePay = PayProvider('IME Pay', Color(0xFFE21B23), asset: 'assets/providers/imepay.png');
  static const fonepay = PayProvider('Fonepay (bank)', Color(0xFFD7141A), asset: 'assets/providers/fonepay.png');
  static const bank = PayProvider('Bank account', C.groups);

  /// Choices offered when adding details, in this order.
  static const choices = [esewa, khalti, imePay, fonepay, bank];

  /// Matches a free-text provider label ("esewa", "Khalti wallet", "NIC Asia (Fonepay)").
  static PayProvider of(String? label) {
    final l = (label ?? '').toLowerCase().replaceAll(' ', '');
    if (l.contains('esewa')) return esewa;
    if (l.contains('khalti')) return khalti;
    if (l.contains('imepay') || l == 'ime') return imePay;
    if (l.contains('fonepay')) return fonepay;
    return PayProvider(label ?? 'Bank', C.person(label), icon: l.contains('bank') || l.isEmpty ? Icons.account_balance_rounded : Icons.account_balance_wallet_rounded);
  }
}

/// Square provider logo with rounded corners.
class ProviderLogo extends StatelessWidget {
  const ProviderLogo(this.label, {super.key, this.size = 40});
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = PayProvider.of(label);
    final radius = BorderRadius.circular(size * 0.28);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: p.asset == null ? p.color : Colors.white,
          borderRadius: radius,
          border: p.asset == null ? null : Border.all(color: C.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: p.asset != null
            ? Image.asset(p.asset!, fit: BoxFit.cover)
            : Icon(p.icon, color: Colors.white, size: size * 0.55),
      ),
    );
  }
}
