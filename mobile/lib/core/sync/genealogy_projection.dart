/// Chiếu cây gia phả trên máy thành 3 collection trên server cho Dòng họ:
/// `clanPersons`, `clanEdges`, `treeEdits`.
/// Thuần Dart, không phụ thuộc Flutter hay Firebase.
library;

import 'dart:convert';

/// Chuẩn hoá tên chi thành khoá so khớp giữa các máy và luật Firestore
/// (giống `FamilyHubState._normBranch`: `"Chi 2 (Thứ)"` thành `"chi 2"`).
String branchKeyOf(String branch) {
  final low = branch.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  final n = RegExp(r'chi \d+').firstMatch(low);
  return n?.group(0) ?? low;
}

/// Phía thành viên trên cây có thuộc dòng họ đang dùng không (quyết định câu 3):
/// - Họ ngoại (`clanSide == 'ngoai'`): gửi `MATERNAL`, `SELF`, `SPOUSE`;
///   giữ `PATERNAL` trên máy.
/// - Họ nội (`''` hoặc `'noi'`, mặc định): gửi `PATERNAL`, `SELF`, `SPOUSE`;
///   giữ `MATERNAL` trên máy.
bool isClanSide(String side, String clanSide) {
  final raw = side.trim().toUpperCase();
  final s = raw.isEmpty ? 'PATERNAL' : raw;
  final cs = clanSide.trim().toLowerCase();
  if (cs == 'ngoai') {
    return s == 'MATERNAL' || s == 'SELF' || s == 'SPOUSE';
  }
  return s == 'PATERNAL' || s == 'SELF' || s == 'SPOUSE';
}

String _safeIdPart(String raw) => raw.replaceAll('/', '_');

/// Mã document cố định cho mỗi quan hệ trên Firestore:
/// - `PARENT_CHILD`: `'PC_<from>_<to>'`
/// - `SPOUSE`: `'SP_<nhỏ>_<lớn>'` (không phụ thuộc chiều)
String edgeDocId(Map<String, dynamic> edge) {
  final from = _safeIdPart(edge['from']?.toString() ?? '');
  final to = _safeIdPart(edge['to']?.toString() ?? '');
  final type = edge['type']?.toString() ?? '';
  if (type == 'SPOUSE') {
    final a = from.compareTo(to) <= 0 ? from : to;
    final b = from.compareTo(to) <= 0 ? to : from;
    return 'SP_${a}_$b';
  }
  if (type == 'PARENT_CHILD') {
    return 'PC_${from}_$to';
  }
  final safeType = _safeIdPart(type.trim().isEmpty ? 'ED' : type.trim());
  return '${safeType}_${from}_$to';
}

/// Mã cố định cho bản ghi lịch sử sửa cây cũ chưa có trường `id`,
/// tính bằng FNV-1a 64-bit trên `atIso|personId|action` (ổn định giữa các
/// phiên chạy Dart, không dùng `hashCode`).
String stableTreeEditId({
  required String atIso,
  required String personId,
  required String action,
}) {
  final bytes = utf8.encode('$atIso|$personId|$action');
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = BigInt.parse('ffffffffffffffff', radix: 16);
  for (final b in bytes) {
    hash = ((hash ^ BigInt.from(b)) * prime) & mask;
  }
  return 'te_${hash.toRadixString(16).padLeft(16, '0')}';
}

/// Trả `{'clanPersons': [...], 'clanEdges': [...], 'treeEdits': [...]}`.
Map<String, dynamic> projectGenealogy(
  Map<String, dynamic> genealogyJson, {
  required String clanSide,
}) {
  final rawMembers = genealogyJson['members'];
  final rawEdges = genealogyJson['edges'];
  final rawHistory = genealogyJson['history'];

  final sideById = <String, String>{};
  final includedIds = <String>{};
  final clanPersons = <Map<String, dynamic>>[];

  if (rawMembers is List) {
    for (final item in rawMembers) {
      if (item is! Map) continue;
      final id = item['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final rawSide = item['side']?.toString() ?? '';
      final side = rawSide.isEmpty ? 'PATERNAL' : rawSide;
      sideById[id] = side;
      if (!isClanSide(side, clanSide)) continue;

      final copy = Map<String, dynamic>.from(item);
      // childrenIds được máy tự tính lại từ parentId khi nhận về để hai máy
      // cùng thêm con cho một cụ không đè mất của nhau.
      copy.remove('childrenIds');
      for (final mediaKey in const ['portraitPath', 'burialPhotoPath']) {
        final rawMedia = copy[mediaKey];
        if (rawMedia is String && rawMedia.startsWith('storage:families/')) {
          copy.remove(mediaKey);
        }
      }
      copy['branchKey'] = branchKeyOf(copy['branch']?.toString() ?? '');
      // DEC-006: chiếu giữ nguyên `phone` trong `clanPersons`, vì luật
      // Firestore không ẩn được từng trường; việc ẩn số điện thoại trên máy
      // người khác vẫn do giao diện làm như hiện nay.
      clanPersons.add(copy);
      includedIds.add(id);
    }
  }

  final clanEdges = <Map<String, dynamic>>[];
  final seenEdgeIds = <String>{};
  if (rawEdges is List) {
    for (final item in rawEdges) {
      if (item is! Map) continue;
      final from = item['from']?.toString() ?? '';
      final to = item['to']?.toString() ?? '';
      if (!includedIds.contains(from) || !includedIds.contains(to)) continue;
      final copy = Map<String, dynamic>.from(item);
      final id = edgeDocId(copy);
      if (!seenEdgeIds.add(id)) continue;
      copy['id'] = id;
      clanEdges.add(copy);
    }
  }

  final treeEdits = <Map<String, dynamic>>[];
  final seenEditIds = <String>{};
  if (rawHistory is List) {
    for (final item in rawHistory) {
      if (item is! Map) continue;
      final personId = item['personId']?.toString() ?? '';
      final side = sideById[personId];
      if (side != null && !isClanSide(side, clanSide)) continue;
      final copy = Map<String, dynamic>.from(item);
      final rawId = copy['id']?.toString() ?? '';
      final id = rawId.isNotEmpty
          ? rawId
          : stableTreeEditId(
              atIso: copy['atIso']?.toString() ?? '',
              personId: personId,
              action: copy['action']?.toString() ?? 'edit',
            );
      if (!seenEditIds.add(id)) continue;
      copy['id'] = id;
      treeEdits.add(copy);
    }
  }

  return {
    'clanPersons': clanPersons,
    'clanEdges': clanEdges,
    'treeEdits': treeEdits,
  };
}
