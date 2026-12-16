/// Dịch vụ đồng bộ Két bảo mật mã hoá đầu-cuối (E2EE) riêng theo tài khoản
/// (`users/{uid}/vaultMeta/keyBundle`, `users/{uid}/vaultDocs/{docId}` và
/// Cloud Storage `users/{uid}/vault/{docId}/{pageId}.enc`).
///
/// Tuyệt đối không đồng bộ Két lên `families/` hay `clans/`, không gửi DEK/KEK/
/// mật khẩu/Mã dự phòng lên máy chủ, và không nhập `dart:io` để dùng chung Web/Mobile.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/app_locale.dart';
import '../auth/auth_service.dart';
import '../media/storage_backend.dart';
import '../security/vault_crypto_service.dart';
import '../security/vault_crypto_v2.dart';
import '../state/app_state.dart';
import '../storage/local_database.dart';
import '../sync/remote_store.dart';

const int _computePbkdf2Threshold = 2000;

Map<String, dynamic> _computeCreateVaultKeyBundle(
  Map<String, dynamic> args,
) {
  final created = VaultCryptoV2().createVaultKeyBundle(
    passphrase: args['passphrase'] as String,
    iterations: args['iterations'] as int,
    existingDek: args['existingDek'] as Uint8List?,
    aad: args['aad'] as String,
  );
  return <String, dynamic>{
    'dek': created.dek,
    'recoveryCode': created.recoveryCode,
    'bundle': created.bundle.toJson(),
  };
}

Uint8List _computeUnlockWithPassphrase(Map<String, dynamic> args) {
  final bundle = VaultWrappedKeyBundle.fromJson(
    args['bundle'] as Map<String, dynamic>,
  );
  return VaultCryptoV2().unlockWithPassphrase(
    bundle,
    args['passphrase'] as String,
    aad: args['aad'] as String,
  );
}

Uint8List _computeUnlockWithRecoveryCode(Map<String, dynamic> args) {
  final bundle = VaultWrappedKeyBundle.fromJson(
    args['bundle'] as Map<String, dynamic>,
  );
  return VaultCryptoV2().unlockWithRecoveryCode(
    bundle,
    args['recoveryCode'] as String,
    aad: args['aad'] as String,
  );
}

Map<String, dynamic> _computeChangePassphrase(Map<String, dynamic> args) {
  final cryptoV2 = VaultCryptoV2();
  final bundle = VaultWrappedKeyBundle.fromJson(
    args['bundle'] as Map<String, dynamic>,
  );
  final current = args['currentPassphraseOrRecovery'] as String;
  final newPassphrase = args['newPassphrase'] as String;
  final aad = args['aad'] as String;
  final parsedRecovery = args['parsedRecovery'] as String;

  Uint8List? dek;
  if (current.isNotEmpty) {
    try {
      dek = cryptoV2.unlockWithPassphrase(bundle, current, aad: aad);
    } on VaultCryptoException {
      // Thử tiếp như Mã dự phòng nếu hợp lệ.
    }
  }
  if (dek == null && VaultCryptoV2.isValidRecoveryCode(parsedRecovery)) {
    try {
      dek = cryptoV2.unlockWithRecoveryCode(bundle, parsedRecovery, aad: aad);
    } on VaultCryptoException {
      dek = null;
    }
  }
  if (dek == null) {
    throw VaultCryptoException(
      appL10n.vaultErrWrongPassOrCode,
    );
  }
  final newKek = cryptoV2.deriveKek(
    newPassphrase,
    bundle.saltBytes,
    iterations: bundle.iterations,
  );
  final updatedBundle = bundle.copyWith(
    wrappedByPassphrase: cryptoV2.wrapDek(dek, newKek, aad: aad),
  );
  return <String, dynamic>{
    'dek': dek,
    'bundle': updatedBundle.toJson(),
  };
}

Map<String, dynamic> _computeResetPassphrase(Map<String, dynamic> args) {
  final cryptoV2 = VaultCryptoV2();
  final bundle = VaultWrappedKeyBundle.fromJson(
    args['bundle'] as Map<String, dynamic>,
  );
  final parsedRecovery = args['parsedRecovery'] as String;
  final newPassphrase = args['newPassphrase'] as String;
  final aad = args['aad'] as String;

  final Uint8List dek;
  try {
    dek = cryptoV2.unlockWithRecoveryCode(bundle, parsedRecovery, aad: aad);
  } on VaultCryptoException {
    throw VaultCryptoException(
      appL10n.vaultErrWrongCode,
    );
  }
  final newKek = cryptoV2.deriveKek(
    newPassphrase,
    bundle.saltBytes,
    iterations: bundle.iterations,
  );
  final updatedBundle = bundle.copyWith(
    wrappedByPassphrase: cryptoV2.wrapDek(dek, newKek, aad: aad),
  );
  return <String, dynamic>{
    'dek': dek,
    'bundle': updatedBundle.toJson(),
  };
}

/// Trạng thái đồng bộ Két mã hoá đầu-cuối của tài khoản hiện tại.
enum VaultSyncStatus {
  off,
  syncing,
  synced,
  needsUnlock,
  offline,
  error,
}

/// Dịch vụ điều phối tạo khoá Két đồng bộ, mở khoá trên máy mới, đổi/khôi phục
/// mật khẩu Két và đồng bộ hai chiều các giấy tờ/tệp `.enc` riêng theo `uid`.
class CloudVaultSyncService {
  CloudVaultSyncService({
    required RemoteStore remote,
    required StorageBackend storage,
    required FamilyHubState state,
    required LocalKeyValueStore local,
    required String deviceId,
    AuthService? auth,
    DateTime Function()? now,
    int pbkdf2Iterations = VaultCryptoV2.defaultPbkdf2Iterations,
  })  : _remote = remote,
        _storage = storage,
        _state = state,
        _local = local,
        _deviceId = deviceId,
        _auth = auth,
        _now = now ?? DateTime.now,
        _pbkdf2Iterations = pbkdf2Iterations {
    attachToState();
  }

  final RemoteStore _remote;
  final StorageBackend _storage;
  final FamilyHubState _state;
  final LocalKeyValueStore _local;
  final String _deviceId;
  final AuthService? _auth;
  final DateTime Function() _now;
  final int _pbkdf2Iterations;

  static const String keyBundleDocId = 'keyBundle';
  static const String _activeUidKey = 'vault_sync_active_uid';
  static String _manifestKey(String uid) => 'vault_sync_manifest_$uid';

  static String vaultMetaCollection(String uid) => 'users/$uid/vaultMeta';
  static String vaultDocsCollection(String uid) => 'users/$uid/vaultDocs';
  static String vaultStorageDir(String uid, String docId) =>
      'users/$uid/vault/$docId';

  static String wrapDekAad(String uid) => 'family-hub:vault:v2:dek:$uid';
  static String docEnvelopeAad(String uid, String docId) =>
      'family-hub:vault:v2:doc:$uid:$docId';

  VaultCryptoService get _crypto => _state.cryptoService;

  final ValueNotifier<VaultSyncStatus> _status =
      ValueNotifier(VaultSyncStatus.off);
  ValueListenable<VaultSyncStatus> get status => _status;

  final ValueNotifier<Object?> _lastError = ValueNotifier(null);
  ValueListenable<Object?> get lastErrorListenable => _lastError;
  Object? get lastError => _lastError.value;

  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  String? _activeUid;
  String? get activeUid => _activeUid;

  bool _syncEnabled = false;
  bool get isSyncEnabled => _syncEnabled && !_state.isExploreMode;

  bool get hasUnlockedDek => _crypto.hasActiveDek;

  bool? _remoteVaultExists;
  bool? get remoteVaultExists => _remoteVaultExists;

  StreamSubscription<List<RemoteChange>>? _watchSub;
  String? _watchingUid;

  /// Lượt nghe thay đổi đã báo lỗi: coi như không còn nghe, lần tải sau phải
  /// nghe lại.
  bool _watchFailed = false;

  /// Lần cuối tải hết giấy tờ từ server thành công (không tính các thay đổi
  /// nhận qua lượt nghe).
  DateTime? _lastFullPullAt;

  /// Quay lại app trong khoảng này sau một lần tải hết thành công thì không
  /// tải lại: lượt nghe thay đổi đã đưa bản mới về. Mỗi lần tải hết tính một
  /// lượt đọc Firestore cho mỗi giấy tờ.
  static const Duration resumePullInterval = Duration(minutes: 30);
  static const Duration _defaultOnlineWriteTimeout = Duration(seconds: 8);
  int _gen = 0;
  int _reencryptCounter = 0;
  Future<void> _opChain = Future<void>.value();

  Future<void> _applyConfirmedOnline(
    List<RemoteOp> ops, {
    Duration timeout = _defaultOnlineWriteTimeout,
  }) async {
    if (ops.isEmpty) return;
    if (_remote case final TrackedRemoteStore trackedRemote) {
      final tracked = await trackedRemote.applyTracked(
        ops,
        deviceId: _deviceId,
        timeout: timeout,
      );
      if (!tracked.confirmed) {
        unawaited(tracked.serverAck.then<void>((_) {}, onError: (Object _) {}));
        throw const RemoteOfflineException();
      }
      return;
    }
    await _remote.apply(ops, deviceId: _deviceId);
  }

  Future<R> _runPbkdf2<Q, R>(
    ComputeCallback<Q, R> callback,
    Q message, {
    required int iterations,
  }) {
    if (iterations <= _computePbkdf2Threshold) {
      return Future<R>.sync(() => callback(message));
    }
    return compute(callback, message);
  }

  /// Đính kèm các hook lên [FamilyHubState] để thêm/sửa/xoá giấy tờ tự đồng bộ.
  void attachToState() {
    _state.onVaultDocumentUpserted = handleLocalDocumentUpsert;
    _state.onVaultDocumentDeleted = handleLocalDocumentDelete;
  }

  /// Huỷ gắn các hook khỏi [FamilyHubState] nếu không còn dùng.
  void detachFromState() {
    if (identical(_state.onVaultDocumentUpserted, handleLocalDocumentUpsert)) {
      _state.onVaultDocumentUpserted = null;
    }
    if (identical(_state.onVaultDocumentDeleted, handleLocalDocumentDelete)) {
      _state.onVaultDocumentDeleted = null;
    }
  }

