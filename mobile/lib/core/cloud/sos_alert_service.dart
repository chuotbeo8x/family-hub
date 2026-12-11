import 'dart:async';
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

/// SOS cũ hơn chừng này thì không cho bấm "Tôi đang xử lý" nữa, chỉ xem
/// (cùng hạn máy chủ thôi gửi báo khẩn).
const sosAckMaxAge = Duration(minutes: 30);

/// Một người đã bấm "Tôi đang xử lý" trên một báo SOS
/// (`families/{fid}/sosAlerts/{id}/acks/{uid}`).
class SosAck {
  const SosAck({required this.uid, required this.name, this.at});

  final String uid;
  final String name;

  /// Giờ máy chủ nhận. Null khi bản ghi còn chờ gửi trên máy.
  final DateTime? at;

  factory SosAck.fromJson(String id, Map<String, dynamic> json) {
    final uid = json['uid'];
    final name = json['name'];
    final at = json['_at'];
    return SosAck(
      uid: uid is String && uid.isNotEmpty ? uid : id,
      name: name is String ? name.trim() : '',
      at: at is String ? DateTime.tryParse(at) : null,
    );
  }
}

/// Xếp theo thứ tự bấm; bản chưa có giờ đứng cuối.
List<SosAck> sortSosAcks(Iterable<SosAck> acks) {
  final list = List<SosAck>.of(acks);
  list.sort((a, b) {
    final at = a.at;
    final bt = b.at;
    if (at == null && bt == null) return a.uid.compareTo(b.uid);
    if (at == null) return 1;
    if (bt == null) return -1;
    return at.compareTo(bt);
  });
  return list;
}

/// Chờ server xác nhận báo khẩn tối đa chừng này rồi mới báo "đang chờ
/// mạng". Ngắn hơn hạn ghi thường vì người bấm SOS cần biết ngay để gọi điện.
const sosConfirmTimeout = Duration(seconds: 5);

enum SosSendStatus {
  /// Server đã nhận, máy chủ sẽ gửi thông báo cho cả nhà.
  sent,

  /// Máy đang mất mạng hoặc mạng chậm: bản ghi nằm chờ trên máy và tự gửi
  /// khi có mạng. Cả nhà CHƯA nhận được gì.
  queued,

  /// Không ghi được (ví dụ bị từ chối quyền).
  failed,
}

/// Kết quả một lần bấm Báo khẩn cho cả nhà.
class SosSendOutcome {
  const SosSendOutcome({
    required this.status,
    required this.alert,
    this.delivered,
  });

  final SosSendStatus status;
  final IncomingSosAlert alert;

