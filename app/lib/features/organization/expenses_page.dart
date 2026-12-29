import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/widgets.dart';
import '../../services/ocr.dart';
import '../../services/receipt_parser.dart';
import '../donor/campaign_screens.dart';

class OrgExpensesPage extends StatefulWidget {
  const OrgExpensesPage({super.key, required this.orgId});
  final String orgId;
  @override
  State<OrgExpensesPage> createState() => _OrgExpensesPageState();
}

class _OrgExpensesPageState extends State<OrgExpensesPage> {
  String _status = '';
  String _campaign = '';
  String _category = '';
  String _month = '';

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: () => openPage<void>(context, ExpenseForm(orgId: widget.orgId)), icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Add Expense')),
        ),
        const SizedBox(height: 14),
        FilterRow(options: const {'': 'All', 'pending': 'Pending', 'verified': 'Verified', 'correction': 'Needs correction', 'rejected': 'Rejected'}, value: _status, onChanged: (v) => setState(() => _status = v)),
        LiveList(
          collection: 'expenses',
          where: {'orgId': widget.orgId},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No expense yet. Press Add Expense and upload a receipt.', icon: Icons.receipt_long_outlined);
            final shown = rows.where((e) {
              return (_status.isEmpty || e.s('status') == _status) && (_campaign.isEmpty || e.s('campaignId') == _campaign) && (_category.isEmpty || e.s('category') == _category) && (_month.isEmpty || monthKey(e.n('date')) == _month);
            }).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChoiceInput(label: 'Campaign', value: _campaign, options: {'': 'All campaigns', for (final e in rows) e.s('campaignId'): e.s('campaignTitle')}, onChanged: (v) => setState(() => _campaign = v)),
                ChoiceInput(label: 'Category', value: _category, options: {'': 'All categories', ...categoryOptions}, onChanged: (v) => setState(() => _category = v)),
                ChoiceInput(label: 'Month', value: _month, options: {'': 'All months', for (final e in rows) monthKey(e.n('date')): monthName(monthKey(e.n('date')))}, onChanged: (v) => setState(() => _month = v)),
                if (shown.isEmpty) const EmptyState('No expense matches these filters.'),
                for (final e in shown) ExpenseTile(e, showCampaign: true, onTap: () => openPage<void>(context, OrgExpenseDetails(expenseId: e.s('expenseId')))),
              ],
            );
          },
        ),
      ],
    );
  }
}

class OrgExpenseDetails extends StatelessWidget {
  const OrgExpenseDetails({super.key, required this.expenseId});
  final String expenseId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expense')),
      body: LiveDoc(
        collection: 'expenses',
        id: expenseId,
        builder: (context, e) {
          if (e == null) return const EmptyState('This expense was not found.');
          final canFix = e.s('status') == 'rejected' || e.s('status') == 'correction';
          return PageBody(
            children: [
              if (e.s('reason').isNotEmpty) Notice('Admin: ${e.s('reason')}', isError: canFix),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusChip(e.s('status')),
                    const SizedBox(height: 6),
                    InfoRow('Amount', money(e.n('amount'))),
                    InfoRow('Campaign', e.s('campaignTitle')),
                    InfoRow('Category', e.s('category')),
                    InfoRow('Vendor', e.s('vendor')),
                    InfoRow('Invoice number', e.s('invoiceNo').isEmpty ? '-' : e.s('invoiceNo')),
                    InfoRow('Date', dateText(e.n('date'))),
                    InfoRow('Description', e.s('description')),
                  ],
                ),
              ),
              if (canFix) ...[
                FilledButton(onPressed: () => openPage<void>(context, ExpenseForm(orgId: e.s('orgId'), old: e)), child: const Text('Correct and submit again')),
                const SizedBox(height: 12),
              ],
              const SectionTitle('Receipt'),
              StoredImage(e.s('receiptFileId'), height: 420),
            ],
          );
        },
      ),
    );
  }
}

/// Take a photo of the receipt, let AI fill the form, check it, submit.
class ExpenseForm extends StatefulWidget {
  const ExpenseForm({super.key, required this.orgId, this.old});
  final String orgId;
  final Rec? old;
  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount = TextEditingController(text: widget.old == null ? '' : '${widget.old!.n('amount')}');
  late final TextEditingController _vendor = TextEditingController(text: widget.old?.s('vendor') ?? '');
  late final TextEditingController _invoice = TextEditingController(text: widget.old?.s('invoiceNo') ?? '');
  late final TextEditingController _description = TextEditingController(text: widget.old?.s('description') ?? '');
  late String _campaign = widget.old?.s('campaignId') ?? '';
  late String _category = widget.old?.s('category') ?? '';
  late DateTime _date = widget.old == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(widget.old!.n('date'));
  PickedImage? _receipt;
  ReceiptData _read = const ReceiptData();
  String _readStatus = '';

