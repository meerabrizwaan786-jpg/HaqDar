import '../core/format.dart';
import '../core/rows.dart';

/// The same rules as functions/src/logic.js, used only in demo mode.
const Map<String, int> alertPoints = {'duplicate': 40, 'mismatch': 30, 'over_balance': 30, 'unusual': 20, 'pattern': 20, 'repeated_rejections': 15};

const Map<String, List<String>> _keywords = {
  'Food & Grocery': ['grocery', 'ration', 'food', 'flour', 'atta', 'rice', 'chawal', 'sugar', 'cooking oil', 'mart', 'kiryana', 'daal', 'bakery'],
  'Medical Assistance': ['medical', 'pharmacy', 'medicine', 'hospital', 'clinic', 'tablet', 'syrup', 'surgical', 'dawai', 'lab test'],
  'Education': ['book', 'stationery', 'school', 'uniform', 'notebook', 'pencil', 'tuition', 'kitab'],
  'Orphan Support': ['orphan', 'yateem', 'orphanage'],
  'Emergency Relief': ['tent', 'blanket', 'flood', 'rescue', 'relief', 'kambal'],
  'Clean Water': ['water', 'hand pump', 'filter', 'boring', 'tanker', 'pani'],
};

String suggestCategory(String text) {
  final t = text.toLowerCase();
  var best = 'Other';
  var score = 0;
  _keywords.forEach((category, words) {
    final n = words.where(t.contains).length;
    if (n > score) {
      best = category;
      score = n;
    }
  });
  return best;
}

String normalize(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

bool isUnusual(int amount, List<int> history) {
  if (history.length < 5) return false;
  final mean = history.reduce((a, b) => a + b) / history.length;
  final variance = history.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) / history.length;
  final sorted = List<int>.from(history)..sort();
  final median = sorted[sorted.length ~/ 2];
  final gap = amount - mean;
  return gap > 0 && gap * gap > 9 * variance && amount > 2 * median;
}

List<Rec> detectAlerts({required Rec expense, required Rec receipt, required Rec campaign, required List<Rec> otherReceipts, required List<Rec> orgExpenses, required int balanceBefore}) {
  final out = <Rec>[];
  void add(String type, String details) => out.add({'type': type, 'details': details, 'points': alertPoints[type]});
  final id = expense.s('expenseId');
  final others = otherReceipts.where((r) => r.s('expenseId') != id);
  final sameImage = others.where((r) => r.s('sha256') == receipt.s('sha256')).toList();
  final sameInvoice = others.where((r) => receipt.s('invoiceKey').isNotEmpty && r.s('invoiceKey') == receipt.s('invoiceKey')).toList();
  if (sameImage.isNotEmpty) {
    add('duplicate', 'The same receipt image was already used for expense ${sameImage.first.s('expenseId')}.');
  } else if (sameInvoice.isNotEmpty) {
    add('duplicate', 'The same vendor and invoice number was already used for expense ${sameInvoice.first.s('expenseId')}.');
  }
  final total = receipt.row('ocr').n('total');
  final amount = expense.n('amount');
  if (total > 0 && total != amount) add('mismatch', 'The receipt shows ${money(total)} but ${money(amount)} was entered.');
  if (amount > balanceBefore) add('over_balance', 'The expense is ${money(amount)} but only ${money(balanceBefore < 0 ? 0 : balanceBefore)} was available.');
  final history = orgExpenses.where((e) => e.s('expenseId') != id && e.s('category') == expense.s('category') && e.s('status') != 'rejected').map((e) => e.n('amount')).toList();
  if (isUnusual(amount, history)) add('unusual', "${money(amount)} is far above this organization's usual ${expense.s('category')} expenses.");
  const day = 24 * 3600 * 1000;
  final now = DateTime.now().millisecondsSinceEpoch;
  final recent = orgExpenses.where((e) => e.s('campaignId') == campaign.s('campaignId') && e.s('expenseId') != id && now - e.n('createdAt') < day).length + 1;
  if (recent >= 5 && campaign.n('endDate') - now < 3 * day) add('pattern', '$recent expenses were recorded within 24 hours, close to the campaign deadline.');
  return out;
}

