import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/member_picker.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('chữ chọn người và mã PIN giữ nghĩa cũ', () {
    expect(vi.memberPickDone(2), 'Xong (2)');
    expect(en.memberPickDone(2), 'Done (2)');
    expect(vi.pinBiometricReason('Mở nội dung riêng tư'),
        'Quét vân tay / khuôn mặt để Mở nội dung riêng tư');
    expect(vi.pinWrong, 'Mã PIN ứng dụng chưa chính xác.');
    expect(vi.pinLengthError, 'Mã PIN phải có từ 4 đến 6 chữ số.');
    expect(en.pinMismatch, "The two PINs don't match.");
  });

  testWidgets('ô mối quan hệ dùng nhãn mặc định khi không truyền nhãn',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HubRelationPicker(
          space: AppSpace.family,
          initialValue: 'Khác',
          onChanged: (_) {},
        ),
      ),
    ));
    expect(find.text('Mối quan hệ *'), findsOneWidget);
    expect(find.text('Cách gọi'), findsOneWidget);
  });
}
