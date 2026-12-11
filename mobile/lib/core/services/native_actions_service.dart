import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../features/genealogy/data/genealogy_state.dart';
import '../l10n/app_locale.dart';
import '../platform/platform_capabilities.dart';
import '../platform/platform_runtime.dart';
import '../state/clan_fund_models.dart';
import '../utils/lunar_calendar.dart';
import 'platform_file_share.dart';
import '../utils/date_format.dart';

/// Native OS bridge for Phone Calls (`tel:`), Emergency SMS (`sms:`),
/// and printable Genealogy Book / Anniversary Calendar PDF generation + native Android share sheet.
class NativeActionsService {
  /// Keeps the screen on while reading a prayer (Android only).
  static Future<void> keepScreenOn(bool on) async {
    if (!isAndroidNative) return;
    try {
      await const MethodChannel('familyhub/sos')
          .invokeMethod('keepScreenOn', {'on': on});
    } catch (_) {}
  }

  static Future<bool> dialPhone(String rawPhone) async {
    if (!PlatformCapabilities.canCallPhoneDirect) return false;
    final cleaned = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return false;
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> sendSms(String rawPhone, String message) async {
    if (!PlatformCapabilities.canCallPhoneDirect) return false;
    final cleaned = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return false;
    final uri = Uri(
      scheme: 'sms',
      path: cleaned,
      queryParameters: {'body': message},
    );
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens the SMS app with the message filled in for several people at
  /// once (one tap on Send reaches everyone). Android separates numbers with
  /// ';', iOS with ','.
  static Future<bool> sendSmsToMany(List<String> phones, String message) async {
    if (!PlatformCapabilities.canCallPhoneDirect) return false;
    final cleaned = phones
        .map((p) => p.replaceAll(RegExp(r'[^0-9+]'), ''))
        .where((p) => p.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) return false;
    final sep = isIosNative ? ',' : ';';
    final uri = Uri(
      scheme: 'sms',
      path: cleaned.join(sep),
      queryParameters: {'body': message},
    );
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openGoogleMapsNavigation({
    double? lat,
    double? lng,
    String? queryLabel,
  }) async {
    Uri? uri;
    if (lat != null && lng != null) {
      uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
      );
    } else if (queryLabel != null && queryLabel.trim().isNotEmpty) {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(queryLabel.trim())}',
      );
    }
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<void> shareTextContent({
    required String subject,
    required String text,
  }) async {
    await SharePlus.instance.share(
      ShareParams(subject: subject, text: text),
    );
  }

  /// Generates a printable Genealogy Book PDF (with optional Nếp Nhà Gia phong appendix).
  static Future<String> generateAndShareGenealogyPdf({
    required String clanName,
    required List<ClanMember> members,
    String? preface,
    String? clanHeadName,
    String? hometown,
    List<({String title, String author, String content})> heritageAppendix =
        const [],
    AnniversaryCustom anniversaryCustom = AnniversaryCustom.standard,
    bool shareImmediately = true,
  }) async {
    final pdf = pw.Document(
      title: 'Gia Pha $clanName',
      author: 'Gia Ký', // l10n-ignore: brand name
    );

    final currentYear = DateTime.now().year;
    final sorted = List<ClanMember>.from(members)
      ..sort((a, b) => a.generation.compareTo(b.generation));
    final deceased = sorted.where((m) => !m.isAlive).toList();

    String asciiSafe(String input) => _stripVietnameseDiacritics(input);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#0F172A'),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'SACH GIA PHA DONG HO',
                  style: pw.TextStyle(
                    color: PdfColor.fromHex('#FBBF24'),
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  asciiSafe(clanName).toUpperCase(),
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (hometown != null && hometown.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Que quan: ${asciiSafe(hometown)}',
                    style: const pw.TextStyle(
                      color: PdfColors.grey300,
                      fontSize: 10,
                    ),
                  ),
                ],
                pw.SizedBox(height: 6),
                pw.Text(
                  'Nam $currentYear • Tong ${sorted.length} thanh vien'
                  '${clanHeadName != null && clanHeadName.isNotEmpty ? " • Truong ho: ${asciiSafe(clanHeadName)}" : ""}',
                  style: const pw.TextStyle(
                    color: PdfColors.grey300,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          if (preface != null && preface.trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Text(
                asciiSafe(preface),
                style: pw.TextStyle(
                  fontSize: 10,
                  fontStyle: pw.FontStyle.italic,
                ),
              ),
            ),
          ],
          pw.SizedBox(height: 20),
          pw.Text(
            '1. DANH SACH PHA DO THEO DOI',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 9.5,
            ),
            headerDecoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#047857'),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            headers: ['Doi', 'Ho va Ten', 'Vai ve', 'Chi ho', 'Nam sinh / Trang thai'],
            data: sorted
                .map((m) => [
                      'Doi ${m.generation}',
                      asciiSafe(m.name),
                      asciiSafe(m.relation),
                      asciiSafe(m.branch),
                      '${m.birthYear ?? "-"} • ${m.isAlive ? "Con song" : "Da khuat"}',
                    ])
                .toList(),
          ),
          if (deceased.isNotEmpty) ...[
            pw.SizedBox(height: 22),
            pw.Text(
              '2. BANG TONG HOP NGAY GIO & MO PHAN NAM $currentYear',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 9,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#B45309'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              headers: [
                'Ho va Ten',
                'Ngay Gio Am',
                'Duong lich $currentYear',
                'Noi an nghi / Mo phan',
              ],
              data: deceased
                  .map((m) {
                    final burialText = [
                      if (m.burialPlace.isNotEmpty) m.burialPlace,
                      if (m.burialNote.isNotEmpty) m.burialNote,
                    ].join(' - ');
                    return [
                      asciiSafe(m.name),
                      asciiSafe(m.deathAnniversaryLunar ?? '-'),
                      m.computeSolarAnniversaryForYear(currentYear,
                              custom: anniversaryCustom) ??
                          '-',
                      burialText.isEmpty ? '-' : asciiSafe(burialText),
                    ];
                  })
                  .toList(),
            ),
          ],
          if (heritageAppendix.isNotEmpty) ...[
            pw.SizedBox(height: 22),
            pw.Text(
              '3. PHU LUC NEP NHA & GIA PHONG',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            for (final art in heritageAppendix) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 10),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F8FAFC'),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      asciiSafe(art.title),
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (art.author.isNotEmpty)
                      pw.Text(
                        'Bien soan: ${asciiSafe(art.author)}',
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      asciiSafe(art.content),
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );

    final bytes = await pdf.save();
    final fileName = 'family_hub_gia_pha_$currentYear.pdf';
    if (shareImmediately) {
      await PlatformFileShare.shareGeneratedFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/pdf',
        subject: appL10n.shareGenealogyBookSubject(clanName, '$currentYear'),
        text: appL10n.shareGenealogyBookText,
      );
    }

    return fileName;
  }

