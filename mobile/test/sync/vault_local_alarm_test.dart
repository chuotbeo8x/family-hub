import 'dart:convert';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

final RegExp _emojiRe = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
  unicode: true,
);

int _expectedVaultId(String docId, int daysBefore) =>
    1200000000 + ((docId.hashCode ^ daysBefore) & 0x0FFFFFFF);

int _expectedTaskId(String taskId) =>
    700000000 + (taskId.hashCode & 0x0FFFFFFF);

int _expectedEventId(String eventId) =>
    800000000 + (eventId.hashCode & 0x0FFFFFFF);

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

void main() {
  test(
      'thêm giấy tờ Két có hạn đặt đúng chuông cục bộ ở dải 1.2B tách khỏi task/event, tại mốc 90, 30 và 0 ngày với nội dung trung tính không lộ tên/số',
      () async {
    final alarms = MockLocalAlarmService();
    final state = FamilyHubState(
      storage: MemoryKeyValueStore(),
      alarmService: alarms,
    );
    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Hùng',
    );

    final now = DateTime.now();
    final taskDay = DateTime(now.year, now.month, now.day + 5);
    state.addTask(HouseholdTask(
      id: 'task_keep',
      title: 'Việc giữ nguyên',
      assignee: 'Nguyễn Hùng',
      dueDate: _dmy(taskDay),
      dueTime: '09:00',
      remindBefore: 30,
      spaceOwner: AppSpace.family,
    ));
    state.addCustomEvent(CustomCalendarEvent(
      id: 'ev_keep',
      title: 'Sự kiện giữ nguyên',
      solarDate: SolarDate.fromDateTime(taskDay),
      lunarLabel: 'Ngày tốt',
      startTime: '10:00',
      remindBefore: 15,
      spaceOwner: AppSpace.family,
    ));

    final expiry = DateTime(now.year, now.month, now.day + 120);
    state.addVaultDocument(VaultDocument(
      id: 'vault_passport_1',
      title: 'Hộ chiếu bí mật',
      type: 'Hộ chiếu',
      encryptedSize: '1.2 MB · đã khoá',
      updatedAt: _dmy(now),
      spaceOwner: 'PERSONAL',
      expiryDate: _dmy(expiry),
      docNumber: 'B98765432',
      ownerName: 'Nguyễn Hùng',
    ));

    // Giấy tờ không có hạn hoặc đã hết hạn không đặt chuông.
    state.addVaultDocument(VaultDocument(
      id: 'vault_no_exp',
      title: 'Sổ đỏ không hạn',
      type: 'Sổ Đỏ',
      encryptedSize: '1 MB · đã khoá',
      updatedAt: _dmy(now),
      expiryDate: '',
    ));
    state.addVaultDocument(VaultDocument(
      id: 'vault_expired',
      title: 'Thẻ hết hạn rồi',
      type: 'CCCD',
      encryptedSize: '1 MB · đã khoá',
      updatedAt: _dmy(now),
      expiryDate: _dmy(DateTime(now.year, now.month, now.day - 2)),
    ));

    await Future<void>.delayed(Duration.zero);

    final active = await alarms.getActiveAlarms();
    final taskId = _expectedTaskId('task_keep');
    final eventId = _expectedEventId('ev_keep');
    expect(active.any((a) => a.id == taskId), isTrue);
    expect(active.any((a) => a.id == eventId), isTrue);

    final expectedIds = [
      _expectedVaultId('vault_passport_1', 90),
      _expectedVaultId('vault_passport_1', 30),
      _expectedVaultId('vault_passport_1', 0),
    ];
    expect(expectedIds.toSet().length, 3);
    for (final id in expectedIds) {
      expect(id, greaterThanOrEqualTo(1200000000));
      expect(id, lessThan(1500000000));
      expect(id, isNot(taskId));
      expect(id, isNot(eventId));
    }

    final vaultAlarms =
        active.where((a) => expectedIds.contains(a.id)).toList();
    expect(vaultAlarms, hasLength(3));

    for (final days in [90, 30, 0]) {
      final id = _expectedVaultId('vault_passport_1', days);
      final alarm = vaultAlarms.singleWhere((a) => a.id == id);
      expect(
        alarm.scheduledTime,
        DateTime(expiry.year, expiry.month, expiry.day - days, 8, 0),
      );
      expect(alarm.channelId, 'family_hub_reminders');
      expect(alarm.isRepeating, isFalse);
      expect(_emojiRe.hasMatch(alarm.title), isFalse);
      expect(_emojiRe.hasMatch(alarm.body), isFalse);
      expect(
        alarm.body,
        'Có giấy tờ trong Két sắp hết hạn — mở Gia Ký để xem',
      );
      expect(alarm.title.contains('Hộ chiếu bí mật'), isFalse);
      expect(alarm.body.contains('Hộ chiếu bí mật'), isFalse);
      expect(alarm.title.contains('B98765432'), isFalse);
      expect(alarm.body.contains('B98765432'), isFalse);
      expect(alarm.title.contains('Hộ chiếu'), isFalse);
      expect(alarm.body.contains('Hộ chiếu'), isFalse);
      expect(
        jsonDecode(alarm.payload!),
        {
          'type': 'vault',
          'space': 'personal',
          'targetId': 'vault_passport_1',
          'familyId': '',
          'clanId': '',
          'alertId': '',
        },
      );
    }

    // Tổng số alarm: 1 task + 1 event + 3 vault (không có cho no_exp hay expired).
    expect(active, hasLength(5));
    state.dispose();
  });

  test(
      'xoá hoặc hết hạn/tắt notifyBillsAndVehicles huỷ chuông Két cũ mà giữ nguyên chuông task/event',
      () async {
    final alarms = MockLocalAlarmService();
    final state = FamilyHubState(
      storage: MemoryKeyValueStore(),
      alarmService: alarms,
    );
    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Hùng',
    );

    final now = DateTime.now();
    final taskDay = DateTime(now.year, now.month, now.day + 5);
    state.addTask(HouseholdTask(
      id: 't1',
      title: 'Việc nhà',
      assignee: 'Nguyễn Hùng',
      dueDate: _dmy(taskDay),
      dueTime: '09:00',
      remindBefore: 30,
    ));
    state.addCustomEvent(CustomCalendarEvent(
      id: 'e1',
      title: 'Sự kiện',
      solarDate: SolarDate.fromDateTime(taskDay),
      lunarLabel: '',
      startTime: '10:00',
      remindBefore: 15,
    ));

    final doc = VaultDocument(
      id: 'v_doc_1',
      title: 'CCCD',
      type: 'CCCD',
      encryptedSize: '1 MB',
      updatedAt: _dmy(now),
      expiryDate: _dmy(DateTime(now.year, now.month, now.day + 120)),
    );
    state.addVaultDocument(doc);
    await Future<void>.delayed(Duration.zero);

    final taskId = _expectedTaskId('t1');
    final eventId = _expectedEventId('e1');
    final id90 = _expectedVaultId('v_doc_1', 90);
    final id30 = _expectedVaultId('v_doc_1', 30);
    final id0 = _expectedVaultId('v_doc_1', 0);

    expect(
      (await alarms.getActiveAlarms()).map((a) => a.id),
      containsAll([taskId, eventId, id90, id30, id0]),
    );

    // 1. Sửa hạn thành còn 40 ngày -> huỷ mốc 90 cũ, chỉ còn 30 và 0.
    state.updateVaultDocument(
      doc.copyWith(
        expiryDate: _dmy(DateTime(now.year, now.month, now.day + 40)),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    var activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId, id30, id0]));
    expect(activeIds, isNot(contains(id90)));

    // 2. Đặt lại hạn 120 ngày, rồi tắt notifyBillsAndVehicles -> huỷ toàn bộ chuông Két, giữ task/event.
    state.updateVaultDocument(
      doc.copyWith(
        expiryDate: _dmy(DateTime(now.year, now.month, now.day + 120)),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    state.updateAppSettings(
      state.appSettings.copyWith(notifyBillsAndVehicles: false),
    );
    await Future<void>.delayed(Duration.zero);

    activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId]));
    expect(activeIds, isNot(contains(id90)));
    expect(activeIds, isNot(contains(id30)));
    expect(activeIds, isNot(contains(id0)));

    // 3. Bật lại notifyBillsAndVehicles -> đặt lại chuông Két, vẫn giữ task/event.
    state.updateAppSettings(
      state.appSettings.copyWith(notifyBillsAndVehicles: true),
    );
    await Future<void>.delayed(Duration.zero);
    activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId, id90, id30, id0]));

    // 4. Đổi sang hết hạn trong quá khứ -> huỷ sạch chuông Két.
    state.updateVaultDocument(
      doc.copyWith(
        expiryDate: _dmy(DateTime(now.year, now.month, now.day - 1)),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId]));
    expect(activeIds, isNot(contains(id90)));
    expect(activeIds, isNot(contains(id30)));
    expect(activeIds, isNot(contains(id0)));

    // 5. Đặt lại hạn rồi xoá giấy tờ -> huỷ sạch chuông Két, giữ nguyên task/event.
    state.updateVaultDocument(
      doc.copyWith(
        expiryDate: _dmy(DateTime(now.year, now.month, now.day + 120)),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    await state.removeVaultDocument('v_doc_1');
    await Future<void>.delayed(Duration.zero);
    activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId]));
    expect(activeIds, isNot(contains(id90)));
    expect(activeIds, isNot(contains(id30)));
    expect(activeIds, isNot(contains(id0)));

    // 6. _reconcileAlarms xử lý khoá 'vaultDocs'.
    state.applyRemoteJson({
      'vaultDocs': [
        doc.copyWith(
          expiryDate: _dmy(DateTime(now.year, now.month, now.day + 120)),
        ).toJson(),
      ],
    });
    await Future<void>.delayed(Duration.zero);
    activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId, id90, id30, id0]));

    state.applyRemoteJson({'vaultDocs': const <Map<String, dynamic>>[]});
    await Future<void>.delayed(Duration.zero);
    activeIds = (await alarms.getActiveAlarms()).map((a) => a.id).toSet();
    expect(activeIds, containsAll([taskId, eventId]));
    expect(activeIds, isNot(contains(id90)));
    expect(activeIds, isNot(contains(id30)));
    expect(activeIds, isNot(contains(id0)));

    state.dispose();
  });

  test('bản Dùng thử isExploreMode không đặt chuông Két và đăng xuất huỷ sạch',
      () async {
    final alarms = MockLocalAlarmService();
    final store = MemoryKeyValueStore();
    final state = FamilyHubState(storage: store, alarmService: alarms);

    // 1. Dùng thử không đặt chuông Két.
    await state.enterExploreMode();
    final now = DateTime.now();
    state.addVaultDocument(VaultDocument(
      id: 'demo_vault_1',
      title: 'Hộ chiếu thử',
      type: 'Hộ chiếu',
      encryptedSize: '1 MB',
      updatedAt: _dmy(now),
      expiryDate: _dmy(DateTime(now.year, now.month, now.day + 120)),
    ));
    await Future<void>.delayed(Duration.zero);
    expect(await alarms.getActiveAlarms(), isEmpty);

    // 2. Thoát dùng thử về tài khoản thật, thêm giấy tờ Két -> đặt chuông; đăng xuất (clearAllAccountData) -> huỷ sạch.
    await state.exitExploreMode();
    state.completeOnboardingCreateNew(
      fullName: 'Nguyễn Hùng',
      familyName: 'Nhà Hùng',
    );
    state.addVaultDocument(VaultDocument(
      id: 'real_vault_1',
      title: 'Hộ chiếu thật',
      type: 'Hộ chiếu',
      encryptedSize: '1 MB',
      updatedAt: _dmy(now),
      expiryDate: _dmy(DateTime(now.year, now.month, now.day + 120)),
    ));
    await Future<void>.delayed(Duration.zero);
    expect(
      (await alarms.getActiveAlarms()).map((a) => a.id),
      containsAll([
        _expectedVaultId('real_vault_1', 90),
        _expectedVaultId('real_vault_1', 30),
        _expectedVaultId('real_vault_1', 0),
      ]),
    );

    final cancelCallsBefore = alarms.cancelAllCalls;
    await state.clearAllAccountData();
    await Future<void>.delayed(Duration.zero);

    expect(alarms.cancelAllCalls, cancelCallsBefore + 1);
    expect(await alarms.getActiveAlarms(), isEmpty);
    expect(state.vaultDocs, isEmpty);
    state.dispose();
  });
}
