import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
import 'package:family_hub/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('câu báo khi vào nhà bằng mã giữ nguyên tiếng Việt', () {
    expect(joinResultMessage(JoinResult.joined), 'Đã vào nhà.');
    expect(joinResultMessage(JoinResult.expired, vi),
        'Mã đã hết hạn. Xin người mời mã mới.');
    expect(joinResultMessage(JoinResult.alreadyMember, en),
        'You are already in this family.');
  });

  test('lỗi lạ khi làm việc với máy chủ có câu chung theo ngôn ngữ', () {
    expect(cloudErrorMessage(Exception('x')), 'Chưa làm được. Thử lại sau.');
    expect(cloudErrorMessage(Exception('x'), en),
        'That did not work. Try again later.');
  });

  test('câu có tên và số của màn bắt đầu', () {
    expect(vi.onboardingJoinedFamily('Nhà Lê', 4), 'Đã vào nhà Nhà Lê (4 thành viên)');
    expect(en.onboardingJoinedFamily('The Les', 1), 'Joined The Les (1 member)');
    expect(en.onboardingJoinedFamily('The Les', 3), 'Joined The Les (3 members)');
    expect(vi.onboardingStep(1, 2), 'Bước 1/2');
    expect(vi.onboardingHomeNamed('Lan'), 'Nhà Lan');
    expect(vi.onboardingDefaultNameHint('Nhà Lan'),
        'Để trống thì dùng "Nhà Lan". Đổi tên sau cũng được.');
    expect(vi.webQrApproveTitle('máy tính'), 'Đăng nhập trên máy tính?');
    expect(vi.onboardingHeadline, 'Gìn giữ nếp nhà,\nkết nối nhiều thế hệ');
  });
}
