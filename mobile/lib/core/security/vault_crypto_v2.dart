/// Mật mã Két bảo mật v2: PBKDF2-HMAC-SHA256 + DEK 256-bit + AES-256-GCM
/// kèm Mã dự phòng 24 ký tự.
///
/// Tệp này thuần Dart (không nhập `dart:io`), chạy an toàn trên Android, iOS và Web.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Lỗi phát sinh khi mã hoá, giải mã, xác thực thẻ GCM hoặc sai khoá Két v2.
class VaultCryptoException implements Exception {
  final String message;

  const VaultCryptoException(this.message);

  @override
  String toString() => 'VaultCryptoException: $message';
}

/// Gói dữ liệu đã mã hoá bằng AES-256-GCM gồm nonce 12 byte, bản mã và thẻ xác thực 16 byte.
class VaultEncryptedBytes {
  final String nonceBase64;
  final String cipherBase64;
  final String tagBase64;

  const VaultEncryptedBytes({
    required this.nonceBase64,
    required this.cipherBase64,
    required this.tagBase64,
  });

  Uint8List get nonceBytes => _decodeBase64(nonceBase64, 'nonceBase64');
  Uint8List get cipherBytes => _decodeBase64(cipherBase64, 'cipherBase64');
  Uint8List get tagBytes => _decodeBase64(tagBase64, 'tagBase64');

  static Uint8List _decodeBase64(String raw, String field) {
    try {
      return Uint8List.fromList(base64Decode(raw));
    } on FormatException {
      throw VaultCryptoException('Dữ liệu mã hoá không hợp lệ ($field).');
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'nonceBase64': nonceBase64,
        'cipherBase64': cipherBase64,
        'tagBase64': tagBase64,
      };

  factory VaultEncryptedBytes.fromJson(Map<String, dynamic> json) {
    final nonce = json['nonceBase64'];
    final cipher = json['cipherBase64'];
    final tag = json['tagBase64'];
    if (nonce is! String || cipher is! String || tag is! String) {
      throw const VaultCryptoException('Thiếu trường dữ liệu mã hoá Két v2.');
    }
    return VaultEncryptedBytes(
      nonceBase64: nonce,
      cipherBase64: cipher,
      tagBase64: tag,
    );
  }

  /// Đóng gói gọn `[12-byte nonce][ciphertext][16-byte tag]` để lưu tệp `.enc`
  /// trên đĩa hoặc tải lên Cloud Storage.
  Uint8List toWireBytes() {
    final nonce = nonceBytes;
    final cipher = cipherBytes;
    final tag = tagBytes;
    if (nonce.length != VaultCryptoV2.nonceLengthBytes) {
      throw const VaultCryptoException('Độ dài nonce phải đúng 12 byte.');
    }
    if (tag.length != VaultCryptoV2.tagLengthBytes) {
      throw const VaultCryptoException('Độ dài thẻ xác thực phải đúng 16 byte.');
    }
    final out = Uint8List(nonce.length + cipher.length + tag.length);
    out.setRange(0, nonce.length, nonce);
    out.setRange(nonce.length, nonce.length + cipher.length, cipher);
    out.setRange(nonce.length + cipher.length, out.length, tag);
    return out;
  }

  /// Giải gói từ định dạng `[12-byte nonce][ciphertext][16-byte tag]`.
  factory VaultEncryptedBytes.fromWireBytes(Uint8List wireBytes) {
    const minLen =
        VaultCryptoV2.nonceLengthBytes + VaultCryptoV2.tagLengthBytes;
    if (wireBytes.length < minLen) {
      throw const VaultCryptoException(
        'Tệp mã hoá Két v2 bị hỏng hoặc quá ngắn.',
      );
    }
    const nonceEnd = VaultCryptoV2.nonceLengthBytes;
    final tagStart = wireBytes.length - VaultCryptoV2.tagLengthBytes;
    final nonce = wireBytes.sublist(0, nonceEnd);
    final cipher = wireBytes.sublist(nonceEnd, tagStart);
    final tag = wireBytes.sublist(tagStart);
    return VaultEncryptedBytes(
      nonceBase64: base64Encode(nonce),
      cipherBase64: base64Encode(cipher),
      tagBase64: base64Encode(tag),
    );
  }
}

/// Gói bọc khoá DEK của Két v2: lưu muối PBKDF2, số vòng lặp, DEK bọc bằng
/// Mật khẩu Két và DEK bọc bằng Mã dự phòng 24 ký tự.
class VaultWrappedKeyBundle {
  final int version;
  final String saltBase64;
  final int iterations;
  final VaultEncryptedBytes wrappedByPassphrase;
  final VaultEncryptedBytes wrappedByRecovery;

