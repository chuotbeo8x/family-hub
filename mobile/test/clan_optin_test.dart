import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/hub/presentation/clan_start.dart';

FamilyHubState freshUser() {
  final s = FamilyHubState();
  s.completeOnboardingCreateNew(
    fullName: 'Lê Văn Nam',
    phone: '0901234567',
    familyName: 'Nhà Nam',
  );
  return s;
}

void main() {
  group('DEC-001 clan is opt-in', () {
    test('a new user has family but no clan', () {
      final s = freshUser();
      expect(s.hasClan, isFalse);
      expect(s.spacesOfType(AppSpace.family), hasLength(1));
      s.setSpace(AppSpace.clan);
      expect(s.activeSpace, AppSpace.family);
      expect(
        s.messageConversations().map((c) => c.channel),
        isNot(contains(MessageChannelType.clanBroadcast)),
      );
    });

    test('the sample data still has a clan', () {
      expect(FamilyHubState.sample().hasClan, isTrue);
    });

    testWidgets('the start panel offers join by code and start new',
        (t) async {
      final s = freshUser();
      await t.pumpWidget(FamilyHubScope(
        state: s,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: ClanStartPanel()),
        ),
      ));
      expect(find.text('Tham gia dòng họ đã có'), findsOneWidget);
      expect(find.text('Khởi tạo dòng họ mới'), findsOneWidget);
    });
  });

  group('DEC-002 app role vs traditional title', () {
    test('the creator is the digital admin, not Trưởng họ', () {
      final s = freshUser();
      s.createClan(name: 'Họ Lê làng Đông', side: 'noi');
      expect(s.hasClan, isTrue);
      expect(s.activeSpace, AppSpace.clan);
      final me = s.spaceSettings(AppSpace.clan).members.single;
      expect(me.accessLevel, SpaceAccessLevel.admin);
      expect(me.role, isNot(contains('Trưởng họ')));
      expect(SpaceAccessLevel.admin.labelFor(AppSpace.clan), 'Quản trị viên số');
      expect(s.clanHeadDisplayName, isEmpty);
      expect(s.spaceSettings(AppSpace.clan).clanSide, 'noi');
    });

    test('Trưởng họ is a title on a person, and only one at a time', () {
      final s = FamilyHubState.sample();
      expect(s.clanHeadDisplayName, 'Nguyễn Khắc Cường');
      expect(s.traditionalTitleOf('m4'), 'Trưởng họ');
      s.setTraditionalTitle('m5', 'Trưởng họ');
      expect(s.traditionalTitleOf('m5'), 'Trưởng họ');
      expect(s.traditionalTitleOf('m4'), isEmpty);
      s.setTraditionalTitle('m4', 'Trưởng chi');
      expect(s.traditionalTitleOf('m4'), 'Trưởng chi');
    });
  });

  group('DEC-003 join by code keeps my own profile', () {
    test('joining a clan links my existing person instead of a new one', () {
      final s = freshUser();
      final me = s.authAccount.claimedPersonId!;
      // Someone in the clan made a code; simulate it on this device.
      s.createClan(name: 'Họ Lê');
      final invite = s.createSpaceInvite(space: AppSpace.clan);
      // Leave the clan member list as if I were not in it yet.
      final cfg = s.spaceSettings(AppSpace.clan);
      s.updateSpaceSettings(cfg.copyWith(members: const []));
      final res = s.redeemInviteCode(
        code: invite.code,
        requesterName: 'Lê Văn Nam',
      );
      expect(res.success, isTrue);
      expect(res.linkedPersonId, me);
      expect(
        s.spaceSettings(AppSpace.clan).members.map((m) => m.effectivePersonId),
        contains(me),
      );
      // My family is untouched.
      expect(s.spaceSettings(AppSpace.family).name, 'Nhà Nam');
    });
  });
}
