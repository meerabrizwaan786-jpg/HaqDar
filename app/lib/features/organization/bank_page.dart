import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/widgets.dart';

/// Checks a Pakistani IBAN, including its check digits, so typing mistakes are found early.
String? checkIban(String value) {
  final s = value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  if (!RegExp(r'^PK\d{2}[A-Z]{4}[A-Z0-9]{16}$').hasMatch(s)) return 'Enter a 24-character IBAN that starts with PK';
  var rest = 0;
  for (final c in (s.substring(4) + s.substring(0, 4)).split('')) {
    final n = int.parse(c, radix: 36);
    rest = (rest * (n > 9 ? 100 : 10) + n) % 97;
  }
  return rest == 1 ? null : 'This IBAN is not correct. Check every digit';
}

class BankPage extends StatefulWidget {
  const BankPage({super.key, required this.orgId});
  final String orgId;
  @override
  State<BankPage> createState() => _BankPageState();
}

class _BankPageState extends State<BankPage> {
  final _form = GlobalKey<FormState>();
  final _bank = TextEditingController();
  final _title = TextEditingController();
  final _iban = TextEditingController();

  @override
  void dispose() {
    _bank.dispose();
    _title.dispose();
    _iban.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final ok = await runAction(context, () => store.call('saveBankAccount', {'bankName': _bank.text.trim(), 'accountTitle': _title.text.trim(), 'iban': _iban.text.trim()}), success: 'Sent to the admin for verification.');
    if (!ok || !mounted) return;
    for (final c in [_bank, _title, _iban]) {
      c.clear();
    }
    _form.currentState!.reset();
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 600,
      children: [
        LiveDoc(
          collection: 'bank_accounts',
          id: widget.orgId,
          builder: (context, a) => a == null ? const Notice('Donors cannot send bank transfers yet, because no account is verified.') : AccountCard(a, title: 'Shown to donors', status: 'verified'),
        ),
        LiveDoc(
          collection: 'bank_requests',
          id: widget.orgId,
          builder: (context, r) {
            if (r == null || r.s('status') == 'approved') return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AccountCard(r, title: 'New account', status: r.s('status')),
                if (r.s('reason').isNotEmpty) Notice('Admin: ${r.s('reason')}', isError: true),
              ],
            );
          },
        ),
        const SectionTitle('Add or change account'),
        const Text('Use the official account of the organization, not a personal account. The admin checks every change.', style: mutedStyle),
        const SizedBox(height: 14),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [TextInput('Bank name', _bank), TextInput('Account title', _title), TextInput('IBAN', _iban, hint: 'PK...', check: checkIban)],
          ),
        ),
        BusyButton(label: 'Send for Verification', onPressed: _save),
      ],
    );
  }
}

class AccountCard extends StatelessWidget {
  const AccountCard(this.account, {super.key, required this.title, required this.status, this.actions});
  final Rec account;
  final String title;
  final String status;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Expanded(child: Text(title, style: boldStyle)), StatusChip(status)]),
          const SizedBox(height: 6),
          InfoRow('Bank', account.s('bankName')),
          InfoRow('Account title', account.s('accountTitle')),
          InfoRow('IBAN', account.s('iban')),
          if (actions != null) Padding(padding: const EdgeInsets.only(top: 10), child: actions!),
        ],
      ),
    );
  }
}

/// A bank transfer that must be compared with the bank statement. Used by organizations and the admin.
class TransferCard extends StatelessWidget {
  const TransferCard(this.donation, {super.key, this.admin = false});
  final Rec donation;
  final bool admin;

  Future<void> _answer(BuildContext context, bool received) async {
    final amount = money(donation.n('amount'));
    final text = received
        ? 'Confirm only if $amount is really in the bank account. This cannot be undone.'
        : (admin ? 'The donation will be marked as failed and the donor will be told.' : 'The admin will check this transfer and decide.');
    if (!await confirm(context, received ? 'Transfer received' : 'Transfer not found', text)) return;
    if (!context.mounted) return;
    await runAction(context, () => store.call('confirmTransfer', {'donationId': donation.s('donationId'), 'received': received}), success: 'Saved.');
  }

  @override
  Widget build(BuildContext context) {
    final d = donation;
    final notFound = d.s('orgAnswer') == 'not_found';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Expanded(child: Text('Bank transfer: ${money(d.n('amount'))}', style: boldStyle)), StatusChip(d.s('paymentStatus'))]),
          const SizedBox(height: 6),
          InfoRow('Bank reference', d.s('transferRef')),
          InfoRow('Donor', d.s('donorName')),
          InfoRow('Campaign', d.s('campaignTitle')),
          if (admin) InfoRow('Organization', d.s('orgName')),
          InfoRow('Date', dateTimeText(d.n('createdAt'))),
          if (notFound) Notice(admin ? 'The organization could not find this transfer.' : 'You reported this transfer as not found. The admin is checking it.', isError: admin),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton(onPressed: () => _answer(context, true), child: const Text('Received')),
              if (admin || !notFound) OutlinedButton(onPressed: () => _answer(context, false), child: const Text('Not found')),
            ],
          ),
        ],
      ),
    );
  }
}
