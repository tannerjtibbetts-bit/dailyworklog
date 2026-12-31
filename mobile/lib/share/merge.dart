// Putting two people's changes together. [base] is what both started from, [mine] and [theirs] the two
// changed copies. Different things changed: both are kept. The same thing changed: mine wins (it is the
// later change, made on this device just now).
import 'dart:convert';

/// Marks "not there" (a key or item that was removed), different from null.
const Object absent = _Absent();

class _Absent {
  const _Absent();
}

bool same(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !same(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!same(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  return a == b;
}

Object? merge(Object? base, Object? mine, Object? theirs) {
  if (same(mine, theirs)) return mine;
  if (same(base, mine)) return theirs;
  if (same(base, theirs)) return mine;
  // Removed on one side but changed on the other: the change stays.
  if (identical(mine, absent)) return theirs;
  if (identical(theirs, absent)) return mine;
  if (mine is Map && theirs is Map) return _maps(base is Map ? base : const {}, mine, theirs);
  if (mine is List && theirs is List) return _lists(base is List ? base : const [], mine, theirs);
  return mine;
}

Map<String, Object?> _maps(Map base, Map mine, Map theirs) {
  final out = <String, Object?>{};
  for (final k in {...theirs.keys, ...mine.keys}) {
    final b = base.containsKey(k) ? base[k] : absent;
    final m = mine.containsKey(k) ? mine[k] : absent;
    final t = theirs.containsKey(k) ? theirs[k] : absent;
    final r = merge(b, m, t);
    if (!identical(r, absent)) out['$k'] = r;
  }
  return out;
}

/// The key of a list item: its id (or photo file name), else the item itself.
String _key(Object? v) {
  if (v is Map) {
    final id = v['id'] ?? v['file'];
    if (id is String && id.isNotEmpty) return 'id:$id';
  }
  return 'v:${jsonEncode(v)}';
}

/// Lists merge item by item: things added on either side are kept, things removed on one side (and not
/// changed on the other) go, and changed items merge. Order follows theirs, with my new items placed after
/// the item they followed in mine.
List<Object?> _lists(List base, List mine, List theirs) {
  Map<String, Object?> byKey(List l) => {for (final v in l) _key(v): v};
  final b = byKey(base), m = byKey(mine), t = byKey(theirs);
  final keep = <String, Object?>{};
  for (final k in {...t.keys, ...m.keys}) {
    final r = merge(
      b.containsKey(k) ? b[k] : absent,
      m.containsKey(k) ? m[k] : absent,
      t.containsKey(k) ? t[k] : absent,
    );
    if (!identical(r, absent)) keep[k] = r;
  }
  final order = <String>[
    for (final k in t.keys)
      if (keep.containsKey(k)) k,
  ];
  final mineKeys = m.keys.toList();
  for (var i = 0; i < mineKeys.length; i++) {
    final k = mineKeys[i];
    if (order.contains(k) || !keep.containsKey(k)) continue;
    var at = 0;
    for (var j = i - 1; j >= 0; j--) {
      final p = order.indexOf(mineKeys[j]);
      if (p >= 0) {
        at = p + 1;
        break;
      }
    }
    order.insert(at, k);
  }
  return [for (final k in order) keep[k]];
}

/// A deep copy of plain JSON (maps, lists, strings, numbers, bools).
Object? copyJson(Object? v) => v == null ? null : jsonDecode(jsonEncode(v));
