import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/pdf_service.dart';
import 'ask_screen.dart';
import 'campaign_screens.dart';
import 'payment_screen.dart';

/// Donations tab: personal summary and history.
class DonationsScreen extends StatelessWidget {
  const DonationsScreen({super.key, required this.user});
  final Rec user;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 1000,
      children: [
        const Text('My Donations', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const Text('Open a donation to follow what happened next.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 18),
        LiveList(
          collection: 'donations',
          where: {'donorUid': user.s('uid')},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('You have not donated yet. Open the Campaigns tab to find a cause.', icon: Icons.favorite_border);
            final ok = rows.where((d) => d.s('paymentStatus') == 'successful').toList();
            final campaigns = ok.map((d) => d.s('campaignId')).toSet();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatGrid({'Total donated': money(sumOf(ok, 'amount')), 'Successful donations': '${ok.length}', 'Campaigns supported': '${campaigns.length}'}),
                const SectionTitle('Donation history'),
                for (final d in rows) DonationTile(d, onTap: () => openPage<void>(context, DonationDetails(donationId: d.s('donationId')))),
              ],
            );
          },
        ),
      ],
    );
  }
}

class DonationTile extends StatelessWidget {
  const DonationTile(this.donation, {super.key, this.onTap, this.donorView = true});
  final Rec donation;
  final VoidCallback? onTap;

  /// Organizations see the donor name instead of the organization name.
  final bool donorView;

  @override
  Widget build(BuildContext context) {
    final d = donation;
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.s('campaignTitle'), style: boldStyle),
                Text(donorView ? d.s('orgName') : d.s('donorName'), style: mutedStyle),
                Text('${d.s('donationId')}, ${dateText(d.n('createdAt'))}', style: mutedStyle),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [Text(money(d.n('amount')), style: boldStyle), const SizedBox(height: 4), StatusChip(d.s('paymentStatus'))],
          ),
        ],
      ),
    );
  }
}

/// The main feature: what happened after the donation.
class DonationDetails extends StatelessWidget {
  const DonationDetails({super.key, required this.donationId, this.justDonated = false});
  final String donationId;
  final bool justDonated;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Donation Tracking')),
      body: LiveDoc(
        collection: 'donations',
        id: donationId,
        builder: (context, d) {
          if (d == null) return const EmptyState('This donation was not found.');
          return PageBody(children: _content(context, d));
        },
      ),
    );
  }

  List<Widget> _content(BuildContext context, Rec d) {
    final status = d.s('paymentStatus');
    final success = status == 'successful';
    return [
      if (justDonated) Notice(success ? 'Thank you! Your donation was successful.' : 'Thank you! Your transfer is waiting for confirmation.', icon: Icons.check_circle_outline),
      if (status == 'processing') ...[
        const Notice('This payment is not finished, so the donation is not counted yet.', icon: Icons.hourglass_empty),
        FilledButton(onPressed: () => openPage<void>(context, PaymentScreen(donationId: donationId, amount: d.n('amount'))), child: const Text('Continue Payment')),
        const SizedBox(height: 12),
      ],
      if (status == 'pending' && !justDonated) const Notice('Your bank transfer is waiting for confirmation.', icon: Icons.hourglass_empty),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(money(d.n('amount')), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
                StatusChip(d.s('paymentStatus')),
              ],
            ),
            const SizedBox(height: 6),
            InfoRow('Campaign', d.s('campaignTitle')),
            InfoRow('Organization', d.s('orgName')),
            InfoRow('Donation ID', d.s('donationId')),
            if (d.s('transferRef').isNotEmpty) InfoRow('Bank reference', d.s('transferRef')),
            InfoRow('Date', dateTimeText(d.n('createdAt'))),
          ],
        ),
      ),
      LiveDoc(
        collection: 'campaigns',
        id: d.s('campaignId'),
        builder: (context, c) {
          if (c == null) return const Notice('This campaign is not public at the moment.');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (success) ReceiptButton(d),
                  OutlinedButton.icon(onPressed: () => openPage<void>(context, AskScreen(campaign: c)), icon: const Icon(Icons.chat_bubble_outline), label: const Text('Ask about this campaign')),
                ],
              ),
              const SectionTitle('Timeline'),
              LiveList(
                collection: 'expenses',
                where: {'campaignId': c.s('campaignId'), 'visible': true},
                builder: (context, expenses) => Timeline(donation: d, campaign: c, expenses: expenses),
              ),
              const SectionTitle('Campaign spending'),
              MoneyUse(c),
              CampaignExpenses(campaignId: c.s('campaignId')),
            ],
          );
        },
      ),
    ];
  }
}

class ReceiptButton extends StatelessWidget {
  const ReceiptButton(this.donation, {super.key});
  final Rec donation;
  @override
  Widget build(BuildContext context) {
    return LiveDoc(
      collection: 'payments',
      id: donation.s('donationId'),
      builder: (context, payment) {
        if (payment == null) return const SizedBox.shrink();
        return OutlinedButton.icon(onPressed: () => runAction(context, () => shareDonationReceipt(donation, payment)), icon: const Icon(Icons.download_outlined), label: const Text('Receipt PDF'));
      },
    );
  }
}

class Timeline extends StatelessWidget {
  const Timeline({super.key, required this.donation, required this.campaign, required this.expenses});
  final Rec donation;
  final Rec campaign;
  final List<Rec> expenses;

  @override
  Widget build(BuildContext context) {
    final received = donation.s('paymentStatus') == 'successful';
    final after = expenses.where((e) => e.n('updatedAt') >= donation.n('createdAt')).toList();
    final verified = after.where((e) => e.s('status') == 'verified').toList();
    final steps = <_Step>[
      _Step('Donation received', received ? '${money(donation.n('amount'))} recorded on ${dateText(donation.n('createdAt'))}' : 'Waiting for a successful payment', received),
      _Step('Campaign funds updated', received ? 'Added to ${campaign.s('title')}' : 'After the payment succeeds', received),
      _Step('Expense recorded', after.isEmpty ? 'No expense since your donation yet' : '${after.length} expense(s), ${money(sumOf(after, 'amount'))}', after.isNotEmpty),
      _Step('Receipt uploaded', after.isEmpty ? 'Every expense needs a receipt' : 'Added with each expense', after.isNotEmpty),
      _Step('Receipt verified', verified.isEmpty ? 'The admin reviews each receipt' : '${verified.length} verified, ${money(sumOf(verified, 'amount'))}', verified.isNotEmpty),
      _Step('Campaign update', verified.isEmpty ? 'You will be notified' : 'Spending report updated', verified.isNotEmpty),
    ];
    return AppCard(
      child: Column(
        children: [
          for (final s in steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(s.done ? Icons.check_circle : Icons.radio_button_unchecked, color: s.done ? AppColors.green : AppColors.muted, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(s.title, style: boldStyle), Text(s.detail, style: mutedStyle)],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Step {
  const _Step(this.title, this.detail, this.done);
  final String title;
  final String detail;
  final bool done;
}