Rec riskOf(List<Rec> openAlerts) {
  final total = sumOf(openAlerts, 'points');
  final score = total > 100 ? 100 : total;
  return {'score': score, 'level': score >= 60 ? 'High' : (score >= 30 ? 'Medium' : 'Low')};
}

final RegExp _urdu = RegExp(r'\b(mera|meri|mere|mein|main|kitna|kitne|kitni|kahan|kaha|hua|hui|hai|hain|ka|ki|ke|kya|paisa|paise|paisay|kharch|bacha|baqi|abhi)\b', caseSensitive: false);

String detectIntent(String question) {
  final t = question.toLowerCase();
  bool has(List<String> words) => words.any(t.contains);
  if (has(['other donor', 'another donor', 'someone else', 'dusre donor', 'doosre donor', 'kisi aur', 'donor list', 'who donated', 'kis ne donate', 'kisne donate'])) return 'private';
  if (has(['pending', 'review mein', 'in review'])) return 'pending';
  if (has(['verif', 'approve', 'tasdeeq'])) return 'verified';
  if (has(['my donation', 'i donate', 'i give', 'meri donation', 'mera donation', 'maine', 'main ne', 'did i'])) return 'mine';
  if (has(['balance', 'remaining', 'left', 'bacha', 'baqi', 'bache'])) return 'balance';
  if (has(['receipt', 'where', 'kahan', 'spent', 'spend', 'kharch', 'expense', 'used'])) return 'spending';
  if (has(['target', 'collected', 'raised', 'progress', 'jama', 'goal', 'percent', 'kitna hua'])) return 'progress';
  if (has(['deadline', 'end date', 'kab khatam', 'kab tak', 'when'])) return 'deadline';
  if (has(['campaign', 'donation', 'organization', 'summary', 'status', 'update'])) return 'summary';
  return 'unknown';
}

