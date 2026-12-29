import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'donations_screen.dart';

/// Opens the Safepay page and waits until the backend confirms the payment.
/// The card number is typed on the Safepay page only, never in this app.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.donationId, required this.amount, this.checkoutUrl = ''});
  final String donationId;
  final int amount;

  /// Empty when an unfinished payment is continued. A new link is then requested.
  final String checkoutUrl;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late String _url = widget.checkoutUrl;
  Timer? _timer;
  int _checks = 0;
  bool _checking = false;
  bool _opened = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    if (_url.isEmpty && !store.isDemo) _newLink();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _newLink() async {
    await runAction(context, () async {
      final r = await store.call('resumePayment', {'donationId': widget.donationId});
      if (!mounted) return;
      if (r.s('paymentStatus') == 'successful') {
        _done();
      } else {
        setState(() => _url = r.s('checkoutUrl'));
      }
    });
  }

  Future<void> _open() async {
    final opened = await launchUrl(Uri.parse(_url), mode: LaunchMode.externalApplication);
    if (!mounted) return;
    if (!opened) {
      showMessage(context, 'The payment page could not be opened. Please check that a browser is installed.', isError: true);
      return;
    }
    setState(() => _opened = true);
    _startChecking();
  }

  /// Checks every 5 seconds for up to 10 minutes. The button can always check again.
  void _startChecking() {
    _timer?.cancel();
    _checks = 0;
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      _checks++;
      if (_checks > 120) {
        timer.cancel();
      } else {
        _check(quiet: true);
      }
    });
  }

  Future<void> _check({bool quiet = false}) async {
    if (_checking || _finished) return;
    _checking = true;
    try {
      final r = await store.call('checkPayment', {'donationId': widget.donationId});
      if (!mounted) return;
      if (r.s('paymentStatus') == 'successful') {
        _done();
      } else if (!quiet) {
        showMessage(context, 'The payment is not confirmed yet. If you have paid, wait a moment and check again.');
      }
    } catch (e) {
      if (mounted && !quiet) showMessage(context, e is AppException ? e.message : 'The payment could not be checked. Please try again.', isError: true);
    } finally {
      _checking = false;
    }
  }

  void _done() {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    Navigator.pushReplacement<void, void>(context, MaterialPageRoute<void>(builder: (_) => DonationDetails(donationId: widget.donationId, justDonated: true)));
  }

  /// Demo mode has no internet payment, so the result is chosen by hand.
  Future<void> _simulate(String outcome) async {
    final ok = await runAction(context, () => store.call('checkPayment', {'donationId': widget.donationId, 'demoOutcome': outcome}));
    if (!ok || !mounted) return;
    if (outcome == 'paid') {
      _done();
    } else {
      showMessage(context, 'The payment failed. Nothing was donated.', isError: true);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payment'), actions: const [DemoTag()]),
      body: PageBody(
        maxWidth: 480,
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.lock_outline, size: 52, color: AppColors.green),
          const SizedBox(height: 12),
          Text(money(widget.amount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
          Text('Donation ID: ${widget.donationId}', textAlign: TextAlign.center, style: mutedStyle),
          const SizedBox(height: 24),
          if (store.isDemo) ..._demo() else ..._real(),
        ],
      ),
    );
  }

  List<Widget> _demo() {
    return [
      const Notice('Demo mode: this screen stands in for the Safepay card page. Choose what should happen.'),
      BusyButton(label: 'Simulate successful payment', onPressed: () => _simulate('paid')),
      const SizedBox(height: 10),
      BusyButton(label: 'Simulate failed payment', outlined: true, onPressed: () => _simulate('failed')),
    ];
  }

  List<Widget> _real() {
    if (_url.isEmpty) {
      return [const Notice('Preparing the payment page...'), BusyButton(label: 'Try again', outlined: true, onPressed: _newLink)];
    }
    return [
      Notice(_opened ? 'Finish the payment in your browser, then come back here. This page updates by itself.' : 'The Safepay page will open in your browser.'),
      BusyButton(label: _opened ? 'Open Payment Page Again' : 'Open Payment Page', outlined: _opened, icon: Icons.open_in_new, onPressed: _open),
      if (_opened) ...[const SizedBox(height: 10), BusyButton(label: 'I Have Paid, Check Now', onPressed: _check)],
      const SizedBox(height: 16),
      const Text('You can leave this page. An unfinished payment stays in My Donations, where you can continue it.', textAlign: TextAlign.center, style: mutedStyle),
    ];
  }
}