  String _validateUid(String rawUid) {
    final uid = rawUid.trim();
    if (uid.isEmpty || uid.contains('/') || uid == '.' || uid == '..') {
      throw ArgumentError.value(rawUid, 'uid', appL10n.vaultErrBadUid);
    }
    return uid;
  }

  String? _resolveCurrentUid([String? explicitUid]) {
    final raw = explicitUid?.trim() ??
        _activeUid ??
        _auth?.currentUser?.uid ??
        _state.authAccount.cloudUid;
    if (raw == null || raw.trim().isEmpty) return null;
    return raw.trim();
  }

  void _requireNotExplore() {
    if (_state.isExploreMode) {
      throw StateError(appL10n.vaultErrDemoMode);
    }
  }

  int _inFlightOps = 0;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    _inFlightOps++;
    final next = _opChain.then((_) => action());
    _opChain = next.then<void>(
      (_) => _inFlightOps--,
      onError: (Object _) => _inFlightOps--,
    );
    return next;
  }

  static Map<String, dynamic> _strip(Map<String, dynamic> raw) {
    final copy = Map<String, dynamic>.from(raw);
    copy.remove('_by');
    copy.remove('_at');
    return copy;
  }

  static String _cleanToken(String raw) {
    final out = StringBuffer();
    for (final code in raw.codeUnits) {
      final ok = (code >= 0x30 && code <= 0x39) ||
          (code >= 0x41 && code <= 0x5A) ||
          (code >= 0x61 && code <= 0x7A) ||
          code == 0x2D ||
          code == 0x5F;
      if (ok) {
        out.writeCharCode(code);
      } else if (code == 0x2B) {
        out.write('-');
      } else if (code == 0x2F) {
        out.write('_');
      }
    }
    final res = out.toString();
    return res.isEmpty ? 'b' : (res.length > 24 ? res.substring(0, 24) : res);
  }

  static bool _isRemoteOlderThanLocal(
    String remoteUpdatedAtIso,
    String localUpdatedAtIso,
  ) {
    final localTrim = localUpdatedAtIso.trim();
    if (localTrim.isEmpty) return false;
    final remoteTrim = remoteUpdatedAtIso.trim();
    if (remoteTrim.isEmpty) return true;
    final localDt = DateTime.tryParse(localTrim)?.toUtc();
    final remoteDt = DateTime.tryParse(remoteTrim)?.toUtc();
    if (localDt != null && remoteDt != null) {
      return remoteDt.isBefore(localDt);
    }
    return remoteTrim.compareTo(localTrim) < 0;
  }

  static bool _vaultDocEquals(VaultDocument a, VaultDocument b) =>
      a.id == b.id &&
      a.title == b.title &&
      a.type == b.type &&
      a.encryptedSize == b.encryptedSize &&
      a.updatedAt == b.updatedAt &&
      a.spaceOwner == b.spaceOwner &&
      a.note == b.note &&
      a.encryptedFilePath == b.encryptedFilePath &&
      a.ivBase64 == b.ivBase64 &&
      a.expiryDate == b.expiryDate &&
      a.ownerName == b.ownerName &&
      a.docNumber == b.docNumber &&
      a.updatedAtIso == b.updatedAtIso &&
      listEquals(a.pagePaths, b.pagePaths) &&
      listEquals(a.pageIvs, b.pageIvs);

  // ==================== MANIFEST CỤC BỘ (CHỈ LƯU ÁNH XẠ ĐỒNG BỘ) ====================

  Future<_VaultSyncManifest> _loadManifest(String uid) async {
    try {
      final raw = await _local.readJson(_manifestKey(uid));
      if (raw != null) return _VaultSyncManifest.fromJson(raw);
    } catch (_) {}
    return _VaultSyncManifest.empty();
  }

  Future<void> _saveManifest(String uid, _VaultSyncManifest manifest) async {
    await _local.writeJson(_activeUidKey, {'uid': uid});
    await _local.writeJson(_manifestKey(uid), manifest.toJson());
  }

  Future<void> _clearAllLocalManifests() async {
    String? savedUid;
    try {
      final active = await _local.readJson(_activeUidKey);
      final raw = active?['uid'];
      if (raw is String && raw.isNotEmpty) savedUid = raw;
    } catch (_) {}
    for (final uid in <String>{
      if (_activeUid != null && _activeUid!.isNotEmpty) _activeUid!,
      if (_watchingUid != null && _watchingUid!.isNotEmpty) _watchingUid!,
      if (savedUid != null && savedUid.isNotEmpty) savedUid,
    }) {
      await _local.deleteKey(_manifestKey(uid)).catchError((Object _) {});
    }
    await _local.deleteKey(_activeUidKey).catchError((Object _) {});
  }

  // ==================== KIỂM TRA & BẬT ĐỒNG BỘ / MỞ KHOÁ ====================

  /// Kiểm tra máy chủ đã có `users/{uid}/vaultMeta/keyBundle` hay chưa (đọc thẳng từ server).
  Future<bool> hasRemoteVault(String uid) async {
    if (_state.isExploreMode) return false;
    final cleanUid = _validateUid(uid);
    final gen = _gen;
    final docs = await _remote.fetchAll(
      vaultMetaCollection(cleanUid),
      serverOnly: true,
    );
    final exists = docs.containsKey(keyBundleDocId);
    if (gen == _gen) {
      _remoteVaultExists = exists;
    }
    return exists;
  }

  /// Tải gói bọc khoá `VaultWrappedKeyBundle` từ Firestore (`null` nếu chưa có, đọc thẳng từ server).
  Future<VaultWrappedKeyBundle?> fetchRemoteKeyBundle(String uid) async {
    if (_state.isExploreMode) return null;
    final cleanUid = _validateUid(uid);
    final gen = _gen;
    final docs = await _remote.fetchAll(
      vaultMetaCollection(cleanUid),
      serverOnly: true,
    );
    final raw = docs[keyBundleDocId];
    if (raw == null) {
      if (gen == _gen) {
        _remoteVaultExists = false;
      }
      return null;
    }
    if (gen == _gen) {
      _remoteVaultExists = true;
    }
    return VaultWrappedKeyBundle.fromJson(_strip(raw));
  }

  /// Bật đồng bộ Két lần đầu cho [uid] với [vaultPassphrase] (>= 8 ký tự).
  ///
  /// - Từ chối nếu máy chủ đã có `users/{uid}/vaultMeta/keyBundle` để không bao giờ
  ///   tạo DEK mới ghi đè lên Két cũ trên server.
  /// - Nâng cấp giấy tờ v1 cục bộ sang v2 (nếu có), đẩy `keyBundle` và toàn bộ
  ///   giấy tờ Két hiện có đã mã hoá lên `users/{uid}/vaultDocs` + Storage.
  /// - Trả về **Mã dự phòng 24 ký tự** (chỉ trả một lần lúc tạo để người dùng lưu).
  Future<String> enableSync({
    required String uid,
    required String vaultPassphrase,
  }) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) {
        throw StateError(appL10n.vaultErrSessionStopped);
      }
      final cleanUid = _validateUid(uid);

      if (!VaultCryptoV2.isValidPassphrase(vaultPassphrase)) {
        throw VaultCryptoException(
          appL10n.vaultSyncPassTooShort(
          VaultCryptoV2.minPassphraseLength,
        ),
        );
      }

      _lastError.value = null;
      _status.value = VaultSyncStatus.syncing;

      try {
        if (await hasRemoteVault(cleanUid)) {
          throw VaultCryptoException(
            appL10n.vaultErrAccountHasSafe,
          );
        }
        if (gen != _gen) {
          throw StateError(appL10n.vaultErrSessionStopped);
        }

        final existingDek =
            _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
        final createdRaw = await _runPbkdf2(
          _computeCreateVaultKeyBundle,
          <String, dynamic>{
            'passphrase': vaultPassphrase,
            'iterations': _pbkdf2Iterations,
            'existingDek': existingDek,
            'aad': wrapDekAad(cleanUid),
          },
          iterations: _pbkdf2Iterations,
        );
        if (gen != _gen) {
          throw StateError(appL10n.vaultErrSessionStopped);
        }

        final createdDek = createdRaw['dek'] as Uint8List;
        final recoveryCode = createdRaw['recoveryCode'] as String;
        final createdBundle = VaultWrappedKeyBundle.fromJson(
          createdRaw['bundle'] as Map<String, dynamic>,
        );

        final metaPayload = <String, dynamic>{
          ...createdBundle.toJson(),
          'updatedAtIso': _now().toUtc().toIso8601String(),
        };
        try {
          if (_remote case final StrictOnlineRemoteStore strictRemote) {
            await strictRemote.applySingleCreateStrictOnline(
              collectionPath: vaultMetaCollection(cleanUid),
              docId: keyBundleDocId,
              data: metaPayload,
              deviceId: _deviceId,
            );
          } else {
            await _remote.apply([
              UpsertOp(
                vaultMetaCollection(cleanUid),
                keyBundleDocId,
                metaPayload,
              ),
            ], deviceId: _deviceId);
          }
        } on RemotePermissionException {
          var existsOnServer = false;
          try {
            existsOnServer = await hasRemoteVault(cleanUid);
          } catch (_) {}
          if (existsOnServer) {
            if (gen == _gen) _remoteVaultExists = true;
            throw VaultCryptoException(
              appL10n.vaultErrAccountHasSafe,
            );
          }
          rethrow;
        }

        // Đọc lại từ server thật để phát hiện mất mạng bị xếp hàng hoặc máy khác vừa tạo song song.
        final confirmedBundle = await fetchRemoteKeyBundle(cleanUid);
        if (confirmedBundle == null) {
          throw const RemoteOfflineException();
        }
        if (confirmedBundle.saltBase64 != createdBundle.saltBase64) {
          if (gen == _gen) _remoteVaultExists = true;
          throw VaultCryptoException(
            appL10n.vaultErrAccountHasSafe,
          );
        }

        // Từ đây keyBundle đã ghi thành công trên server: luôn trả về recoveryCode
        // kể cả khi đẩy từng giấy tờ gặp lỗi mạng hay lỗi Storage/tệp.
        Object? firstPostCreateError;
        var sawOffline = false;

        try {
          await _crypto.setActiveDek(createdDek, persist: true);
          await _state.migrateVaultV1ToV2(
            dek: createdDek,
            persistDekToKeyStorage: true,
            continueOnMissingFile: true,
          );
        } catch (e) {
          firstPostCreateError ??= e;
        }

        if (gen == _gen) {
          _activeUid = cleanUid;
          _syncEnabled = true;
          _remoteVaultExists = true;

          try {
            final manifest = await _loadManifest(cleanUid);
            manifest.enabled = true;
            await _saveManifest(cleanUid, manifest);
          } catch (e) {
            firstPostCreateError ??= e;
          }

          for (final doc in List<VaultDocument>.from(_state.vaultDocs)) {
            if (gen != _gen) break;
            try {
              await _pushDocumentInternal(
                doc,
                uid: cleanUid,
                dek: createdDek,
                gen: gen,
              );
              if (_status.value == VaultSyncStatus.offline) {
                sawOffline = true;
              }
            } catch (e) {
              firstPostCreateError ??= e;
              try {
                final m = await _loadManifest(cleanUid);
                m.pendingPushIds.add(doc.id);
                m.pendingDeletes.remove(doc.id);
                await _saveManifest(cleanUid, m);
              } catch (_) {}
            }
          }

          if (gen == _gen) {
            final refreshedManifest = await _loadManifest(cleanUid);
            await _startWatchingInternal(cleanUid, gen);
            if (firstPostCreateError != null) {
              _lastError.value = firstPostCreateError;
              _status.value = VaultSyncStatus.error;
            } else if (sawOffline ||
                refreshedManifest.pendingPushIds.isNotEmpty) {
              _lastError.value = null;
              _status.value = VaultSyncStatus.offline;
            } else {
              _lastSyncedAt = _now();
              _lastError.value = null;
              _status.value = VaultSyncStatus.synced;
            }
          }
        }
        return recoveryCode;
      } catch (e) {
        if (gen == _gen) {
          _lastError.value = e;
          _status.value = e is RemoteOfflineException ||
                  e is StorageNetworkException
              ? VaultSyncStatus.offline
              : VaultSyncStatus.error;
        }
        rethrow;
      }
    });
  }

  /// Mở khoá Két đồng bộ trên máy thứ hai bằng [vaultPassphrase] hoặc [recoveryCode],
  /// lưu bền vững DEK vào [VaultKeyStorage], kéo toàn bộ giấy tờ & ảnh `.enc` về máy.
  Future<bool> unlockOnSecondDevice({
    required String uid,
    String? vaultPassphrase,
    String? recoveryCode,
  }) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return false;
      final cleanUid = _validateUid(uid);

      final pass = vaultPassphrase ?? '';
      final rec = recoveryCode?.trim() ?? '';
      if (pass.isEmpty && rec.isEmpty) {
        throw VaultCryptoException(
          appL10n.vaultErrEnterPassOrCode,
        );
      }

      _lastError.value = null;
      _status.value = VaultSyncStatus.syncing;

      try {
        final bundle = await fetchRemoteKeyBundle(cleanUid);
        if (gen != _gen) return false;
        if (bundle == null) {
          throw VaultCryptoException(
            appL10n.vaultErrNoCloudSafe,
          );
        }

        final Uint8List serverDek;
        if (pass.isNotEmpty) {
          try {
            serverDek = await _runPbkdf2(
              _computeUnlockWithPassphrase,
              <String, dynamic>{
                'bundle': bundle.toJson(),
                'passphrase': pass,
                'aad': wrapDekAad(cleanUid),
              },
              iterations: bundle.iterations,
            );
          } on VaultCryptoException {
            throw VaultCryptoException(
              appL10n.vaultErrWrongPass,
            );
          }
        } else {
          final parsedRec = parseRecoveryInput(rec);
          if (!VaultCryptoV2.isValidRecoveryCode(parsedRec)) {
            throw VaultCryptoException(
              appL10n.vaultErrCodeFormat,
            );
          }
          try {
            serverDek = await _runPbkdf2(
              _computeUnlockWithRecoveryCode,
              <String, dynamic>{
                'bundle': bundle.toJson(),
                'recoveryCode': parsedRec,
                'aad': wrapDekAad(cleanUid),
              },
              iterations: bundle.iterations,
            );
          } on VaultCryptoException {
            throw VaultCryptoException(
              appL10n.vaultErrWrongCode,
            );
          }
        }

        if (gen != _gen) return false;

        // Nếu máy hiện tại trước đó có dữ liệu v1 hoặc v2 tạo bằng một DEK cục bộ
        // khác, chuyển đổi an toàn 5 bước sang [serverDek] trước khi ghi đè Keystore.
        final previousLocalDek =
            _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
        if (previousLocalDek != null &&
            !vaultBytesEqual(previousLocalDek, serverDek)) {
          await _reencryptLocalV2Documents(
            fromDek: previousLocalDek,
            toDek: serverDek,
          );
        }
        await _state.migrateVaultV1ToV2(
          dek: serverDek,
          persistDekToKeyStorage: true,
          continueOnMissingFile: true,
        );
        await _crypto.setActiveDek(serverDek, persist: true);

        if (gen != _gen) return false;
        _activeUid = cleanUid;
        _syncEnabled = true;
        _remoteVaultExists = true;

        final manifest = await _loadManifest(cleanUid);
        manifest.enabled = true;
        await _saveManifest(cleanUid, manifest);

        await _pullAllInternal(uid: cleanUid, dek: serverDek, gen: gen);
        if (gen == _gen) {
          await _startWatchingInternal(cleanUid, gen);
        }
        return true;
      } catch (e) {
        if (gen == _gen) {
          _lastError.value = e;
          _status.value = e is RemoteOfflineException ||
                  e is StorageNetworkException
              ? VaultSyncStatus.offline
              : (e is VaultCryptoException && !_crypto.hasActiveDek
                  ? (_remoteVaultExists == true
                      ? VaultSyncStatus.needsUnlock
                      : VaultSyncStatus.error)
                  : VaultSyncStatus.error);
        }
        rethrow;
      }
    });
  }

  /// Tách chuỗi mã dự phòng từ link QR `giaky://vault-recovery?code=...` hoặc chuỗi thường.
  static String parseRecoveryInput(String raw) {
    final trimmed = raw.trim();
    final match = RegExp(r'[?&]code=([A-Za-z0-9\-_\s]+)').firstMatch(trimmed);
    if (match != null) {
      return match.group(1)!.trim();
    }
    return trimmed;
  }

  /// Đổi Mật khẩu Két (chỉ bọc lại DEK trên `users/{uid}/vaultMeta/keyBundle`,
  /// chấp nhận mật khẩu Két hiện tại hoặc Mã dự phòng 24 ký tự).
  Future<void> changePassphrase({
    required String uid,
    required String currentPassphraseOrRecovery,
    required String newPassphrase,
  }) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final cleanUid = _validateUid(uid);
      if (!VaultCryptoV2.isValidPassphrase(newPassphrase)) {
        throw VaultCryptoException(
          appL10n.vaultSyncNewPassTooShort(
          VaultCryptoV2.minPassphraseLength,
        ),
        );
      }
      final bundle = await fetchRemoteKeyBundle(cleanUid);
      if (gen != _gen) return;
      if (bundle == null) {
        throw VaultCryptoException(
          appL10n.vaultErrNoCloudSafe,
        );
      }

      final result = await _runPbkdf2(
        _computeChangePassphrase,
        <String, dynamic>{
          'bundle': bundle.toJson(),
          'currentPassphraseOrRecovery': currentPassphraseOrRecovery,
          'parsedRecovery': parseRecoveryInput(currentPassphraseOrRecovery),
          'newPassphrase': newPassphrase,
          'aad': wrapDekAad(cleanUid),
        },
        iterations: bundle.iterations,
      );
      if (gen != _gen) return;

      final dek = result['dek'] as Uint8List;
      final updatedBundle = VaultWrappedKeyBundle.fromJson(
        result['bundle'] as Map<String, dynamic>,
      );

      try {
        await _applyConfirmedOnline([
          UpsertOp(
            vaultMetaCollection(cleanUid),
            keyBundleDocId,
            {
              ...updatedBundle.toJson(),
              'updatedAtIso': _now().toUtc().toIso8601String(),
            },
          ),
        ]);
        if (gen != _gen) return;
        final confirmed = await fetchRemoteKeyBundle(cleanUid);
        if (gen != _gen) return;
        if (confirmed == null ||
            confirmed.saltBase64 != updatedBundle.saltBase64 ||
            confirmed.wrappedByPassphrase.cipherBase64 !=
                updatedBundle.wrappedByPassphrase.cipherBase64) {
          throw const RemoteOfflineException();
        }
      } on RemoteOfflineException {
        if (gen == _gen) {
          _lastError.value = null;
          _status.value = VaultSyncStatus.offline;
        }
        rethrow;
      }

      final previousLocalDek =
          _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
      if (previousLocalDek != null && !vaultBytesEqual(previousLocalDek, dek)) {
        await _reencryptLocalV2Documents(
          fromDek: previousLocalDek,
          toDek: dek,
        );
      }
      await _state.migrateVaultV1ToV2(
        dek: dek,
        persistDekToKeyStorage: true,
        continueOnMissingFile: true,
      );
      await _crypto.setActiveDek(dek, persist: true);
      if (gen != _gen) return;

      _activeUid = cleanUid;
      _syncEnabled = true;
      _remoteVaultExists = true;
      final manifest = await _loadManifest(cleanUid);
      if (gen != _gen) return;
      manifest.enabled = true;
      await _saveManifest(cleanUid, manifest);
      if (gen != _gen) return;
      _lastSyncedAt = _now();
      _lastError.value = null;
      _status.value = VaultSyncStatus.synced;
      if (_watchingUid != cleanUid || _watchSub == null || _watchFailed) {
        await _pullAllInternal(uid: cleanUid, dek: dek, gen: gen);
      }
    });
  }

  /// Đặt lại Mật khẩu Két mới bằng Mã dự phòng 24 ký tự (không đổi DEK hay giấy tờ).
  Future<void> resetPassphraseWithRecoveryCode({
    required String uid,
    required String recoveryCode,
    required String newPassphrase,
  }) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final cleanUid = _validateUid(uid);
      if (!VaultCryptoV2.isValidPassphrase(newPassphrase)) {
        throw VaultCryptoException(
          appL10n.vaultSyncNewPassTooShort(
          VaultCryptoV2.minPassphraseLength,
        ),
        );
      }
      final bundle = await fetchRemoteKeyBundle(cleanUid);
      if (gen != _gen) return;
      if (bundle == null) {
        throw VaultCryptoException(
          appL10n.vaultErrNoCloudSafe,
        );
      }
      final parsedRec = parseRecoveryInput(recoveryCode);
      if (!VaultCryptoV2.isValidRecoveryCode(parsedRec)) {
        throw VaultCryptoException(
          appL10n.vaultErrCodeFormat,
        );
      }

      final result = await _runPbkdf2(
        _computeResetPassphrase,
        <String, dynamic>{
          'bundle': bundle.toJson(),
          'parsedRecovery': parsedRec,
          'newPassphrase': newPassphrase,
          'aad': wrapDekAad(cleanUid),
        },
        iterations: bundle.iterations,
      );
      if (gen != _gen) return;

      final dek = result['dek'] as Uint8List;
      final updatedBundle = VaultWrappedKeyBundle.fromJson(
        result['bundle'] as Map<String, dynamic>,
      );

      try {
        await _applyConfirmedOnline([
          UpsertOp(
            vaultMetaCollection(cleanUid),
            keyBundleDocId,
            {
              ...updatedBundle.toJson(),
              'updatedAtIso': _now().toUtc().toIso8601String(),
            },
          ),
        ]);
        if (gen != _gen) return;
        final confirmed = await fetchRemoteKeyBundle(cleanUid);
        if (gen != _gen) return;
        if (confirmed == null ||
            confirmed.saltBase64 != updatedBundle.saltBase64 ||
            confirmed.wrappedByPassphrase.cipherBase64 !=
                updatedBundle.wrappedByPassphrase.cipherBase64) {
          throw const RemoteOfflineException();
        }
      } on RemoteOfflineException {
        if (gen == _gen) {
          _lastError.value = null;
          _status.value = VaultSyncStatus.offline;
        }
        rethrow;
      }

      final previousLocalDek =
          _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
      if (previousLocalDek != null && !vaultBytesEqual(previousLocalDek, dek)) {
        await _reencryptLocalV2Documents(
          fromDek: previousLocalDek,
          toDek: dek,
        );
      }
      await _state.migrateVaultV1ToV2(
        dek: dek,
        persistDekToKeyStorage: true,
        continueOnMissingFile: true,
      );
      await _crypto.setActiveDek(dek, persist: true);
      if (gen != _gen) return;

      _activeUid = cleanUid;
      _syncEnabled = true;
      _remoteVaultExists = true;
      final manifest = await _loadManifest(cleanUid);
      if (gen != _gen) return;
      manifest.enabled = true;
      await _saveManifest(cleanUid, manifest);
      if (gen != _gen) return;
      _lastSyncedAt = _now();
      _lastError.value = null;
      _status.value = VaultSyncStatus.synced;
      if (_watchingUid != cleanUid || _watchSub == null || _watchFailed) {
        await _pullAllInternal(uid: cleanUid, dek: dek, gen: gen);
      }
    });
  }

  // ==================== ĐẨY / XOÁ / KÉO GIẤY TỜ KÉT ====================

  Future<void> handleLocalDocumentUpsert(VaultDocument doc) {
    if (!isSyncEnabled) return Future<void>.value();
    return pushDocument(doc);
  }

  Future<void> handleLocalDocumentDelete(String docId) {
    if (!isSyncEnabled) return Future<void>.value();
    return deleteDocument(docId);
  }

  /// Mã hoá metadata giấy tờ + đẩy nguyên trạng tệp `.enc` lên Storage & Firestore.
  Future<void> pushDocument(VaultDocument doc, {String? uid}) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final resolvedUid = _resolveCurrentUid(uid);
      if (resolvedUid == null || !_syncEnabled) return;
      final dek = _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
      if (gen != _gen) return;
      if (dek == null) {
        _status.value = VaultSyncStatus.needsUnlock;
        return;
      }
      await _pushDocumentInternal(doc, uid: resolvedUid, dek: dek, gen: gen);
    });
  }

  Future<void> _pushDocumentInternal(
    VaultDocument doc, {
    required String uid,
    required Uint8List dek,
    int? gen,
  }) async {
    bool isStale() => gen != null && gen != _gen;
    final manifest = await _loadManifest(uid);
    if (isStale()) return;
    final entry = manifest.docs[doc.id] ?? _VaultDocManifest.empty();
    final oldRemotePaths = entry.allRemotePaths();

    try {
      var effectiveDoc = doc;
      if (_needsV1Migration(effectiveDoc)) {
        await _state.migrateVaultV1ToV2(
          dek: dek,
          persistDekToKeyStorage: true,
          onlyDocId: effectiveDoc.id,
        );
        if (isStale()) return;
        effectiveDoc =
            _state.vaultDocs.where((d) => d.id == doc.id).firstOrNull ?? doc;
      }

      final nextLocalToRemote = <String, String>{};
      String? remoteCoverPath;
      final remotePagePaths = <String>[];
      final uploadedPageIvs = <String>[];

      if (effectiveDoc.hasEncryptedAttachment) {
        final localCover = effectiveDoc.encryptedFilePath!;
        final coverIv = effectiveDoc.ivBase64!;
        remoteCoverPath = await _ensureUploadedAttachment(
          uid: uid,
          docId: effectiveDoc.id,
          localFileRef: localCover,
          ivBase64: coverIv,
          slotTag: 'cover',
          existingRemote: entry.localToRemote[localCover],
        );
        if (isStale()) return;
        if (remoteCoverPath != null) {
          nextLocalToRemote[localCover] = remoteCoverPath;
        }
      }

      final pageCount = effectiveDoc.pagePaths.length < effectiveDoc.pageIvs.length
          ? effectiveDoc.pagePaths.length
          : effectiveDoc.pageIvs.length;
      for (var i = 0; i < pageCount; i++) {
        final localPage = effectiveDoc.pagePaths[i];
        final pageIv = effectiveDoc.pageIvs[i];
        final remotePage = await _ensureUploadedAttachment(
          uid: uid,
          docId: effectiveDoc.id,
          localFileRef: localPage,
          ivBase64: pageIv,
          slotTag: 'p$i',
          existingRemote: entry.localToRemote[localPage],
        );
        if (isStale()) return;
        if (remotePage != null) {
          remotePagePaths.add(remotePage);
          uploadedPageIvs.add(pageIv);
          nextLocalToRemote[localPage] = remotePage;
        }
      }

      final keepPaths = <String>{
        if (remoteCoverPath != null) remoteCoverPath,
        ...remotePagePaths,
      };

      final updatedAtIso = effectiveDoc.updatedAtIso.isNotEmpty
          ? effectiveDoc.updatedAtIso
          : _now().toUtc().toIso8601String();
      final plainEnvelope = <String, dynamic>{
        'id': effectiveDoc.id,
        'title': effectiveDoc.title,
        'type': effectiveDoc.type,
        'encryptedSize': effectiveDoc.encryptedSize,
        'updatedAt': effectiveDoc.updatedAt,
        'spaceOwner': effectiveDoc.spaceOwner,
        'note': effectiveDoc.note,
        'ivBase64': remoteCoverPath != null ? effectiveDoc.ivBase64 : null,
        'expiryDate': effectiveDoc.expiryDate,
        'ownerName': effectiveDoc.ownerName,
        'docNumber': effectiveDoc.docNumber,
        'pageIvs': uploadedPageIvs,
        'updatedAtIso': updatedAtIso,
        if (remoteCoverPath != null) 'remoteCoverPath': remoteCoverPath,
        if (remotePagePaths.isNotEmpty) 'remotePagePaths': remotePagePaths,
      };

      final encryptedEnvelope = _crypto.cryptoV2.encryptJson(
        plainEnvelope,
        dek,
        aad: docEnvelopeAad(uid, effectiveDoc.id),
      );

      await _applyConfirmedOnline([
        UpsertOp(
          vaultDocsCollection(uid),
          effectiveDoc.id,
          {
            'id': effectiveDoc.id,
            'version': VaultCryptoV2.currentVersion,
            'updatedAtIso': updatedAtIso,
            'deleted': false,
            'envelopeIvBase64': encryptedEnvelope.nonceBase64,
            'envelopeCipherBase64': encryptedEnvelope.cipherBase64,
            'envelopeTagBase64': encryptedEnvelope.tagBase64,
          },
        ),
      ]);
      if (isStale()) return;

      // Chỉ dọn các tệp Storage cũ sau khi metadata mới trên Firestore đã ghi thành công.
      for (final oldPath in oldRemotePaths) {
        if (!keepPaths.contains(oldPath)) {
          try {
            await _safeDeleteStorage(oldPath);
          } on StorageNetworkException {
            // Bỏ qua nếu mất mạng tức thời ngay sau khi Firestore đã ghi; không làm hỏng trạng thái.
          }
          if (isStale()) return;
        }
      }

      manifest.docs[effectiveDoc.id] = _VaultDocManifest(
        updatedAtIso: updatedAtIso,
        deleted: false,
        remoteCoverPath: remoteCoverPath,
        remotePagePaths: remotePagePaths,
        localToRemote: nextLocalToRemote,
      );
      manifest.pendingPushIds.remove(effectiveDoc.id);
      manifest.pendingDeletes.remove(effectiveDoc.id);
      await _saveManifest(uid, manifest);
      if (isStale()) return;

      _lastSyncedAt = _now();
      _lastError.value = null;
      _status.value = VaultSyncStatus.synced;
    } on RemoteOfflineException {
      if (isStale()) return;
      manifest.pendingPushIds.add(doc.id);
      manifest.pendingDeletes.remove(doc.id);
      await _saveManifest(uid, manifest);
      if (isStale()) return;
      _lastError.value = null;
      _status.value = VaultSyncStatus.offline;
    } on StorageNetworkException {
      if (isStale()) return;
      manifest.pendingPushIds.add(doc.id);
      manifest.pendingDeletes.remove(doc.id);
      await _saveManifest(uid, manifest);
      if (isStale()) return;
      _lastError.value = null;
      _status.value = VaultSyncStatus.offline;
    } catch (e) {
      if (!isStale()) {
        _lastError.value = e;
        _status.value = VaultSyncStatus.error;
      }
      rethrow;
    }
  }

  Future<String?> _ensureUploadedAttachment({
    required String uid,
    required String docId,
    required String localFileRef,
    required String ivBase64,
    required String slotTag,
    String? existingRemote,
  }) async {
    if (localFileRef.isEmpty || !VaultCryptoService.isV2Iv(ivBase64)) {
      return null;
    }
    final expectedNonce = ivBase64.substring(VaultCryptoService.v2IvPrefix.length);
    final nonceToken = _cleanToken(expectedNonce);
    final remotePath =
        '${vaultStorageDir(uid, docId)}/${slotTag}_$nonceToken.enc';
    if (existingRemote != null && existingRemote == remotePath) {
      return existingRemote;
    }
    final wireBytes = await _crypto.fileStore.readEncryptedBytes(localFileRef);
    if (wireBytes == null || wireBytes.isEmpty) {
      return null;
    }
    // Xác minh cấu trúc wire bytes trước khi tải nguyên trạng lên Storage.
    final parsed = VaultEncryptedBytes.fromWireBytes(wireBytes);
    if (parsed.nonceBase64 != expectedNonce) {
      throw VaultCryptoException(
        appL10n.vaultErrLocalNonce,
      );
    }
    await _storage.putBytes(
      remotePath,
      wireBytes,
      contentType: 'application/octet-stream',
    );
    return remotePath;
  }

  /// Xoá giấy tờ đồng bộ: ghi tombstone `deleted: true` ở `users/{uid}/vaultDocs/{docId}`
  /// trước rồi mới xoá các tệp `.enc` tương ứng trên Cloud Storage.
  Future<void> deleteDocument(String docId, {String? uid}) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final resolvedUid = _resolveCurrentUid(uid);
      if (resolvedUid == null || !_syncEnabled) return;
      await _deleteDocumentInternal(docId, uid: resolvedUid, gen: gen);
    });
  }

  Future<void> _deleteDocumentInternal(
    String docId, {
    required String uid,
    List<String>? extraKnownRemotePaths,
    int? gen,
  }) async {
    bool isStale() => gen != null && gen != _gen;
    final manifest = await _loadManifest(uid);
    if (isStale()) return;
    final entry = manifest.docs[docId];
    final existingPending = manifest.pendingDeletes[docId];
    final pathsToDelete = <String>{
      ...?entry?.allRemotePaths(),
      ...?existingPending?.paths,
      ...?extraKnownRemotePaths,
    };
    final alreadyTombstoned = existingPending?.tombstoneWritten == true;
    final deletedAtIso =
        existingPending != null && existingPending.deletedAtIso.isNotEmpty
            ? existingPending.deletedAtIso
            : _now().toUtc().toIso8601String();

    try {
      // Nếu máy này chưa biết paths trên Storage (doc tạo từ máy khác),
      // thử lấy từ metadata trên Firestore nếu còn tồn tại và đang có DEK.
      final dek = _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
      if (isStale()) return;
      if (!alreadyTombstoned && dek != null) {
        final remoteDoc = await _remote.getDoc(vaultDocsCollection(uid), docId);
        if (isStale()) return;
        if (remoteDoc != null && remoteDoc['deleted'] != true) {
          final plain = _tryDecryptEnvelope(
            uid: uid,
            docId: docId,
            raw: remoteDoc,
            dek: dek,
          );
          if (plain != null) {
            final cover = plain['remoteCoverPath'];
            if (cover is String && cover.isNotEmpty) {
              pathsToDelete.add(cover);
            }
            final pages = plain['remotePagePaths'];
            if (pages is List) {
              for (final p in pages) {
                if (p is String && p.isNotEmpty) pathsToDelete.add(p);
              }
            }
          }
        }
      }

      // Bước 1: Ghi tombstone `deleted: true` (không kèm envelopeCipherBase64) lên Firestore TRƯỚC.
      if (!alreadyTombstoned) {
        await _applyConfirmedOnline([
          UpsertOp(
            vaultDocsCollection(uid),
            docId,
            {
              'id': docId,
              'version': VaultCryptoV2.currentVersion,
              'updatedAtIso': deletedAtIso,
              'deleted': true,
            },
          ),
        ]);
        if (isStale()) return;
      }

      // Bước 2: Sau khi tombstone đã ghi thành công mới dọn tệp trên Cloud Storage;
      // nếu mất mạng giữa chừng, giữ danh sách đường dẫn chưa xoá trong pendingDeletes để dọn bù.
      final remainingPaths = <String>[];
      var sawStorageNetworkError = false;
      Object? firstStorageError;
      for (final path in pathsToDelete) {
        if (sawStorageNetworkError) {
          remainingPaths.add(path);
          continue;
        }
        try {
          await _safeDeleteStorage(path);
        } on StorageNetworkException {
          sawStorageNetworkError = true;
          remainingPaths.add(path);
        } catch (e) {
          firstStorageError ??= e;
          remainingPaths.add(path);
        }
        if (isStale()) return;
      }

      manifest.pendingPushIds.remove(docId);
      manifest.docs[docId] = _VaultDocManifest(
        updatedAtIso: deletedAtIso,
        deleted: true,
      );
      if (remainingPaths.isEmpty) {
        manifest.pendingDeletes.remove(docId);
        await _saveManifest(uid, manifest);
        if (isStale()) return;
        _lastSyncedAt = _now();
        _lastError.value = null;
        _status.value = VaultSyncStatus.synced;
      } else {
        manifest.pendingDeletes[docId] = _PendingVaultDelete(
          deletedAtIso: deletedAtIso,
          paths: remainingPaths,
          tombstoneWritten: true,
        );
        await _saveManifest(uid, manifest);
        if (isStale()) return;
        if (sawStorageNetworkError) {
          _lastError.value = null;
          _status.value = VaultSyncStatus.offline;
        } else if (firstStorageError != null) {
          _lastError.value = firstStorageError;
          _status.value = VaultSyncStatus.error;
          throw firstStorageError;
        }
      }
    } on RemoteOfflineException {
      if (isStale()) return;
      manifest.pendingPushIds.remove(docId);
      manifest.pendingDeletes[docId] = _PendingVaultDelete(
        deletedAtIso: deletedAtIso,
        paths: pathsToDelete.toList(),
        tombstoneWritten: alreadyTombstoned,
      );
      await _saveManifest(uid, manifest);
      if (isStale()) return;
      _lastError.value = null;
      _status.value = VaultSyncStatus.offline;
    } on StorageNetworkException {
      if (isStale()) return;
      manifest.pendingPushIds.remove(docId);
      manifest.pendingDeletes[docId] = _PendingVaultDelete(
        deletedAtIso: deletedAtIso,
        paths: pathsToDelete.toList(),
        tombstoneWritten: alreadyTombstoned,
      );
      await _saveManifest(uid, manifest);
      if (isStale()) return;
      _lastError.value = null;
      _status.value = VaultSyncStatus.offline;
    } catch (e) {
      if (!isStale()) {
        _lastError.value = e;
        _status.value = VaultSyncStatus.error;
      }
      rethrow;
    }
  }

  /// Đẩy nốt các thao tác thêm/sửa/xoá Két đang chờ từ lúc mất mạng.
  Future<void> flushPending({String? uid}) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final resolvedUid = _resolveCurrentUid(uid);
      if (resolvedUid == null || !_syncEnabled) return;
      final dek = _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
      if (gen != _gen || dek == null) return;
      await _flushPendingInternal(uid: resolvedUid, dek: dek, gen: gen);
    });
  }

  Future<Object?> _flushPendingInternal({
    required String uid,
    required Uint8List dek,
    int? gen,
  }) async {
    bool isStale() => gen != null && gen != _gen;
    final manifest = await _loadManifest(uid);
    if (isStale()) return null;
    Object? firstError;
    for (final entry in manifest.pendingDeletes.entries.toList()) {
      if (isStale()) return null;
      try {
        await _deleteDocumentInternal(
          entry.key,
          uid: uid,
          extraKnownRemotePaths: entry.value.paths,
          gen: gen,
        );
      } catch (e) {
        firstError ??= e;
      }
    }
    for (final docId in manifest.pendingPushIds.toList()) {
      if (isStale()) return null;
      final localDoc =
          _state.vaultDocs.where((d) => d.id == docId).firstOrNull;
      if (localDoc == null) {
        final refreshed = await _loadManifest(uid);
        if (isStale()) return null;
        refreshed.pendingPushIds.remove(docId);
        await _saveManifest(uid, refreshed);
        continue;
      }
      try {
        await _pushDocumentInternal(localDoc, uid: uid, dek: dek, gen: gen);
      } catch (e) {
        firstError ??= e;
      }
    }
    return firstError;
  }

  /// Kéo toàn bộ giấy tờ Két từ Firestore + tệp `.enc` từ Storage về máy.
  /// Khi gặp `deleted: true` sẽ xoá luôn bản ghi và tệp `.enc` tương ứng trên máy.
  Future<void> pullAll({String? uid}) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final resolvedUid = _resolveCurrentUid(uid);
      if (resolvedUid == null) return;
      final dek = _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
      if (gen != _gen) return;
      if (dek == null) {
        final exists = await hasRemoteVault(resolvedUid);
        if (gen != _gen) return;
        _status.value =
            exists ? VaultSyncStatus.needsUnlock : VaultSyncStatus.off;
        return;
      }
      await _pullAllInternal(uid: resolvedUid, dek: dek, gen: gen);
    });
  }

  Future<void> _pullAllInternal({
    required String uid,
    required Uint8List dek,
    required int gen,
  }) async {
    _status.value = VaultSyncStatus.syncing;
    try {
      Object? firstDocError =
          await _flushPendingInternal(uid: uid, dek: dek, gen: gen);
      if (gen != _gen) return;

      final remoteDocs = await _remote.fetchAll(
        vaultDocsCollection(uid),
        serverOnly: true,
      );
      if (gen != _gen) return;

      final manifest = await _loadManifest(uid);
      if (gen != _gen) return;
      final serverDeletedIds = <String>{};

      for (final entry in remoteDocs.entries) {
        if (gen != _gen) return;
        final docId = entry.key;
        if (manifest.pendingPushIds.contains(docId) ||
            manifest.pendingDeletes.containsKey(docId)) {
          continue;
        }
        final data = _strip(entry.value);
        try {
          if (data['deleted'] == true) {
            serverDeletedIds.add(docId);
            await _applyRemoteTombstone(
              uid: uid,
              docId: docId,
              remoteUpdatedAtIso: data['updatedAtIso'] as String? ?? '',
              manifest: manifest,
            );
            continue;
          }
          await _applyRemoteUpsert(
            uid: uid,
            docId: docId,
            raw: data,
            dek: dek,
            manifest: manifest,
          );
        } on RemoteOfflineException {
          rethrow;
        } on StorageNetworkException {
          rethrow;
        } catch (e) {
          firstDocError ??= e;
        }
      }

      if (gen != _gen) return;
      manifest.enabled = true;
      await _saveManifest(uid, manifest);
      if (gen != _gen) return;

      // Đẩy các giấy tờ cục bộ chưa từng có trên server (nhưng không hồi sinh bản đã xoá).
      final localDocsSnapshot = List<VaultDocument>.from(_state.vaultDocs);
      for (final localDoc in localDocsSnapshot) {
        if (gen != _gen) return;
        if (!remoteDocs.containsKey(localDoc.id) &&
            !serverDeletedIds.contains(localDoc.id) &&
            !manifest.pendingDeletes.containsKey(localDoc.id) &&
            !(manifest.docs[localDoc.id]?.deleted ?? false)) {
          try {
            await _pushDocumentInternal(localDoc, uid: uid, dek: dek, gen: gen);
          } catch (e) {
            firstDocError ??= e;
          }
        }
      }

      if (gen == _gen) {
        _activeUid = uid;
        _syncEnabled = true;
        await _startWatchingInternal(uid, gen);
        final latestManifest = await _loadManifest(uid);
        if (gen != _gen) return;
        if (firstDocError != null) {
          _lastError.value = firstDocError;
          _status.value = VaultSyncStatus.error;
        } else if (latestManifest.pendingPushIds.isEmpty &&
            latestManifest.pendingDeletes.isEmpty) {
          _lastSyncedAt = _now();
          _lastFullPullAt = _lastSyncedAt;
          _lastError.value = null;
          _status.value = VaultSyncStatus.synced;
        } else {
          _status.value = VaultSyncStatus.offline;
        }
      }
    } on RemoteOfflineException {
      if (gen == _gen) {
        _lastError.value = null;
        _status.value = VaultSyncStatus.offline;
      }
    } on StorageNetworkException {
      if (gen == _gen) {
        _lastError.value = null;
        _status.value = VaultSyncStatus.offline;
      }
    } catch (e) {
      if (gen == _gen) {
        _lastError.value = e;
        _status.value = VaultSyncStatus.error;
      }
    }
  }

  /// Kiểm tra trạng thái khi mở app / đăng nhập:
  /// - Nếu đã có DEK trong `VaultKeyStorage` (và đã bật hoặc server có vault khớp):
  ///   chạy `pullAll()` và bật watch realtime.
  /// - Nếu server đã có `keyBundle` mà máy chưa có DEK: chuyển trạng thái `needsUnlock`.
  Future<void> refreshAndSyncOnLaunch({required String uid}) async {
    if (_state.isExploreMode) return;
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) return;
    final gen = _gen;
    _activeUid = cleanUid;

    final manifest = await _loadManifest(cleanUid);
    if (gen != _gen || _state.isExploreMode) return;
    final dek = _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
    if (gen != _gen || _state.isExploreMode) return;

    if (manifest.enabled && dek != null) {
      _syncEnabled = true;
      await _enqueue(() async {
        if (gen != _gen || _state.isExploreMode) return;
        await _pullAllInternal(uid: cleanUid, dek: dek, gen: gen);
        if (gen != _gen || _state.isExploreMode) return;
        await _startWatchingInternal(cleanUid, gen);
      });
      return;
    }

    try {
      final exists = await hasRemoteVault(cleanUid);
      if (gen != _gen || _state.isExploreMode) return;
      if (!exists) {
        _syncEnabled = false;
        _status.value = VaultSyncStatus.off;
        return;
      }
      _syncEnabled = false;
      _status.value = VaultSyncStatus.needsUnlock;
    } on RemoteOfflineException {
      if (gen == _gen) {
        _status.value =
            manifest.enabled ? VaultSyncStatus.offline : VaultSyncStatus.off;
      }
    } catch (e) {
      if (gen == _gen) {
        _lastError.value = e;
      }
    }
  }

  /// Tự động đồng bộ bù khi app quay lại foreground nếu đã mở khoá.
  Future<void> syncIfReady({String? uid}) async {
    final resolvedUid = _resolveCurrentUid(uid);
    if (resolvedUid == null || _state.isExploreMode) return;
    if (_syncEnabled && _crypto.hasActiveDek) {
      if (await _canSkipResumePull(resolvedUid)) return;
      await pullAll(uid: resolvedUid);
    } else {
      await refreshAndSyncOnLaunch(uid: resolvedUid);
    }
  }

  /// Vừa tải hết thành công, lượt nghe còn sống và không còn gì chờ gửi:
  /// không cần tải lại khi quay lại app.
  Future<bool> _canSkipResumePull(String uid) async {
    final last = _lastFullPullAt;
    if (last == null ||
        _status.value != VaultSyncStatus.synced ||
        _activeUid != uid ||
        _watchingUid != uid ||
        _watchSub == null ||
        _watchFailed) {
      return false;
    }
    if (_now().difference(last) >= resumePullInterval) return false;
    final manifest = await _loadManifest(uid);
    // Lượt nghe có thể vừa báo lỗi trong lúc đọc manifest.
    if (_watchFailed || _watchSub == null || _watchingUid != uid) return false;
    return manifest.pendingPushIds.isEmpty && manifest.pendingDeletes.isEmpty;
  }

  /// Bật lắng nghe thay đổi realtime trên `users/{uid}/vaultDocs`.
  Future<void> startWatching(String uid) {
    final gen = _gen;
    return _enqueue(() async {
      _requireNotExplore();
      if (gen != _gen) return;
      final cleanUid = _validateUid(uid);
      await _startWatchingInternal(cleanUid, gen);
    });
  }

  Future<void> _startWatchingInternal(String uid, int gen) async {
    if (gen != _gen) return;
    if (_watchingUid == uid && _watchSub != null && !_watchFailed) return;
    await _watchSub?.cancel();
    _watchingUid = uid;
    _watchFailed = false;
    _watchSub = _remote.watch(vaultDocsCollection(uid)).listen(
      (changes) {
        if (gen != _gen) return;
        unawaited(_enqueue(() => _handleWatchChanges(uid, changes, gen)));
      },
      onError: (Object e) {
        if (gen != _gen) return;
        _watchFailed = true;
        _lastError.value = e;
        if (e is RemoteOfflineException) {
          _status.value = VaultSyncStatus.offline;
        }
      },
    );
  }

  Future<void> _handleWatchChanges(
    String uid,
    List<RemoteChange> changes,
    int gen,
  ) async {
    if (gen != _gen || !_syncEnabled || _state.isExploreMode) return;
    final dek = _crypto.activeDek ?? await _crypto.restoreDekFromStorage();
    if (gen != _gen || dek == null) return;

    final manifest = await _loadManifest(uid);
    if (gen != _gen) return;
    var changed = false;
    Object? firstDocError;
    for (final c in changes) {
      if (gen != _gen) return;
      if (c.fromThisDevice) continue;
      if (manifest.pendingPushIds.contains(c.id) ||
          manifest.pendingDeletes.containsKey(c.id)) {
        continue;
      }
      final data = c.data == null ? null : _strip(c.data!);
      try {
        if (data == null || data['deleted'] == true) {
          final applied = await _applyRemoteTombstone(
            uid: uid,
            docId: c.id,
            remoteUpdatedAtIso: (data?['updatedAtIso'] as String?) ?? '',
            manifest: manifest,
          );
          if (applied) changed = true;
        } else {
          final applied = await _applyRemoteUpsert(
            uid: uid,
            docId: c.id,
            raw: data,
            dek: dek,
            manifest: manifest,
          );
          if (applied) changed = true;
        }
      } on RemoteOfflineException {
        if (gen == _gen) {
          if (changed) await _saveManifest(uid, manifest);
          if (gen == _gen) {
            _lastError.value = null;
            _status.value = VaultSyncStatus.offline;
          }
        }
        return;
      } on StorageNetworkException {
        if (gen == _gen) {
          if (changed) await _saveManifest(uid, manifest);
          if (gen == _gen) {
            _lastError.value = null;
            _status.value = VaultSyncStatus.offline;
          }
        }
        return;
      } catch (e) {
        firstDocError ??= e;
      }
    }
    if (changed && gen == _gen) {
      await _saveManifest(uid, manifest);
    }
    if (gen != _gen) return;
    if (firstDocError != null) {
      _lastError.value = firstDocError;
      _status.value = VaultSyncStatus.error;
    } else if (changed) {
      _lastSyncedAt = _now();
      _lastError.value = null;
      _status.value = VaultSyncStatus.synced;
    }
  }

  /// Dừng lắng nghe đồng bộ (giữ nguyên DEK trong Keystore khi đóng app bình thường).
  Future<void> stop() async {
    _gen++;
    await _watchSub?.cancel();
    _watchSub = null;
    _watchingUid = null;
    _watchFailed = false;
    _lastFullPullAt = null;
    if (_inFlightOps > 0) {
      await _opChain;
    }
    _opChain = Future<void>.value();
    _status.value = VaultSyncStatus.off;
  }

  /// Khi đăng xuất tài khoản: dừng mọi lắng nghe, xoá sạch DEK trong RAM &
  /// `VaultKeyStorage`, xoá tệp `.enc` cục bộ & manifest trên máy, tuyệt đối
  /// KHÔNG xoá bất kỳ dữ liệu nào trên server của người dùng.
  Future<void> clearLocalOnSignOut() async {
    _gen++;
    await _watchSub?.cancel();
    _watchSub = null;
    _watchingUid = null;
    _watchFailed = false;
    _lastFullPullAt = null;
    if (_inFlightOps > 0) {
      await _opChain.timeout(const Duration(seconds: 2), onTimeout: () {});
    }
    _opChain = Future<void>.value();
    await _clearAllLocalManifests();
    _syncEnabled = false;
    _activeUid = null;
    _remoteVaultExists = null;
    _lastSyncedAt = null;
    _lastError.value = null;
    _status.value = VaultSyncStatus.off;
    await _crypto.clearAllVaultKeyAndFiles();
  }

  // ==================== GIẢI MÃ & NẠP TỆP TỪ CLOUD STORAGE ====================

  Map<String, dynamic>? _tryDecryptEnvelope({
    required String uid,
    required String docId,
    required Map<String, dynamic> raw,
    required Uint8List dek,
  }) {
    final iv = raw['envelopeIvBase64'];
    final cipher = raw['envelopeCipherBase64'];
    final tag = raw['envelopeTagBase64'];
    if (iv is! String ||
        iv.isEmpty ||
        cipher is! String ||
        cipher.isEmpty ||
        tag is! String ||
        tag.isEmpty) {
      return null;
    }
    try {
      return _crypto.cryptoV2.decryptJson(
        VaultEncryptedBytes(
          nonceBase64: iv,
          cipherBase64: cipher,
          tagBase64: tag,
        ),
        dek,
        aad: docEnvelopeAad(uid, docId),
      );
    } on VaultCryptoException {
      return null;
    }
  }

  Future<bool> _applyRemoteTombstone({
    required String uid,
    required String docId,
    required String remoteUpdatedAtIso,
    required _VaultSyncManifest manifest,
  }) async {
    if (manifest.pendingPushIds.contains(docId) ||
        manifest.pendingDeletes.containsKey(docId)) {
      return false;
    }
    final existingLocal =
        _state.vaultDocs.where((d) => d.id == docId).firstOrNull;
    if (existingLocal != null &&
        _isRemoteOlderThanLocal(remoteUpdatedAtIso, existingLocal.updatedAtIso)) {
      return false;
    }
    await _state.removeVaultDocumentFromSync(docId);
    manifest.pendingPushIds.remove(docId);
    manifest.pendingDeletes.remove(docId);
    manifest.docs[docId] = _VaultDocManifest(
      updatedAtIso: remoteUpdatedAtIso,
      deleted: true,
    );
    return true;
  }

  Future<bool> _applyRemoteUpsert({
    required String uid,
    required String docId,
    required Map<String, dynamic> raw,
    required Uint8List dek,
    required _VaultSyncManifest manifest,
  }) async {
    if (manifest.pendingPushIds.contains(docId) ||
        manifest.pendingDeletes.containsKey(docId)) {
      return false;
    }
    final existingLocal =
        _state.vaultDocs.where((d) => d.id == docId).firstOrNull;
    final rawUpdatedAtIso = raw['updatedAtIso'] as String? ?? '';
    if (existingLocal != null &&
        rawUpdatedAtIso.isNotEmpty &&
        _isRemoteOlderThanLocal(rawUpdatedAtIso, existingLocal.updatedAtIso)) {
      return false;
    }

    final plain = _tryDecryptEnvelope(
      uid: uid,
      docId: docId,
      raw: raw,
      dek: dek,
    );
    if (plain == null) {
      throw VaultCryptoException(
        appL10n.vaultErrDocDecrypt(docId),
      );
    }

    final remoteUpdatedAtIso = rawUpdatedAtIso.isNotEmpty
        ? rawUpdatedAtIso
        : (plain['updatedAtIso'] as String? ?? '');
    if (existingLocal != null &&
        _isRemoteOlderThanLocal(remoteUpdatedAtIso, existingLocal.updatedAtIso)) {
      return false;
    }

    final entry = manifest.docs[docId];
    final remoteToLocal = <String, String>{
      if (entry != null)
        for (final kv in entry.localToRemote.entries) kv.value: kv.key,
    };

    String? localCoverPath;
    final remoteCoverPath = plain['remoteCoverPath'] as String?;
    final coverIv = plain['ivBase64'] as String?;
    if (remoteCoverPath != null &&
        remoteCoverPath.isNotEmpty &&
        coverIv != null &&
        coverIv.isNotEmpty) {
      final candidateCoverRef = remoteToLocal[remoteCoverPath] ??
          (existingLocal?.ivBase64 == coverIv
              ? existingLocal?.encryptedFilePath
              : null);
      localCoverPath = await _downloadAndStoreEncryptedAttachment(
        docId: docId,
        remotePath: remoteCoverPath,
        expectedIvBase64: coverIv,
        slotTag: 'cover',
        dek: dek,
        existingLocalRef: candidateCoverRef,
      );
    }

    final rawPagePaths = plain['remotePagePaths'] as List<dynamic>? ?? const [];
    final rawPageIvs = plain['pageIvs'] as List<dynamic>? ?? const [];
    final localPagePaths = <String>[];
    final pageIvs = <String>[];
    final nextLocalToRemote = <String, String>{
      if (localCoverPath != null && remoteCoverPath != null)
        localCoverPath: remoteCoverPath,
    };

    final n = rawPagePaths.length < rawPageIvs.length
        ? rawPagePaths.length
        : rawPageIvs.length;
    for (var i = 0; i < n; i++) {
      final rp = rawPagePaths[i]?.toString() ?? '';
      final piv = rawPageIvs[i]?.toString() ?? '';
      if (rp.isEmpty || piv.isEmpty) continue;
      String? existingPageRef = remoteToLocal[rp];
      if (existingPageRef == null && existingLocal != null) {
        final matchIdx = existingLocal.pageIvs.indexOf(piv);
        if (matchIdx != -1 && matchIdx < existingLocal.pagePaths.length) {
          existingPageRef = existingLocal.pagePaths[matchIdx];
        }
      }
      final localPage = await _downloadAndStoreEncryptedAttachment(
        docId: docId,
        remotePath: rp,
        expectedIvBase64: piv,
        slotTag: 'p$i',
        dek: dek,
        existingLocalRef: existingPageRef,
      );
      if (localPage != null) {
        localPagePaths.add(localPage);
        pageIvs.add(piv);
        nextLocalToRemote[localPage] = rp;
      }
    }

    final doc = VaultDocument(
      id: docId,
      title: plain['title'] as String? ?? '',
      type: plain['type'] as String? ?? 'Khác', // l10n-ignore: saved default name
      encryptedSize: plain['encryptedSize'] as String? ?? '',
      updatedAt: plain['updatedAt'] as String? ?? '',
      spaceOwner: plain['spaceOwner'] as String? ?? 'PERSONAL',
      note: plain['note'] as String? ?? '',
      encryptedFilePath: localCoverPath,
      ivBase64: localCoverPath == null ? null : coverIv,
      expiryDate: plain['expiryDate'] as String? ?? '',
      ownerName: plain['ownerName'] as String? ?? '',
      docNumber: plain['docNumber'] as String? ?? '',
      pagePaths: localPagePaths,
      pageIvs: pageIvs,
      updatedAtIso: remoteUpdatedAtIso,
    );

    final docChanged =
        existingLocal == null || !_vaultDocEquals(existingLocal, doc);
    if (docChanged) {
      _state.upsertVaultDocumentFromSync(doc);

      // Dọn các tệp `.enc` cục bộ cũ không còn được giấy tờ này tham chiếu.
      if (existingLocal != null) {
        final keepLocalRefs = <String>{
          if (localCoverPath != null && localCoverPath.isNotEmpty)
            localCoverPath,
          ...localPagePaths,
        };
        final previousLocalRefs = <String>{
          if (existingLocal.encryptedFilePath != null &&
              existingLocal.encryptedFilePath!.isNotEmpty)
            existingLocal.encryptedFilePath!,
          ...existingLocal.pagePaths.where((p) => p.isNotEmpty),
        };
        for (final oldRef in previousLocalRefs) {
          if (!keepLocalRefs.contains(oldRef)) {
            try {
              await _crypto.deleteStoredFile(oldRef);
            } catch (_) {}
          }
        }
      }
    }

    manifest.docs[docId] = _VaultDocManifest(
      updatedAtIso: remoteUpdatedAtIso,
      deleted: false,
      remoteCoverPath: remoteCoverPath,
      remotePagePaths: [for (final p in rawPagePaths) '$p'],
      localToRemote: nextLocalToRemote,
    );
    return docChanged;
  }

  Future<String?> _downloadAndStoreEncryptedAttachment({
    required String docId,
    required String remotePath,
    required String expectedIvBase64,
    required String slotTag,
    required Uint8List dek,
    String? existingLocalRef,
  }) async {
    final expectedNonce = VaultCryptoService.isV2Iv(expectedIvBase64)
        ? expectedIvBase64.substring(VaultCryptoService.v2IvPrefix.length)
        : null;
    if (existingLocalRef != null && existingLocalRef.isNotEmpty) {
      final localExisting =
          await _crypto.fileStore.readEncryptedBytes(existingLocalRef);
      if (localExisting != null && localExisting.isNotEmpty) {
        if (expectedNonce == null) {
          return existingLocalRef;
        }
        try {
          final parsedLocal = VaultEncryptedBytes.fromWireBytes(localExisting);
          if (parsedLocal.nonceBase64 == expectedNonce) {
            return existingLocalRef;
          }
        } on VaultCryptoException {
          // Tệp cục bộ không khớp/hỏng -> tải lại bản chuẩn từ Storage.
        }
      }
    }
    final Uint8List? wireBytes;
    try {
      wireBytes = await _storage.getBytes(remotePath);
    } on StorageNotFoundException {
      return null;
    }
    if (wireBytes == null || wireBytes.isEmpty) {
      return null;
    }
    // Xác minh toàn vẹn AES-256-GCM trước khi ghi xuống kho tệp cục bộ.
    final parsed = VaultEncryptedBytes.fromWireBytes(wireBytes);
    if (expectedNonce != null && parsed.nonceBase64 != expectedNonce) {
      throw VaultCryptoException(
        appL10n.vaultErrDownloadNonce,
      );
    }
    _crypto.cryptoV2.decryptBytes(
      parsed,
      dek,
      aad: VaultCryptoService.vaultFileAad(docId),
    );
    final fileId =
        'v2_sync_${docId}_${slotTag}_${_cleanToken(parsed.nonceBase64)}';
    return _crypto.fileStore.writeEncryptedBytes(fileId, wireBytes);
  }

  /// Mã hoá lại an toàn 5 bước toàn bộ tệp Két v2 cục bộ từ [fromDek] sang [toDek]:
  /// 1. Đọc & giải mã từng tệp bằng [fromDek].
  /// 2. Mã hoá bằng [toDek] sang `fileId` duy nhất hoàn toàn tách biệt ref cũ.
  /// 3. Đọc lại & giải mã xác minh khớp 100% từng byte bằng [toDek].
  /// 4. Cập nhật tham chiếu state + `flushPersistence()` + lưu bền vững [toDek] xuống Keystore.
  /// 5. Chỉ sau khi bước 3 & 4 thành công toàn bộ mới xoá tệp cũ; nếu lỗi giữa chừng
  ///    thì dọn sạch tệp mới dở dang và khôi phục nguyên trạng state + tệp cũ.
  Future<void> _reencryptLocalV2Documents({
    required Uint8List fromDek,
    required Uint8List toDek,
  }) async {
    final newRefsCreated = <String>[];
    final oldRefsToDelete = <String>[];
    final originalDocs = <VaultDocument>[];
    final updatedDocs = <VaultDocument>[];
    var stateMutated = false;

    try {
      Future<({String path, String iv, bool changed})> reencryptSlot({
        required String docId,
        required String oldRef,
        required String oldIv,
        required String slotTag,
      }) async {
        Uint8List? plain;
        try {
          plain = await _crypto.decryptStoredFile(
            oldRef,
            oldIv,
            docId: docId,
            dek: fromDek,
          );
        } on VaultCryptoException {
          // Kiểm tra xem tệp đã được mã hoá sẵn bằng toDek chưa.
          final alreadyToDek = await _crypto.decryptStoredFile(
            oldRef,
            oldIv,
            docId: docId,
            dek: toDek,
          );
          if (alreadyToDek != null) {
            return (path: oldRef, iv: oldIv, changed: false);
          }
          rethrow;
        }
        if (plain == null) {
          return (path: oldRef, iv: oldIv, changed: false);
        }

        final uniqueFileId =
            'v2_reenc_${docId}_${slotTag}_${_now().microsecondsSinceEpoch}_${_reencryptCounter++}';
        final re = await _crypto.encryptBytesAndStore(
          plain,
          uniqueFileId,
          docId: docId,
          dek: toDek,
        );
        if (re.encryptedFilePath == oldRef) {
          throw VaultCryptoException(
            appL10n.vaultErrRewrapPathClash,
          );
        }
        newRefsCreated.add(re.encryptedFilePath);

        final verifiedPlain = await _crypto.decryptStoredFile(
          re.encryptedFilePath,
          re.ivBase64,
          docId: docId,
          dek: toDek,
        );
        if (verifiedPlain == null || !vaultBytesEqual(verifiedPlain, plain)) {
          throw VaultCryptoException(
            appL10n.vaultErrRewrapVerify,
          );
        }

        oldRefsToDelete.add(oldRef);
        return (path: re.encryptedFilePath, iv: re.ivBase64, changed: true);
      }

      for (final doc in List<VaultDocument>.from(_state.vaultDocs)) {
        var changed = false;
        String? nextCoverPath = doc.encryptedFilePath;
        String? nextCoverIv = doc.ivBase64;
        final nextPagePaths = <String>[];
        final nextPageIvs = <String>[];

        if (doc.hasEncryptedAttachment &&
            VaultCryptoService.isV2Iv(doc.ivBase64)) {
          final res = await reencryptSlot(
            docId: doc.id,
            oldRef: doc.encryptedFilePath!,
            oldIv: doc.ivBase64!,
            slotTag: 'cover',
          );
          nextCoverPath = res.path;
          nextCoverIv = res.iv;
          if (res.changed) changed = true;
        }

        for (var i = 0; i < doc.pagePaths.length && i < doc.pageIvs.length; i++) {
          final pth = doc.pagePaths[i];
          final iv = doc.pageIvs[i];
          if (VaultCryptoService.isV2Iv(iv)) {
            final res = await reencryptSlot(
              docId: doc.id,
              oldRef: pth,
              oldIv: iv,
              slotTag: 'p$i',
            );
            nextPagePaths.add(res.path);
            nextPageIvs.add(res.iv);
            if (res.changed) changed = true;
          } else {
            nextPagePaths.add(pth);
            nextPageIvs.add(iv);
          }
        }

        if (changed) {
          originalDocs.add(doc);
          updatedDocs.add(
            doc.copyWith(
              encryptedFilePath: nextCoverPath,
              ivBase64: nextCoverIv,
              pagePaths: nextPagePaths,
              pageIvs: nextPageIvs,
            ),
          );
        }
      }

      if (updatedDocs.isNotEmpty) {
        stateMutated = true;
        for (final updated in updatedDocs) {
          _state.updateVaultDocumentLocalRefsOnly(updated);
        }
        await _state.flushPersistence();
        await _crypto.setActiveDek(toDek, persist: true);
      }
    } catch (_) {
      if (stateMutated) {
        for (final orig in originalDocs) {
          _state.updateVaultDocumentLocalRefsOnly(orig);
        }
        try {
          await _state.flushPersistence();
        } catch (_) {}
      }
      for (final newRef in newRefsCreated) {
        try {
          await _crypto.deleteStoredFile(newRef);
        } catch (_) {}
      }
      rethrow;
    }

    for (final oldRef in oldRefsToDelete) {
      try {
        await _crypto.deleteStoredFile(oldRef);
      } catch (_) {}
    }
  }

  Future<void> _safeDeleteStorage(String path) async {
    try {
      await _storage.delete(path);
    } on StorageNotFoundException {
      // Đã được xoá trước đó.
    }
  }

  bool _needsV1Migration(VaultDocument doc) {
    if (doc.hasEncryptedAttachment && !VaultCryptoService.isV2Iv(doc.ivBase64)) {
      return true;
    }
    return doc.pageIvs.any((iv) => !VaultCryptoService.isV2Iv(iv));
  }
}

