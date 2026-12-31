// A shared project in pieces: 'head' (everything but the days) and one piece per day ('log:<id>').
// Private things stay on this device and are never put in a piece.
import '../data/models.dart';
import 'merge.dart';

/// Kept only on this device: crew phone numbers, emails, Employee / BP / DISN numbers, who gets texts.
const privateKeys = ['phones', 'emails', 'employeeNumbers', 'bpNumbers', 'disnNumbers', 'assignTexts'];

const headPart = 'head';
String logPart(String id) => 'log:$id';

Map<String, Object?> splitProject(Project p) {
  final j = copyJson(p.toJson()) as Map<String, dynamic>;
  final logs = (j.remove('logs') as List?) ?? const [];
  for (final k in privateKeys) {
    j.remove(k);
  }
  j['logOrder'] = [for (final l in logs) (l as Map)['id']];
  return {headPart: j, for (final l in logs) logPart('${(l as Map)['id']}'): l};
}

/// Builds the project from its pieces, keeping this device's private things from [local].
Project joinParts(Map<String, Object?> parts, Project? local) {
  final head = Map<String, dynamic>.from((parts[headPart] as Map?) ?? const {});
  final order = [for (final id in (head.remove('logOrder') as List?) ?? const []) '$id'];
  final logs = <String, Object?>{
    for (final e in parts.entries)
      if (e.key.startsWith('log:') && e.value is Map) e.key.substring(4): e.value,
  };
  final ids = [...order.where(logs.containsKey), ...logs.keys.where((k) => !order.contains(k))];
  head['logs'] = [for (final id in ids) logs[id]];
  if (local != null) {
    final lj = local.toJson();
    for (final k in privateKeys) {
      if (lj.containsKey(k)) head[k] = lj[k];
    }
  }
  return Project.fromJson(head);
}

/// Every photo / document file name the pieces refer to.
Set<String> filesIn(Object? v, [Set<String>? out]) {
  out ??= <String>{};
  if (v is Map) {
    final f = v['file'];
    if (f is String && f.isNotEmpty && !f.contains('/') && !f.contains('\\')) out.add(f);
    for (final x in v.values) {
      filesIn(x, out);
    }
  } else if (v is List) {
    for (final x in v) {
      filesIn(x, out);
    }
  }
  return out;
}

/// Changes [p] in place to [n] (screens keep the same project and day objects while they are open).
void copyProject(Project p, Project n) {
  final oldLogs = {for (final l in p.logs) l.id: l};
  p
    ..name = n.name
    ..location = n.location
    ..createdAt = n.createdAt
    ..crew = n.crew
    ..phones = n.phones
    ..areaNames = n.areaNames
    ..logs = [
      for (final l in n.logs)
        if (oldLogs[l.id] case final o?) (_copyLog(o, l)) else l,
    ]
    ..templates = n.templates
    ..notices = n.notices
    ..notes = n.notes
    ..emails = n.emails
    ..overtime = n.overtime
    ..attendance = n.attendance
    ..courses = n.courses
    ..removedCourses = n.removedCourses
    ..removedCourseIds = n.removedCourseIds
    ..groups = n.groups
    ..roles = n.roles
    ..levels = n.levels
    ..trades = n.trades
    ..unionLocals = n.unionLocals
    ..terms = n.terms
    ..employeeNumbers = n.employeeNumbers
    ..bpNumbers = n.bpNumbers
    ..disnNumbers = n.disnNumbers
    ..assignTexts = n.assignTexts
    ..seaCans = n.seaCans
    ..seaCanInclude = n.seaCanInclude
    ..year = n.year;
}

DailyLog _copyLog(DailyLog o, DailyLog n) => o
  ..date = n.date
  ..name = n.name
  ..createdAt = n.createdAt
  ..crew = n.crew
  ..tasks = n.tasks
  ..extras = n.extras
  ..overtime = n.overtime
  ..attendance = n.attendance
  ..training = n.training
  ..docs = n.docs;
