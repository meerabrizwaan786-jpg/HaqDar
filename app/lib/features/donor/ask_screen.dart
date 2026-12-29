import 'package:flutter/material.dart';

import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'campaign_screens.dart';
import 'donations_screen.dart';

/// AI transparency assistant. Answers come from campaign records only.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, required this.campaign});
  final Rec campaign;
  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _Message {
  const _Message(this.text, {this.mine = false, this.records = const [], this.byClaude = false});
  final String text;
  final bool mine;
  final List<Rec> records;
  final bool byClaude;
}

class _AskScreenState extends State<AskScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Message> _messages = [];
  bool _busy = false;

  static const List<String> _examples = ['Kitna expense verify hua?', 'What is the available balance?', 'Paise kahan kharch hue?', 'How much did I donate?'];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  Future<void> _ask(String text) async {
    final question = text.trim();
    if (question.isEmpty || _busy) return;
    setState(() {
      _messages.add(_Message(question, mine: true));
      _busy = true;
      _input.clear();
    });
    _toEnd();
    _Message reply;
    try {
      final r = await store.call('askAssistant', {'campaignId': widget.campaign.s('campaignId'), 'question': question});
      reply = _Message(r.s('answer'), records: r.rows('records'), byClaude: r.s('source') == 'claude');
    } catch (e) {
      reply = _Message(e is AppException ? e.message : 'The assistant is not available. Please try again.');
    }
    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _busy = false;
    });
    _toEnd();
  }

  void _open(Rec record) {
    switch (record.s('type')) {
      case 'expense':
        openPage<void>(context, ExpenseDetails(expenseId: record.s('id')));
      case 'donation':
        openPage<void>(context, DonationDetails(donationId: record.s('id')));
      default:
        Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ask')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(widget.campaign.s('title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      const Text('Ask in English or Roman Urdu. Answers use recorded data only.', style: mutedStyle),
                      const SizedBox(height: 14),
                      if (_messages.isEmpty)
                        Wrap(spacing: 8, runSpacing: 8, children: [for (final q in _examples) ActionChip(label: Text(q), onPressed: () => _ask(q))]),
                      for (final m in _messages) _bubble(m),
                      if (_busy) const Padding(padding: EdgeInsets.all(8), child: Text('Checking records...', style: mutedStyle)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(
                    children: [
                      Expanded(child: TextField(controller: _input, maxLength: 300, onSubmitted: _ask, textInputAction: TextInputAction.send, decoration: fieldStyle('Type your question').copyWith(counterText: ''))),
                      const SizedBox(width: 8),
                      IconButton.filled(tooltip: 'Send', onPressed: _busy ? null : () => _ask(_input.text), icon: const Icon(Icons.send)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubble(_Message m) {
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: m.mine ? AppColors.soft : const Color(0xFFF2F4F3), borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.text),
            if (m.byClaude) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Written by Claude AI from the campaign records', style: mutedStyle)),
            if (m.records.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Records used', style: mutedStyle),
              for (final r in m.records)
                TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                  onPressed: () => _open(r),
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: Text(r.s('label')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
