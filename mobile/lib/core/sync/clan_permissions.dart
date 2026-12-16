/// Phân quyền ghi cho Dòng họ trên máy (khớp với luật Firestore).
/// Thuần Dart, không phụ thuộc Flutter hay Firebase.
library;

import '../utils/hub_clock.dart';
import 'genealogy_projection.dart';
import 'sync_merge.dart' show syncDeepEq;

class ClanRole {
  final String uid;
  final String level;
  final Set<String> duties;
  final String branchKey;
  final String personId;

  const ClanRole({
    required this.uid,
    required this.level,
    required this.duties,
    required this.branchKey,
    required this.personId,
  });

  bool get isAdmin => level == 'admin';
  bool get isViewer => level == 'viewer';
  bool get isManager => level == 'manager';
  bool get isNonViewer =>
      level == 'admin' || level == 'manager' || level == 'member';

  bool hasDuty(String duty) =>
      isAdmin || (isNonViewer && duties.contains(duty));
}

const _selfEditableClanPersonFields = {
  'phone',
  'biography',
  'portraitPath',
  'shareContactWithClan',
};

const _resubmitSubmissionFields = {
  'achievement',
  'category',
  'photoPath',
  'status',
  'reviewNote',
  'submittedAtIso',
};

/// Khoá nếp giỗ trong cài đặt họ, Ban lễ nghi được đổi (giống luật
/// Firestore của `clans/{cid}/spaceSettings`).
const anniversaryCustomSettingKeys = {
  'anniversaryLeapRule',
  'anniversaryObserve',
};

bool _onlyChangedKeys(
  Map<String, dynamic> before,
  Map<String, dynamic> after,
  Set<String> allowed,
) {
  final allKeys = <String>{...before.keys, ...after.keys};
  for (final k in allKeys) {
    if (k == '_by' || k == '_at' || allowed.contains(k)) continue;
    if (!syncDeepEq(before[k], after[k])) return false;
  }
  return true;
}

String _personBranchKey(Map<String, dynamic> doc) {
  final bk = doc['branchKey']?.toString() ?? '';
  if (bk.isNotEmpty) return branchKeyOf(bk);
  return branchKeyOf(doc['branch']?.toString() ?? '');
}

/// Lọc nhanh theo collection cho vai trò [me] trong Dòng họ.
bool clanLevelCanWrite(ClanRole me, String collection) {
  if (!me.isNonViewer) return false;
  switch (collection) {
    case 'spaceSettings':
      // Ban lễ nghi chỉ đổi được nếp giỗ (xem [clanCanWriteItem]).
      return me.isAdmin || me.hasDuty('rites');
    case 'fundAccount':
    case 'fundCampaigns':
    case 'expenses':
    case 'categoryBudgets':
      return me.hasDuty('treasurer');
    case 'scholarshipRounds':
    case 'scholarshipAwards':
      return me.hasDuty('scholarship');
    case 'heritageArticles':
    case 'customEvents':
      return me.hasDuty('rites');
    case 'tasks':
    case 'plans':
    case 'sharedNotes':
    case 'eventInvitations':
    case 'familyMessages':
    case 'spaceInvites':
      return me.isAdmin || me.isManager;
    case 'clanEdges':
      return me.hasDuty('secretary') || me.isManager;
    case 'clanPersons':
    case 'treeEdits':
    case 'treeChanges':
    case 'claimRequests':
    case 'fundEntries':
    case 'scholarshipSubmissions':
    case 'eventRsvps':
      return true;
    default:
      return false;
  }
}