  const VaultWrappedKeyBundle({
    this.version = VaultCryptoV2.currentVersion,
    required this.saltBase64,
    this.iterations = VaultCryptoV2.defaultPbkdf2Iterations,
    required this.wrappedByPassphrase,
    required this.wrappedByRecovery,
  });

  Uint8List get saltBytes {
    try {
      return Uint8List.fromList(base64Decode(saltBase64));
    } on FormatException {
      throw const VaultCryptoException('Muối khoá Két không hợp lệ.');
    }
  }

  VaultWrappedKeyBundle copyWith({
    int? version,
    String? saltBase64,
    int? iterations,
    VaultEncryptedBytes? wrappedByPassphrase,
    VaultEncryptedBytes? wrappedByRecovery,
  }) =>
      VaultWrappedKeyBundle(
        version: version ?? this.version,
        saltBase64: saltBase64 ?? this.saltBase64,
        iterations: iterations ?? this.iterations,
        wrappedByPassphrase: wrappedByPassphrase ?? this.wrappedByPassphrase,
        wrappedByRecovery: wrappedByRecovery ?? this.wrappedByRecovery,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'saltBase64': saltBase64,
        'iterations': iterations,
        'wrappedByPassphrase': wrappedByPassphrase.toJson(),
        'wrappedByRecovery': wrappedByRecovery.toJson(),
      };

  factory VaultWrappedKeyBundle.fromJson(Map<String, dynamic> json) {
    final version = (json['version'] as num?)?.toInt();
    final salt = json['saltBase64'];
    final iterations = (json['iterations'] as num?)?.toInt();
    final byPass = json['wrappedByPassphrase'];
    final byRec = json['wrappedByRecovery'];
    if (version == null ||
        salt is! String ||
        salt.isEmpty ||
        iterations == null ||
        iterations <= 0 ||
        byPass is! Map<String, dynamic> ||
        byRec is! Map<String, dynamic>) {
      throw const VaultCryptoException('Gói khoá Két v2 không hợp lệ.');
    }
    return VaultWrappedKeyBundle(
      version: version,
      saltBase64: salt,
      iterations: iterations,
      wrappedByPassphrase: VaultEncryptedBytes.fromJson(byPass),
      wrappedByRecovery: VaultEncryptedBytes.fromJson(byRec),
    );
  }
}

/// Bộ công cụ mật mã Két v2:
/// - Sinh DEK ngẫu nhiên 256-bit bằng `Random.secure()`.
/// - Sinh Mã dự phòng 24 ký tự không gây nhầm lẫn (`0/O/1/I`).
/// - Suy khoá KEK bằng PBKDF2-HMAC-SHA256 (mặc định 210.000 vòng).
/// - Mã hoá / giải mã DEK, JSON và tệp ảnh bằng AES-256-GCM với nonce 12 byte
///   ngẫu nhiên và thẻ xác thực 128-bit kèm AAD.
class VaultCryptoV2 {
  static const int currentVersion = 2;
  static const int dekLengthBytes = 32;
  static const int kekLengthBytes = 32;
  static const int saltLengthBytes = 16;
  static const int nonceLengthBytes = 12;
  static const int tagLengthBytes = 16;
  static const int defaultPbkdf2Iterations = 210000;
  static const int minPassphraseLength = 8;
  static const int recoveryCodeLength = 24;
  static const String defaultWrapDekAad = 'family-hub:vault:v2:dek';

  /// 32 ký tự viết hoa & số, loại bỏ `0`, `O`, `1`, `I` để người dùng dễ ghi giấy.
  static const String _recoveryAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final Random _random;

  VaultCryptoV2({Random? random}) : _random = random ?? Random.secure();

  /// Sinh 32 byte ngẫu nhiên an toàn làm khoá dữ liệu DEK.
  Uint8List generateDek() => _randomBytes(dekLengthBytes);

  /// Sinh muối ngẫu nhiên (mặc định 16 byte) cho PBKDF2.
  Uint8List generateSalt([int length = saltLengthBytes]) {
    if (length <= 0) {
      throw const VaultCryptoException('Độ dài muối phải lớn hơn 0.');
    }
    return _randomBytes(length);
  }

