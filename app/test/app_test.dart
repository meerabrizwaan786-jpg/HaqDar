import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transparent_welfare/backend/demo_logic.dart';
import 'package:transparent_welfare/core/format.dart';
import 'package:transparent_welfare/core/rows.dart';
import 'package:transparent_welfare/core/validators.dart';
import 'package:transparent_welfare/core/widgets.dart';
import 'package:transparent_welfare/features/organization/bank_page.dart';
import 'package:transparent_welfare/services/receipt_parser.dart';

void main() {
  test('money and balance', () {
    expect(money(100000), 'Rs. 100,000');
    expect(money(500), 'Rs. 500');
    final Rec c = {'collected': 65000, 'verifiedTotal': 25000, 'pendingTotal': 5000, 'target': 100000};
    expect(c.available, 35000);
    expect(c.stillNeeded, 35000);
    expect(percent(c.progress), '65%');
  });

  test('receipt text is read', () {
    final r = parseReceipt('ABC Store\nInvoice No: INV-1025\nDate: 15-12-2026\nSub Total 24,000\nTotal Items 12\nTotal: Rs. 25,000');
    expect(r.vendor, 'ABC Store');
    expect(r.invoiceNo, 'INV-1025');
    expect(r.date, DateTime(2026, 12, 15));
    expect(r.total, 25000);
  });

  test('payment slips without a total are read', () {
    expect(parseReceipt('Pay m\nPaid Successfully\n34,000\nRupees Four Thousand Only').total, 4000);
    expect(parseReceipt('Money Sent\nPKR 12,000\nFee Rs. 10').total, 12000);
    expect(parseReceipt('Flour Rs. 100\nRice Rs. 200\nTea Rs. 300').total, 0);
  });

  test('assistant answers from records', () {
    final Rec c = {'campaignId': 'c', 'title': 'Food for Families', 'collected': 65000, 'verifiedTotal': 25000, 'pendingTotal': 5000, 'target': 100000, 'endDate': 1};
    final r = answerQuestion(question: 'Kitna expense verify hua?', campaign: c, expenses: [], myDonations: []);
    expect(r.s('answer'), 'Food for Families mein Rs. 25,000 ka expense verify ho chuka hai. Rs. 5,000 abhi pending hai.');
  });

  test('IBAN typing mistakes are found', () {
    expect(checkIban('PK44 DEMO 0000 0000 0000 1234'), isNull);
    expect(checkIban('PK44DEMO0000000000001243'), isNotNull);
    expect(checkIban('1234'), isNotNull);
  });

  test('login and sign-up checks', () {
    for (final v in ['Sara Ali', "M. D'Souza", 'حق دار']) {
      expect(checkName(v), isNull);
    }
    for (final v in ['Al', 'Sara123', '@@@@']) {
      expect(checkName(v), isNotNull);
    }
    for (final v in ['sara@gmail.com', 'sara.ali+1@uni.edu.pk']) {
      expect(checkEmail(v), isNull);
    }
    for (final v in ['sara', 'sara@', 'sara@gmail', 'a b@gmail.com', 'sara..a@gmail.com', 'sara@gmial.com']) {
      expect(checkEmail(v), isNotNull);
    }
    expect(checkPassword('Demo@123'), isNull);
    expect(checkPassword('demo123'), 'Still needed: 8 characters, a capital letter');
    expect(checkPhone('0300 1234567'), isNull);
    expect(checkPhone('12345'), isNotNull);
  });

  test('risk levels', () {
    expect(riskOf([]).s('level'), 'Low');
    expect(riskOf([{'points': 30}, {'points': 20}]).s('level'), 'Medium');
    expect(riskOf([{'points': 40}, {'points': 40}, {'points': 40}]).n('score'), 100);
  });

  testWidgets('status label is readable', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: StatusChip('correction'))));
    expect(find.text('Needs correction'), findsOneWidget);
  });
}
