import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';
import '../impact/impact_screens.dart';
import '../organization/bank_page.dart';
import '../organization/reports_page.dart';
import 'receipt_review.dart';

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) {
    return DashboardShell(
      title: 'Admin Panel',
      items: [
        NavItem('Overview', Icons.dashboard_outlined, (goTo) => _Overview(goTo: goTo)),
        NavItem('Organizations', Icons.business_outlined, (_) => const _Organizations()),
        NavItem('Campaign Approvals', Icons.campaign_outlined, (_) => const _Campaigns()),
        NavItem('Receipt Verification', Icons.receipt_long_outlined, (_) => const ReceiptQueue()),
        NavItem('Bank & Transfers', Icons.account_balance_outlined, (_) => const _Transfers()),
        NavItem('Suspicious Activity', Icons.warning_amber_outlined, (_) => const _Alerts()),
        NavItem('Impact Stories', Icons.auto_stories_outlined, (_) => const _Stories()),
        NavItem('Users', Icons.people_outline, (_) => const _Users()),
        NavItem('Complaints', Icons.feedback_outlined, (_) => const _Complaints()),
        NavItem('Reports', Icons.bar_chart, (_) => const _Reports()),
        NavItem('Audit Logs', Icons.history, (_) => const _AuditLogs()),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.goTo});
  final void Function(String label) goTo;

  Widget _task(String label, String page, int count) {
    return AppCard(
      onTap: () => goTo(page),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text('$count', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: count > 0 ? AppColors.amber : AppColors.muted)),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }

  Widget _count(String collection, Map<String, Object> where, String label, String page) {
    return LiveList(collection: collection, where: where, builder: (context, rows) => _task(label, page, rows.length));
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 1000,
      children: [
        LiveList(
          collection: 'campaigns',
          builder: (context, c) => StatGrid({
            'Total donations': money(sumOf(c, 'collected')),
            'Recorded expenses': money(sumOf(c, 'verifiedTotal') + sumOf(c, 'pendingTotal')),
            'Verified expenses': money(sumOf(c, 'verifiedTotal')),
            'Active campaigns': '${c.where((x) => x.s('status') == 'active').length}',
          }),
        ),
        const SizedBox(height: 10),
        LiveList(
          collection: 'users',
          builder: (context, u) => StatGrid({
            'Registered donors': '${u.where((x) => x.s('role') == 'donor').length}',
            'Welfare organizations': '${u.where((x) => x.s('role') == 'organization').length}',
          }),
        ),
        const SectionTitle('Needs your attention'),
        _count('organizations', const {'status': 'pending'}, 'Organizations to verify', 'Organizations'),
        _count('campaigns', const {'status': 'pending'}, 'Campaigns to approve', 'Campaign Approvals'),
        _count('expenses', const {'status': 'pending'}, 'Receipts to review', 'Receipt Verification'),
        _count('expenses', const {'status': 'rejected'}, 'Rejected receipts', 'Receipt Verification'),
        _count('bank_requests', const {'status': 'pending'}, 'Bank accounts to verify', 'Bank & Transfers'),
        _count('donations', const {'paymentStatus': 'pending', 'orgAnswer': 'not_found'}, 'Transfers the organization could not find', 'Bank & Transfers'),
        _count('ai_alerts', const {'status': 'open'}, 'Open AI alerts', 'Suspicious Activity'),
        _count('impact_stories', const {'status': 'pending'}, 'Impact stories to review', 'Impact Stories'),
        _count('complaints', const {'status': 'open'}, 'Open complaints and feedback', 'Complaints'),
      ],
    );
  }
}

/// Runs a decision. When [needsReason] is true the admin must write a reason first.
Future<bool> decide(BuildContext context, String action, Rec data, {required String title, bool needsReason = false}) async {
  var reason = '';
  if (needsReason) {
    final text = await askText(context, title: title, label: 'Reason');
    if (text == null) return false;
    reason = text;
  } else if (!await confirm(context, title, 'This will be recorded in the audit log.')) {
    return false;
  }
  if (!context.mounted) return false;
  return runAction(context, () => store.call(action, {...data, 'reason': reason}), success: 'Done.');
}

