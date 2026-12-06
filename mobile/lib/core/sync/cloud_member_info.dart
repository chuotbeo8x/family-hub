/// Một người trong `{families|clans}/{id}/members/{uid}` trên server (chỉ đọc).
library;

class CloudMemberInfo {
  const CloudMemberInfo({
    required this.uid,
    required this.personId,
    required this.name,
    required this.level,
    this.duties = const [],
    this.branchKey = '',
    this.avatarPath,
    this.hasAvatarPath = false,
  });

  /// Đọc từ bản ghi members. Thiếu personId thì null (không hiển thị được).
  static CloudMemberInfo? fromDoc(String uid, Map<String, dynamic> data) {
    final personId = data['personId'];
    if (personId is! String || personId.isEmpty) return null;
    final name = data['name'];
    final level = data['level'];
    final rawDuties = data['duties'];
    final rawBranch = data['branchKey'];
    final hasAvatarPath = data.containsKey('avatarPath');
    final rawAvatar = data['avatarPath'];
    final avatarPath =
        rawAvatar is String && rawAvatar.trim().isNotEmpty ? rawAvatar.trim() : null;
    return CloudMemberInfo(
      uid: uid,
      personId: personId,
      name: name is String ? name : '',
      level: switch (level) {
        'admin' || 'manager' || 'viewer' || 'senior' => level as String,
        _ => 'member',
      },
      duties: rawDuties is List
          ? List<String>.unmodifiable([
              for (final d in rawDuties)
                if (d != null && '$d'.isNotEmpty) '$d',
            ])
          : const [],
      branchKey: rawBranch is String ? rawBranch : '',
      avatarPath: avatarPath,
      hasAvatarPath: hasAvatarPath,
    );
  }

  final String uid;
  final String personId;
  final String name;

  /// 'admin', 'manager', 'member', 'viewer' hoặc 'senior'.
  final String level;
  final List<String> duties;
  final String branchKey;
  final String? avatarPath;
  final bool hasAvatarPath;
}
