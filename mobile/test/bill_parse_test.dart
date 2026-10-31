import 'package:flutter_test/flutter_test.dart';
import 'package:group_expenses/features/expenses/bill_parse.dart';

void main() {
  test('typical Kathmandu restaurant bill', () {
    final b = parseRows([
      'HIMALAYAN JAVA RESTRO',
      'Thamel-26, Kathmandu',
      'Ph: 01-4412345',
      'PAN No: 601234567',
      'Bill No: 1045  Date: 2083/07/12',
      'Table: 5  Pax: 3',
      'S.N  Particulars  Qty  Rate  Amount',
      '1  Buff Momo  2  180  360.00',
      '2  Chicken Chowmein  1  220  220.00',
      '3  Coke 500ml  2  90  180.00',
      '4  Masala Tea  3  60  180.00',
      'Sub Total  940.00',
      'Service Charge 10%  94.00',
      'VAT 13%  134.42',
      'Grand Total  1,168.42',
      'Cash  1,200.00',
      'Change  31.58',
      'Thank you! Visit again',
    ]);
    expect(b.merchant, 'HIMALAYAN JAVA RESTRO');
    expect(b.items.map((i) => i.name), ['Buff Momo', 'Chicken Chowmein', 'Coke 500ml', 'Masala Tea']);
    expect(b.items.map((i) => i.amount), [36000, 22000, 18000, 18000]);
    expect(b.items.map((i) => i.qty), [2, 1, 2, 3]);
    expect(b.subtotal, 94000);
    expect(b.serviceCharge, 9400);
    expect(b.vat, 13442);
    expect(b.total, 116842);
    expect(b.mismatch, 0);
  });

  test('supermarket bill: "1)." numbering, names on two lines, HS codes', () {
    final b = parseRows([
      'BIG MART',
      '** MEGA MART PVT. LTD. **',
      'Taulung, Kathmandu, PH: 9802373090',
      'www.bigmart.com.np',
      'VAT NO. : 303408110',
      '** Abbreviated Tax Invoice **',
      'Bill Date :  29/Oct/2026',
      'Bill No: 585/CM/00002506/Oct/26',
      'Customer: Mr. Bikash shah',
      'CRM No.: BM_KD_10512',
      'PANNO.:',
      'Particulars  Qty  Rate  Amount',
      '1). DORITOS SWEET  1.00 100.00  100.00',
      'CHILLI 758,', // the camera reads 75G as 758
      'HSCODE:19.05',
      '2). SAMYANG HOT  1.00 245.00  245.00',
      'CHICKEN CHEES,',
      'HSCODE:19.02',
      '3). WAI WAI QUICK  5.00  20.00  100.00',
      'MASALA CURR,',
      'HSCODE:',
      'Gross Total:  7.00  445.00',
      'GrossAmt  :  445.00',
      'Grand Total :  445.00',
      'Rs. Four Hundred Forty-Five Only',
      'Fone Pay  445.00',
      'Customer Paid:  445.00Refund:  0.00',
      'E.& O.E  TIME: 7:40 pm  Kal Bohora',
      'CONDITIONS APPLY',
      '1. Return/Exchange within 7 days with',
      'Receipt except Saturday.',
      'No of Print: 1',
    ]);
    expect(b.merchant, 'BIG MART');
    expect(b.items.map((i) => i.name), ['DORITOS SWEET CHILLI 758', 'SAMYANG HOT CHICKEN CHEES', 'WAI WAI QUICK MASALA CURR']);
    expect(b.items.map((i) => i.amount), [10000, 24500, 10000]);
    expect(b.items.map((i) => i.qty), [1, 1, 5]);
    expect(b.total, 44500);
    expect(b.mismatch, 0);
  });

  test('Bhatbhateni-style bill: taxable and non-taxable, discount, total qty, tender', () {
    final b = parseRows([
      'BHAT-BHATENI SUPER MARKET',
      'Maharajgunj, Kathmandu  Tel: 01-4721234',
      'VAT No: 300045678',
      'TAX INVOICE',
      'Invoice No: BB-1-2083-45678  Date: 2083/07/12 18:22',
      'S.N  Item Description  Qty  Rate  Amount',
      '1  Rice Jeera Masino 5kg  1  950.00  950.00',
      '2  Sunflower Oil 1L  2  285.00  570.00',
      '3  Tomato  0.500  120.00  60.00',
      'Total Qty: 3.500',
      'Gross Amount  1,580.00',
      'Discount  80.00',
      'Non Taxable Amount  60.00',
      'Taxable Amount  1,327.43',
      'VAT 13%  172.57',
      'Net Amount  1,500.00',
      'Tender Cash  2,000.00',
      'Change  500.00',
    ]);
    expect(b.merchant, 'BHAT-BHATENI SUPER MARKET');
    expect(b.items.map((i) => i.amount), [95000, 57000, 6000]);
    expect(b.items[1].qty, 2);
    expect(b.subtotal, 158000);
    expect(b.discount, 8000);
    expect(b.total, 150000);
    expect(b.chargesIncluded, true); // VAT 172.57 is inside the prices
    expect(b.mismatch, 0);
    expect(guessCategory(b), 'SHOPPING');
  });

  test('pharmacy bill: batch, expiry dates and MRP columns', () {
    final b = parseRows([
      'Sagarmatha Pharmacy',
      'Baneshwor, Kathmandu  PAN: 609876543',
      'Particulars  Batch  Exp  Qty  Rate  Amount',
      'Paracetamol 500mg  B2341  12/27  10  2.50  25.00',
      'Cetirizine 10mg  CT88  03/26  10  4.00  40.00',
      'Total  65.00',
    ]);
    expect(b.items.map((i) => i.amount), [2500, 4000]);
    expect(b.items.map((i) => i.qty), [10, 10]);
    expect(b.grandTotal, 6500);
    expect(guessCategory(b), 'HEALTH');
  });

  test('Nepali digits and NRs', () {
    final b = parseRows(['Khaja Ghar', 'Chowmein  ३  १५०  ४५०', 'Jeri  २  ५०  १००', 'Grand Total  NRs ५५०']);
    expect(b.items.map((i) => i.amount), [45000, 10000]);
    expect(b.items[0].qty, 3);
    expect(b.total, 55000);
  });

  test('restaurant with VAT already in the menu price', () {
    final b = parseRows(['Thakali Bhanchha Ghar', 'Particulars  Qty  Rate  Amount', 'Thakali Set Chicken  2  650  1300', 'Lassi  2  150  300', 'Total  1,600', 'Rupees Sixteen Hundred Only']);
    expect(b.items.length, 2);
    expect(b.vat, 0);
    expect(b.grandTotal, 160000);
    expect(b.mismatch, 0);
  });

  test('bill with discount, round off and plain Total', () {
    final b = parseRows([
      'Cafe Mitra',
      'Item  Qty  Amount',
      'Americano x1  250',
      'Croissant  2  400',
      'Total  650',
      'Discount  65',
      'VAT  76.05',
      'Round off  -0.05',
      'Net Amount  661',
    ]);
    expect(b.items.length, 2);
    expect(b.items[0].name, 'Americano');
    expect(b.subtotal, 65000);
    expect(b.discount, 6500);
    expect(b.roundOff, -5);
    expect(b.total, 66100);
    expect(b.mismatch, 0);
  });

  test('without a header, address numbers are not items when there is no price', () {
    final b = parseRows(['Momo Hut', 'Veg Momo  150', 'Jhol Momo  200', 'Total  350']);
    expect(b.merchant, 'Momo Hut');
    expect(b.items.map((i) => i.amount), [15000, 20000]);
    expect(b.grandTotal, 35000);
  });

  test('rows are rebuilt from columns read separately', () {
    final rows = rowsOf(const [
      OcrLine('Buff Momo', 10, 100, 120, 120),
      OcrLine('360', 300, 102, 340, 121),
      OcrLine('Coke', 10, 130, 60, 150),
      OcrLine('90', 300, 131, 330, 149),
    ]);
    expect(rows, ['Buff Momo  360', 'Coke  90']);
  });

  test('a tilted photo still pairs each label with its amount', () {
    // Bill turned 1.5°: the right column sits ~14 px higher than its label, about a line height.
    const k = -0.026;
    OcrLine at(String t, double x, double y, double w) => OcrLine(t, x, y + k * (x + w / 2), x + w, y + k * (x + w / 2) + 22, slope: k);
    final rows = rowsOf([
      at('Sub Total', 50, 900, 140), at('940.00', 700, 900, 90),
      at('Service Charge 10%', 50, 945, 300), at('94.00', 715, 945, 75),
      at('VAT 13%', 50, 990, 120), at('134.42', 700, 990, 90),
    ]);
    expect(rows, ['Sub Total  940.00', 'Service Charge 10%  94.00', 'VAT 13%  134.42']);
  });

  test('split: shared items, charges in proportion, adds up exactly', () {
    final items = [
      ScanItem('Buff Momo', 36000, people: {1, 2}),
      ScanItem('Chowmein', 22000, people: {3}),
      ScanItem('Coke', 18000, people: {1, 2, 3}),
    ];
    final s = splitScanned(items, 85987, [1, 2, 3]);
    expect(s.values.reduce((a, b) => a + b), 85987);
    // Items: 1 → 180+60, 2 → 180+60, 3 → 220+60.
    expect(s[1], s[2]);
    expect(s[3]! > s[1]!, true);
  });

  test('split with a discount bigger than the charges', () {
    final s = splitScanned([ScanItem('A', 10000, people: {1}), ScanItem('B', 20000, people: {2})], 27000, [1, 2]);
    expect(s, {1: 9000, 2: 18000});
  });

  test('My Money: only my items, with my part of the charges', () {
    final b = parseRows(['Cafe', 'Coffee  200', 'Cake  300', 'VAT  65', 'Grand Total  565']);
    for (final i in b.items) {
      i.people.add(1);
    }
    expect(personalShare(b), 56500);
    b.items[1].people.clear(); // the cake was a friend's
    expect(personalShare(b), 22600);
    expect(guessCategory(b), 'FOOD');
  });

  test('allocate keeps every paisa', () {
    expect(allocate(100, [1, 1, 1]), [34, 33, 33]);
    expect(allocate(-10, [1, 3]), [-3, -7]);
    expect(allocate(0, [5, 5]), [0, 0]);
  });

  test('a space read into the total: "2,988. 85"', () {
    final b = parseRows([
      'SAJILO MART',
      'Baneshwor, Kathmandu',
      'PAN No: 608112233',
      'Item  Qty  Rate  Amount',
      'Basmati Rice 5kg  1  875  875.00',
      'Sunflower Oil 1L  2  295  590.00',
      'Wai Wai Noodles  10  25  250.00',
      'Fresh Milk 1L  3  110  330.00',
      'Bath Soap  4  65  260.00',
      'Tea Leaves 500g  1  340  340.00',
      'Taxable Amount  2, 645.00',
      'VAT 13%  343. 85',
      'Grand Total  2,988. 85',
    ]);
    expect(b.items.length, 6);
    expect(b.subtotal, 264500);
    expect(b.vat, 34385);
    expect(b.total, 298885);
    expect(b.mismatch, 0);
  });
}
