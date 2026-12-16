import 'dart:convert';

import '../../../core/utils/vietnamese_utils.dart';
import '../../../core/l10n/app_locale.dart';
import 'genealogy_state.dart';
import '../../../core/utils/hub_clock.dart';

// DEC-004: graft a branch from another tree onto ours through one shared
// person (the anchor). Done on this device for now: the branch travels as
// a text code (Zalo / SMS); with the server it will be a direct merge code.

const _codePrefix = 'FHB1:';

/// A branch sent by another tree's admin.
class BranchPackage {
  final String rootId;
  final String senderId;
  final String senderName;
  final String clanName;
  final List<ClanMember> members;

  const BranchPackage({
    required this.rootId,
    required this.senderId,
    required this.senderName,
    required this.clanName,
    required this.members,
  });

  ClanMember? find(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// The branch under [rootId] (blood line + their spouses) as a share code.
String exportBranch(
  GenealogyState g,
  String rootId, {
  required String senderId,
  required String senderName,
  String clanName = '',
  bool Function(ClanMember member)? includePhone,
}) {
  final ids = <String>{rootId};
  final queue = [rootId];
  while (queue.isNotEmpty) {
    final id = queue.removeLast();
    for (final m in g.members) {
      if (m.parentId == id && ids.add(m.id)) queue.add(m.id);
    }
  }
  final spouses = <String>{
    for (final m in g.members)
      if (m.spouseId != null && ids.contains(m.spouseId)) m.id,
    for (final id in ids)
      for (final mar in g.marriagesOf(id)) mar.person.id,
  };
  ids.addAll(spouses);
  final allowPhone = includePhone ?? (ClanMember m) => m.shareContactWithClan;
  final data = {
    'rootId': rootId,
    'senderId': senderId,
    'senderName': senderName,
    'clanName': clanName,
    'members': [
      for (final m in g.members)
        if (ids.contains(m.id))
          () {
            final j = m.toJson();
            if (!allowPhone(m)) {
              j['phone'] = '';
              j.remove('shareContactWithClan');
            }
            final portrait = j['portraitPath']?.toString() ?? '';
            if (portrait.startsWith('storage:') || portrait.startsWith('media:')) {
              j.remove('portraitPath');
            }
            final burialPhoto = j['burialPhotoPath']?.toString() ?? '';
            if (burialPhoto.startsWith('storage:') || burialPhoto.startsWith('media:')) {
              j.remove('burialPhotoPath');
            }
            return j;
          }(),
    ],
  };
  return _codePrefix + base64Url.encode(utf8.encode(jsonEncode(data)));
}

/// Reads a branch code; null when it is not one.
BranchPackage? parseBranch(String code) {
  final raw = code.trim();
  if (!raw.startsWith(_codePrefix)) return null;
  try {
    final j = jsonDecode(utf8.decode(base64Url.decode(raw.substring(_codePrefix.length))))
        as Map<String, dynamic>;
    return BranchPackage(
      rootId: j['rootId'] as String,
      senderId: j['senderId'] as String? ?? '',
      senderName: j['senderName'] as String? ?? '',
      clanName: j['clanName'] as String? ?? '',
      members: [
        for (final m in j['members'] as List<dynamic>)
          ClanMember.fromJson(m as Map<String, dynamic>),
      ],
    );
  } catch (_) {
    return null;
  }
}

String _key(String name) => normalizeVietnamese(name).trim().toLowerCase();

bool _sameYear(int? a, int? b) => a == null || b == null || (a - b).abs() <= 1;

bool samePerson(ClanMember a, ClanMember b) =>
    _key(a.name) == _key(b.name) && _sameYear(a.birthYear, b.birthYear);

/// Likely shared people (same name, close birth year) to anchor on,
/// earliest generation first.
List<({ClanMember incoming, ClanMember mine})> suggestAnchors(
    BranchPackage p, GenealogyState g) {
  final out = <({ClanMember incoming, ClanMember mine})>[];
  for (final inc in p.members) {
    for (final mine in g.members) {
      if (samePerson(inc, mine)) out.add((incoming: inc, mine: mine));
    }
  }
  out.sort((a, b) => a.incoming.generation.compareTo(b.incoming.generation));
  return out;
}

enum MergeKind { add, merge, conflict }

class MergeItem {
  final ClanMember incoming;
  final MergeKind kind;

  /// The person in my tree it merges into (merge) or may be (conflict).
  final ClanMember? match;
  final String reason;

  const MergeItem({
    required this.incoming,
    required this.kind,
    this.match,
    this.reason = '',
  });
}

class MergePlan {
  final BranchPackage package;
  final String anchorIn;
  final String anchorMine;

  /// Anchor first, then parents before children.
  final List<MergeItem> items;

  /// People in the code outside the anchor's branch (left out).
  final int skipped;

  const MergePlan({
    required this.package,
    required this.anchorIn,
    required this.anchorMine,
    required this.items,
    required this.skipped,
  });

  int count(MergeKind k) => items.where((i) => i.kind == k).length;
}

/// Compares the branch under [anchorIn] with my tree under [anchorMine].
MergePlan planMerge(
  BranchPackage p,
  String anchorIn,
  GenealogyState g,
  String anchorMine,
) {
  final anchor = p.find(anchorIn);
  if (anchor == null) {
    return MergePlan(
      package: p,
      anchorIn: anchorIn,
      anchorMine: anchorMine,
      items: const [],
      skipped: p.members.length,
    );
  }
  final items = <MergeItem>[];
  final mapped = <String, String>{anchorIn: anchorMine};
  items.add(MergeItem(
      incoming: anchor, kind: MergeKind.merge, match: g.findMember(anchorMine)));

  final queue = [anchorIn];
  final inBranch = <String>{anchorIn};
  while (queue.isNotEmpty) {
    final parentIn = queue.removeAt(0);
    final parentMine = mapped[parentIn];
    for (final c in p.members.where((m) => m.parentId == parentIn)) {
      if (!inBranch.add(c.id)) continue;
      queue.add(c.id);
      ClanMember? sibling;
      if (parentMine != null) {
        for (final m in g.members) {
          if (m.parentId == parentMine && samePerson(m, c)) sibling = m;
        }
      }
      if (sibling != null) {
        mapped[c.id] = sibling.id;
        items.add(MergeItem(incoming: c, kind: MergeKind.merge, match: sibling));
        continue;
      }
      ClanMember? elsewhere;
      for (final m in g.members) {
        if (samePerson(m, c)) elsewhere = m;
      }
      if (elsewhere != null) {
        // Assume the same person for planning the children below.
        mapped[c.id] = elsewhere.id;
        final reason = elsewhere.generation != c.generation
            ? appL10n.genealogyMergeSameNameOtherGeneration(elsewhere.name)
            : appL10n.genealogyMergeSameNameOtherFather(elsewhere.name);
        items.add(MergeItem(
            incoming: c,
            kind: MergeKind.conflict,
            match: elsewhere,
            reason: reason));
      } else {
        items.add(MergeItem(incoming: c, kind: MergeKind.add));
      }
    }
  }
  // Spouses of people in the branch.
  for (final m in p.members) {
    if (inBranch.contains(m.id) || m.spouseId == null) continue;
    if (!inBranch.contains(m.spouseId)) continue;
    inBranch.add(m.id);
    final partnerMine = mapped[m.spouseId];
    ClanMember? match;
    if (partnerMine != null) {
      for (final mar in g.marriagesOf(partnerMine)) {
        if (samePerson(mar.person, m)) match = mar.person;
      }
    }
    items.add(match == null
        ? MergeItem(incoming: m, kind: MergeKind.add)
        : MergeItem(incoming: m, kind: MergeKind.merge, match: match));
  }
  return MergePlan(
    package: p,
    anchorIn: anchorIn,
    anchorMine: anchorMine,
    items: items,
    skipped: p.members.length - inBranch.length,
  );
}

/// Fills my empty fields from [inc]; differing values go to the story as
/// "Theo nhánh ghép: …" so nothing is lost.
ClanMember mergeFields(ClanMember mine, ClanMember inc) {
  final t = appL10n;
  final notes = <String>[];
  T pick<T>(T mineV, T incV, bool Function(T) isEmpty, String label) {
    if (isEmpty(mineV)) return incV;
    if (!isEmpty(incV) && incV != mineV) notes.add('$label $incV');
    return mineV;
  }

  bool emptyStr(String? s) => s == null || s.trim().isEmpty;
  bool emptyInt(int? v) => v == null;

  final birthYear = pick<int?>(mine.birthYear, inc.birthYear, emptyInt, t.genealogyChangeBirthYear);
  final birthDate = pick<String?>(mine.birthDate, inc.birthDate, emptyStr, t.genealogyChangeBirthDate);
  final phone = pick<String>(mine.phone, inc.phone, emptyStr, t.genealogyChangePhone);
  final province = pick<String>(mine.province, inc.province, emptyStr, t.genealogyChangeResidence);
  final burialPlace = !mine.isAlive
      ? pick<String>(mine.burialPlace, inc.burialPlace, emptyStr, t.genealogyChangeResting)
      : mine.burialPlace;
  var bio = emptyStr(mine.biography) ? inc.biography : mine.biography;
  if (!emptyStr(mine.biography) &&
      !emptyStr(inc.biography) &&
      mine.biography != inc.biography) {
    notes.add('${t.genealogyChangeBiography}: ${inc.biography}');
  }
  if (notes.isNotEmpty) {
    bio = [if (bio.trim().isNotEmpty) bio.trim(), t.genealogyMergeNote(notes.join('; '))]
        .join('\n');
  }
  return mine.copyWith(
    birthYear: birthYear,
    birthDate: birthDate,
    phone: phone,
    province: province,
    burialPlace: burialPlace,
    burialNote: !mine.isAlive && emptyStr(mine.burialNote) ? inc.burialNote : null,
    burialLat: !mine.isAlive ? (mine.burialLat ?? inc.burialLat) : mine.burialLat,
    burialLng: !mine.isAlive ? (mine.burialLng ?? inc.burialLng) : mine.burialLng,
    biography: bio,
    deathLunarDay: !mine.isAlive ? (mine.deathLunarDay ?? inc.deathLunarDay) : mine.deathLunarDay,
    deathLunarMonth: !mine.isAlive ? (mine.deathLunarMonth ?? inc.deathLunarMonth) : mine.deathLunarMonth,
    deathLunarLeap: !mine.isAlive ? (mine.deathLunarLeap || inc.deathLunarLeap) : mine.deathLunarLeap,
    deathYear: !mine.isAlive ? (mine.deathYear ?? inc.deathYear) : mine.deathYear,
    deathAnniversaryLunar: !mine.isAlive
        ? (mine.deathAnniversaryLunar ?? inc.deathAnniversaryLunar)
        : mine.deathAnniversaryLunar,
  );
}

bool _isForeignStorageRef(String? ref) =>
    ref != null && (ref.startsWith('storage:') || ref.startsWith('media:'));

/// Applies [plan] to [g]. [sameAsMatch] holds the answer for each conflict
/// (incoming id → true = same person, merge). Returns the incoming → my-tree
/// id map, or null while a conflict is unanswered.
Map<String, String>? applyMerge(
  MergePlan plan,
  GenealogyState g,
  Map<String, bool> sameAsMatch,
) {
  for (final i in plan.items) {
    if (i.kind == MergeKind.conflict && !sameAsMatch.containsKey(i.incoming.id)) {
      return null;
    }
  }
  final mapped = <String, String>{plan.anchorIn: plan.anchorMine};
  final stamp = hubNow().microsecondsSinceEpoch;
  var seq = 0;
  final spouseItems = <MergeItem>[];
  final pendingMothers = <String, String>{};
  for (final item in plan.items) {
    final inc = item.incoming;
    if (inc.id == plan.anchorIn) {
      final mine = g.findMember(plan.anchorMine);
      if (mine != null) g.updateMember(mergeFields(mine, inc));
      continue;
    }
    final isBlood = inc.parentId != null && mapped.containsKey(inc.parentId);
    if (!isBlood) {
      spouseItems.add(item);
      continue;
    }
    final parentMine = mapped[inc.parentId]!;
    final mergeInto = switch (item.kind) {
      MergeKind.merge => item.match,
      MergeKind.conflict => sameAsMatch[inc.id]! ? item.match : null,
      MergeKind.add => null,
    };
    // A merge only holds under the same parent; otherwise add as new.
    if (mergeInto != null &&
        (item.kind == MergeKind.conflict || mergeInto.parentId == parentMine)) {
      g.updateMember(mergeFields(mergeInto, inc));
      mapped[inc.id] = mergeInto.id;
    } else {
      final newId = 'mg_${stamp}_${seq++}';
      final parent = g.findMember(parentMine);
      final rawMom = inc.motherId;
      final remappedMom = rawMom != null ? mapped[rawMom] : null;
      if (rawMom != null && rawMom.isNotEmpty && remappedMom == null) {
        pendingMothers[newId] = rawMom;
      }
      g.addMember(inc
          .copyWith(
            clearSpouse: true,
            parentId: parentMine,
            motherId: remappedMom,
            clearMother: remappedMom == null,
            generation: (parent?.generation ?? (inc.generation - 1)) + 1,
            childrenIds: const [],
            branch: inc.branch.isEmpty ? parent?.branch : inc.branch,
            clearPortrait: _isForeignStorageRef(inc.portraitPath),
            clearBurialPhoto: _isForeignStorageRef(inc.burialPhotoPath),
          )
          .cloneWithId(newId));
      mapped[inc.id] = newId;
    }
  }
  for (final item in spouseItems) {
    final inc = item.incoming;
    final partner = mapped[inc.spouseId];
    if (partner == null) continue;
    final partnerSpouseMatch = (item.kind == MergeKind.merge &&
            item.match != null &&
            g.marriagesOf(partner).any((m) => m.person.id == item.match!.id))
        ? item.match
        : null;
    if (partnerSpouseMatch != null) {
      g.updateMember(mergeFields(partnerSpouseMatch, inc));
      mapped[inc.id] = partnerSpouseMatch.id;
    } else {
      final newId = 'mg_${stamp}_${seq++}';
      final partnerGen = g.findMember(partner)?.generation;
      g.addMember(inc
          .copyWith(
            clearSpouse: true,
            clearParent: true,
            clearMother: true,
            generation: partnerGen ?? inc.generation,
            childrenIds: const [],
            clearPortrait: _isForeignStorageRef(inc.portraitPath),
            clearBurialPhoto: _isForeignStorageRef(inc.burialPhotoPath),
          )
          .cloneWithId(newId));
      g.setMarriage(partner, newId, '');
      mapped[inc.id] = newId;
    }
  }
  for (final e in pendingMothers.entries) {
    final remappedMom = mapped[e.value];
    if (remappedMom != null && g.findMember(remappedMom) != null) {
      final child = g.findMember(e.key);
      if (child != null) {
        g.updateMember(child.copyWith(motherId: remappedMom));
      }
    }
  }
  return mapped;
}
