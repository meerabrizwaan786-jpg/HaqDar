/// One database record. Times are stored as milliseconds and money as whole rupees.
typedef Rec = Map<String, dynamic>;

extension RowRead on Map<String, dynamic> {
  String s(String key) => (this[key] ?? '').toString();
  int n(String key) {
    final v = this[key];
    return v is num ? v.round() : 0;
  }

  bool yes(String key) => this[key] == true;
  Rec row(String key) {
    final v = this[key];
    return v is Map ? toRow(v) : <String, dynamic>{};
  }

  List<Rec> rows(String key) {
    final v = this[key];
    return v is List ? v.whereType<Map>().map(toRow).toList() : <Rec>[];
  }

  /// Money the campaign still has after verified and pending expenses.
  int get available => n('collected') - n('verifiedTotal') - n('pendingTotal');
  int get stillNeeded => n('target') > n('collected') ? n('target') - n('collected') : 0;
  double get progress => n('target') == 0 ? 0 : (n('collected') / n('target')).clamp(0, 1).toDouble();
  bool get acceptsDonations => s('status') == 'active' && n('endDate') > DateTime.now().millisecondsSinceEpoch;
}

/// Platform channels return loosely typed maps; this makes them safe to use.
Rec toRow(Map<dynamic, dynamic> m) => m.map((k, v) => MapEntry(k.toString(), _clean(v)));

dynamic _clean(dynamic v) {
  if (v is Map) return toRow(v);
  if (v is List) return v.map(_clean).toList();
  return v;
}

List<Rec> newestFirst(List<Rec> list) {
  final copy = List<Rec>.from(list);
  copy.sort((a, b) => b.n('createdAt').compareTo(a.n('createdAt')));
  return copy;
}

int sumOf(Iterable<Rec> list, String key) => list.fold<int>(0, (t, r) => t + r.n(key));
