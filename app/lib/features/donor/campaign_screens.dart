import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/pdf_service.dart';
import 'ask_screen.dart';
import 'donate_screen.dart';
import 'feedback_screen.dart';

class CampaignCard extends StatelessWidget {
  const CampaignCard(this.campaign, {super.key, this.user});
  final Rec campaign;

  /// The logged-in donor, or null for a public visitor.
  final Rec? user;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => openPage<void>(context, CampaignDetails(campaignId: c.s('campaignId'), user: user)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              CoverImage(fileId: c.s('imageFileId'), category: c.s('category'), height: 190),
              Positioned(left: 12, top: 12, child: CategoryTag(c.s('category'))),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.s('title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                VerifiedOrg(c.s('orgName')),
                const SizedBox(height: 14),
                ProgressLine(c.progress),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(money(c.n('collected')), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
                          Text('of ${money(c.n('target'))}', style: mutedStyle),
                        ],
                      ),
                    ),
                    Text('${percent(c.progress)} funded', style: boldStyle),
                  ],
                ),
                if (user != null) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: c.acceptsDonations ? () => openPage<void>(context, DonateScreen(campaign: c)) : null, child: Text(c.acceptsDonations ? 'Donate' : 'Closed')),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CategoryTag extends StatelessWidget {
  const CategoryTag(this.category, {super.key});
  final String category;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Text(category, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.darkGreen)),
    );
  }
}

/// One line with a small picture. Used for recently funded campaigns.
class CampaignRow extends StatelessWidget {
  const CampaignRow(this.campaign, {super.key, required this.note, this.user});
  final Rec campaign;
  final String note;
  final Rec? user;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    return AppCard(
      padding: const EdgeInsets.all(10),
      onTap: () => openPage<void>(context, CampaignDetails(campaignId: c.s('campaignId'), user: user)),
      child: Row(
        children: [
          SizedBox(width: 84, child: CoverImage(fileId: c.s('imageFileId'), category: c.s('category'), height: 68, radius: 12)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.s('title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: boldStyle),
                Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: mutedStyle),
                const SizedBox(height: 8),
                ProgressLine(c.progress),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(percent(c.progress), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
        ],
      ),
    );
  }
}

class VerifiedOrg extends StatelessWidget {
  const VerifiedOrg(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.verified, size: 16, color: AppColors.green),
        const SizedBox(width: 5),
        Flexible(child: Text(name, style: mutedStyle, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// Search and category filters. Used as the Campaigns tab.
class CampaignList extends StatefulWidget {
  const CampaignList({super.key, required this.user, this.query = '', this.category = ''});
  final Rec user;
  final String query;
  final String category;
  @override
  State<CampaignList> createState() => _CampaignListState();
}

class _CampaignListState extends State<CampaignList> {
  late final TextEditingController _search = TextEditingController(text: widget.query);
  late String _category = widget.category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 1120,
      children: [
        const Text('Find a cause', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const Text('Every campaign belongs to an organization that the admin has verified.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 18),
        TextField(controller: _search, onChanged: (_) => setState(() {}), decoration: fieldStyle('Search campaigns', icon: Icons.search)),
        const SizedBox(height: 18),
        CategoryPictures(selected: _category, onSelected: (v) => setState(() => _category = v == _category ? '' : v)),
        const SizedBox(height: 18),
        LiveList(
          collection: 'campaigns',
          where: const {'visible': true},
          builder: (context, rows) {
            final q = _search.text.trim().toLowerCase();
            final found = rows.where((c) {
              final text = '${c.s('title')} ${c.s('orgName')} ${c.s('purpose')}'.toLowerCase();
              return (q.isEmpty || text.contains(q)) && (_category.isEmpty || c.s('category') == _category);
            }).toList();
            if (found.isEmpty) return const EmptyState('No campaign matches. Try another word or category.', icon: Icons.search_off);
            return CardGrid(children: [for (final c in found) CampaignCard(c, user: widget.user)]);
          },
        ),
      ],
    );
  }
}

/// Picture buttons for the categories. They scroll sideways on a phone.
class CategoryPictures extends StatelessWidget {
  const CategoryPictures({super.key, required this.onSelected, this.selected = ''});
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Material(
                color: c == selected ? AppColors.green : Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c == selected ? AppColors.green : AppColors.line)),
                child: InkWell(
                  onTap: () => onSelected(c),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.asset(categoryImage(c), width: 48, height: 44, fit: BoxFit.cover, excludeFromSemantics: true),
                        ),
                        const SizedBox(width: 10),
                        Text(c, style: TextStyle(fontWeight: FontWeight.w600, color: c == selected ? Colors.white : AppColors.text)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class CampaignDetails extends StatelessWidget {
  const CampaignDetails({super.key, required this.campaignId, this.user});
  final String campaignId;
  final Rec? user;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 860;
    return Material(
      color: AppColors.warm,
      child: LiveDoc(
        collection: 'campaigns',
        id: campaignId,
        builder: (context, c) {
          if (c == null) return Scaffold(appBar: AppBar(), body: const EmptyState('This campaign is not available.'));
          return Scaffold(
            appBar: AppBar(
              title: const Text('Campaign Details'),
              actions: [
                if (user != null) IconButton(tooltip: 'Feedback or complaint', icon: const Icon(Icons.flag_outlined), onPressed: () => openPage<void>(context, FeedbackScreen(campaign: c))),
              ],
            ),
            bottomNavigationBar: user == null || wide
                ? null
                : Material(
                    color: Colors.white,
                    child: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 12), child: _buttons(context, c))),
                  ),
            body: PageBody(
              maxWidth: 1120,
              children: [TwoColumns(leftFlex: 3, rightFlex: 2, left: _story(context, c), right: _money(context, c, wide))],
            ),
          );
        },
      ),
    );
  }