  /// Sinh Mã dự phòng 24 ký tự viết hoa không nhầm `0/O/1/I`, nhóm 4 ký tự bằng `-`.
  String generateRecoveryCode() {
    final chars = List<String>.generate(
      recoveryCodeLength,
      (_) => _recoveryAlphabet[_random.nextInt(_recoveryAlphabet.length)],
    );
    return formatRecoveryCode(chars.join());
  }

  /// Chuẩn hoá Mã dự phòng người dùng nhập lại: bỏ khoảng trắng, `-`, `_` và viết hoa.
  static String normalizeRecoveryCode(String input) {
    return input.replaceAll(RegExp(r'[\s\-_]+'), '').toUpperCase();
  }

  /// Định dạng chuỗi 24 ký tự thành dạng `XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`.
  static String formatRecoveryCode(String input) {
    final norm = normalizeRecoveryCode(input);
    final groups = <String>[];
    for (var i = 0; i < norm.length; i += 4) {
      final end = (i + 4 < norm.length) ? i + 4 : norm.length;
      groups.add(norm.substring(i, end));
    }
    return groups.join('-');
  }

  /// Kiểm tra Mã dự phòng hợp lệ sau khi chuẩn hoá (đủ 24 ký tự thuộc bảng chữ an toàn).
  static bool isValidRecoveryCode(String input) {
    final norm = normalizeRecoveryCode(input);
    if (norm.length != recoveryCodeLength) return false;
    for (var i = 0; i < norm.length; i++) {
      if (!_recoveryAlphabet.contains(norm[i])) return false;
    }
    return true;
  }

  /// Kiểm tra Mật khẩu Két đạt tối thiểu 8 ký tự.
  static bool isValidPassphrase(String passphrase) =>
      passphrase.length >= minPassphraseLength;

  /// Suy khoá KEK 256-bit từ chuỗi bí mật và muối bằng PBKDF2-HMAC-SHA256.
  Uint8List deriveKek(
    String secret,
    Uint8List salt, {
    int iterations = defaultPbkdf2Iterations,
  }) {
    if (secret.isEmpty) {
      throw const VaultCryptoException('Mật khẩu hoặc mã bí mật không được rỗng.');
    }
    if (salt.isEmpty) {
      throw const VaultCryptoException('Muối suy khoá không được rỗng.');
    }
    if (iterations <= 0) {
      throw const VaultCryptoException('Số vòng PBKDF2 phải lớn hơn 0.');
    }
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    derivator.init(Pbkdf2Parameters(salt, iterations, kekLengthBytes));
    return derivator.process(Uint8List.fromList(utf8.encode(secret)));
  }

  /// Bọc DEK 32 byte bằng KEK 32 byte dùng AES-256-GCM.
  VaultEncryptedBytes wrapDek(
    Uint8List dek,
    Uint8List kek, {
    String aad = defaultWrapDekAad,
  }) {
    if (dek.length != dekLengthBytes) {
      throw const VaultCryptoException('Khoá DEK phải dài đúng 32 byte.');
    }
    if (kek.length != kekLengthBytes) {
      throw const VaultCryptoException('Khoá KEK phải dài đúng 32 byte.');
    }
    return encryptBytes(dek, kek, aad: aad);
  }

  /// Mở bọc DEK 32 byte từ [wrapped] bằng KEK 32 byte.
  Uint8List unwrapDek(
    VaultEncryptedBytes wrapped,
    Uint8List kek, {
    String aad = defaultWrapDekAad,
  }) {
    if (kek.length != kekLengthBytes) {
      throw const VaultCryptoException('Khoá KEK phải dài đúng 32 byte.');
    }
    final dek = decryptBytes(wrapped, kek, aad: aad);
    if (dek.length != dekLengthBytes) {
      throw const VaultCryptoException('Khoá DEK giải mã có độ dài không hợp lệ.');
    }
    return dek;
  }

