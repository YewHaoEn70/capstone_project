import 'package:capstone_project/domain/parser/receipt_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('water bill records current charges and keeps past debt in the bill details', () {
    final doc = ReceiptParser().parse('''
Air Selangor  INVOIS
BIL AIR
4 Cagaran  :RM 40.00
Tarikh  05/02/2021
7611XXX000  57.85
7Baki Terdahulu  RM 38.40
8 Bayaran Sehingga Kini  RM 0.00
10Bil Semasa (Bayar Sebelum 08O3/2021)  RM 19.45
11 Jumlah Perlu Dibayar  RM 57.85
Caj bagi 2.00 m3 pada RM2.00 per m3  4.00
Baki Belum Dijelaskan  38.40
Jumlah Perlu Dibayar  57.85''');
    expect(doc.vendor, 'Air Selangor');
    expect(doc.account, 'Utilities Expense');
    expect(doc.date, DateTime(2021, 2, 5));
    expect(doc.isBill, isTrue);
    expect(doc.splitByItem, isFalse);
    expect(doc.items.single.name, 'Bil Air');
    expect(doc.total, 1945);
    expect(doc.amountDue, 5785);
    expect(doc.details['Baki Terdahulu'], 'RM 38.40');
  });
}
