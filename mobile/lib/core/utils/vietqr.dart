// DEC-008: dynamic VietQR (Napas EMVCo) so relatives can scan and transfer
// to the treasurer with the amount and message already filled in.

/// Common Napas bank BINs.
const vietQrBanks = <({String bin, String name})>[
  (bin: '970436', name: 'Vietcombank'),
  (bin: '970415', name: 'VietinBank'),
  (bin: '970418', name: 'BIDV'),
  (bin: '970405', name: 'Agribank'),
  (bin: '970407', name: 'Techcombank'),
  (bin: '970422', name: 'MB Bank'),
  (bin: '970416', name: 'ACB'),
  (bin: '970432', name: 'VPBank'),
  (bin: '970423', name: 'TPBank'),
  (bin: '970403', name: 'Sacombank'),
];

String bankNameForBin(String bin) {
  for (final b in vietQrBanks) {
    if (b.bin == bin) return b.name;
  }
  return bin;
}

String _tlv(String id, String value) =>
    '$id${value.length.toString().padLeft(2, '0')}$value';

/// CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF), as EMVCo requires.
String emvCrc16(String data) {
  var crc = 0xFFFF;
  for (final byte in data.codeUnits) {
    crc ^= (byte & 0xFF) << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

const _withDia =
    'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ' // l10n-ignore: character table
    'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ'; // l10n-ignore: character table
const _noDia =
    'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'
    'AAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';

/// Transfer message banks accept: no accents, letters/digits/spaces,
/// upper case, at most 50 characters.
String vietQrMessage(String raw) {
  final buf = StringBuffer();
  for (final ch in raw.split('')) {
    final i = _withDia.indexOf(ch);
    buf.write(i >= 0 ? _noDia[i] : ch);
  }
  final clean = buf
      .toString()
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return clean.length > 50 ? clean.substring(0, 50).trim() : clean;
}

/// The EMVCo payload for a transfer to [accountNo] at bank [bin].
/// [amount] 0 leaves the amount for the sender to type.
String buildVietQr({
  required String bin,
  required String accountNo,
  int amount = 0,
  String message = '',
}) {
  final account = _tlv('00', 'A000000727') +
      _tlv('01', _tlv('00', bin) + _tlv('01', accountNo.trim())) +
      _tlv('02', 'QRIBFTTA');
  final msg = vietQrMessage(message);
  final body = StringBuffer()
    ..write(_tlv('00', '01'))
    ..write(_tlv('01', amount > 0 ? '12' : '11'))
    ..write(_tlv('38', account))
    ..write(_tlv('53', '704'));
  if (amount > 0) body.write(_tlv('54', '$amount'));
  body.write(_tlv('58', 'VN'));
  if (msg.isNotEmpty) body.write(_tlv('62', _tlv('08', msg)));
  body.write('6304');
  final s = body.toString();
  return s + emvCrc16(s);
}