Rec answerQuestion({required String question, required Rec campaign, required List<Rec> expenses, required List<Rec> myDonations}) {
  final ur = _urdu.hasMatch(question);
  final c = campaign;
  final title = c.s('title');
  final verifiedMoney = money(c.n('verifiedTotal'));
  final pendingMoney = money(c.n('pendingTotal'));
  final verified = expenses.where((e) => e.s('status') == 'verified').toList();
  final pending = expenses.where((e) => e.s('status') == 'pending' || e.s('status') == 'correction').toList();
  List<Rec> records(List<Rec> list) => list.take(5).map<Rec>((e) => {'type': 'expense', 'id': e.s('expenseId'), 'label': '${e.s('description')}: ${money(e.n('amount'))}'}).toList();
  final campaignRecord = <Rec>[
    {'type': 'campaign', 'id': c.s('campaignId'), 'label': title},
  ];
  Rec reply(String en, String roman, List<Rec> list) => {'answer': ur ? roman : en, 'records': list};

  switch (detectIntent(question)) {
    case 'private':
      return reply('I can only share your own donations and public campaign records, not details about other donors.', 'Main sirf aap ki apni donations aur campaign ke public records bata sakta hoon, doosre donors ki details nahi.', []);
    case 'verified':
      return reply('In $title, expenses of $verifiedMoney are verified. Another $pendingMoney is still pending.', '$title mein $verifiedMoney ka expense verify ho chuka hai. $pendingMoney abhi pending hai.', [...records(verified), ...campaignRecord]);
    case 'pending':
      return reply('In $title, expenses of $pendingMoney are pending admin review.', '$title mein $pendingMoney ke expenses abhi admin review mein pending hain.', [...records(pending), ...campaignRecord]);
    case 'mine':
      final ok = myDonations.where((d) => d.s('paymentStatus') == 'successful').toList();
      final total = money(sumOf(ok, 'amount'));
      if (ok.isEmpty) return reply('You have no successful donation to $title yet.', '$title mein abhi aap ki koi successful donation nahi hai.', []);
      return reply('You have donated $total to $title in ${ok.length} donation(s).', 'Aap ne $title mein ${ok.length} donation(s) se $total diye hain.', ok.take(5).map<Rec>((d) => {'type': 'donation', 'id': d.s('donationId'), 'label': 'Donation: ${money(d.n('amount'))}'}).toList());
    case 'balance':
      return reply('The available balance of $title is ${money(c.available)}, after verified and pending expenses.', '$title ka available balance ${money(c.available)} hai. Is mein se verified aur pending expenses minus ho chuke hain.', campaignRecord);
    case 'spending':
      final all = [...verified, ...pending];
      if (all.isEmpty) return reply('No expense has been recorded for $title yet.', '$title mein abhi koi expense record nahi hua.', campaignRecord);
      final by = totalsByCategory(all);
      final text = by.entries.map((e) => '${e.key}: ${money(e.value)}').join(', ');
      return reply('Recorded spending in $title: $text. Of this, $verifiedMoney is verified and $pendingMoney is pending.', '$title mein recorded kharch: $text. Is mein se $verifiedMoney verified aur $pendingMoney pending hai.', records(all));
    case 'progress':
      return reply('$title has collected ${money(c.n('collected'))} of its ${money(c.n('target'))} target (${percent(c.progress)}).', '$title mein ${money(c.n('target'))} ke target mein se ${money(c.n('collected'))} jama hue hain (${percent(c.progress)}).', campaignRecord);
    case 'deadline':
      final d = dateText(c.n('endDate'));
      return reply('$title ends on $d.', '$title ki aakhri tareekh $d hai.', campaignRecord);
    case 'summary':
      return reply('$title: collected ${money(c.n('collected'))} of ${money(c.n('target'))}, verified expenses $verifiedMoney, pending $pendingMoney, available balance ${money(c.available)}.',
          '$title: ${money(c.n('target'))} mein se ${money(c.n('collected'))} jama hue. Verified expenses $verifiedMoney, pending $pendingMoney, available balance ${money(c.available)}.', campaignRecord);
    default:
      return reply('I could not find a record that answers this. You can ask about donations, expenses, balance, progress or the deadline.', 'Is sawal ka jawab mujhe records mein nahi mila. Aap donations, expenses, balance, progress ya deadline ke baare mein pooch sakte hain.', []);
  }
}

/// Largest category first.
Map<String, int> totalsByCategory(Iterable<Rec> expenses) {
  final by = <String, int>{};
  for (final e in expenses) {
    by[e.s('category')] = (by[e.s('category')] ?? 0) + e.n('amount');
  }
  final entries = by.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return Map<String, int>.fromEntries(entries);
}

Rec buildReport(String month, List<Rec> donations, List<Rec> expenses) {
  final d = donations.where((x) => x.s('paymentStatus') == 'successful' && monthKey(x.n('createdAt')) == month).toList();
  final e = expenses.where((x) => x.s('status') != 'rejected' && monthKey(x.n('createdAt')) == month).toList();
  final received = sumOf(d, 'amount');
  final total = sumOf(e, 'amount');
  final verified = sumOf(e.where((x) => x.s('status') == 'verified'), 'amount');
  return {
    'totals': <String, dynamic>{'donations': received, 'donationCount': d.length, 'expenses': total, 'verified': verified, 'pending': total - verified, 'byCategory': totalsByCategory(e)},
    'summary': 'In ${monthName(month)}, ${money(received)} was received in ${d.length} donation(s). Expenses of ${money(total)} were recorded: ${money(verified)} is verified and ${money(total - verified)} is pending.',
  };
}
