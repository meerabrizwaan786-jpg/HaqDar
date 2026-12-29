import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';

/// The last 12 months, newest first.
Map<String, String> recentMonths() {
  final now = DateTime.now();
  final out = <String, String>{};
  for (var i = 0; i < 12; i++) {
    final d = DateTime(now.year, now.month - i);
    final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    out[key] = monthName(key);
  }
  return out;
}

class OrgReportsPage extends StatefulWidget {
  const OrgReportsPage({super.key, required this.orgId});
  final String orgId;
  @override
  State<OrgReportsPage> createState() => _OrgReportsPageState();
}

class _OrgReportsPageState extends State<OrgReportsPage> {
  final Map<String, String> _months = recentMonths();
  late String _month = _months.keys.first;
  String _campaign = '';

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        ChoiceInput(label: 'Month', value: _month, options: _months, onChanged: (v) => setState(() => _month = v)),
        LiveList(
          collection: 'campaigns',
          where: {'orgId': widget.orgId},
          builder: (context, rows) => ChoiceInput(label: 'Campaign', value: _campaign, options: {'': 'All campaigns', for (final c in rows) c.s('campaignId'): c.s('title')}, onChanged: (v) => setState(() => _campaign = v)),
        ),
        BusyButton(
          label: 'Generate Report',
          icon: Icons.auto_awesome,
          onPressed: () => runAction(context, () => store.call('generateReport', {'month': _month, 'campaignId': _campaign}), success: 'Report ready. The admin will review it before it is public.'),
        ),
        const SectionTitle('Reports'),
        LiveList(
          collection: 'reports',
          where: {'orgId': widget.orgId},
          builder: (context, rows) => rows.isEmpty ? const EmptyState('Choose a month and press Generate Report.', icon: Icons.bar_chart) : Column(children: [for (final r in rows) ReportCard(r)]),
        ),
      ],
    );
  }
}