  Widget _buttons(BuildContext context, Rec c) {
    return Row(
      children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => openPage<void>(context, AskScreen(campaign: c)), icon: const Icon(Icons.chat_bubble_outline, size: 19), label: const Text('Ask'))),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton(onPressed: c.acceptsDonations ? () => openPage<void>(context, DonateScreen(campaign: c)) : null, child: Text(c.acceptsDonations ? 'Donate Now' : 'Campaign closed')),
        ),
      ],
    );
  }

  Widget _story(BuildContext context, Rec c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoverImage(fileId: c.s('imageFileId'), category: c.s('category'), height: 320, radius: 20),
        const SizedBox(height: 18),
        Align(alignment: Alignment.centerLeft, child: CategoryTag(c.s('category'))),
        const SizedBox(height: 10),
        Text(c.s('title'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.2)),
        const SizedBox(height: 6),
        VerifiedOrg(c.s('orgName')),
        const SectionTitle('The story'),
        Text(c.s('description'), style: const TextStyle(fontSize: 16, height: 1.5)),
        const SectionTitle('Who this helps'),
        AppCard(
          child: Column(
            children: [
              InfoRow('People to support', '${c.n('estimatedBeneficiaries')}'),
              InfoRow('Type of help', c.s('category')),
              InfoRow('Purpose', c.s('purpose')),
            ],
          ),
        ),
        const Text('Names and personal details of beneficiaries are private, so they are not shown.', style: mutedStyle),
        const SectionTitle('About the organization'),
        LiveDoc(
          collection: 'organizations',
          id: c.s('orgId'),
          builder: (context, o) => AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(radius: 24, backgroundColor: AppColors.soft, child: Icon(Icons.volunteer_activism_outlined, color: AppColors.green)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(c.s('orgName'), style: boldStyle), const SizedBox(height: 4), Text(o?.s('description') ?? '')],
                  ),
                ),
                const SizedBox(width: 10),
                const StatusChip('verified'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _money(BuildContext context, Rec c, bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide) const SectionTitle('Progress'),
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(money(c.n('collected')), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
              Text('collected of ${money(c.n('target'))}', style: mutedStyle),
              const SizedBox(height: 14),
              ProgressLine(c.progress),
              const SizedBox(height: 10),
              InfoRow('Funded', percent(c.progress)),
              InfoRow('Still needed', money(c.stillNeeded)),
              InfoRow('Donations', '${c.n('donationCount')}'),
              InfoRow('Deadline', dateText(c.n('endDate'))),
              if (wide && user != null) ...[const SizedBox(height: 14), _buttons(context, c)],
            ],
          ),
        ),
        const SectionTitle('Where the money went'),
        MoneyUse(c),
        CampaignExpenses(campaignId: c.s('campaignId')),
        LiveList(
          collection: 'reports',
          where: {'campaignId': c.s('campaignId'), 'visible': true},
          builder: (context, rows) => rows.isEmpty
              ? const SizedBox.shrink()
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SectionTitle('Monthly reports'), for (final r in rows) ReportCard(r)]),
        ),
      ],
    );
  }
}

