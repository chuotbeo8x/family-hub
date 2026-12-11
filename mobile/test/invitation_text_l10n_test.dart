import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('ngày trên lời mời có thứ và ngày âm', () {
    final label = FamilyHubState.invitationDateLabel(DateTime(2026, 12, 3));
    expect(label, startsWith('Thứ 5 03/12/2026 · '));
    expect(label, endsWith(' âm'));
  });

  test('câu lời mời giữ chữ cũ', () {
    expect(vi.invitationPostFamily('Giỗ ông', 'Thứ 5 03/12/2026'),
        'Mời cả nhà dự Giỗ ông, Thứ 5 03/12/2026.');
    expect(vi.invitationRemindPostDeadline('Giỗ ông', 'Thứ 5', '01/12'),
        'Nhắc lời mời: Giỗ ông, Thứ 5. Trả lời giúp trước ngày 01/12 nhé.');
    expect(vi.invitationSummaryTables(30, 5, 6), 'Tổng 30 người, 5 mâm (6 người/mâm)');
    expect(vi.notifTimeYesterday('20:30'), 'Hôm qua, 20:30');
    expect(en.invitationSummaryTotal(12), '12 people in total');
    expect(en.msgConversationSeniorMailbox, 'Grandparents’ mailbox');
  });
}
