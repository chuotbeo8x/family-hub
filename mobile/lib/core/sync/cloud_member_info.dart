/// Một người trong `families/{fid}/members/{uid}` trên server (chỉ đọc).
library;

class CloudMemberInfo {
  const CloudMemberInfo({
    required this.uid,
    required this.personId,
    required this.name,
    required this.level,
  });

  /// Đọc từ bản ghi members. Thiếu personId thì null (không hiển thị được).
  static CloudMemberInfo? fromDoc(String uid, Map<String, dynamic> data) {
    final personId = data['personId'];
    if (personId is! String || personId.isEmpty) return null;
    final name = data['name'];
    final level = data['level'];
    return CloudMemberInfo(
      uid: uid,
      personId: personId,
      name: name is String ? name : '',
      level: level == 'admin' || level == 'senior' ? level as String : 'member',
    );
  }

  final String uid;
  final String personId;
  final String name;

  /// 'admin', 'member' hoặc 'senior'.
  final String level;
}
