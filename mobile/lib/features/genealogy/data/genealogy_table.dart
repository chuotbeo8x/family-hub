import '../../../core/l10n/app_locale.dart';
import 'genealogy_state.dart';
import '../../../core/utils/hub_clock.dart';

// Gia phả <-> bảng (Excel, Google Sheets). Export writes a CSV that Excel
// opens; import reads cells copied from a sheet (tab-separated) or a CSV.

/// Columns of the template, in order. The table is a file format: its
/// Vietnamese column names and cell words (Nam, Nữ, đã mất) stay the same
/// in every app language, so the import below can read any exported file.
const genealogyTableColumns = [ // l10n-ignore: table file format
  'Mã',
  'Họ và tên',
  'Giới tính',
  'Đời',
  'Chi',
  'Mã cha',
  'Mã mẹ',
  'Con thứ',
  'Năm sinh',
  'Năm mất',
  'Giỗ (âm, ngày/tháng)',
  'Tên huý',
  'Ghi chú',
];

String _csvCell(Object? v) {
  final s = v?.toString() ?? '';
  if (s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

/// The clan tree as CSV with a BOM, so Excel reads Vietnamese right.
String exportGenealogyCsv(GenealogyState state, {String clanSide = ''}) {
  final rows = <List<Object?>>[genealogyTableColumns];
  final primary = state.treeMembersForSide(clanSide);
  final primaryIds = {for (final m in primary) m.id};
  final tree = state.members.where((m) {
    if (GenealogyState.isPrimaryTreeSide(m.side, clanSide)) return true;
    if (m.side != 'SPOUSE') return false;
    if (GenealogyState.primarySideFor(clanSide) == 'PATERNAL') return true;
    return (m.spouseId != null && primaryIds.contains(m.spouseId)) ||
        state.marriagesOf(m.id).any((x) => primaryIds.contains(x.person.id));
  }).toList()
    ..sort((a, b) {
      final g = a.generation.compareTo(b.generation);
      return g != 0 ? g : a.name.compareTo(b.name);
    });
  for (final m in tree) {
    rows.add([
      m.id,
      m.name,
      m.isMale ? 'Nam' : (m.isFemale ? 'Nữ' : ''),
      m.generation,
      m.branch,
      m.parentId ?? '',
      m.motherId ?? '',
      m.birthOrder ?? '',
      m.birthYear ?? '',
      m.deathYear ?? (m.isAlive ? '' : 'đã mất'),
      m.deathLunarDay == null ? '' : '${m.deathLunarDay}/${m.deathLunarMonth}',
      m.tabooName,
      m.biography,
    ]);
  }
  return '﻿${rows.map((r) => r.map(_csvCell).join(',')).join('\r\n')}\r\n';
}

List<List<String>> _parseCsvRecords(String raw) {
  final records = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var atFieldStart = true;

  void endCell() {
    row.add(cell.toString().trim());
    cell.clear();
    atFieldStart = true;
  }

  void endRow() {
    endCell();
    if (row.any((c) => c.isNotEmpty)) {
      records.add(row);
    }
    row = <String>[];
  }

  for (var i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < raw.length && raw[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
      continue;
    }
    if (atFieldStart && c == '"') {
      quoted = true;
      atFieldStart = false;
    } else if (c == ',') {
      endCell();
    } else if (c == '\r') {
      if (i + 1 < raw.length && raw[i + 1] == '\n') i++;
      endRow();
    } else if (c == '\n') {
      endRow();
    } else {
      cell.write(c);
      if (c.trim().isNotEmpty) atFieldStart = false;
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    endRow();
  }
  return records;
}

class GenealogyImportResult {
  final int added;
  final int skipped;
  final List<String> problems;
  const GenealogyImportResult(this.added, this.skipped, this.problems);
}

String _norm(String s) => s.trim().toLowerCase();

/// Reads a pasted table. The first row names the columns (any order,
/// matched by words such as "tên", "cha", "đời"). Fathers are found by the
/// "Mã cha" of a row in the table, or by name among people already in the
/// tree. People already there (same name and birth year) are skipped.
GenealogyImportResult importGenealogyTable(
  GenealogyState state,
  String text, {
  bool dryRun = false,
  String clanSide = '',
}) {
  final cleaned = text.replaceAll('\ufeff', '');
  final firstLine = cleaned
      .split(RegExp(r'\r?\n'))
      .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  final records = firstLine.contains('\t')
      ? cleaned
          .split(RegExp(r'\r?\n'))
          .where((l) => l.trim().isNotEmpty)
          .map((l) => l.split('\t').map((c) => c.trim()).toList())
          .toList()
      : _parseCsvRecords(cleaned);
  if (records.length < 2) {
    return GenealogyImportResult(0, 0, [appL10n.genealogyImportNeedRows]);
  }
  final head = records.first.map(_norm).toList();
  int col(List<String> words, {List<String> not = const []}) => head.indexWhere(
      (h) => words.any((w) => h.contains(w)) && !not.any((w) => h.contains(w)));
  final cId = col(['mã'], not: ['cha', 'mẹ']);
  final cName = col(['tên'], not: ['huý', 'húy', 'tự']);
  final cGender = col(['giới']);
  final cGen = col(['đời']);
  final cBranch = col(['chi']);
  final cFather = col(['cha', 'bố']);
  final cMother = col(['mẹ']);
  final cOrder = col(['con thứ', 'thứ tự']);
  final cBirth = col(['năm sinh', 'sinh']);
  final cDeath = col(['năm mất', 'mất']);
  final cGio = col(['giỗ']);
  final cTaboo = col(['huý', 'húy']);
  final cNote = col(['ghi chú', 'tiểu sử']);
  if (cName == -1) return GenealogyImportResult(0, 0, [appL10n.genealogyImportNoNameColumn]);

  String at(List<String> r, int i) => i >= 0 && i < r.length ? r[i] : '';
  final problems = <String>[];
  final stamp = hubNow().microsecondsSinceEpoch;
  // Table code -> new id; rows waiting for their father.
  final codeToId = <String, String>{};
  final rows = <({int line, List<String> r, String id})>[];
  for (var i = 1; i < records.length; i++) {
    final r = records[i];
    if (at(r, cName).isEmpty) continue;
    final id = 'm_imp_${stamp}_$i';
    final code = at(r, cId);
    if (code.isNotEmpty) codeToId[code] = id;
    rows.add((line: i + 1, r: r, id: id));
  }

  // Rows already in the tree point to the person there.
  final redirect = <String, String>{};
  final placed = <String>{};
  String? resolve(String ref, Map<String, ClanMember> pending) {
    if (ref.isEmpty) return null;
    if (codeToId.containsKey(ref)) {
      final id = codeToId[ref]!;
      return redirect[id] ?? id;
    }
    if (state.findMember(ref) != null) return ref;
    final byName = state.members.where((m) => _norm(m.name) == _norm(ref)).toList();
    if (byName.length == 1) return byName.first.id;
    final pend = pending.values.where((m) => _norm(m.name) == _norm(ref)).toList();
    return pend.length == 1 ? pend.first.id : null;
  }

  // Parents before children: keep passing until nothing more can be placed.
  final pending = <String, ClanMember>{};
  final insertOrder = <String>[];
  final rawMotherRefById = <String, String>{};
  final primarySide = GenealogyState.primarySideFor(clanSide);
  var added = 0, skipped = 0;
  final left = [...rows];
  var progress = true;
  while (left.isNotEmpty && progress) {
    progress = false;
    for (final row in [...left]) {
      final r = row.r;
      final fatherRef = at(r, cFather);
      final fatherId = resolve(fatherRef, pending);
      final fatherInTable = fatherId != null && rows.any((x) => x.id == fatherId);
      if (fatherRef.isNotEmpty && fatherId == null) continue; // maybe later
      if (fatherInTable && !placed.contains(fatherId)) continue;
      placed.add(row.id);
      left.remove(row);
      progress = true;
      final name = at(r, cName);
      final birth = int.tryParse(at(r, cBirth));
      final dup = state.members.where((m) => _norm(m.name) == _norm(name) && m.birthYear == birth).firstOrNull;
      if (dup != null) {
        redirect[row.id] = dup.id;
        skipped++;
        continue;
      }
      final father = fatherId == null ? null : (pending[fatherId] ?? state.findMember(fatherId));
      final g = _norm(at(r, cGender));
      final gender = g.startsWith('n') && g.contains('ữ') ? 'female' : (g == 'nam' ? 'male' : ClanMember.guessGender(name, ''));
      final deathText = at(r, cDeath);
      final deathYear = int.tryParse(deathText);
      final rawGio = at(r, cGio);
      int? gDay;
      int? gMonth;
      if (rawGio.isNotEmpty) {
        final gio = rawGio.split(RegExp(r'[/\-.]'));
        final parsedDay = gio.isNotEmpty ? int.tryParse(gio[0].trim()) : null;
        final parsedMonth = gio.length > 1 ? int.tryParse(gio[1].trim()) : null;
        if (parsedDay != null &&
            parsedMonth != null &&
            parsedDay >= 1 &&
            parsedDay <= 30 &&
            parsedMonth >= 1 &&
            parsedMonth <= 12) {
          gDay = parsedDay;
          gMonth = parsedMonth;
        } else {
          problems.add('$name: $rawGio');
        }
      }
      final dead = deathYear != null || deathText.isNotEmpty || (gDay != null && gMonth != null);
      final gen = int.tryParse(at(r, cGen)) ?? (father != null ? father.generation + 1 : 1);
      final momRef = at(r, cMother);
      if (momRef.isNotEmpty) rawMotherRefById[row.id] = momRef;
      final m = ClanMember(
        id: row.id,
        name: name,
        relation: gender == 'female' ? 'Con gái' : (father == null ? 'Thành viên' : 'Con trai'),
        branch: at(r, cBranch).isNotEmpty ? at(r, cBranch) : (father?.branch ?? ''),
        generation: gen,
        birthYear: birth,
        isAlive: !dead,
        deathYear: deathYear,
        deathLunarDay: gDay,
        deathLunarMonth: gMonth,
        deathAnniversaryLunar: gDay != null && gMonth != null
            ? '${gDay.toString().padLeft(2, '0')}/${gMonth.toString().padLeft(2, '0')} Âm'
            : null,
        parentId: father?.id,
        motherId: resolve(momRef, pending),
        birthOrder: int.tryParse(at(r, cOrder)),
        gender: gender,
        tabooName: at(r, cTaboo),
        biography: at(r, cNote),
        side: primarySide,
      );
      pending[m.id] = m;
      insertOrder.add(m.id);
    }
  }
  for (final row in left) {
    problems.add(appL10n.genealogyImportFatherNotFound(row.line, at(row.r, cFather)));
  }
  if (!dryRun) {
    for (final id in insertOrder) {
      var m = pending[id]!;
      final momRef = rawMotherRefById[id];
      final resolvedMom = momRef != null ? resolve(momRef, pending) : m.motherId;
      final validMom = resolvedMom != null &&
              (pending.containsKey(resolvedMom) || state.findMember(resolvedMom) != null)
          ? resolvedMom
          : null;
      if (validMom != m.motherId) {
        m = validMom == null
            ? m.copyWith(clearMother: true)
            : m.copyWith(motherId: validMom);
      }
      final res = state.addMember(m);
      if (res.valid) {
        added++;
      } else {
        problems.add('${m.name}: ${res.error}');
      }
    }
    if (added > 0) {
      state.rebuildChildren();
    }
  } else {
    added = pending.length;
  }
  return GenealogyImportResult(added, skipped, problems);
}