class _Organizations extends StatefulWidget {
  const _Organizations();
  @override
  State<_Organizations> createState() => _OrganizationsState();
}

class _OrganizationsState extends State<_Organizations> {
  String _status = 'pending';

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        FilterRow(options: const {'pending': 'Pending', 'approved': 'Approved', 'rejected': 'Rejected', 'suspended': 'Suspended'}, value: _status, onChanged: (v) => setState(() => _status = v)),
        LiveList(
          collection: 'organizations',
          where: {'status': _status},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No organization in this list.', icon: Icons.business_outlined);
            return Column(
              children: [
                for (final o in rows)
                  AppCard(
                    onTap: () => openPage<void>(context, _OrganizationDetails(orgId: o.s('orgId'))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text(o.s('name'), style: boldStyle), Text('Registered ${dateText(o.n('createdAt'))}', style: mutedStyle)],
                          ),
                        ),
                        StatusChip(o.s('status')),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _OrganizationDetails extends StatelessWidget {
  const _OrganizationDetails({required this.orgId});
  final String orgId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Organization')),
      body: LiveDoc(
        collection: 'organizations',
        id: orgId,
        builder: (context, o) {
          if (o == null) return const EmptyState('This organization was not found.');
          final status = o.s('status');
          return PageBody(
            children: [
              Row(children: [Expanded(child: Text(o.s('name'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))), StatusChip(status)]),
              const SizedBox(height: 8),
              Text(o.s('description')),
              if (o.s('rejectionReason').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Notice('Reason: ${o.s('rejectionReason')}', isError: true)),
              const SizedBox(height: 12),
              LiveDoc(
                collection: 'organizations_private',
                id: orgId,
                builder: (context, p) {
                  if (p == null) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppCard(
                        child: Column(
                          children: [
                            InfoRow('Registration number', p.s('registrationNo')),
                            InfoRow('Email', p.s('email')),
                            InfoRow('Phone', p.s('phone')),
                            InfoRow('Address', p.s('address')),
                            InfoRow('Representative', p.s('representative')),
                          ],
                        ),
                      ),
                      const SectionTitle('Registration certificate'),
                      StoredImage(p.s('certificateFileId'), height: 360),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (status != 'approved') FilledButton(onPressed: () => decide(context, 'reviewOrganization', {'orgId': orgId, 'decision': 'approve'}, title: 'Approve organization'), child: const Text('Approve')),
                  if (status == 'pending') OutlinedButton(onPressed: () => decide(context, 'reviewOrganization', {'orgId': orgId, 'decision': 'reject'}, title: 'Reject organization', needsReason: true), child: const Text('Reject')),
                  if (status == 'approved') OutlinedButton(onPressed: () => decide(context, 'reviewOrganization', {'orgId': orgId, 'decision': 'suspend'}, title: 'Suspend organization', needsReason: true), child: const Text('Suspend')),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Campaigns extends StatefulWidget {
  const _Campaigns();
  @override
  State<_Campaigns> createState() => _CampaignsState();
}

class _CampaignsState extends State<_Campaigns> {
  String _status = 'pending';

  Widget _button(BuildContext context, Rec c, String decision, String label, {bool reason = false, bool main = false}) {
    void press() => decide(context, 'reviewCampaign', {'campaignId': c.s('campaignId'), 'decision': decision}, title: '$label campaign', needsReason: reason);
    return main ? FilledButton(onPressed: press, child: Text(label)) : OutlinedButton(onPressed: press, child: Text(label));
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        FilterRow(
          options: const {'pending': 'Pending', 'active': 'Active', 'closed': 'Closed', 'completed': 'Completed', 'hidden': 'Hidden', 'rejected': 'Rejected'},
          value: _status,
          onChanged: (v) => setState(() => _status = v),
        ),
        LiveList(
          collection: 'campaigns',
          where: {'status': _status},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No campaign in this list.', icon: Icons.campaign_outlined);
            return Column(children: [for (final c in rows) _card(context, c)]);
          },
        ),
      ],
    );
  }

  Widget _card(BuildContext context, Rec c) {
    final status = c.s('status');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Expanded(child: Text(c.s('title'), style: boldStyle)), StatusChip(status)]),
          Text(c.s('orgName'), style: mutedStyle),
          const SizedBox(height: 8),
          Text(c.s('description')),
          const SizedBox(height: 6),
          InfoRow('Category', c.s('category')),
          InfoRow('Target', money(c.n('target'))),
          InfoRow('People to support', '${c.n('estimatedBeneficiaries')}'),
          InfoRow('Dates', '${dateText(c.n('startDate'))} to ${dateText(c.n('endDate'))}'),
          if (c.s('rejectionReason').isNotEmpty) InfoRow('Reason', c.s('rejectionReason')),
          if (c.s('documentFileId').isNotEmpty)
            TextButton.icon(
              onPressed: () => openPage<void>(context, Scaffold(appBar: AppBar(title: const Text('Supporting document')), body: PageBody(children: [StoredImage(c.s('documentFileId'), height: 520)]))),
              icon: const Icon(Icons.description_outlined),
              label: const Text('View supporting document'),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (status == 'pending') ...[_button(context, c, 'approve', 'Approve', main: true), _button(context, c, 'reject', 'Reject', reason: true)],
              if (status == 'active') _button(context, c, 'close', 'Close'),
              if (['active', 'closed', 'completed'].contains(status)) _button(context, c, 'hide', 'Hide', reason: true),
              if (status == 'hidden') _button(context, c, 'show', 'Show again', main: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _Transfers extends StatelessWidget {
  const _Transfers();

  Widget _actions(BuildContext context, Rec r) {
    final data = <String, dynamic>{'orgId': r.s('orgId'), 'iban': r.s('iban')};
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton(onPressed: () => decide(context, 'reviewBankAccount', {...data, 'decision': 'approve'}, title: 'Approve bank account'), child: const Text('Approve')),
        OutlinedButton(onPressed: () => decide(context, 'reviewBankAccount', {...data, 'decision': 'reject'}, title: 'Reject bank account', needsReason: true), child: const Text('Reject')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        const SectionTitle('Bank accounts to verify'),
        LiveList(
          collection: 'bank_requests',
          where: const {'status': 'pending'},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No bank account is waiting.', icon: Icons.account_balance_outlined);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Notice('Call the organization on its registered phone number and check that the account title matches its registered name.'),
                for (final r in rows) AccountCard(r, title: r.s('orgName'), status: r.s('status'), actions: _actions(context, r)),
              ],
            );
          },
        ),
        const SectionTitle('Transfers waiting'),
        const Text('The organization normally confirms its own transfers. Decide only when it could not find one.', style: mutedStyle),
        const SizedBox(height: 12),
        LiveList(
          collection: 'donations',
          where: const {'paymentStatus': 'pending'},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No bank transfer is waiting.', icon: Icons.account_balance_outlined);
            return Column(children: [for (final d in rows) TransferCard(d, admin: true)]);
          },
        ),
      ],
    );
  }
}

class _Stories extends StatefulWidget {
  const _Stories();
  @override
  State<_Stories> createState() => _StoriesState();
}

class _StoriesState extends State<_Stories> {
  String _status = 'pending';

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        const Notice('Approve a story only when it protects the people in it: no full names, addresses or documents, and no child whose guardian has not agreed.'),
        FilterRow(options: const {'pending': 'Pending', 'approved': 'Published', 'rejected': 'Rejected'}, value: _status, onChanged: (v) => setState(() => _status = v)),
        LiveList(
          collection: 'impact_stories',
          where: {'status': _status},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No story in this list.', icon: Icons.auto_stories_outlined);
            return Column(
              children: [
                for (final s in rows)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        StoryContent(s),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (s.s('status') == 'pending')
                              FilledButton(onPressed: () => decide(context, 'reviewStory', {'storyId': s.s('storyId'), 'decision': 'approve'}, title: 'Publish story'), child: const Text('Publish')),
                            if (s.s('status') != 'rejected')
                              OutlinedButton(
                                onPressed: () => decide(context, 'reviewStory', {'storyId': s.s('storyId'), 'decision': 'reject'}, title: 'Remove story', needsReason: true),
                                child: Text(s.s('status') == 'pending' ? 'Reject' : 'Remove'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Alerts extends StatefulWidget {
  const _Alerts();
  @override
  State<_Alerts> createState() => _AlertsState();
}

class _AlertsState extends State<_Alerts> {
  String _status = 'open';

  Future<void> _resolve(Rec a) async {
    final note = await askText(context, title: 'Resolve alert', label: 'What did you find?', action: 'Resolve');
    if (note == null || !mounted) return;
    await runAction(context, () => store.call('resolveAlert', {'alertId': a.s('alertId'), 'resolution': note}), success: 'Alert resolved.');
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        const Notice('Alerts are warnings to investigate. They do not prove fraud.'),
        const SectionTitle('Risk scores'),
        LiveList(
          collection: 'risk_scores',
          builder: (context, rows) {
            final list = rows.where((r) => r.n('score') > 0).toList()..sort((a, b) => b.n('score').compareTo(a.n('score')));
            if (list.isEmpty) return const EmptyState('No organization or campaign has an open risk.', icon: Icons.verified_user_outlined);
            return Column(
              children: [
                for (final r in list)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(r.s('name'), style: boldStyle)),
                            Text('${r.n('score')} / 100', style: boldStyle),
                            const SizedBox(width: 10),
                            StatusChip(r.s('level')),
                          ],
                        ),
                        Text(r.s('targetType') == 'campaign' ? 'Campaign' : 'Organization', style: mutedStyle),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        const SectionTitle('Alerts'),
        FilterRow(options: const {'open': 'Open', 'resolved': 'Resolved'}, value: _status, onChanged: (v) => setState(() => _status = v)),
        LiveList(
          collection: 'ai_alerts',
          where: {'status': _status},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No alert in this list.', icon: Icons.check_circle_outline);
            return Column(children: [for (final a in rows) AlertCard(a, onResolve: a.s('status') == 'open' ? () => _resolve(a) : null)]);
          },
        ),
      ],
    );
  }
}

class _Users extends StatefulWidget {
  const _Users();
  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  String _search = '';

  Future<void> _change(Rec u) async {
    final suspend = u.s('status') == 'active';
    final ok = await confirm(context, suspend ? 'Suspend account' : 'Restore account', '${u.s('fullName')} (${u.s('email')})');
    if (!ok || !mounted) return;
    await runAction(context, () => store.call('setUserStatus', {'uid': u.s('uid'), 'status': suspend ? 'suspended' : 'active'}), success: 'Saved.');
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        TextField(onChanged: (v) => setState(() => _search = v.trim().toLowerCase()), decoration: fieldStyle('Search name or email', icon: Icons.search)),
        const SizedBox(height: 12),
        LiveList(
          collection: 'users',
          builder: (context, rows) {
            final shown = rows.where((u) => '${u.s('fullName')} ${u.s('email')}'.toLowerCase().contains(_search)).toList();
            if (shown.isEmpty) return const EmptyState('No user found.');
            return Column(
              children: [
                for (final u in shown)
                  AppCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text(u.s('fullName'), style: boldStyle), Text(u.s('email'), style: mutedStyle), Text('Role: ${u.s('role')}', style: mutedStyle)],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            StatusChip(u.s('status')),
                            if (u.s('role') != 'admin') TextButton(onPressed: () => _change(u), child: Text(u.s('status') == 'active' ? 'Suspend' : 'Restore')),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Complaints extends StatelessWidget {
  const _Complaints();

  Future<void> _reply(BuildContext context, Rec c) async {
    final text = await askText(context, title: 'Reply to donor', label: 'Reply', action: 'Send');
    if (text == null || !context.mounted) return;
    await runAction(context, () => store.call('resolveComplaint', {'complaintId': c.s('complaintId'), 'resolution': text}), success: 'Reply sent.');
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        LiveList(
          collection: 'complaints',
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No feedback or complaint yet.', icon: Icons.feedback_outlined);
            return Column(
              children: [
                for (final c in rows)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [Expanded(child: Text('${c.s('type')}: ${c.s('campaignTitle')}', style: boldStyle)), StatusChip(c.s('status'))]),
                        Text('${c.s('donorName')}, ${dateText(c.n('createdAt'))}', style: mutedStyle),
                        const SizedBox(height: 6),
                        Text(c.s('message')),
                        const SizedBox(height: 8),
                        if (c.s('status') == 'open') OutlinedButton(onPressed: () => _reply(context, c), child: const Text('Reply and resolve')) else Text('Reply: ${c.s('resolution')}', style: boldStyle),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Reports extends StatefulWidget {
  const _Reports();
  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  final Map<String, String> _months = recentMonths();
  late String _month = _months.keys.first;
  String _org = '';

  Future<void> _publish(Rec r) async {
    if (!await confirm(context, 'Publish report', 'Donors and the public will be able to read this report.', action: 'Publish')) return;
    if (!mounted) return;
    await runAction(context, () => store.call('publishReport', {'reportId': r.s('reportId')}), success: 'Report published.');
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        ChoiceInput(label: 'Month', value: _month, options: _months, onChanged: (v) => setState(() => _month = v)),
        LiveList(
          collection: 'organizations',
          where: const {'status': 'approved'},
          builder: (context, rows) => ChoiceInput(label: 'Organization', value: _org, options: {for (final o in rows) o.s('orgId'): o.s('name')}, onChanged: (v) => setState(() => _org = v)),
        ),
        BusyButton(
          label: 'Generate Report',
          icon: Icons.auto_awesome,
          onPressed: _org.isEmpty ? null : () => runAction(context, () => store.call('generateReport', {'month': _month, 'orgId': _org}), success: 'Report ready. Read it before publishing.'),
        ),
        const SectionTitle('Reports'),
        LiveList(
          collection: 'reports',
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No report yet.', icon: Icons.bar_chart);
            return Column(
              children: [
                for (final r in rows) ReportCard(r, extra: r.s('status') == 'draft' ? FilledButton(onPressed: () => _publish(r), child: const Text('Publish')) : null),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AuditLogs extends StatelessWidget {
  const _AuditLogs();

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        const Text('The latest 200 actions. Logs cannot be edited or deleted from the app.', style: mutedStyle),
        const SizedBox(height: 12),
        LiveList(
          collection: 'audit_logs',
          latest: 200,
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No action recorded yet.', icon: Icons.history);
            return Column(
              children: [
                for (final l in rows.take(200))
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.s('action'), style: boldStyle),
                        Text('${l.s('actorName')} (${l.s('actorRole')}), ${dateTimeText(l.n('createdAt'))}', style: mutedStyle),
                        Text('${l.s('targetType')}: ${l.s('targetId')}', style: mutedStyle),
                        if (l.s('oldValue').isNotEmpty || l.s('newValue').isNotEmpty) Text('From "${l.s('oldValue')}" to "${l.s('newValue')}"'),
                        if (l.s('reason').isNotEmpty) Text('Reason: ${l.s('reason')}'),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
