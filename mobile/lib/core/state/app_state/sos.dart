part of '../app_state.dart';

/// SOS: người được gọi, nhật ký bấm SOS, tin nhắn gửi người thân; danh bạ gọi nhanh.
extension FamilyHubSos on FamilyHubState {
  List<SosLogEntry> get sosLog => List.unmodifiable(_sosLog);

  List<SosContact> get sosContacts {
    final seen = <String>{};
    final configured = [
      for (final c in _userProfile.sosContacts)
        if (FamilyHubState.sosDialable(c.phone).isNotEmpty && seen.add(FamilyHubState.sosDialable(c.phone)))
          SosContact(name: c.name, phone: FamilyHubState.sosDialable(c.phone)),
    ];
    if (configured.isNotEmpty) return configured.take(3).toList();
    final emergencyDial =
        FamilyHubState.sosDialable(_userProfile.emergencyContactPhone);
    if (emergencyDial.isNotEmpty) {
      return [
        SosContact(
          name: _userProfile.emergencyContactName,
          phone: emergencyDial,
        ),
      ];
    }
    final quick = _seniorContacts
        .where((c) => FamilyHubState.sosDialable(c.phone).isNotEmpty);
    return quick.isEmpty
        ? const []
        : [
            SosContact(
              name: quick.first.name,
              phone: FamilyHubState.sosDialable(quick.first.phone),
            ),
          ];
  }

  /// Whom the countdown calls: the first family contact (default) or 115.
  /// Falls back to 115 when nobody is set up.
  ({String name, String phone}) get sosFirstCall {
    final list = sosContacts;
    if (_userProfile.sosCallFirst == '115' || list.isEmpty) {
      return (name: appL10n.sosEmergency115, phone: '115');
    }
    return (name: list.first.name, phone: list.first.phone);
  }

  /// Người gợi ý gọi tiếp khi báo SOS đã 3 phút mà chưa ai nhận: người kế
  /// sau người được gọi đầu tiên trong danh sách; hết người, danh sách trống
  /// hoặc đã chọn gọi 115 trước thì là 115.
  ({String name, String phone}) get sosNextCall {
    final list = sosContacts;
    if (_userProfile.sosCallFirst == '115' || list.length < 2) {
      return (name: appL10n.sosEmergency115, phone: '115');
    }
    return (name: list[1].name, phone: list[1].phone);
  }

  /// Name family will recognise in the SOS text.
  String get sosSenderName {
    final nick = _userProfile.nickname.trim();
    return nick.isNotEmpty ? nick : _userProfile.fullName.trim();
  }

  /// SOS text: who, when, where (with accuracy), home address, battery.
  /// Short and in this order so the most useful facts survive truncation.
  String buildSosMessage({
    required DateTime at,
    double? lat,
    double? lng,
    double? accuracyM,
    int? batteryPercent,
    bool isTest = false,
    bool locationIsOld = false,
  }) {
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    final t = appL10n;
    final b = StringBuffer();
    if (isTest) b.write('${t.sosSmsTestTag} ');
    b.write(t.sosSmsHeader(sosSenderName.toUpperCase(), '$hh:$mm'));
    if (lat != null && lng != null) {
      b.write(' ${t.sosSmsLocation('https://maps.google.com/?q='
          '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}')}');
      if (locationIsOld) {
        b.write(' ${t.sosSmsLocationOld}');
      } else if (accuracyM != null) {
        b.write(' ${t.sosSmsAccuracy(accuracyM.round())}');
      }
      b.write('.');
    } else {
      b.write(' ${t.sosSmsNoLocation}');
    }
    final home = _userProfile.homeAddress.trim();
    if (home.isNotEmpty) b.write(' ${t.sosSmsHome(home)}');
    if (batteryPercent != null) b.write(' ${t.sosSmsBattery(batteryPercent)}');
    b.write(' ${t.sosSmsCallBack}');
    return b.toString();
  }

  void recordSos(String summary, {bool isTest = false, DateTime? at}) {
    _sosLog.insert(
      0,
      SosLogEntry(
        atIso: (at ?? hubNow()).toIso8601String(),
        summary: summary,
        isTest: isTest,
      ),
    );
    if (_sosLog.length > 20) _sosLog.removeRange(20, _sosLog.length);
    _commit();
  }

  void addSeniorContact(SeniorContact c) {
    if (!canEditHealth(AppSpace.family)) return;
    final next = c.id.trim().isEmpty
        ? SeniorContact.fromJson({
            ...c.toJson(),
            'id': _newUniqueId('sc', _seniorContacts.map((x) => x.id)),
          })
        : c;
    _seniorContacts.add(next);
    _commit();
  }

  void updateSeniorContact(SeniorContact updated) {
    if (!canEditHealth(AppSpace.family)) return;
    final idx = _seniorContacts.indexWhere((c) => c.id == updated.id);
    if (idx != -1) {
      _seniorContacts[idx] = updated;
      _commit();
    }
  }

  void removeSeniorContact(String id) {
    if (!canEditHealth(AppSpace.family)) return;
    _seniorContacts.removeWhere((c) => c.id == id);
    _commit();
  }
}
