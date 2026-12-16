import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ghi lại mã nhắc được đặt và huỷ.
class _RecAlarms extends MockLocalAlarmService {
  final List<int> scheduled = [];
  final List<int> cancelled = [];
  bool failAsync = false;

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) {
    scheduled.add(id);
    if (failAsync) return Future<void>.error(StateError('alarm error'));
    return super.scheduleMedicineReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      weekly: weekly,
      payload: payload,
    );
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) {
    scheduled.add(id);
    if (failAsync) return Future<void>.error(StateError('alarm error'));
    return super.scheduleOneShotReminder(
        id: id,
        title: title,
        body: body,
        time: time,
        isEmergency: isEmergency,
        payload: payload);
  }

  @override
  Future<void> cancelReminder(int id) {
    cancelled.add(id);
    if (failAsync) return Future<void>.error(StateError('alarm error'));
    return super.cancelReminder(id);
  }

  void clear() {
    scheduled.clear();
    cancelled.clear();
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

Map<String, dynamic> _dose(int id, {String time = '08:00'}) => {
      'alarmId': id,
      'title': 'Thuốc $id',
      'timeLabel': time,
      'dosage': '1 viên',
      'memberName': 'Bà',
    };

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

Map<String, dynamic> _task(String id) {
  final tomorrow = DateTime.now().add(const Duration(days: 2));
  return {
    'id': id,
    'title': 'Việc $id',
    'assignee': '',
    'dueDate': _dmy(tomorrow),
    'dueTime': '08:00',
    'remindBefore': 30,
  };
}

Map<String, dynamic> _event(String id) {
  final d = DateTime.now().add(const Duration(days: 3));
  return {
    'id': id,
    'title': 'Sự kiện $id',
    'day': d.day,
    'month': d.month,
    'year': d.year,
    'lunarLabel': '',
    'startTime': '09:00',
    'remindBefore': 30,
  };
}

List<dynamic> _list(FamilyHubState s, String key) =>
    List<dynamic>.from(s.toJson()[key] as List);

void main() {
  late _RecAlarms alarms;
  late FamilyHubState s;

  setUp(() {
    alarms = _RecAlarms();
    s = FamilyHubState(alarmService: alarms);
  });

  test('nhận liều thuốc mới từ xa thì đặt nhắc', () async {
    final doses = _list(s, 'medicineDoses');
    s.applyRemoteJson({
      'medicineDoses': [...doses, _dose(4242)],
    });
    await _settle();
    expect(alarms.scheduled, contains(4242));
  });

  test('liều bị xoá từ xa thì huỷ nhắc', () async {
    s.applyRemoteJson({
      'medicineDoses': [..._list(s, 'medicineDoses'), _dose(4242)],
    });
    await _settle();
    alarms.clear();
    s.applyRemoteJson({
      'medicineDoses': [
        for (final d in _list(s, 'medicineDoses'))
          if ((d as Map)['alarmId'] != 4242) d,
      ],
    });
    await _settle();
    expect(alarms.cancelled, contains(4242));
  });

  test('việc/sự kiện mới từ xa có nhắc thì đặt nhắc', () async {
    s.applyRemoteJson({
      'tasks': [..._list(s, 'tasks'), _task('tx')],
      'customEvents': [..._list(s, 'customEvents'), _event('ex')],
    });
    await _settle();
    final taskId = FamilyHubState.taskAlarmId('tx');
    final eventId = FamilyHubState.eventAlarmId('ex');
    expect(alarms.scheduled, contains(taskId));
    expect(alarms.scheduled, contains(eventId));
  });

  test('việc bị xoá từ xa thì huỷ nhắc', () async {
    s.applyRemoteJson({
      'tasks': [..._list(s, 'tasks'), _task('tx')],
      'customEvents': [..._list(s, 'customEvents'), _event('ex')],
    });
    await _settle();
    alarms.clear();
    s.applyRemoteJson({
      'tasks': [
        for (final t in _list(s, 'tasks'))
          if ((t as Map)['id'] != 'tx') t,
      ],
      'customEvents': [
        for (final e in _list(s, 'customEvents'))
          if ((e as Map)['id'] != 'ex') e,
      ],
    });
    await _settle();
    expect(alarms.cancelled, contains(FamilyHubState.taskAlarmId('tx')));
    expect(alarms.cancelled, contains(FamilyHubState.eventAlarmId('ex')));
  });

  test('sửa giờ liều từ xa thì đặt lại nhắc', () async {
    s.applyRemoteJson({
      'medicineDoses': [..._list(s, 'medicineDoses'), _dose(4242)],
    });
    await _settle();
    alarms.clear();
    s.applyRemoteJson({
      'medicineDoses': [
        for (final d in _list(s, 'medicineDoses'))
          if ((d as Map)['alarmId'] == 4242) _dose(4242, time: '20:30') else d,
      ],
    });
    await _settle();
    expect(alarms.scheduled, [4242]);
  });

  test('không đổi gì thì không đặt lại', () async {
    s.applyRemoteJson({
      'medicineDoses': [..._list(s, 'medicineDoses'), _dose(4242)],
      'tasks': [..._list(s, 'tasks'), _task('tx')],
    });
    await _settle();
    alarms.clear();
    s.applyRemoteJson({
      'medicineDoses': _list(s, 'medicineDoses'),
      'tasks': _list(s, 'tasks'),
    });
    await _settle();
    expect(alarms.scheduled, isEmpty);
    expect(alarms.cancelled, isEmpty);
  });

  test('tắt nhắc thuốc trong cài đặt thì nhận liều mới không đặt nhắc',
      () async {
    s.updateAppSettings(s.appSettings.copyWith(notifyMedicine: false));
    alarms.clear();
    s.applyRemoteJson({
      'medicineDoses': [..._list(s, 'medicineDoses'), _dose(4242)],
    });
    await _settle();
    expect(alarms.scheduled, isEmpty);
  });

  test('mã nhắc thuốc: 200 liều liền nhau không trùng, nằm trong khoảng',
      () async {
    for (var i = 0; i < 200; i++) {
      await s.addMedicineDose(
        title: 'T$i',
        timeLabel: '08:00',
        dosage: '1',
        memberName: 'A',
      );
    }
    final ids = [
      for (final d in _list(s, 'medicineDoses')) (d as Map)['alarmId'] as int
    ];
    expect(ids.length, greaterThanOrEqualTo(200));
    expect(ids.toSet().length, ids.length);
    final mine = ids.skip(ids.length - 200);
    expect(mine.every((i) => i >= 1000 && i < 600000000), isTrue);
  });

  test('lỗi bất đồng bộ của alarm khi đặt hoặc huỷ không làm văng lỗi',
      () async {
    await _settle();
    alarms.clear();
    alarms.failAsync = true;
    s.applyRemoteJson({
      'medicineDoses': [..._list(s, 'medicineDoses'), _dose(4242)],
      'tasks': [..._list(s, 'tasks'), _task('tx')],
      'customEvents': [..._list(s, 'customEvents'), _event('ex')],
    });
    await _settle();
    s.applyRemoteJson({
      'medicineDoses': [
        for (final d in _list(s, 'medicineDoses'))
          if ((d as Map)['alarmId'] != 4242) d,
      ],
      'tasks': [
        for (final t in _list(s, 'tasks'))
          if ((t as Map)['id'] != 'tx') t,
      ],
      'customEvents': [
        for (final e in _list(s, 'customEvents'))
          if ((e as Map)['id'] != 'ex') e,
      ],
    });
    await _settle();
    final taskId = FamilyHubState.taskAlarmId('tx');
    final eventId = FamilyHubState.eventAlarmId('ex');
    expect(alarms.scheduled, containsAll([taskId, eventId]));
    expect(alarms.cancelled, containsAll([4242, taskId, eventId]));
  });

  test('danh sách liều từ xa trùng alarmId chỉ đặt nhắc một lần', () async {
    final doses = _list(s, 'medicineDoses');
    s.applyRemoteJson({
      'medicineDoses': [
        ...doses,
        _dose(4242, time: '08:00'),
        _dose(4242, time: '20:00'),
      ],
    });
    await _settle();
    expect(alarms.scheduled.where((id) => id == 4242).length, 1);
  });
}