/// Impact analyzer: explains the campaign's financial progress in plain words.
String impactText(Rec c) {
  final collected = c.n('collected');
  final spent = c.n('verifiedTotal') + c.n('pendingTotal');
  if (collected == 0) return 'This campaign has not received a donation yet.';
  final funded = 'The campaign is ${percent(c.progress)} funded.';
  if (spent == 0) return '$funded No expense has been recorded yet.';
  return '$funded Expenses equal ${percent(spent / collected)} of the donations, and ${percent(c.n('verifiedTotal') / spent)} of those expenses are verified with a receipt.';
}

class MoneyUse extends StatelessWidget {
  const MoneyUse(this.campaign, {super.key});
  final Rec campaign;
  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(impactText(campaign)),
          const SizedBox(height: 8),
          InfoRow('Verified expenses', money(campaign.n('verifiedTotal')), color: AppColors.darkGreen),
          InfoRow('Pending expenses', money(campaign.n('pendingTotal')), color: AppColors.amber),
          InfoRow('Available balance', money(campaign.available)),
          const SizedBox(height: 4),
          const Text('Donations are pooled, so spending is shown for the whole campaign.', style: mutedStyle),
        ],
      ),
    );
  }
}

class CampaignExpenses extends StatelessWidget {
  const CampaignExpenses({super.key, required this.campaignId});
  final String campaignId;
  @override
  Widget build(BuildContext context) {
    return LiveList(
      collection: 'expenses',
      where: {'campaignId': campaignId, 'visible': true},
      builder: (context, rows) {
        if (rows.isEmpty) return const EmptyState('No expense has been recorded yet.', icon: Icons.receipt_long_outlined);
        return Column(children: [for (final e in rows) ExpenseTile(e, onTap: () => openPage<void>(context, ExpenseDetails(expenseId: e.s('expenseId'))))]);
      },
    );
  }
}

class ExpenseTile extends StatelessWidget {
  const ExpenseTile(this.expense, {super.key, this.onTap, this.showCampaign = false});
  final Rec expense;
  final VoidCallback? onTap;
  final bool showCampaign;

  @override
  Widget build(BuildContext context) {
    final e = expense;
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Icon(categoryIcon(e.s('category')), color: AppColors.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.s('description'), style: boldStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
                Text('${showCampaign ? '${e.s('campaignTitle')}, ' : ''}${dateText(e.n('date'))}', style: mutedStyle),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [Text(money(e.n('amount')), style: boldStyle), const SizedBox(height: 4), StatusChip(e.s('status'))],
          ),
        ],
      ),
    );
  }
}

class ExpenseDetails extends StatelessWidget {
  const ExpenseDetails({super.key, required this.expenseId});
  final String expenseId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expense')),
      body: LiveDoc(
        collection: 'expenses',
        id: expenseId,
        builder: (context, e) {
          if (e == null) return const EmptyState('This expense is not available.');
          final verified = e.s('status') == 'verified';
          return PageBody(
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(money(e.n('amount')), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
                        StatusChip(e.s('status')),
                      ],
                    ),
                    const SizedBox(height: 8),
                    InfoRow('Category', e.s('category')),
                    InfoRow('Description', e.s('description')),
                    InfoRow('Vendor', e.s('vendor')),
                    InfoRow('Date', dateText(e.n('date'))),
                    InfoRow('Campaign', e.s('campaignTitle')),
                    if (verified) InfoRow('Verified on', dateText(e.n('reviewedAt'))),
                  ],
                ),
              ),
              const SectionTitle('Receipt'),
              if (verified) StoredImage(e.s('receiptFileId'), height: 420) else const Notice('The receipt is being reviewed. Its image will be shown here after the admin verifies it.', icon: Icons.hourglass_empty),
            ],
          );
        },
      ),
    );
  }
}

class ReportCard extends StatelessWidget {
  const ReportCard(this.report, {super.key, this.extra});
  final Rec report;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final raw = r.row('totals').row('byCategory');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('${monthName(r.s('month'))}: ${r.s('campaignTitle')}', style: boldStyle)),
              StatusChip(r.s('status')),
            ],
          ),
          Text(r.s('orgName'), style: mutedStyle),
          const SizedBox(height: 8),
          Text(r.s('summary')),
          if (raw.isNotEmpty) ...[
            const SizedBox(height: 14),
            BarList({for (final k in raw.keys) k: raw.n(k)}),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton.icon(onPressed: () => runAction(context, () => shareReport(r)), icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Download PDF')),
              if (extra != null) extra!,
            ],
          ),
        ],
      ),
    );
  }
}
