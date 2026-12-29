const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const List<String> _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December', //
];

String money(num amount) {
  final digits = amount.round().abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return '${amount < 0 ? '-' : ''}Rs. $digits';
}

String dateText(int millis) {
  if (millis <= 0) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String dateTimeText(int millis) {
  if (millis <= 0) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${dateText(millis)}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "2026-12" for a time, using Pakistan time like the server does.
String monthKey(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).add(const Duration(hours: 5));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

String monthName(String key) {
  final parts = key.split('-');
  if (parts.length != 2) return key;
  final m = int.tryParse(parts[1]) ?? 0;
  return m < 1 || m > 12 ? key : '${_fullMonths[m - 1]} ${parts[0]}';
}

String percent(num value) => '${(value * 100).floor()}%';