  /// Generates a dedicated chronological Anniversary Calendar PDF for a selected year.
  static Future<String> generateAndShareAnniversaryCalendarPdf({
    required String clanName,
    required List<ClanMember> members,
    required int year,
    String? clanHeadName,
    String? hometown,
    AnniversaryCustom anniversaryCustom = AnniversaryCustom.standard,
    bool shareImmediately = true,
  }) async {
    final pdf = pw.Document(
      title: 'Lich Gio Chap $clanName Nam $year',
      author: 'Gia Ký', // l10n-ignore: brand name
    );
    String asciiSafe(String input) => _stripVietnameseDiacritics(input);

    final entries = <({
      ClanMember member,
      SolarDate? solar,
      String weekday,
      String lunarLabel,
    })>[];

    for (final m in members) {
      if (!m.isAlive && m.deathLunarDay != null && m.deathLunarMonth != null) {
        final lunarStr =
            '${m.deathLunarDay.toString().padLeft(2, '0')}/${m.deathLunarMonth.toString().padLeft(2, '0')}${m.deathLunarLeap ? " nhuan" : ""} Am';
        // Năm dương [year] có thể có 0, 1 hoặc 2 lần giỗ của cùng một người,
        // mỗi lần một hoặc hai ngày cúng theo nếp giỗ của họ.
        for (final occ in anniversaryOccurrencesInSolarYear(
          m.deathLunarDay!,
          m.deathLunarMonth!,
          m.deathLunarLeap,
          year,
          anniversaryCustom,
        )) {
          final solar = occ.solar;
          entries.add((
            member: m,
            solar: solar,
            weekday:
                weekdayName(solar.toDateTime().weekday),
            lunarLabel: occ.isEve
                ? '$lunarStr • ${asciiSafe(appL10n.annivNoteEve)}'
                : lunarStr,
          ));
        }
      }
    }

    entries.sort((a, b) {
      final ad = a.solar?.toDateTime() ?? DateTime(year, 12, 31);
      final bd = b.solar?.toDateTime() ?? DateTime(year, 12, 31);
      return ad.compareTo(bd);
    });

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#78350F'),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'LICH GIO CHAP NAM $year',
                  style: pw.TextStyle(
                    color: PdfColor.fromHex('#FDE68A'),
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  asciiSafe(clanName).toUpperCase(),
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (hometown != null && hometown.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Nha tho to / Que quan: ${asciiSafe(hometown)}',
                    style: const pw.TextStyle(
                      color: PdfColors.grey200,
                      fontSize: 10,
                    ),
                  ),
                ],
                pw.SizedBox(height: 6),
                pw.Text(
                  'Tong cong ${entries.length} ngay gio trong nam $year (da quy doi sang Duong lich)'
                  '${clanHeadName != null && clanHeadName.isNotEmpty ? " • Truong ho: ${asciiSafe(clanHeadName)}" : ""}',
                  style: const pw.TextStyle(
                    color: PdfColors.grey200,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          if (entries.isEmpty)
            pw.Text(
              'Chua co du lieu ngay gio Am lich nao trong ho so Gia pha.',
              style: const pw.TextStyle(fontSize: 11),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 9.5,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#B45309'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 9.5),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              headers: [
                'STT',
                'Ngay Gio Am',
                'Duong Lich $year',
                'Ho va Ten',
                'Vai ve / Doi',
                'Chi ho',
              ],
              data: [
                for (var i = 0; i < entries.length; i++)
                  [
                    '${i + 1}',
                    entries[i].lunarLabel,
                    entries[i].solar != null
                        ? '${asciiSafe(entries[i].weekday)}, ${entries[i].solar!.formatted}'
                        : '-',
                    asciiSafe(entries[i].member.name),
                    '${asciiSafe(entries[i].member.relation)} (Doi ${entries[i].member.generation})',
                    asciiSafe(entries[i].member.branch),
                  ],
              ],
            ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Ghi chu: Lich Duong quy doi theo thuat toan Am lich Viet Nam (Ho Ngoc Duc).',
            style: pw.TextStyle(
              fontSize: 8.5,
              color: PdfColors.grey700,
              fontStyle: pw.FontStyle.italic,
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final fileName = 'family_hub_lich_gio_$year.pdf';
    if (shareImmediately) {
      await PlatformFileShare.shareGeneratedFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/pdf',
        subject: appL10n.shareAnniversarySubject(clanName, '$year'),
        text: appL10n.shareAnniversaryText('$year'),
      );
    }

    return fileName;
  }

  /// Thu – Chi report of one fund campaign, to print at the ancestral hall
  /// (DEC-008). Voided entries stay listed and are marked.
  static Future<String> generateAndShareFundReportPdf({
    required String clanName,
    required FundCampaign campaign,
    required List<FundEntry> entries,
    required FundTotals totals,
    required Set<String> voidedIds,
    bool showAmounts = true,
    bool shareImmediately = true,
  }) async {
    String a(String s) => _stripVietnameseDiacritics(s);
    String money(int v) {
      final d = v.abs().toString();
      final b = StringBuffer();
      for (var i = 0; i < d.length; i++) {
        if (i > 0 && (d.length - i) % 3 == 0) b.write('.');
        b.write(d[i]);
      }
      return '${v < 0 ? '-' : ''}$b d';
    }

    final now = DateTime.now();
    final pdf = pw.Document(title: 'Bao cao quy ${a(campaign.title)}', author: 'Gia Ký'); // l10n-ignore: brand name
    final rows = entries.where((e) => !e.isVoid).toList()
      ..sort((x, y) => x.atIso.compareTo(y.atIso));
    final voids = entries.where((e) => e.isVoid).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          pw.Text(a(clanName).toUpperCase(),
              style: pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Text('BAO CAO THU - CHI: ${a(campaign.title).toUpperCase()}',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(
            'Cach dong: ${a(campaign.modeLabel)}'
            '${campaign.goal > 0 ? '  -  Muc tieu: ${money(campaign.goal)}' : ''}'
            '${campaign.deadline.isEmpty ? '' : '  -  Han: ${campaign.deadline}'}',
            style: const pw.TextStyle(fontSize: 10),
          ),
          pw.SizedBox(height: 12),
          pw.Row(children: [
            for (final (label, v) in [
              ('Da thu', totals.collected),
              ('Da chi', totals.spent),
              ('Con lai', totals.balance),
            ])
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.only(right: 8),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
                      pw.Text(money(v),
                          style: pw.TextStyle(
                              fontSize: 13, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
              ),
          ]),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: ['Ngay', 'Thu / Chi', 'Ten / Noi dung', 'So tien', 'Ghi chu'],
            data: [
              for (final e in rows)
                [
                  formatDdMmYyyy(e.at),
                  e.isIn ? 'Thu' : 'Chi',
                  a(e.isIn ? e.personName : e.note),
                  e.isIn && !showAmounts ? 'Da dong' : money(e.amount),
                  voidedIds.contains(e.id)
                      ? 'DA HUY'
                      : (e.isIn && !e.confirmed ? 'Cho xac nhan' : ''),
                ],
            ],
          ),
          if (voids.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('But toan dieu chinh',
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            for (final v in voids)
              pw.Text(
                '${formatDdMmYyyy(v.at)}: huy ${money(v.amount)} - ${a(v.note)} (${a(v.personName)})',
                style: const pw.TextStyle(fontSize: 9),
              ),
          ],
          pw.SizedBox(height: 16),
          pw.Text(
            'Lap ngay ${now.day}/${now.month}/${now.year}. So cai khong xoa: ghi nham duoc huy bang but toan dieu chinh.',
            style: pw.TextStyle(
                fontSize: 8.5, color: PdfColors.grey700, fontStyle: pw.FontStyle.italic),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final fileName = 'bao_cao_quy_${campaign.id}.pdf';
    if (shareImmediately) {
      await PlatformFileShare.shareGeneratedFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/pdf',
        subject: appL10n.shareFundReportSubject(campaign.title),
        text: appL10n.shareFundReportText(campaign.title),
      );
    }
    return fileName;
  }

  /// Shares or downloads the JSON backup across Mobile and Web.
  static Future<String> shareBackupJsonFile(String jsonContent) async {
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final fileName = 'family_hub_backup_$stamp.json';
    await PlatformFileShare.shareGeneratedFile(
      bytes: Uint8List.fromList(utf8.encode(jsonContent)),
      fileName: fileName,
      mimeType: 'application/json',
      subject: appL10n.shareBackupSubject(stamp),
      text: appL10n.shareBackupText,
    );
    return fileName;
  }

  static String _stripVietnameseDiacritics(String str) {
    const withDia =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ' // l10n-ignore: character table
        'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ'; // l10n-ignore: character table
    const withoutDia =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'
        'AAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';
    final buf = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      final ch = str[i];
      final idx = withDia.indexOf(ch);
      buf.write(idx >= 0 ? withoutDia[idx] : ch);
    }
    return buf.toString();
  }
}