  /// Mã hoá mảng byte bất kỳ bằng AES-256-GCM với nonce 12 byte ngẫu nhiên và thẻ 128-bit.
  VaultEncryptedBytes encryptBytes(
    Uint8List plainBytes,
    Uint8List dek, {
    required String aad,
  }) {
    if (dek.length != dekLengthBytes) {
      throw const VaultCryptoException('Khoá mã hoá phải dài đúng 32 byte.');
    }
    final nonce = _randomBytes(nonceLengthBytes);
    final aadBytes = Uint8List.fromList(utf8.encode(aad));
    final cipher = GCMBlockCipher(AESEngine());
    cipher.init(
      true,
      AEADParameters(
        KeyParameter(dek),
        tagLengthBytes * 8,
        nonce,
        aadBytes,
      ),
    );
    final output = cipher.process(plainBytes);
    final cipherLen = output.length - tagLengthBytes;
    final cipherBytes = output.sublist(0, cipherLen);
    final tagBytes = output.sublist(cipherLen);
    return VaultEncryptedBytes(
      nonceBase64: base64Encode(nonce),
      cipherBase64: base64Encode(cipherBytes),
      tagBase64: base64Encode(tagBytes),
    );
  }

  /// Giải mã & xác thực toàn vẹn dữ liệu AES-256-GCM.
  /// Ném [VaultCryptoException] nếu sai khoá, sai AAD hoặc dữ liệu/thẻ bị sửa.
  Uint8List decryptBytes(
    VaultEncryptedBytes encrypted,
    Uint8List dek, {
    required String aad,
  }) {
    if (dek.length != dekLengthBytes) {
      throw const VaultCryptoException('Khoá giải mã phải dài đúng 32 byte.');
    }
    final nonce = encrypted.nonceBytes;
    final cipherBytes = encrypted.cipherBytes;
    final tagBytes = encrypted.tagBytes;
    if (nonce.length != nonceLengthBytes) {
      throw const VaultCryptoException('Nonce giải mã không hợp lệ.');
    }
    if (tagBytes.length != tagLengthBytes) {
      throw const VaultCryptoException('Thẻ xác thực GCM không hợp lệ.');
    }

    final input = Uint8List(cipherBytes.length + tagBytes.length);
    input.setRange(0, cipherBytes.length, cipherBytes);
    input.setRange(cipherBytes.length, input.length, tagBytes);

    final aadBytes = Uint8List.fromList(utf8.encode(aad));
    final cipher = GCMBlockCipher(AESEngine());
    try {
      cipher.init(
        false,
        AEADParameters(
          KeyParameter(dek),
          tagLengthBytes * 8,
          nonce,
          aadBytes,
        ),
      );
      final plain = cipher.process(input);
      return Uint8List.fromList(plain);
    } on InvalidCipherTextException {
      throw const VaultCryptoException(
        'Giải mã thất bại: sai khoá, sai ngữ cảnh hoặc dữ liệu đã bị sửa.',
      );
    } on ArgumentError catch (e) {
      throw VaultCryptoException('Tham số giải mã không hợp lệ: ${e.message}');
    }
  }

  /// Mã hoá đối tượng JSON bằng AES-256-GCM.
  VaultEncryptedBytes encryptJson(
    Map<String, dynamic> json,
    Uint8List dek, {
    required String aad,
  }) {
    final plain = Uint8List.fromList(utf8.encode(jsonEncode(json)));
    return encryptBytes(plain, dek, aad: aad);
  }

  /// Giải mã đối tượng JSON từ AES-256-GCM.
  Map<String, dynamic> decryptJson(
    VaultEncryptedBytes encrypted,
    Uint8List dek, {
    required String aad,
  }) {
    final plain = decryptBytes(encrypted, dek, aad: aad);
    try {
      final decoded = jsonDecode(utf8.decode(plain));
      if (decoded is! Map<String, dynamic>) {
        throw const VaultCryptoException('Dữ liệu JSON Két không hợp lệ.');
      }
      return decoded;
    } on FormatException {
      throw const VaultCryptoException('Không đọc được nội dung JSON Két.');
    }
  }

