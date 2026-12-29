import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';

class OrgCampaignsPage extends StatelessWidget {
  const OrgCampaignsPage({super.key, required this.orgId});
  final String orgId;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: () => openPage<void>(context, const CampaignForm()), icon: const Icon(Icons.add), label: const Text('Create Campaign')),
        ),
        const SizedBox(height: 14),
        LiveList(
          collection: 'campaigns',
          where: {'orgId': orgId},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('You have no campaign yet. Press Create Campaign to add one.', icon: Icons.campaign_outlined);
            return Column(children: [for (final c in rows) _card(context, c)]);
          },
        ),
      ],
    );
  }

  Widget _card(BuildContext context, Rec c) {
    return AppCard(
      onTap: () => openPage<void>(context, CampaignDetails(campaignId: c.s('campaignId'))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Expanded(child: Text(c.s('title'), style: boldStyle)), StatusChip(c.s('status'))]),
          const SizedBox(height: 8),
          ProgressLine(c.progress),
          InfoRow('Collected', '${money(c.n('collected'))} of ${money(c.n('target'))}'),
          InfoRow('Available balance', money(c.available)),
          InfoRow('Deadline', dateText(c.n('endDate'))),
          if (c.s('rejectionReason').isNotEmpty) Notice('Reason: ${c.s('rejectionReason')}', isError: true),
          if (c.s('status') == 'rejected') OutlinedButton(onPressed: () => openPage<void>(context, CampaignForm(old: c)), child: const Text('Edit and submit again')),
        ],
      ),
    );
  }
}

class CampaignForm extends StatefulWidget {
  const CampaignForm({super.key, this.old});

  /// A rejected campaign that is being corrected.
  final Rec? old;
  @override
  State<CampaignForm> createState() => _CampaignFormState();
}

class _CampaignFormState extends State<CampaignForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(text: widget.old?.s('title') ?? '');
  late final TextEditingController _purpose = TextEditingController(text: widget.old?.s('purpose') ?? '');
  late final TextEditingController _story = TextEditingController(text: widget.old?.s('description') ?? '');
  late final TextEditingController _target = TextEditingController(text: widget.old == null ? '' : '${widget.old!.n('target')}');
  late final TextEditingController _people = TextEditingController(text: widget.old == null ? '' : '${widget.old!.n('estimatedBeneficiaries')}');
  late String _category = widget.old?.s('category') ?? categories.first;
  DateTime _start = DateTime.now();
  DateTime _end = DateTime.now().add(const Duration(days: 30));
  PickedImage? _image;
  PickedImage? _document;

  @override
  void dispose() {
    for (final c in [_title, _purpose, _story, _target, _people]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_end.isAfter(_start)) {
      showMessage(context, 'The end date must be after the start date.', isError: true);
      return;
    }
    if (_document == null && widget.old == null) {
      showMessage(context, 'Add a supporting document, for example a photo of the plan or an approval letter.', isError: true);
      return;
    }
    final ok = await runAction(
      context,
      () => store.call('createCampaign', {
        if (widget.old != null) 'campaignId': widget.old!.s('campaignId'),
        'title': _title.text.trim(),
        'category': _category,
        'purpose': _purpose.text.trim(),
        'description': _story.text.trim(),
        'target': amountOf(_target),
        'estimatedBeneficiaries': amountOf(_people),
        'startDate': _start.millisecondsSinceEpoch,
        'endDate': _end.millisecondsSinceEpoch,
        if (_image != null) 'image': _image!.toData(),
        if (_document != null) 'document': _document!.toData(),
      }),
      success: 'Campaign sent to the admin for approval.',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.old == null ? 'Create Campaign' : 'Edit Campaign')),
      body: PageBody(
        maxWidth: 600,
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                TextInput('Campaign title', _title),
                ChoiceInput(label: 'Category', value: _category, options: categoryOptions, onChanged: (v) => setState(() => _category = v)),
                TextInput('Purpose of donation', _purpose, hint: 'Books and bags for 100 students'),
                TextInput('Campaign story', _story, lines: 4),
                TextInput('Donation target in rupees', _target, keyboard: TextInputType.number, check: checkAmount),
                TextInput('Estimated beneficiaries', _people, keyboard: TextInputType.number, check: checkAmount),
                DateInput(label: 'Start date', value: _start, onChanged: (v) => setState(() => _start = v)),
                DateInput(label: 'End date', value: _end, first: DateTime.now(), onChanged: (v) => setState(() => _end = v)),
              ],
            ),
          ),
          ImageInput(label: 'Campaign image (optional)', help: 'Do not show beneficiaries without their permission.', image: _image, onPicked: (v) => setState(() => _image = v)),
          ImageInput(label: widget.old == null ? 'Supporting document' : 'Supporting document (only if changed)', help: 'Seen by the admin only.', image: _document, onPicked: (v) => setState(() => _document = v)),
          BusyButton(label: 'Submit for Approval', onPressed: _submit),
        ],
      ),
    );
  }
}