/// Kiểm tra quyền ghi từng bản ghi trong Dòng họ (dùng cùng bảng với luật Firestore).
bool clanCanWriteItem(
  ClanRole me,
  String collection,
  Map<String, dynamic>? before,
  Map<String, dynamic>? after, {
  String Function(String personId)? branchOfPerson,
}) {
  if (!clanLevelCanWrite(me, collection)) return false;
  if (before == null && after == null) return false;

  if (collection == 'fundEntries') {
    if (after == null) return false;
    if (before == null) {
      if (me.hasDuty('treasurer')) return true;
      final kind = after['kind'];
      if (me.hasDuty('scholarship') &&
          (kind == 'out' ||
              (kind == 'void' &&
                  after['voidOf'] is String &&
                  (after['voidOf'] as String).isNotEmpty))) {
        return true;
      }
      // Thành viên tự báo khoản của chính mình (Gói 3, L2), giống luật
      // memberContributionValid trong firestore.rules.
      final amount = after['amount'];
      return kind == 'in' &&
          after['confirmed'] == false &&
          me.personId.isNotEmpty &&
          after['personId'] == me.personId &&
          amount is int &&
          amount > 0 &&
          after['voidOf'] == null &&
          (after['confirmedBy'] ?? '') == '';
    }
    if (!me.hasDuty('treasurer')) return false;
    if (before['confirmed'] == true || after['confirmed'] != true) return false;
    return _onlyChangedKeys(before, after, const {'confirmed', 'confirmedBy'});
  }

  if (collection == 'treeEdits') {
    return me.isNonViewer && before == null && after != null;
  }

  if (me.isAdmin) return true;

  // Nếp giỗ của họ (DEC-036): Ban lễ nghi sửa được, chỉ hai khoá này.
  if (collection == 'spaceSettings') {
    return before != null &&
        after != null &&
        me.hasDuty('rites') &&
        _onlyChangedKeys(before, after, anniversaryCustomSettingKeys);
  }

  final myBranch = branchKeyOf(me.branchKey);
  bool branchMatchesPerson(String? pid) {
    if (myBranch.isEmpty ||
        branchOfPerson == null ||
        pid == null ||
        pid.isEmpty) {
      return false;
    }
    return branchKeyOf(branchOfPerson(pid)) == myBranch;
  }

  bool isMinorBirthYear(Object? raw) {
    if (raw == null) return true;
    final year = raw is int ? raw : int.tryParse(raw.toString());
    if (year == null) return true;
    return hubNow().year - year < 16;
  }

  switch (collection) {
    case 'clanPersons':
      String titleOf(Map<String, dynamic> d) =>
          d['traditionalTitle']?.toString() ?? '';
      if (me.hasDuty('secretary')) {
        if (before == null && titleOf(after!).isNotEmpty) return false;
        if (before != null &&
            after != null &&
            titleOf(before) != titleOf(after)) {
          return false;
        }
        return true;
      }
      if (me.isManager) {
        final beforeOk = before == null ||
            (myBranch.isNotEmpty && _personBranchKey(before) == myBranch);
        final afterOk = after == null ||
            (myBranch.isNotEmpty && _personBranchKey(after) == myBranch);
        final titleOk = before == null
            ? titleOf(after!).isEmpty
            : (after == null || titleOf(before) == titleOf(after));
        if (beforeOk && afterOk && titleOk) return true;
      }
      if (before == null || after == null || me.personId.isEmpty) return false;
      final id = before['id']?.toString() ?? '';
      if (id.isEmpty || after['id']?.toString() != id) return false;
      final isLivingMinorChild =
          (before['parentId']?.toString() == me.personId ||
                  before['motherId']?.toString() == me.personId) &&
              before['isAlive'] != false &&
              before['lifecycleStatus']?.toString() != 'claimed' &&
              (before['claimedByAccountId']?.toString() ?? '').isEmpty &&
              isMinorBirthYear(before['birthYear']);
      final isOwnOrChild = id == me.personId || isLivingMinorChild;
      if (!isOwnOrChild) return false;
      return _onlyChangedKeys(before, after, _selfEditableClanPersonFields);

    case 'clanEdges':
      if (me.hasDuty('secretary')) return true;
      if (!me.isManager) return false;
      if (before != null &&
          (!branchMatchesPerson(before['from']?.toString()) ||
              !branchMatchesPerson(before['to']?.toString()))) {
        return false;
      }
      if (after != null &&
          (!branchMatchesPerson(after['from']?.toString()) ||
              !branchMatchesPerson(after['to']?.toString()))) {
        return false;
      }
      if (before != null &&
          after != null &&
          (before['from']?.toString() != after['from']?.toString() ||
              before['to']?.toString() != after['to']?.toString())) {
        return false;
      }
      return true;

    case 'treeChanges':
      if (after == null) return false;
      if (before == null) {
        return me.personId.isNotEmpty &&
            after['status'] == 'pending' &&
            after['requesterId'] == me.personId;
      }
      final pid = before['personId']?.toString();
      if (pid == null || pid.isEmpty) return false;
      final canResolve = me.hasDuty('secretary') ||
          (me.isManager && branchMatchesPerson(pid));
      if (!canResolve) return false;
      return before['status'] == 'pending' &&
          (after['status'] == 'approved' || after['status'] == 'rejected') &&
          _onlyChangedKeys(before, after, const {'status'});

    case 'claimRequests':
      if (after == null) return false;
      if (before == null) {
        return me.uid.isNotEmpty &&
            after['status'] == 'pending' &&
            after['requesterAccountId'] == me.uid;
      }
      return false;

    case 'scholarshipSubmissions':
      if (before == null && after != null) {
        if (me.hasDuty('scholarship')) return true;
        return me.personId.isNotEmpty &&
            after['submittedById'] == me.personId &&
            after['status'] == 'pending';
      }
      if (before != null && after == null) {
        if (me.hasDuty('scholarship')) return true;
        return me.personId.isNotEmpty &&
            before['submittedById'] == me.personId &&
            before['status'] == 'pending';
      }
      if (before != null && after != null) {
        if (me.hasDuty('scholarship')) return true;
        return me.personId.isNotEmpty &&
            before['submittedById'] == me.personId &&
            before['status'] == 'rejected' &&
            after['status'] == 'pending' &&
            _onlyChangedKeys(before, after, _resubmitSubmissionFields);
      }
      return false;

    case 'eventRsvps':
      if (me.personId.isEmpty) return false;
      if (before != null && before['personId'] != me.personId) return false;
      if (after != null && after['personId'] != me.personId) return false;
      return true;

    default:
      return true;
  }
}
