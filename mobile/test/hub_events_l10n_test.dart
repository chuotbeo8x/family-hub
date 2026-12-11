import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/inbox_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('trả lời lời mời theo ngôn ngữ, mặc định vẫn là tiếng Việt', () {
    expect(RsvpStatus.going.label, 'Tham dự');
    expect(RsvpStatus.declined.labelIn(vi), 'Bận / Gửi lễ');
    expect(RsvpStatus.going.labelIn(en), 'Attending');
    expect(RsvpStatus.maybe.labelIn(en), 'Not sure');
  });

  test('loại lời mời theo ngôn ngữ', () {
    expect(InvitationKind.meal.label, 'Ăn uống');
    expect(InvitationKind.meeting.labelIn(en), 'Gathering');
    expect(InvitationKind.other.labelIn(vi), 'Đi chơi, việc khác');
  });

  test('chữ trang chủ, hồ sơ và xuất PDF đếm số đúng ở cả hai ngôn ngữ', () {
    expect(vi.hubGenealogySummary(12), '12 người, nhiều thế hệ');
    expect(en.hubGenealogySummary(1), '1 person, many generations');
    expect(en.hubProfileCount(3), '3 profiles');
    expect(vi.memberProfileAge(70), '70 tuổi');
    expect(en.memberProfileAge(1), '1 year old');
    expect(en.memberProfileBirthdayIn(2), 'Birthday in 2 days');
    expect(vi.clanPdfBookHint(5), '5 hồ sơ các đời & lời tựa');
    expect(en.clanPdfBookHint(1), '1 profile across generations & foreword');
    expect(en.clanPdfPreviewDays(1), 'Preview (1 day)');
    expect(vi.commonYearN(2027), 'Năm 2027');
  });

  test('chữ lời mời đúng ở cả hai ngôn ngữ', () {
    expect(vi.invitationSeatsPerTable(8), '8 người/mâm');
    expect(en.invitationSeatsPerTable(10), '10 per table');
    expect(vi.invitationAnsweredCount(3, 5), '3/5 đã trả lời');
    expect(en.invitationAnsweredCount(3, 5), '3/5 answered');
    expect(vi.invitationHeadcount(2, 1), '2 lớn, 1 nhỏ');
    expect(en.invitationAnswerBy('20/12'), 'Reply by 20/12');
    expect(vi.commonCallPerson('Bà'), 'Gọi Bà');
    expect(en.commonClanHeadLine('Ông Tư'), 'Clan head: Ông Tư');
  });
}