class _VaultDocManifest {
  _VaultDocManifest({
    required this.updatedAtIso,
    required this.deleted,
    this.remoteCoverPath,
    List<String>? remotePagePaths,
    Map<String, String>? localToRemote,
  })  : remotePagePaths = remotePagePaths ?? <String>[],
        localToRemote = localToRemote ?? <String, String>{};

  factory _VaultDocManifest.empty() => _VaultDocManifest(
        updatedAtIso: '',
        deleted: false,
      );

  final String updatedAtIso;
  final bool deleted;
  final String? remoteCoverPath;
  final List<String> remotePagePaths;
  final Map<String, String> localToRemote;

  Set<String> allRemotePaths() => <String>{
        if (remoteCoverPath != null && remoteCoverPath!.isNotEmpty)
          remoteCoverPath!,
        ...remotePagePaths.where((p) => p.isNotEmpty),
        ...localToRemote.values.where((p) => p.isNotEmpty),
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'updatedAtIso': updatedAtIso,
        'deleted': deleted,
        if (remoteCoverPath != null) 'remoteCoverPath': remoteCoverPath,
        if (remotePagePaths.isNotEmpty) 'remotePagePaths': remotePagePaths,
        if (localToRemote.isNotEmpty) 'localToRemote': localToRemote,
      };

