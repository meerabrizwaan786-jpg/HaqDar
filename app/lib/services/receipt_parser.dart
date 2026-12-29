/// Values found on a receipt. Staff always check them before submitting.
class ReceiptData {
  const ReceiptData({this.vendor = '', this.date, this.total = 0, this.invoiceNo = ''});
  final String vendor;
  final DateTime? date;
  final int total;
  final String invoiceNo;

  bool get isEmpty => vendor.isEmpty && date == null && total == 0 && invoiceNo.isEmpty;
}

final RegExp _amount = RegExp(r'\d{1,3}(?:,\d{2,3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?');
final RegExp _totalWord = RegExp(r'\b(grand\s*total|net\s*(total|amount|payable)|total\s*(amount|bill|payable)?|amount(\s*(due|payable))?|payable)\b', caseSensitive: false);
final RegExp _notTotal = RegExp(r'sub\s*-?\s*total|total\s*(items?|qty|quantity|discount|tax|gst)', caseSensitive: false);
final RegExp _invoice = RegExp(r'\b(?:invoice|inv|bill|receipt|slip)\s*(?:no|number|num|#)?\s*[.:#-]*\s*([A-Z]{0,5}[-/]?\d[A-Z0-9/-]*)', caseSensitive: false);
final RegExp _dayFirst = RegExp(r'\b(\d{1,2})[-/. ](\d{1,2})[-/. ](\d{4}|\d{2})\b');
final RegExp _yearFirst = RegExp(r'\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b');
final RegExp _named = RegExp(r'\b(\d{1,2})[- ]?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[-, ]*(\d{4}|\d{2})\b', caseSensitive: false);

ReceiptData parseReceipt(String text) {
  final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  return ReceiptData(vendor: _findVendor(lines), date: _findDate(text), total: _findTotal(lines), invoiceNo: _findInvoice(lines));
}

int _lastAmount(String line) {
  final found = _amount.allMatches(line).map((m) => double.tryParse(m.group(0)!.replaceAll(',', '')) ?? 0).where((v) => v > 0).toList();
  return found.isEmpty ? 0 : found.last.round();
}

int _findTotal(List<String> lines) {
  var plain = 0;
  var strong = 0;
  for (var i = 0; i < lines.length; i++) {
    final match = _totalWord.firstMatch(lines[i]);
    if (match == null || _notTotal.hasMatch(lines[i])) continue;
    var value = _lastAmount(lines[i].substring(match.end));
    if (value == 0 && i + 1 < lines.length && RegExp(r'^(rs\.?|pkr)?\s*[\d,.]+\s*(/-)?$', caseSensitive: false).hasMatch(lines[i + 1])) value = _lastAmount(lines[i + 1]);
    if (value == 0) continue;
    if (RegExp(r'grand|net|payable|due', caseSensitive: false).hasMatch(match.group(0)!)) {
      strong = value;
    } else if (value > plain) {
      plain = value;
    }
  }
  if (strong > 0) return strong;
  if (plain > 0) return plain;
  // Payment slips often have no "Total". The amount in words is safest, because ₹ is easily read as a digit.
  final words = _amountInWords(lines);
  return words > 0 ? words : _amountWithCurrency(lines);
}

const Map<String, int> _numberWords = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, //
  'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fourty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
};
const Map<String, int> _scaleWords = {'thousand': 1000, 'lakh': 100000, 'lac': 100000, 'million': 1000000, 'crore': 10000000};

/// Reads lines such as "Rupees Four Thousand Only". Returns 0 when there is no such line.
int _amountInWords(List<String> lines) {
  for (final line in lines) {
    final text = line.toLowerCase();
    if (!RegExp(r'\b(rupees|only)\b').hasMatch(text)) continue;
    var total = 0;
    var part = 0;
    for (final word in text.split(RegExp(r'[^a-z]+'))) {
      if (word == 'paisa' || word == 'paise') break;
      if (_numberWords.containsKey(word)) {
        part += _numberWords[word]!;
      } else if (word == 'hundred') {
        part = (part == 0 ? 1 : part) * 100;
      } else if (_scaleWords.containsKey(word)) {
        total += (part == 0 ? 1 : part) * _scaleWords[word]!;
        part = 0;
      }
    }
    if (total + part > 0) return total + part;
  }
  return 0;
}

/// Uses an amount written with Rs or PKR. Many different amounts mean an item list, so nothing is guessed then.
int _amountWithCurrency(List<String> lines) {
  final skip = RegExp(r'fee|charge|balance|discount|tax|gst|change|saved|rate', caseSensitive: false);
  final found = <int>{};
  for (final line in lines) {
    if (skip.hasMatch(line)) continue;
    for (final m in RegExp(r'(?:\brs\.?|\bpkr|₹|¥)\s*(\d[\d,]*(?:\.\d{1,2})?)', caseSensitive: false).allMatches(line)) {
      final value = (double.tryParse(m.group(1)!.replaceAll(',', '')) ?? 0).round();
      if (value > 0) found.add(value);
    }
  }
  return found.isEmpty || found.length > 2 ? 0 : found.reduce((a, b) => a > b ? a : b);
}

String _findInvoice(List<String> lines) {
  for (final line in lines) {
    final m = _invoice.firstMatch(line);
    if (m != null) return m.group(1)!.toUpperCase();
  }
  return '';
}

DateTime? _findDate(String text) {
  DateTime? make(int year, int month, int day) {
    final y = year < 100 ? 2000 + year : year;
    if (y < 2000 || y > 2100 || month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(y, month, day);
  }

  final a = _yearFirst.firstMatch(text);
  if (a != null) return make(int.parse(a.group(1)!), int.parse(a.group(2)!), int.parse(a.group(3)!));
  final b = _dayFirst.firstMatch(text);
  if (b != null) return make(int.parse(b.group(3)!), int.parse(b.group(2)!), int.parse(b.group(1)!));
  final c = _named.firstMatch(text);
  if (c != null) {
    const names = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
    return make(int.parse(c.group(3)!), names.indexOf(c.group(2)!.toLowerCase()) + 1, int.parse(c.group(1)!));
  }
  return null;
}

String _findVendor(List<String> lines) {
  final skip = RegExp(r'invoice|receipt|bill|date|cash memo|welcome|tel|phone|ntn|strn|www', caseSensitive: false);
  for (final line in lines.take(5)) {
    final letters = line.replaceAll(RegExp(r'[^A-Za-z]'), '').length;
    if (letters >= 3 && letters * 2 >= line.length && !skip.hasMatch(line)) return line;
  }
  return '';
}
