import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';

/// Open to everyone, without an account.
class PublicDashboard extends StatelessWidget {
  const PublicDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transparency Dashboard'), actions: const [DemoTag()]),
      body: const TransparencyPage(),
    );
  }
}

/// Approved campaigns only, and nothing that identifies a donor or a beneficiary.
class TransparencyPage extends StatelessWidget {
  const TransparencyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 1120,
      children: [
        const Text('Where the money goes', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const Text('Live figures from recorded donations and expenses.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 18),
        LiveList(collection: 'campaigns', where: const {'visible': true}, builder: (context, rows) => _totals(context, rows)),
        TwoColumns(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Latest donation records'),
              LiveList(collection: 'donation_records', latest: 8, builder: (context, rows) => _records(rows)),
              const Text('Donor names are private, so only the amount, campaign and date are shown.', style: mutedStyle),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Monthly totals'),
              LiveList(collection: 'monthly_stats', builder: (context, rows) => _months(rows)),
            ],
          ),
        ),
        const SectionTitle('Published reports'),
        LiveList(
          collection: 'reports',
          where: const {'visible': true},
          builder: (context, rows) => rows.isEmpty ? const EmptyState('Monthly reports appear here after the admin publishes them.', icon: Icons.bar_chart) : Column(children: [for (final r in rows) ReportCard(r)]),
        ),
      ],
    );
  }

  Widget _totals(BuildContext context, List<Rec> campaigns) {
    if (campaigns.isEmpty) return const EmptyState('No public campaign yet.');
    final received = sumOf(campaigns, 'collected');
    final verified = sumOf(campaigns, 'verifiedTotal');
    final pending = sumOf(campaigns, 'pendingTotal');
    final used = verified + pending;
    final left = received - used;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatGrid({
          'Total donations received': money(received),
          'Total amount utilized': money(used),
          'Remaining funds': money(left),
          'Public campaigns': '${campaigns.length}',
        }),
        const SizedBox(height: 18),
        TwoColumns(
          left: AppCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Use of funds', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 16),
                Center(
                  child: RingChart(
                    values: [verified, pending, left],
                    colors: const [AppColors.green, AppColors.gold, Color(0xFFBFDCCB)],
                    title: received == 0 ? '0%' : percent(used / received),
                    subtitle: 'utilized',
                  ),
                ),
                const SizedBox(height: 14),
                ColorKey(color: AppColors.green, label: 'Verified expenses', value: money(verified)),
                ColorKey(color: AppColors.gold, label: 'Pending review', value: money(pending)),
                ColorKey(color: const Color(0xFFBFDCCB), label: 'Remaining', value: money(left)),
              ],
            ),
          ),
          right: AppCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Expense breakdown', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const Text('Verified and pending expenses by category', style: mutedStyle),
                const SizedBox(height: 16),
                LiveList(collection: 'expenses', where: const {'visible': true}, builder: (context, rows) => rows.isEmpty ? const EmptyState('No expense recorded yet.') : BarList(_byCategory(rows))),
              ],
            ),
          ),
        ),
        const SectionTitle('Campaign progress'),
        CardGrid(
          columns: 2,
          children: [
            for (final c in campaigns) CampaignRow(c, note: '${money(c.n('collected'))} received, ${money(c.n('verifiedTotal') + c.n('pendingTotal'))} utilized'),
          ],
        ),
      ],
    );
  }

  /// Largest category first.
  Map<String, int> _byCategory(List<Rec> expenses) {
    final totals = <String, int>{};
    for (final e in expenses) {
      totals[e.s('category')] = (totals[e.s('category')] ?? 0) + e.n('amount');
    }
    final entries = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Map<String, int>.fromEntries(entries);
  }

  Widget _records(List<Rec> rows) {
    if (rows.isEmpty) return const EmptyState('Donation records will appear here.');
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (final r in rows.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 20, color: AppColors.emerald),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(r.s('campaignTitle'), style: boldStyle), Text(dateText(r.n('createdAt')), style: mutedStyle)],
                    ),
                  ),
                  Text(money(r.n('amount')), style: boldStyle),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _months(List<Rec> rows) {
    if (rows.isEmpty) return const EmptyState('No monthly totals yet.');
    final list = List<Rec>.from(rows)..sort((a, b) => b.s('month').compareTo(a.s('month')));
    return Column(
      children: [
        for (final m in list.take(6))
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(monthName(m.s('month')), style: boldStyle),
                const SizedBox(height: 10),
                BarList({'Donations': m.n('donations'), 'Verified expenses': m.n('verifiedExpenses')}),
              ],
            ),
          ),
      ],
    );
  }
}