  factory _VaultDocManifest.fromJson(Map<String, dynamic> j) =>
      _VaultDocManifest(
        updatedAtIso: j['updatedAtIso'] as String? ?? '',
        deleted: j['deleted'] == true,
        remoteCoverPath: j['remoteCoverPath'] as String?,
        remotePagePaths: [
          for (final x in j['remotePagePaths'] as List<dynamic>? ?? const [])
            '$x',
        ],
        localToRemote: {
          for (final e
              in (j['localToRemote'] as Map<String, dynamic>? ?? const {})
                  .entries)
            e.key: '${e.value}',
        },
      );
}

class _PendingVaultDelete {
  _PendingVaultDelete({
    required this.deletedAtIso,
    required this.paths,
    this.tombstoneWritten = false,
  });

  final String deletedAtIso;
  final List<String> paths;
  final bool tombstoneWritten;

  Map<String, dynamic> toJson() => {
        'deletedAtIso': deletedAtIso,
        'paths': paths,
        if (tombstoneWritten) 'tombstoneWritten': true,
      };

  factory _PendingVaultDelete.fromJson(Map<String, dynamic> j) =>
      _PendingVaultDelete(
        deletedAtIso: j['deletedAtIso'] as String? ?? '',
        paths: [
          for (final x in j['paths'] as List<dynamic>? ?? const []) '$x',
        ],
        tombstoneWritten: j['tombstoneWritten'] == true,
      );
}