  /// Khởi tạo bộ khoá Két v2 hoàn chỉnh: sinh DEK (hoặc dùng [existingDek]),
  /// sinh muối & Mã dự phòng 24 ký tự, bọc DEK bằng cả Mật khẩu Két và Mã dự phòng.
  ({Uint8List dek, String recoveryCode, VaultWrappedKeyBundle bundle})
      createVaultKeyBundle({
    required String passphrase,
    int iterations = defaultPbkdf2Iterations,
    Uint8List? existingDek,
    String aad = defaultWrapDekAad,
  }) {
    if (!isValidPassphrase(passphrase)) {
      throw const VaultCryptoException(
        'Mật khẩu Két cần tối thiểu $minPassphraseLength ký tự.',
      );
    }
    final dek = existingDek != null
        ? Uint8List.fromList(existingDek)
        : generateDek();
    if (dek.length != dekLengthBytes) {
      throw const VaultCryptoException('Khoá DEK phải dài đúng 32 byte.');
    }
    final salt = generateSalt();
    final recoveryCode = generateRecoveryCode();
    final passKek = deriveKek(passphrase, salt, iterations: iterations);
    final recKek = deriveKek(
      normalizeRecoveryCode(recoveryCode),
      salt,
      iterations: iterations,
    );
    final bundle = VaultWrappedKeyBundle(
      version: currentVersion,
      saltBase64: base64Encode(salt),
      iterations: iterations,
      wrappedByPassphrase: wrapDek(dek, passKek, aad: aad),
      wrappedByRecovery: wrapDek(dek, recKek, aad: aad),
    );
    return (dek: dek, recoveryCode: recoveryCode, bundle: bundle);
  }

  /// Mở lấy DEK từ [bundle] bằng Mật khẩu Két.
  Uint8List unlockWithPassphrase(
    VaultWrappedKeyBundle bundle,
    String passphrase, {
    String aad = defaultWrapDekAad,
  }) {
    final kek = deriveKek(
      passphrase,
      bundle.saltBytes,
      iterations: bundle.iterations,
    );
    return unwrapDek(bundle.wrappedByPassphrase, kek, aad: aad);
  }

  /// Mở lấy DEK từ [bundle] bằng Mã dự phòng 24 ký tự (không phân biệt hoa thường/dấu gạch).
  Uint8List unlockWithRecoveryCode(
    VaultWrappedKeyBundle bundle,
    String recoveryCode, {
    String aad = defaultWrapDekAad,
  }) {
    final normalized = normalizeRecoveryCode(recoveryCode);
    if (normalized.isEmpty) {
      throw const VaultCryptoException('Vui lòng nhập Mã dự phòng.');
    }
    final kek = deriveKek(
      normalized,
      bundle.saltBytes,
      iterations: bundle.iterations,
    );
    return unwrapDek(bundle.wrappedByRecovery, kek, aad: aad);
  }

  /// Đổi Mật khẩu Két: chỉ mở bọc DEK bằng mật khẩu cũ và bọc lại bằng KEK mới,
  /// giữ nguyên DEK và giữ nguyên bọc bằng Mã dự phòng nên không cần mã hoá lại giấy tờ.
  VaultWrappedKeyBundle changePassphrase({
    required VaultWrappedKeyBundle currentBundle,
    required String oldPassphrase,
    required String newPassphrase,
    String aad = defaultWrapDekAad,
  }) {
    if (!isValidPassphrase(newPassphrase)) {
      throw const VaultCryptoException(
        'Mật khẩu Két mới cần tối thiểu $minPassphraseLength ký tự.',
      );
    }
    final dek = unlockWithPassphrase(currentBundle, oldPassphrase, aad: aad);
    final newKek = deriveKek(
      newPassphrase,
      currentBundle.saltBytes,
      iterations: currentBundle.iterations,
    );
    return currentBundle.copyWith(
      wrappedByPassphrase: wrapDek(dek, newKek, aad: aad),
    );
  }

  /// Khôi phục & đặt lại Mật khẩu Két mới bằng Mã dự phòng 24 ký tự mà vẫn giữ nguyên DEK.
  VaultWrappedKeyBundle resetPassphraseWithRecoveryCode({
    required VaultWrappedKeyBundle currentBundle,
    required String recoveryCode,
    required String newPassphrase,
    String aad = defaultWrapDekAad,
  }) {
    if (!isValidPassphrase(newPassphrase)) {
      throw const VaultCryptoException(
        'Mật khẩu Két mới cần tối thiểu $minPassphraseLength ký tự.',
      );
    }
    final dek =
        unlockWithRecoveryCode(currentBundle, recoveryCode, aad: aad);
    final newKek = deriveKek(
      newPassphrase,
      currentBundle.saltBytes,
      iterations: currentBundle.iterations,
    );
    return currentBundle.copyWith(
      wrappedByPassphrase: wrapDek(dek, newKek, aad: aad),
    );
  }

  Uint8List _randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }
}
