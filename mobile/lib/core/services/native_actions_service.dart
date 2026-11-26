import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../features/genealogy/data/genealogy_state.dart';

/// Native OS bridge for Phone Calls (`tel:`), Emergency SMS (`sms:`),
/// and printable Genealogy Book PDF generation + native Android share sheet.
class NativeActionsService {
  static Future<bool> dialPhone(String rawPhone) async {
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

  /// Generates a real multi-page printable Genealogy Book PDF and opens Android share sheet.
  static Future<String> generateAndShareGenealogyPdf({
    required String clanName,
    required List<ClanMember> members,
    String? preface,
    String? clanHeadName,
    String? hometown,
    bool shareImmediately = true,
  }) async {
    final pdf = pw.Document(
      title: 'Gia Pha $clanName',
      author: 'Family Hub',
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
                  'GIA PHA DONG HO',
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
            '1. DANH SACH THANH VIEN THEO DOI',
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
            headers: ['Doi', 'Ho va Ten', 'Vai ve', 'Chi ho', 'Trang thai'],
            data: sorted
                .map((m) => [
                      'Doi ${m.generation}',
                      asciiSafe(m.name),
                      asciiSafe(m.relation),
                      asciiSafe(m.branch),
                      m.isAlive ? 'Con song' : 'Da khuat',
                    ])
                .toList(),
          ),
          if (deceased.isNotEmpty) ...[
            pw.SizedBox(height: 22),
            pw.Text(
              '2. LICH GIO CHAP NAM $currentYear',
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
                color: PdfColor.fromHex('#B45309'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 9.5),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              headers: ['Ho va Ten', 'Chi ho', 'Ngay Gio Am', 'Duong lich $currentYear'],
              data: deceased
                  .map((m) => [
                        asciiSafe(m.name),
                        asciiSafe(m.branch),
                        asciiSafe(m.deathAnniversaryLunar ?? '-'),
                        m.computeSolarAnniversaryForYear(currentYear) ?? '-',
                      ])
                  .toList(),
            ),
          ],
        ],
      ),
    );

    final bytes = await pdf.save();
    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, 'family_hub_gia_pha_$currentYear.pdf');
    await File(filePath).writeAsBytes(bytes, flush: true);

    if (shareImmediately) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          subject: 'Gia phả $clanName ($currentYear)',
          text: 'Sách Gia Phả & Lịch Giỗ Chạp xuất từ Family Hub',
        ),
      );
    }

    return filePath;
  }

  /// Writes the JSON backup to local storage and opens the native share sheet.
  static Future<String> shareBackupJsonFile(String jsonContent) async {
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, 'family_hub_backup_$stamp.json');
    await File(filePath).writeAsString(jsonContent, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        subject: 'Bản sao lưu dữ liệu Family Hub ($stamp)',
        text: 'File sao lưu toàn bộ dữ liệu gia đình và cài đặt Family Hub.',
      ),
    );
    return filePath;
  }

  static String _stripVietnameseDiacritics(String str) {
    const withDia =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
        'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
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
