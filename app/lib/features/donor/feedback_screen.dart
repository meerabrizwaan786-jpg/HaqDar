import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/widgets.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, this.campaign});
  final Rec? campaign;
  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _form = GlobalKey<FormState>();
  final _message = TextEditingController();
  String _type = 'Feedback';

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final ok = await runAction(context, () => store.call('submitComplaint', {'type': _type, 'campaignId': widget.campaign?.s('campaignId') ?? '', 'message': _message.text.trim()}), success: 'Sent. You will see the reply here.');
    if (ok && mounted) _message.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Feedback & Complaints')),
      body: PageBody(
        children: [
          Text('About: ${widget.campaign?.s('title') ?? 'General'}', style: boldStyle),
          const SizedBox(height: 12),
          FilterRow(options: const {'Feedback': 'Feedback', 'Complaint': 'Complaint'}, value: _type, onChanged: (v) => setState(() => _type = v)),
          Form(key: _form, child: TextInput('Message', _message, lines: 5)),
          BusyButton(label: 'Send', onPressed: _send),
          const SectionTitle('Sent before'),
          LiveList(
            collection: 'complaints',
            where: {'donorUid': store.account?.uid ?? ''},
            builder: (context, rows) {
              if (rows.isEmpty) return const EmptyState('Nothing sent yet.');
              return Column(
                children: [
                  for (final c in rows)
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [Expanded(child: Text('${c.s('type')}: ${c.s('campaignTitle')}', style: boldStyle)), StatusChip(c.s('status'))]),
                          Text(dateText(c.n('createdAt')), style: mutedStyle),
                          const SizedBox(height: 6),
                          Text(c.s('message')),
                          if (c.s('resolution').isNotEmpty) ...[const SizedBox(height: 6), Text('Reply: ${c.s('resolution')}', style: boldStyle)],
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
