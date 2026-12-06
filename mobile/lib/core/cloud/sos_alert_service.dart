import 'dart:math';

import '../auth/auth_service.dart';
import '../state/app_state.dart';
import '../sync/remote_store.dart';

/// Thông tin một lần bấm SOS được gửi lên `families/{fid}/sosAlerts/{id}`
/// và mở ra trên máy người thân khi nhận thông báo đẩy.
class IncomingSosAlert {
  const IncomingSosAlert({
    required this.id,
    required this.familyId,
    required this.senderUid,
    required this.senderPersonId,
    required this.senderName,
    required this.atIso,
    this.lat,
    this.lng,
    this.accuracyM,
    this.locationIsOld = false,
    this.batteryPercent,
    this.homeAddress = '',
    this.calledName = '',
    this.calledPhone = '',
  });

  final String id;
  final String familyId;
  final String senderUid;
  final String senderPersonId;
  final String senderName;
  final String atIso;
  final double? lat;
  final double? lng;
  final double? accuracyM;
  final bool locationIsOld;
  final int? batteryPercent;
  final String homeAddress;
  final String calledName;
  final String calledPhone;

  static String _str(dynamic v) => v is String ? v : '';
  static double? _doubleOrNull(dynamic v) => v is num ? v.toDouble() : null;
  static int? _intOrNull(dynamic v) => v is num ? v.round() : null;

  factory IncomingSosAlert.fromJson(
    Map<String, dynamic> json, {
    String? id,
    String? familyId,
  }) {
    final resolvedId =
        (id != null && id.trim().isNotEmpty) ? id.trim() : _str(json['id']);
    final resolvedFid = (familyId != null && familyId.trim().isNotEmpty)
        ? familyId.trim()
        : _str(json['familyId']);
    final rawAtIso = _str(json['atIso']);
    return IncomingSosAlert(
      id: resolvedId,
      familyId: resolvedFid,
      senderUid: _str(json['senderUid']),
      senderPersonId: _str(json['senderPersonId']),
      senderName: _str(json['senderName']),
      atIso: rawAtIso.isNotEmpty ? rawAtIso : _str(json['createdAt']),
      lat: _doubleOrNull(json['lat']),
      lng: _doubleOrNull(json['lng']),
      accuracyM: _doubleOrNull(json['accuracyM']),
      locationIsOld: json['locationIsOld'] == true,
      batteryPercent: _intOrNull(json['batteryPercent']),
      homeAddress: _str(json['homeAddress']),
      calledName: _str(json['calledName']),
      calledPhone: _str(json['calledPhone']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'familyId': familyId,
        'senderUid': senderUid,
        'senderPersonId': senderPersonId,
        'senderName': senderName,
        'atIso': atIso,
        'lat': lat,
        'lng': lng,
        'accuracyM': accuracyM,
        'locationIsOld': locationIsOld,
        'batteryPercent': batteryPercent,
        'homeAddress': homeAddress,
        'calledName': calledName,
        'calledPhone': calledPhone,
      };
}

const _idAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

/// Gửi cảnh báo SOS tức thì lên Firestore (`families/{fid}/sosAlerts/{id}`)
/// và đọc chi tiết cảnh báo khi người thân mở thông báo.
class SosAlertService {
  SosAlertService({
    required RemoteStore remote,
    required FamilyHubState state,
    required String deviceId,
    AuthService? auth,
    DateTime Function()? now,
    Random? random,
  })  : _remote = remote,
        _state = state,
        _deviceId = deviceId,
        _auth = auth,
        _now = now ?? DateTime.now,
        _random = random ?? Random.secure();

  final RemoteStore _remote;
  final FamilyHubState _state;
  final String _deviceId;
  final AuthService? _auth;
  final DateTime Function() _now;
  final Random _random;

  String _pick(int n) => String.fromCharCodes([
        for (var i = 0; i < n; i++)
          _idAlphabet.codeUnitAt(_random.nextInt(_idAlphabet.length)),
      ]);

  /// Ghi ngay một bản ghi SOS thật lên `families/{fid}/sosAlerts/{id}`.
  /// Tự bỏ qua nếu chưa gắn nhà trên server, đang ở chế độ Dùng thử, đang thử
  /// SOS (`isTest: true`), hoặc thiếu `uid`. Không bao giờ ném lỗi để tránh làm
  /// chậm hoặc chặn cuộc gọi điện khẩn cấp.
  Future<IncomingSosAlert?> sendSosAlert({
    double? lat,
    double? lng,
    double? accuracyM,
    bool locationIsOld = false,
    int? batteryPercent,
    String? calledName,
    String? calledPhone,
    bool isTest = false,
    DateTime? at,
  }) async {
    if (isTest || !_state.isCloudBound || _state.isExploreMode) {
      return null;
    }
    final fid = (_state.cloudFamilyId ?? '').trim();
    if (fid.isEmpty) return null;

    final uid =
        (_auth?.currentUser?.uid ?? _state.authAccount.cloudUid ?? '').trim();
    if (uid.isEmpty) return null;

    final atTime = (at ?? _now()).toUtc();
    final id = 'sos_${atTime.millisecondsSinceEpoch}_${_pick(6)}';
    final first = _state.sosFirstCall;
    final resolvedCalledName = (calledName ?? first.name).trim();
    final resolvedCalledPhone = (calledPhone ?? first.phone).trim();

    final rawSenderName = _state.sosSenderName.trim();
    final fullName = _state.userProfile.fullName.trim();
    final authName = _state.authAccount.displayName.trim();
    final senderName = rawSenderName.isNotEmpty
        ? rawSenderName
        : (fullName.isNotEmpty
            ? fullName
            : (authName.isNotEmpty ? authName : 'Thành viên'));

    final alert = IncomingSosAlert(
      id: id,
      familyId: fid,
      senderUid: uid,
      senderPersonId: _state.myPersonId,
      senderName: senderName,
      atIso: atTime.toIso8601String(),
      lat: lat,
      lng: lng,
      accuracyM: accuracyM,
      locationIsOld: locationIsOld,
      batteryPercent: batteryPercent,
      homeAddress: _state.userProfile.homeAddress.trim(),
      calledName: resolvedCalledName,
      calledPhone: resolvedCalledPhone,
    );

    try {
      await _remote.apply(
        [
          UpsertOp(
            'families/$fid/sosAlerts',
            id,
            {
              ...alert.toJson(),
              'isTest': false,
            },
          ),
        ],
        deviceId: _deviceId,
      );
      return alert;
    } catch (_) {
      return null;
    }
  }

  /// Đọc chi tiết cảnh báo SOS từ `families/{familyId}/sosAlerts/{alertId}`.
  /// Trả null an toàn khi mất mạng, không đủ quyền hoặc bản ghi không tồn tại.
  Future<IncomingSosAlert?> fetchAlert(String familyId, String alertId) async {
    final fid = familyId.trim();
    final aid = alertId.trim();
    if (fid.isEmpty || aid.isEmpty) return null;
    try {
      final doc = await _remote.getDoc('families/$fid/sosAlerts', aid);
      if (doc == null) return null;
      return IncomingSosAlert.fromJson(doc, id: aid, familyId: fid);
    } catch (_) {
      return null;
    }
  }
}