  /// Chỉ có khi [status] là [SosSendStatus.queued]: xong với true khi server
  /// nhận bản ghi sau đó, false khi server từ chối.
  final Future<bool>? delivered;
}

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
    Duration confirmTimeout = sosConfirmTimeout,
  })  : _remote = remote,
        _confirmTimeout = confirmTimeout,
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
  final Duration _confirmTimeout;

  /// Tài khoản đang đăng nhập trên máy này (rỗng khi chưa đăng nhập).
  String get myUid =>
      (_auth?.currentUser?.uid ?? _state.authAccount.cloudUid ?? '').trim();

  /// Tên cả nhà nhận ra: tên gọi ở nhà, tên đầy đủ, rồi tên tài khoản.
  String _myName() {
    final rawSenderName = _state.sosSenderName.trim();
    final fullName = _state.userProfile.fullName.trim();
    final authName = _state.authAccount.displayName.trim();
    return rawSenderName.isNotEmpty
        ? rawSenderName
        : (fullName.isNotEmpty
            ? fullName
            : (authName.isNotEmpty ? authName : 'Thành viên')); // l10n-ignore: saved default name
  }

  String _pick(int n) => String.fromCharCodes([
        for (var i = 0; i < n; i++)
          _idAlphabet.codeUnitAt(_random.nextInt(_idAlphabet.length)),
      ]);

  /// Ghi ngay một bản ghi SOS thật lên `families/{fid}/sosAlerts/{id}` và cho
  /// biết server đã nhận thật chưa ([SosSendOutcome.status]).
  /// Trả null (không ghi gì) nếu chưa gắn nhà trên server, đang ở chế độ Dùng
  /// thử, đang thử SOS (`isTest: true`), hoặc thiếu `uid`. Không bao giờ ném
  /// lỗi để tránh làm chậm hoặc chặn cuộc gọi điện khẩn cấp.
  Future<SosSendOutcome?> sendSosAlert({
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

    final uid = myUid;
    if (uid.isEmpty) return null;

    final atTime = (at ?? _now()).toUtc();
    final id = 'sos_${atTime.millisecondsSinceEpoch}_${_pick(6)}';
    final first = _state.sosFirstCall;
    final resolvedCalledName = (calledName ?? first.name).trim();
    final resolvedCalledPhone = (calledPhone ?? first.phone).trim();

    final senderName = _myName();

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

    final ops = [
      UpsertOp(
        'families/$fid/sosAlerts',
        id,
        {
          ...alert.toJson(),
          'isTest': false,
        },
      ),
    ];
    final remote = _remote;
    try {
      if (remote is! TrackedRemoteStore) {
        await remote.apply(ops, deviceId: _deviceId);
        return SosSendOutcome(status: SosSendStatus.sent, alert: alert);
      }
      final write = await (remote as TrackedRemoteStore).applyTracked(
        ops,
        deviceId: _deviceId,
        timeout: _confirmTimeout,
      );
      if (write.confirmed) {
        return SosSendOutcome(status: SosSendStatus.sent, alert: alert);
      }
      return SosSendOutcome(
        status: SosSendStatus.queued,
        alert: alert,
        delivered: write.serverAck.then((_) => true, onError: (_) => false),
      );
    } catch (_) {
      return SosSendOutcome(status: SosSendStatus.failed, alert: alert);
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

  /// SOS này đã quá [sosAckMaxAge] kể từ lúc bấm: chỉ xem, không nhận nữa.
  bool isTooOldToAck(IncomingSosAlert alert) {
    final at = DateTime.tryParse(alert.atIso);
    if (at == null) return false;
    return _now().toUtc().difference(at.toUtc()) > sosAckMaxAge;
  }

  /// Máy này được bấm "Tôi đang xử lý" cho [alert] không: đã gắn nhà, không
  /// phải người gửi, SOS chưa cũ.
  bool canAcknowledge(IncomingSosAlert alert) {
    if (!_state.isCloudBound || _state.isExploreMode) return false;
    final uid = myUid;
    if (uid.isEmpty || alert.id.trim().isEmpty) return false;
    if (alert.senderUid.trim() == uid) return false;
    return !isTooOldToAck(alert);
  }

  /// Ghi "Tôi đang xử lý" của chính máy này lên
  /// `families/{fid}/sosAlerts/{id}/acks/{uid}`; máy chủ báo cho người gửi
  /// và cả nhà. Trả null (không ghi) khi [canAcknowledge] sai. Không ném lỗi.
  Future<SosSendOutcome?> acknowledge(IncomingSosAlert alert) async {
    if (!canAcknowledge(alert)) return null;
    final fid = alert.familyId.trim().isNotEmpty
        ? alert.familyId.trim()
        : (_state.cloudFamilyId ?? '').trim();
    if (fid.isEmpty) return null;
    final uid = myUid;
    var name = _myName();
    if (name.length > 80) name = name.substring(0, 80);
    final ops = [
      UpsertOp(
        'families/$fid/sosAlerts/${alert.id.trim()}/acks',
        uid,
        {'uid': uid, 'name': name},
      ),
    ];
    final remote = _remote;
    try {
      if (remote is! TrackedRemoteStore) {
        await remote.apply(ops, deviceId: _deviceId);
        return SosSendOutcome(status: SosSendStatus.sent, alert: alert);
      }
      final write = await (remote as TrackedRemoteStore).applyTracked(
        ops,
        deviceId: _deviceId,
        timeout: _confirmTimeout,
      );
      if (write.confirmed) {
        return SosSendOutcome(status: SosSendStatus.sent, alert: alert);
      }
      return SosSendOutcome(
        status: SosSendStatus.queued,
        alert: alert,
        delivered: write.serverAck.then((_) => true, onError: (_) => false),
      );
    } catch (_) {
      return SosSendOutcome(status: SosSendStatus.failed, alert: alert);
    }
  }

  /// Danh sách người đã nhận [alertId] (máy chủ đã nhận), theo thứ tự bấm,
  /// cập nhật liên tục.
  /// Mất mạng hay không đủ quyền thì giữ danh sách đang có, không báo lỗi.
  Stream<List<SosAck>> watchAcks(String familyId, String alertId) {
    final fid = familyId.trim();
    final aid = alertId.trim();
    if (fid.isEmpty || aid.isEmpty) return const Stream.empty();
    final path = 'families/$fid/sosAlerts/$aid/acks';
    final acks = <String, SosAck>{};
    StreamSubscription<List<RemoteChange>>? sub;
    late final StreamController<List<SosAck>> controller;
    void emit() {
      // Chỉ tính bản máy chủ đã nhận (có giờ): bản còn chờ trên máy chưa
      // tới ai cả.
      if (!controller.isClosed) {
        controller.add(sortSosAcks(acks.values.where((a) => a.at != null)));
      }
    }

    controller = StreamController<List<SosAck>>(
      onListen: () {
        sub = _remote.watch(path).listen(
          (changes) {
            for (final c in changes) {
              final data = c.data;
              if (data == null) {
                acks.remove(c.id);
              } else {
                acks[c.id] = SosAck.fromJson(c.id, data);
              }
            }
            emit();
          },
          onError: (Object _) {},
        );
        unawaited(_remote.fetchAll(path).then(
          (docs) {
            for (final e in docs.entries) {
              acks.putIfAbsent(e.key, () => SosAck.fromJson(e.key, e.value));
            }
            emit();
          },
          onError: (Object _) {},
        ));
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }
}
