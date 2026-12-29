import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/format.dart';
import '../core/rows.dart';

/// The built-in PDF font supports basic Latin letters only.
String _safe(String s) => s.replaceAll(RegExp(r'[^\x20-\x7E]'), '?');

pw.Widget _line(String label, String value) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 7),
    decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.6))),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(flex: 2, child: pw.Text(_safe(label), style: const pw.TextStyle(color: PdfColors.grey700))),
        pw.Expanded(flex: 3, child: pw.Text(_safe(value), style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
      ],
    ),
  );
}

Future<Uint8List> _build(String title, List<pw.Widget> content) async {
  final logo = pw.MemoryImage((await rootBundle.load('assets/images/logo_full.png')).buffer.asUint8List());
  final doc = pw.Document(title: title);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (context) => [
        pw.Align(alignment: pw.Alignment.centerLeft, child: pw.Image(logo, height: 46)),
        pw.SizedBox(height: 14),
        pw.Text(_safe(title), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 18),
        ...content,
      ],
    ),
  );
  return doc.save();
}

Future<void> shareDonationReceipt(Rec donation, Rec payment) async {
  final demo = payment.yes('test');
  final bytes = await _build('Donation Receipt', [
    _line('Donor', payment.s('payerName')),
    _line('Donation ID', donation.s('donationId')),
    _line('Organization', donation.s('orgName')),
    _line('Campaign', donation.s('campaignTitle')),
    _line('Amount', money(donation.n('amount'))),
    _line('Date', dateTimeText(donation.n('createdAt'))),
    _line('Payment reference', payment.s('reference')),
    _line('Status', donation.s('paymentStatus') == 'successful' ? 'Successful' : donation.s('paymentStatus')),
    pw.SizedBox(height: 18),
    if (demo) pw.Text('Test payment for demonstration. No real money was transferred.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.red800)),
    pw.SizedBox(height: 6),
    pw.Text('Campaign donations are pooled. Spending is shown at campaign level in the app.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
  ]);
  await Printing.sharePdf(bytes: bytes, filename: 'receipt_${donation.s('donationId')}.pdf');
}

Future<void> shareReport(Rec report) async {
  final totals = report.row('totals');
  final byCategory = totals.row('byCategory');
  final bytes = await _build('Report: ${monthName(report.s('month'))}', [
    _line('Organization', report.s('orgName')),
    _line('Campaign', report.s('campaignTitle')),
    _line('Status', report.s('status') == 'published' ? 'Published' : 'Draft, not yet reviewed'),
    pw.SizedBox(height: 14),
    pw.Text(_safe(report.s('summary'))),
    pw.SizedBox(height: 14),
    _line('Donations received', money(totals.n('donations'))),
    _line('Expenses recorded', money(totals.n('expenses'))),
    _line('Verified expenses', money(totals.n('verified'))),
    _line('Pending expenses', money(totals.n('pending'))),
    if (byCategory.isNotEmpty) ...[
      pw.SizedBox(height: 18),
      pw.Text('Expenses by category', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      for (final k in byCategory.keys) _line(k, money(byCategory.n(k))),
    ],
  ]);
  await Printing.sharePdf(bytes: bytes, filename: 'report_${report.s('month')}.pdf');
}