class _VaultSyncManifest {
  _VaultSyncManifest({
    required this.enabled,
    Map<String, _VaultDocManifest>? docs,
    Set<String>? pendingPushIds,
    Map<String, _PendingVaultDelete>? pendingDeletes,
  })  : docs = docs ?? <String, _VaultDocManifest>{},
        pendingPushIds = pendingPushIds ?? <String>{},
        pendingDeletes = pendingDeletes ?? <String, _PendingVaultDelete>{};

  factory _VaultSyncManifest.empty() => _VaultSyncManifest(enabled: false);

  bool enabled;
  final Map<String, _VaultDocManifest> docs;
  final Set<String> pendingPushIds;
  final Map<String, _PendingVaultDelete> pendingDeletes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'docs': {
          for (final e in docs.entries) e.key: e.value.toJson(),
        },
        if (pendingPushIds.isNotEmpty)
          'pendingPushIds': pendingPushIds.toList(),
        if (pendingDeletes.isNotEmpty)
          'pendingDeletes': {
            for (final e in pendingDeletes.entries) e.key: e.value.toJson(),
          },
      };

  factory _VaultSyncManifest.fromJson(Map<String, dynamic> j) =>
      _VaultSyncManifest(
        enabled: j['enabled'] == true,
        docs: {
          for (final e
              in (j['docs'] as Map<String, dynamic>? ?? const {}).entries)
            if (e.value is Map<String, dynamic>)
              e.key:
                  _VaultDocManifest.fromJson(e.value as Map<String, dynamic>),
        },
        pendingPushIds: {
          for (final x in j['pendingPushIds'] as List<dynamic>? ?? const [])
            '$x',
        },
        pendingDeletes: {
          for (final e
              in (j['pendingDeletes'] as Map<String, dynamic>? ?? const {})
                  .entries)
            if (e.value is Map<String, dynamic>)
              e.key: _PendingVaultDelete.fromJson(
                e.value as Map<String, dynamic>,
              ),
        },
      );
}
