import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';
import 'admin_home.dart';

class ReceiptQueue extends StatefulWidget {
  const ReceiptQueue({super.key});
  @override
  State<ReceiptQueue> createState() => _ReceiptQueueState();
}

class _ReceiptQueueState extends State<ReceiptQueue> {
  String _status = 'pending';

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        FilterRow(options: const {'pending': 'Pending', 'correction': 'Needs correction', 'verified': 'Verified', 'rejected': 'Rejected'}, value: _status, onChanged: (v) => setState(() => _status = v)),
        LiveList(
          collection: 'expenses',
          where: {'status': _status},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No receipt in this list.', icon: Icons.receipt_long_outlined);
            return Column(
              children: [for (final e in rows) ExpenseTile(e, showCampaign: true, onTap: () => openPage<void>(context, ReceiptReview(expenseId: e.s('expenseId'))))],
            );
          },
        ),
      ],
    );
  }
}

/// Receipt image beside the entered values, the values read by AI, and the alerts.
class ReceiptReview extends StatelessWidget {
  const ReceiptReview({super.key, required this.expenseId});
  final String expenseId;

  Future<void> _decide(BuildContext context, String decision, String title, {bool reason = true}) async {
    final ok = await decide(context, 'reviewExpense', {'expenseId': expenseId, 'decision': decision}, title: title, needsReason: reason);
    if (ok && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt Verification')),
      body: LiveDoc(
        collection: 'expenses',
        id: expenseId,
        builder: (context, e) {
          if (e == null) return const EmptyState('This expense was not found.');
          return PageBody(
            maxWidth: 1100,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final image = StoredImage(e.s('receiptFileId'), height: 480);
                  final details = _details(context, e);
                  if (box.maxWidth < 800) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [image, const SizedBox(height: 16), details]);
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: image), const SizedBox(width: 20), Expanded(child: details)]);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _details(BuildContext context, Rec e) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [Expanded(child: Text(money(e.n('amount')), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))), StatusChip(e.s('status'))]),
        Text('${e.s('orgName')}, ${e.s('campaignTitle')}', style: mutedStyle),
        const SizedBox(height: 12),
        LiveDoc(
          collection: 'receipts',
          id: e.s('receiptId'),
          builder: (context, r) => _compare(e, (r ?? <String, dynamic>{}).row('ocr')),
        ),
        AppCard(
          child: Column(
            children: [
              InfoRow('Category', e.s('category')),
              InfoRow('Description', e.s('description')),
              InfoRow('Submitted', dateTimeText(e.n('updatedAt'))),
              if (e.s('reason').isNotEmpty) InfoRow('Reason', e.s('reason')),
            ],
          ),
        ),
        LiveList(
          collection: 'ai_alerts',
          where: {'expenseId': expenseId, 'status': 'open'},
          builder: (context, rows) {
            if (rows.isEmpty) return const Notice('No AI alert. Please still check the receipt yourself.', icon: Icons.check_circle_outline);
            return Column(children: [for (final a in rows) AlertCard(a)]);
          },
        ),
        if (e.s('status') == 'pending') ...[
          FilledButton(onPressed: () => _decide(context, 'approve', 'Approve receipt', reason: false), child: const Text('Approve')),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => _decide(context, 'correction', 'Request correction'), child: const Text('Request Correction')),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => _decide(context, 'reject', 'Reject receipt'), child: const Text('Reject')),
        ],
      ],
    );
  }

  Widget _compare(Rec e, Rec ocr) {
    final total = ocr.n('total');
    final differs = total > 0 && total != e.n('amount');
    TableRow line(String label, String entered, String read, {bool bad = false, bool head = false}) {
      final style = TextStyle(fontWeight: head || bad ? FontWeight.w600 : FontWeight.w400, color: bad ? AppColors.red : AppColors.text);
      return TableRow(
        decoration: BoxDecoration(color: bad ? AppColors.redSoft : (head ? AppColors.soft : Colors.white)),
        children: [
          for (final t in [label, entered, read]) Padding(padding: const EdgeInsets.all(9), child: Text(t.isEmpty ? '-' : t, style: style)),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Table(
        border: TableBorder.all(color: AppColors.line),
        children: [
          line('Field', 'Entered', 'Read by AI', head: true),
          line('Amount', money(e.n('amount')), total == 0 ? '' : money(total), bad: differs),
          line('Vendor', e.s('vendor'), ocr.s('vendor')),
          line('Date', dateText(e.n('date')), ocr.s('date')),
          line('Invoice no.', e.s('invoiceNo'), ocr.s('invoiceNo')),
        ],
      ),
    );
  }
}

const Map<String, String> alertTitles = {
  'duplicate': 'Possible duplicate receipt',
  'mismatch': 'Amount does not match the receipt',
  'over_balance': 'Expense above available balance',
  'unusual': 'Unusual expense',
  'pattern': 'Suspicious pattern',
  'repeated_rejections': 'Repeated rejected receipts',
};

class AlertCard extends StatelessWidget {
  const AlertCard(this.alert, {super.key, this.onResolve});
  final Rec alert;
  final VoidCallback? onResolve;

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final open = a.s('status') == 'open';
    return AppCard(
      color: open ? AppColors.amberSoft : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_outlined, color: AppColors.amber),
              const SizedBox(width: 8),
              Expanded(child: Text(alertTitles[a.s('type')] ?? a.s('type'), style: boldStyle)),
              Text('+${a.n('points')}', style: boldStyle),
            ],
          ),
          const SizedBox(height: 6),
          Text(a.s('details')),
          Text('${a.s('orgName')}, ${a.s('campaignTitle')}, ${dateText(a.n('createdAt'))}', style: mutedStyle),
          if (!open) Text('Resolved: ${a.s('resolution')}', style: boldStyle),
          if (onResolve != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (a.s('expenseId').isNotEmpty) FilledButton(onPressed: () => openPage<void>(context, ReceiptReview(expenseId: a.s('expenseId'))), child: const Text('Open receipt')),
                  OutlinedButton(onPressed: onResolve, child: const Text('Resolve')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
