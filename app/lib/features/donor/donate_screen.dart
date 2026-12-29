import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'donations_screen.dart';
import 'payment_screen.dart';

class DonateScreen extends StatefulWidget {
  const DonateScreen({super.key, required this.campaign});
  final Rec campaign;
  @override
  State<DonateScreen> createState() => _DonateScreenState();
}

class _DonateScreenState extends State<DonateScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController(text: '1000');
  final _reference = TextEditingController();
  String _method = '';
  Rec? _options;
  String _problem = '';

  /// Sent with the donation so that a repeated request is counted only once.
  String _requestId = _newRequest();
  String _lastTry = '';

  static String _newRequest() {
    final r = Random.secure();
    return List<String>.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  /// Asks the backend which payment methods are switched on.
  Future<void> _loadOptions() async {
    try {
      final r = await store.call('getPaymentOptions');
      if (mounted) setState(() => _options = r);
    } catch (_) {
      if (mounted) setState(() => _problem = 'Payment methods could not be loaded. Check your internet connection and open this page again.');
    }
  }

  Map<String, String> _methods(Rec options, Rec? bank) {
    return {
      if (options.yes('safepay')) 'safepay': options.yes('sandbox') ? 'Card payment, Safepay (test mode)' : 'Card payment (Safepay)',
      if (bank != null) 'bank_transfer': 'Bank transfer',
      if (options.yes('demo')) 'demo': 'Demo payment',
      if (options.yes('demo')) 'demo_fail': 'Demo payment that fails (for testing)',
    };
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _donate(String method) async {
    if (!_form.currentState!.validate()) return;
    final amount = amountOf(_amount);
    final title = widget.campaign.s('title');
    if (!await confirm(context, 'Confirm donation', 'Donate ${money(amount)} to $title?', action: 'Donate')) return;
    if (!mounted) return;
    // A changed amount, method or reference is a new donation, not a repeat of the last one.
    final thisTry = '$amount/$method/${_reference.text.trim()}';
    if (_lastTry.isNotEmpty && _lastTry != thisTry) _requestId = _newRequest();
    _lastTry = thisTry;
    Rec result = {};
    final ok = await runAction(context, () async {
      result = await store.call('donate', {'campaignId': widget.campaign.s('campaignId'), 'amount': amount, 'method': method, 'reference': _reference.text.trim(), 'requestId': _requestId});
    });
    if (!ok || !mounted) return;
    if (result.s('paymentStatus') == 'processing') {
      Navigator.pushReplacement<void, void>(context, MaterialPageRoute<void>(builder: (_) => PaymentScreen(donationId: result.s('donationId'), amount: amount, checkoutUrl: result.s('checkoutUrl'))));
      return;
    }
    if (result.s('paymentStatus') == 'failed') {
      _requestId = _newRequest();
      showMessage(context, 'The payment failed. Nothing was donated. Please try again.', isError: true);
      return;
    }
    Navigator.pushReplacement<void, void>(context, MaterialPageRoute<void>(builder: (_) => DonationDetails(donationId: result.s('donationId'), justDonated: true)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Donate'), actions: const [DemoTag()]),
      body: PageBody(
        maxWidth: 520,
        children: [
          Text(widget.campaign.s('title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          Text(widget.campaign.s('orgName'), style: mutedStyle),
          const SectionTitle('Choose an amount'),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final v in const [100, 500, 1000, 2000])
                ChoiceChip(label: Text(money(v)), selected: amountOf(_amount) == v, onSelected: (_) => setState(() => _amount.text = '$v')),
            ],
          ),
          const SizedBox(height: 14),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextInput('Amount in rupees', _amount, keyboard: TextInputType.number, check: checkAmount, onChanged: (_) => setState(() {})),
                const SectionTitle('Payment method'),
                if (_problem.isNotEmpty) Notice(_problem, isError: true) else if (_options == null) const Loading() else _payment(_options!),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text('You can follow this campaign\'s expenses and receipts in the Donations tab.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
        ],
      ),
    );
  }

  Widget _payment(Rec options) {
    return LiveDoc(
      collection: 'bank_accounts',
      id: widget.campaign.s('orgId'),
      builder: (context, bank) {
        final methods = _methods(options, bank);
        if (methods.isEmpty) return const Notice('This organization cannot receive payments yet. Please check again later.');
        final method = methods.containsKey(_method) ? _method : methods.keys.first;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ChoiceInput(label: 'Method', value: method, options: methods, onChanged: (v) => setState(() => _method = v)),
            if (method == 'safepay')
              Notice(options.yes('sandbox') ? 'Test mode: use a Safepay test card. No real money is taken. Never enter a real card here.' : 'You will enter your card on the secure Safepay page. This app never sees your card number.', icon: Icons.lock_outline),
            if (method == 'bank_transfer' && bank != null) ...[
              BankDetails(bank),
              TextInput('Transfer reference number', _reference, hint: 'Shown by your bank after the transfer'),
              const Notice('First send the amount from your bank app, then write the reference here. The donation is counted after the transfer is confirmed.'),
            ],
            if (method.startsWith('demo')) const Notice('This is a simulated payment. No real money is taken.'),
            const SizedBox(height: 8),
            BusyButton(label: method == 'safepay' ? 'Continue to Payment' : (method == 'bank_transfer' ? 'I Have Sent the Money' : 'Confirm Donation'), onPressed: () => _donate(method)),
          ],
        );
      },
    );
  }
}

/// The verified account of the organization, with a button that copies the IBAN.
class BankDetails extends StatelessWidget {
  const BankDetails(this.bank, {super.key});
  final Rec bank;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Send the money to', style: boldStyle),
          InfoRow('Bank', bank.s('bankName')),
          InfoRow('Account title', bank.s('accountTitle')),
          InfoRow('IBAN', bank.s('iban')),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: bank.s('iban')));
              if (context.mounted) showMessage(context, 'IBAN copied.');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy IBAN'),
          ),
        ],
      ),
    );
  }
}
