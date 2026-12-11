import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/plan_templates.dart';
import 'package:family_hub/core/state/settings_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('mẫu kế hoạch giữ chữ cũ', () {
    final gio = planTemplates.firstWhere((t) => t.id == 'gio');
    expect(gio.title, 'Chuẩn bị cỗ giỗ');
    expect(gio.steps.first, 'Báo họ hàng, gửi lời mời');
    expect(gio.steps.length, gio.daysBefore.length);
    final tet = planTemplates.firstWhere((t) => t.id == 'tet');
    expect(tet.steps[1], 'Cúng ông Công ông Táo (23 tháng Chạp)');
  });

  test('mẫu kế hoạch có bản tiếng Anh, cùng mã và số bước', () {
    final vi = planTemplatesIn();
    final eng = planTemplatesIn(en);
    expect(eng.map((t) => t.id), vi.map((t) => t.id));
    for (var i = 0; i < vi.length; i++) {
      expect(eng[i].steps.length, vi[i].steps.length);
      expect(eng[i].title, isNot(vi[i].title));
    }
    expect(planTemplatesFor(AppSpace.clan, en).first.title,
        'Ancestor Day and clan meeting');
  });

  test('tên kế hoạch giỗ theo người được giỗ', () {
    expect(lookupAppLocalizations(const Locale('vi'))
        .planTplGioTitleFor('Ông nội', 'Nguyễn Văn A'),
        'Chuẩn bị giỗ Ông nội (Nguyễn Văn A)');
  });
}
