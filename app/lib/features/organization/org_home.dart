import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';
import '../donor/donations_screen.dart';
import '../donor/profile_screens.dart';
import '../impact/impact_screens.dart';
import 'bank_page.dart';
import 'beneficiaries_page.dart';
import 'campaigns_page.dart';
import 'expenses_page.dart';
import 'reports_page.dart';

class OrgHome extends StatelessWidget {
  const OrgHome({super.key, required this.user});
  final Rec user;

  @override
  Widget build(BuildContext context) {
    final orgId = user.s('orgId');
    return LiveDoc(
      collection: 'organizations',
      id: orgId,
      builder: (context, org) {
        if (org == null) return const Scaffold(body: Loading());
        final approved = org.s('status') == 'approved';
        return DashboardShell(
          title: org.s('name'),
          items: [
            NavItem('Dashboard', Icons.dashboard_outlined, (goTo) => _Dashboard(user: user, org: org, goTo: goTo)),
            if (approved) ...[
              NavItem('Campaigns', Icons.campaign_outlined, (_) => OrgCampaignsPage(orgId: orgId)),
              NavItem('Donations', Icons.favorite_border, (_) => _DonationsPage(orgId: orgId)),
              NavItem('Bank Account', Icons.account_balance_outlined, (_) => BankPage(orgId: orgId)),
              NavItem('Expenses & Receipts', Icons.receipt_long_outlined, (_) => OrgExpensesPage(orgId: orgId)),
              NavItem('Beneficiaries', Icons.groups_outlined, (_) => BeneficiariesPage(orgId: orgId)),
              NavItem('Impact Stories', Icons.auto_stories_outlined, (_) => OrgStoriesPage(orgId: orgId)),
              NavItem('Reports', Icons.bar_chart, (_) => OrgReportsPage(orgId: orgId)),
            ],
            NavItem('Notifications', Icons.notifications_none, (_) => PageBody(children: [NotificationList(uid: user.s('uid'))])),
            NavItem('Settings', Icons.settings_outlined, (_) => _Settings(user: user, org: org)),
          ],
        );
      },
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.user, required this.org, required this.goTo});
  final Rec user;
  final Rec org;
  final void Function(String label) goTo;

  @override
  Widget build(BuildContext context) {
    final status = org.s('status');
    if (status != 'approved') {
      final text = {
            'pending': 'Your registration is being reviewed. You can create campaigns after the admin approves it.',
            'rejected': 'Your registration was rejected. Reason: ${org.s('rejectionReason')}',
            'suspended': 'Your organization is suspended. Reason: ${org.s('rejectionReason')}',
          }[status] ??
          status;
      return PageBody(children: [Notice(text, isError: status != 'pending', icon: Icons.hourglass_empty)]);
    }
    final orgId = org.s('orgId');
    return PageBody(
      maxWidth: 1000,
      children: [
        LiveList(
          collection: 'campaigns',
          where: {'orgId': orgId},
          builder: (context, rows) {
            final verified = sumOf(rows, 'verifiedTotal');
            final pending = sumOf(rows, 'pendingTotal');
            final active = rows.where((c) => c.s('status') == 'active').length;
            final done = rows.where((c) => c.s('status') == 'completed' || c.s('status') == 'closed').length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatGrid({
                  'Total donations': money(sumOf(rows, 'collected')),
                  'Total expenses': money(verified + pending),
                  'Verified expenses': money(verified),
                  'Pending expenses': money(pending),
                  'Available balance': money(rows.fold<int>(0, (t, c) => t + c.available)),
                  'Active campaigns': '$active',
                  'Finished campaigns': '$done',
                }),
                if (rows.isEmpty) const EmptyState('Create your first campaign to start receiving donations.', icon: Icons.campaign_outlined),
              ],
            );
          },
        ),
        LiveDoc(
          collection: 'bank_requests',
          id: orgId,
          builder: (context, r) => r != null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: AppCard(
                    color: AppColors.amberSoft,
                    onTap: () => goTo('Bank Account'),
                    child: const Text('Add your bank account so that donors can send bank transfers.'),
                  ),
                ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(onPressed: () => openPage<void>(context, ExpenseForm(orgId: orgId)), icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Add Expense')),
            OutlinedButton.icon(onPressed: () => openPage<void>(context, const CampaignForm()), icon: const Icon(Icons.add), label: const Text('Create Campaign')),
          ],
        ),
        const SectionTitle('Spending by category'),
        LiveList(
          collection: 'expenses',
          where: {'orgId': orgId},
          builder: (context, rows) {
            final counted = rows.where((e) => e.s('status') != 'rejected').toList();
            if (rows.isEmpty) return const EmptyState('No expense recorded yet.');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(child: BarList(spendingByCategory(counted))),
                const SectionTitle('Recent expenses'),
                for (final e in rows.take(4)) ExpenseTile(e, showCampaign: true, onTap: () => goTo('Expenses & Receipts')),
              ],
            );
          },
        ),
        const SectionTitle('Recent donations'),
        LiveList(
          collection: 'donations',
          where: {'orgId': orgId},
          builder: (context, rows) => rows.isEmpty ? const EmptyState('No donation yet.') : Column(children: [for (final d in rows.take(4)) DonationTile(d, donorView: false, onTap: () => goTo('Donations'))]),
        ),
      ],
    );
  }
}

/// Largest category first.
Map<String, int> spendingByCategory(List<Rec> expenses) {
  final totals = <String, int>{};
  for (final e in expenses) {
    totals[e.s('category')] = (totals[e.s('category')] ?? 0) + e.n('amount');
  }
  final entries = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return Map<String, int>.fromEntries(entries);
}

class _DonationsPage extends StatefulWidget {
  const _DonationsPage({required this.orgId});
  final String orgId;
  @override
  State<_DonationsPage> createState() => _DonationsPageState();
}

class _DonationsPageState extends State<_DonationsPage> {
  String _status = '';

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        FilterRow(options: const {'': 'All', 'successful': 'Successful', 'pending': 'Transfers to confirm', 'processing': 'Not finished', 'failed': 'Failed'}, value: _status, onChanged: (v) => setState(() => _status = v)),
        LiveList(
          collection: 'donations',
          where: {'orgId': widget.orgId},
          builder: (context, rows) {
            final shown = rows.where((d) => _status.isEmpty || d.s('paymentStatus') == _status).toList();
            if (shown.isEmpty) return const EmptyState('No donation to show.');
            return Column(children: [for (final d in shown) d.s('paymentStatus') == 'pending' ? TransferCard(d) : DonationTile(d, donorView: false)]);
          },
        ),
      ],
    );
  }
}

class _Settings extends StatelessWidget {
  const _Settings({required this.user, required this.org});
  final Rec user;
  final Rec org;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        LiveDoc(
          collection: 'organizations_private',
          id: org.s('orgId'),
          builder: (context, p) => AppCard(
            child: Column(
              children: [
                InfoRow('Organization', org.s('name')),
                InfoRow('Status', org.s('status')),
                InfoRow('Registration number', p?.s('registrationNo') ?? '-'),
                InfoRow('Phone', p?.s('phone') ?? '-'),
                InfoRow('Address', p?.s('address') ?? '-'),
                InfoRow('Representative', p?.s('representative') ?? '-'),
              ],
            ),
          ),
        ),
        const Text('To change verified organization details, contact the admin.', style: mutedStyle),
        const SectionTitle('Your profile'),
        ProfileForm(user: user),
      ],
    );
  }
}
