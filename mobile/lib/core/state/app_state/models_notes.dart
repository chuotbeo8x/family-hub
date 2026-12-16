part of '../app_state.dart';

/// QR text a phone camera reads to join a Wi-Fi network.
String wifiQrPayload(String ssid, String password, {String security = 'WPA'}) {
  String esc(String v) =>
      v.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');
  final t = security == 'nopass' ? 'nopass' : security;
  return 'WIFI:T:$t;S:${esc(ssid)};${t == 'nopass' ? '' : 'P:${esc(password)};'};';
}

class SharedNote {
  final String id;
  final String title;
  final String content;
  final String updatedBy;
  final String spaceOwner; // 'FAMILY' | 'PERSONAL' | 'CLAN'
  final bool pinned;
  final bool isSensitive;

  /// A Wi-Fi network: name, password and 'WPA' | 'WEP' | 'nopass'.
  final String wifiSsid;
  final String wifiPassword;
  final String wifiSecurity;

  bool get isWifi => wifiSsid.trim().isNotEmpty;

  /// When it was last saved (ISO), '' for old notes.
  final String updatedAtIso;

  const SharedNote({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedBy,
    this.spaceOwner = 'FAMILY',
    this.pinned = false,
    this.isSensitive = false,
    this.wifiSsid = '',
    this.wifiPassword = '',
    this.wifiSecurity = 'WPA',
    this.updatedAtIso = '',
  });

  SharedNote copyWith({
    String? title,
    String? content,
    String? updatedBy,
    String? spaceOwner,
    bool? pinned,
    bool? isSensitive,
    String? wifiSsid,
    String? wifiPassword,
    String? wifiSecurity,
    String? updatedAtIso,
  }) =>
      SharedNote(
        id: id,
        title: title ?? this.title,
        content: content ?? this.content,
        updatedBy: updatedBy ?? this.updatedBy,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        pinned: pinned ?? this.pinned,
        isSensitive: isSensitive ?? this.isSensitive,
        wifiSsid: wifiSsid ?? this.wifiSsid,
        wifiPassword: wifiPassword ?? this.wifiPassword,
        wifiSecurity: wifiSecurity ?? this.wifiSecurity,
        updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'updatedBy': updatedBy,
        'updatedAtIso': updatedAtIso,
        'spaceOwner': spaceOwner,
        'pinned': pinned,
        'isSensitive': isSensitive,
        'wifiSsid': wifiSsid,
        'wifiPassword': wifiPassword,
        'wifiSecurity': wifiSecurity,
      };

  factory SharedNote.fromJson(Map<String, dynamic> j) => SharedNote(
        id: j['id'] as String,
        title: j['title'] as String,
        content: j['content'] as String,
        updatedBy: j['updatedBy'] as String,
        spaceOwner: spaceToOwnerCode(ownerCodeToSpace(j['spaceOwner'] as String? ?? 'FAMILY')),
        pinned: j['pinned'] as bool? ?? false,
        isSensitive: j['isSensitive'] as bool? ?? false,
        wifiSsid: j['wifiSsid'] as String? ?? '',
        wifiPassword: j['wifiPassword'] as String? ?? '',
        wifiSecurity: j['wifiSecurity'] as String? ?? 'WPA',
        updatedAtIso: j['updatedAtIso'] as String? ?? '',
      );
}

/// Why a Wi-Fi password would not work, or null: WPA needs 8 to 63
/// characters, WEP 5 or 13 (or 10/26 hex digits).
String? wifiPasswordProblem(String password, String security, [AppLocalizations? l10n]) {
  if (security == 'nopass') return null;
  final t = l10n ?? appL10n;
  final n = password.length;
  if (n == 0) return t.notebookWifiPasswordEmpty;
  if (security == 'WEP') {
    return const {5, 10, 13, 26}.contains(n) ? null : t.notebookWifiWepLength;
  }
  if (n < 8 || n > 63) return t.notebookWifiWpaLength;
  return null;
}