  @override
  void dispose() {
    for (final c in [_amount, _vendor, _invoice, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _picked(PickedImage image) async {
    setState(() {
      _receipt = image;
      _read = const ReceiptData();
      _readStatus = ocrAvailable ? 'Reading the receipt...' : 'Automatic reading works in the Android app. Please type the details.';
    });
    if (!ocrAvailable) return;
    var text = '';
    try {
      text = await readReceiptText(image.file.path);
    } catch (_) {
      text = '';
    }
    if (!mounted || _receipt != image) return;
    final data = parseReceipt(text);
    setState(() {
      _read = data;
      _readStatus = data.isEmpty ? 'The receipt could not be read. Please type the details.' : 'Details read by AI. Please check every value.';
      if (data.vendor.isNotEmpty) _vendor.text = data.vendor;
      if (data.total > 0) _amount.text = '${data.total}';
      if (data.invoiceNo.isNotEmpty) _invoice.text = data.invoiceNo;
      if (data.date != null && !data.date!.isAfter(DateTime.now())) _date = data.date!;
    });
    if (text.trim().isNotEmpty) await _suggest(text);
  }

  /// Suggests a category. It is only a suggestion, so a failure is ignored.
  Future<void> _suggest(String text) async {
    if (text.trim().isEmpty) return;
    try {
      final r = await store.call('suggestCategory', {'text': text.length > 3000 ? text.substring(0, 3000) : text});
      final found = r.s('category');
      if (mounted && categories.contains(found) && found != 'Other') setState(() => _category = found);
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (_receipt == null) {
      showMessage(context, 'Add a photo of the receipt.', isError: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (_campaign.isEmpty || _category.isEmpty) {
      showMessage(context, 'Choose a campaign and a category.', isError: true);
      return;
    }
    final ok = await runAction(
      context,
      () => store.call('submitExpense', {
        if (widget.old != null) 'expenseId': widget.old!.s('expenseId'),
        'campaignId': _campaign,
        'category': _category,
        'amount': amountOf(_amount),
        'date': _date.millisecondsSinceEpoch,
        'vendor': _vendor.text.trim(),
        'invoiceNo': _invoice.text.trim(),
        'description': _description.text.trim(),
        'receipt': _receipt!.toData(),
        'ocr': <String, dynamic>{
          'vendor': _read.vendor.length > 100 ? _read.vendor.substring(0, 100) : _read.vendor,
          'total': _read.total,
          'invoiceNo': _read.invoiceNo.length > 60 ? _read.invoiceNo.substring(0, 60) : _read.invoiceNo,
          'date': _read.date == null ? '' : dateText(_read.date!.millisecondsSinceEpoch),
        },
      }),
      success: 'Expense submitted. It is now pending verification.',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.old == null ? 'Add Expense' : 'Correct Expense')),
      body: PageBody(
        maxWidth: 600,
        children: [
          ImageInput(label: 'Receipt photo', help: 'Use good light and show the whole receipt.', image: _receipt, onPicked: _picked),
          if (_readStatus.isNotEmpty) Notice(_readStatus, icon: Icons.auto_awesome),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.old == null)
                  LiveList(
                    collection: 'campaigns',
                    where: {'orgId': widget.orgId},
                    builder: (context, rows) {
                      final usable = rows.where((c) => ['active', 'closed', 'completed'].contains(c.s('status'))).toList();
                      if (usable.isEmpty) return const Notice('You need an approved campaign before you can add an expense.');
                      return ChoiceInput(
                        label: 'Campaign',
                        value: _campaign,
                        options: {for (final c in usable) c.s('campaignId'): '${c.s('title')} (${money(c.available)} available)'},
                        onChanged: (v) => setState(() => _campaign = v),
                      );
                    },
                  ),
                TextInput('Amount in rupees', _amount, keyboard: TextInputType.number, check: checkAmount),
                TextInput('Vendor or store name', _vendor),
                TextInput('Invoice number', _invoice, optional: true),
                DateInput(label: 'Expense date', value: _date, last: DateTime.now(), onChanged: (v) => setState(() => _date = v)),
                TextInput('Description', _description, hint: 'Grocery packages for families'),
                ChoiceInput(label: 'Category', value: _category, options: categoryOptions, onChanged: (v) => setState(() => _category = v)),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(onPressed: () => _suggest('${_vendor.text} ${_description.text}'), icon: const Icon(Icons.auto_awesome), label: const Text('Suggest category')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          BusyButton(label: 'Submit Expense', onPressed: _submit),
        ],
      ),
    );
  }
}
