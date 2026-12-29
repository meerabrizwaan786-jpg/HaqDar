import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/widgets.dart';

class BeneficiariesPage extends StatelessWidget {
  const BeneficiariesPage({super.key, required this.orgId});
  final String orgId;

  Future<void> _delete(BuildContext context, Rec b) async {
    if (!await confirm(context, 'Delete record', 'Delete ${b.s('internalRef')}? This cannot be undone.', action: 'Delete')) return;
    if (!context.mounted) return;
    await runAction(context, () => store.call('deleteBeneficiary', {'beneficiaryId': b.s('beneficiaryId')}), success: 'Record deleted.');
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        const Notice('These records are private. They are never shown to donors or the public.', icon: Icons.lock_outline),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: () => openPage<void>(context, BeneficiaryForm(orgId: orgId)), icon: const Icon(Icons.person_add_alt), label: const Text('Add Beneficiary')),
        ),
        const SizedBox(height: 14),
        LiveList(
          collection: 'beneficiaries',
          where: {'orgId': orgId},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('No beneficiary recorded yet.', icon: Icons.groups_outlined);
            return Column(
              children: [
                for (final b in rows)
                  AppCard(
                    onTap: () => openPage<void>(context, BeneficiaryForm(orgId: orgId, old: b)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.s('internalRef'), style: boldStyle),
                              Text('${b.s('category')}, ${dateText(b.n('supportDate'))}', style: mutedStyle),
                              Text('${b.s('campaignTitle')}: ${b.s('details')}'),
                              const SizedBox(height: 6),
                              StatusChip(b.s('status')),
                            ],
                          ),
                        ),
                        IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(context, b)),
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

class BeneficiaryForm extends StatefulWidget {
  const BeneficiaryForm({super.key, required this.orgId, this.old});
  final String orgId;
  final Rec? old;
  @override
  State<BeneficiaryForm> createState() => _BeneficiaryFormState();
}

class _BeneficiaryFormState extends State<BeneficiaryForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _ref = TextEditingController(text: widget.old?.s('internalRef') ?? '');
  late final TextEditingController _details = TextEditingController(text: widget.old?.s('details') ?? '');
  late String _campaign = widget.old?.s('campaignId') ?? '';
  late String _category = widget.old?.s('category') ?? categories.first;
  late String _status = widget.old?.s('status') ?? 'Recorded';
  late DateTime _date = widget.old == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(widget.old!.n('supportDate'));

  @override
  void dispose() {
    _ref.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_campaign.isEmpty) {
      showMessage(context, 'Choose a campaign.', isError: true);
      return;
    }
    final ok = await runAction(
      context,
      () => store.call('saveBeneficiary', {
        if (widget.old != null) 'beneficiaryId': widget.old!.s('beneficiaryId'),
        'campaignId': _campaign,
        'internalRef': _ref.text.trim(),
        'category': _category,
        'supportDate': _date.millisecondsSinceEpoch,
        'details': _details.text.trim(),
        'status': _status,
      }),
      success: 'Beneficiary saved.',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.old == null ? 'Add Beneficiary' : 'Edit Beneficiary')),
      body: PageBody(
        maxWidth: 560,
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                TextInput('Name or internal reference', _ref, hint: 'Family 12'),
                LiveList(
                  collection: 'campaigns',
                  where: {'orgId': widget.orgId},
                  builder: (context, rows) => ChoiceInput(label: 'Campaign', value: _campaign, options: {for (final c in rows) c.s('campaignId'): c.s('title')}, onChanged: (v) => setState(() => _campaign = v)),
                ),
                ChoiceInput(label: 'Assistance category', value: _category, options: categoryOptions, onChanged: (v) => setState(() => _category = v)),
                DateInput(label: 'Support date', value: _date, onChanged: (v) => setState(() => _date = v)),
                TextInput('Assistance details', _details, lines: 3),
                ChoiceInput(label: 'Status', value: _status, options: const {'Recorded': 'Recorded', 'Verified by organization': 'Verified by organization'}, onChanged: (v) => setState(() => _status = v)),
              ],
            ),
          ),
          BusyButton(label: 'Save', onPressed: _save),
        ],
      ),
    );
  }
}
