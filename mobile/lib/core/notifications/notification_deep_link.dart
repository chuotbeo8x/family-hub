import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/events/presentation/invitation_screens.dart';
import '../../features/inbox/presentation/conversation_screens.dart';
import '../../features/inbox/presentation/inbox_hub_screen.dart';
import '../../features/notebook/presentation/tasks_plans_views.dart';
import '../../features/senior/presentation/incoming_sos_alert_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/vault/presentation/vault_screen.dart';
import '../../features/vehicles/presentation/vehicle_screens.dart';
import '../cloud/cloud_scope.dart';
import '../cloud/sos_alert_service.dart';
import '../state/app_state.dart';
import '../widgets/hub_components.dart';
import '../l10n/app_locale.dart';
import '../utils/date_format.dart';
import '../utils/hub_clock.dart';

/// Dữ liệu điều hướng rút từ thông báo đẩy FCM hoặc thông báo cục bộ.
class NotificationDeepLink {
  const NotificationDeepLink({
    required this.type,
    this.space = 'family',
    this.targetId = '',
    this.familyId = '',
    this.clanId = '',
    this.alertId = '',
    this.extras = const {},
  });

  final String type;
  final String space;
  final String targetId;
  final String familyId;
  final String clanId;
  final String alertId;
  final Map<String, dynamic> extras;

  AppSpace get appSpace => switch (space.trim().toLowerCase()) {
        'personal' => AppSpace.personal,
        'clan' => AppSpace.clan,
        _ => AppSpace.family,
      };

  static String _str(dynamic v) => v is String ? v.trim() : (v?.toString().trim() ?? '');

  factory NotificationDeepLink.fromPayloadMap(Map<String, dynamic> map) {
    final merged = <String, dynamic>{};

    final rawNotification = map['notification'];
    if (rawNotification is Map) {
      for (final entry in rawNotification.entries) {
        final key = entry.key.toString();
        if (entry.value != null) {
          merged[key] = entry.value;
        }
      }
    }

    final rawExtras = map['extras'];
    if (rawExtras is Map) {
      for (final entry in rawExtras.entries) {
        final key = entry.key.toString();
        if (entry.value != null) {
          merged[key] = entry.value;
        }
      }
    }

    final rawData = map['data'];
    if (rawData is Map) {
      for (final entry in rawData.entries) {
        final key = entry.key.toString();
        if (entry.value != null) {
          merged[key] = entry.value;
        }
      }
    }

    for (final entry in map.entries) {
      final key = entry.key.toString();
      if (key == 'data' || key == 'notification' || key == 'extras') continue;
      if (entry.value != null) {
        merged[key] = entry.value;
      }
    }

    final type = _str(merged['type']).toLowerCase();
    final space = _str(merged['space']);
    final targetId = _str(merged['targetId']);
    final familyId = _str(merged['familyId']);
    final clanId = _str(merged['clanId']);
    final alertId = _str(merged['alertId']);

    const coreKeys = {
      'type',
      'space',
      'targetId',
      'familyId',
      'clanId',
      'alertId',
    };
    final extras = <String, dynamic>{
      for (final entry in merged.entries)
        if (!coreKeys.contains(entry.key)) entry.key: entry.value,
    };

    return NotificationDeepLink(
      type: type,
      space: space,
      targetId: targetId,
      familyId: familyId,
      clanId: clanId,
      alertId: alertId,
      extras: Map<String, dynamic>.unmodifiable(extras),
    );
  }

  String encodePayload() => jsonEncode({
        ...extras,
        'type': type,
        'space': space,
        'targetId': targetId,
        'familyId': familyId,
        'clanId': clanId,
        'alertId': alertId,
      });

  static NotificationDeepLink? decodePayload(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final map = <String, dynamic>{
        for (final entry in decoded.entries) entry.key.toString(): entry.value,
      };
      final link = NotificationDeepLink.fromPayloadMap(map);
      if (link.type.isEmpty) return null;
      return link;
    } catch (_) {
      return null;
    }
  }
}

/// Điều hướng đúng màn hình và không gian khi người dùng bấm thông báo.
class NotificationDeepLinkRouter {
  NotificationDeepLinkRouter._();

  static final Set<String> _openingSosIds = <String>{};

  static NavigatorState? _resolveNavigator(BuildContext context) {
    if (context is StatefulElement && context.state is NavigatorState) {
      return context.state as NavigatorState;
    }
    return Navigator.maybeOf(context);
  }

  static Future<void> _pushPage(
    BuildContext context,
    NavigatorState? nav,
    Widget page,
  ) {
    final route = HubPageRoute<void>(builder: (_) => page);
    if (nav != null) {
      return nav.push(route);
    }
    return Navigator.of(context).push(route);
  }

  static AppSpace _resolveAvailableSpace(
    FamilyHubState state,
    AppSpace requested,
  ) {
    if (requested == AppSpace.clan && !state.hasClan) {
      return AppSpace.family;
    }
    return requested;
  }

  static String _str(dynamic v) => v is String ? v.trim() : '';

  static double? _doubleOrNull(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  static int? _intOrNull(dynamic v) {
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static bool _boolFlag(dynamic v) =>
      v == true || (v is String && v.trim().toLowerCase() == 'true');

  static DateTime? _parseDateFromExtras(Map<String, dynamic> extras) {
    for (final key in const [
      'focusDate',
      'solarDate',
      'eventDate',
      'date',
      'atIso',
    ]) {
      final raw = _str(extras[key]);
      if (raw.isEmpty) continue;
      final dmy = parseDdMmYyyy(raw);
      if (dmy != null) return dmy;
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) {
        final local = parsed.isUtc ? parsed.toLocal() : parsed;
        return dateOnly(local);
      }
    }
    return null;
  }

  static String _inferSosSenderName(Map<String, dynamic> extras) {
    final direct = _str(extras['senderName']);
    if (direct.isNotEmpty) return direct;
    var title = _str(extras['title']);
    if (title.isNotEmpty) {
      title = title.replaceFirst(RegExp(r'^KHẨN CẤP:\s*'), ''); // l10n-ignore: reads server title
      title = title.replaceFirst(RegExp(r'\s*vừa bấm SOS$'), ''); // l10n-ignore: reads server title
      title = title.trim();
      if (title.isNotEmpty) return title;
    }
    return appL10n.commonRelative;
  }

  static IncomingSosAlert _fallbackSosAlert(
    NotificationDeepLink link, {
    required String familyId,
    required String alertId,
  }) {
    final extras = link.extras;
    final rawAt = _str(extras['atIso']);
    final createdAt = _str(extras['createdAt']);
    return IncomingSosAlert(
      id: alertId,
      familyId: familyId,
      senderUid: _str(extras['senderUid']),
      senderPersonId: _str(extras['senderPersonId']),
      senderName: _inferSosSenderName(extras),
      atIso: rawAt.isNotEmpty
          ? rawAt
          : (createdAt.isNotEmpty
              ? createdAt
              : hubNow().toIso8601String()),
      lat: _doubleOrNull(extras['lat']),
      lng: _doubleOrNull(extras['lng']),
      accuracyM: _doubleOrNull(extras['accuracyM']),
      locationIsOld: _boolFlag(extras['locationIsOld']),
      batteryPercent: _intOrNull(extras['batteryPercent']),
      homeAddress: _str(extras['homeAddress']),
      calledName: _str(extras['calledName']),
      calledPhone: _str(extras['calledPhone']),
    );
  }

  static bool matchesBoundSpaces(
    FamilyHubState state,
    NotificationDeepLink link,
  ) {
    if (link.type.trim().toLowerCase() == 'sos') return true;
    if (link.familyId.isNotEmpty &&
        state.isCloudBound &&
        (state.cloudFamilyId ?? '').isNotEmpty &&
        link.familyId != state.cloudFamilyId) {
      return false;
    }
    if (link.clanId.isNotEmpty &&
        state.isClanCloudBound &&
        (state.cloudClanId ?? '').isNotEmpty &&
        link.clanId != state.cloudClanId) {
      return false;
    }
    return true;
  }

  static Future<bool> open(
    BuildContext context,
    FamilyHubState state,
    CloudServices? cloud,
    NotificationDeepLink link,
  ) async {
    if (!context.mounted || state.needsOnboarding) return false;
    final type = link.type.trim().toLowerCase();
    if (type.isEmpty) return false;
    if (state.isExploreMode && type != 'vault') return false;
    if (!matchesBoundSpaces(state, link)) return false;

    final nav = _resolveNavigator(context);
    final routeCtx = nav?.overlay?.context ?? context;
    if (!routeCtx.mounted) return false;

    switch (type) {
      case 'sos':
        final familyId = link.familyId.isNotEmpty
            ? link.familyId
            : (state.cloudFamilyId ?? '').trim();
        final alertId =
            link.alertId.isNotEmpty ? link.alertId : link.targetId.trim();
        final dedupKey = '${familyId}_$alertId';
        if (alertId.isNotEmpty && _openingSosIds.contains(dedupKey)) {
          return false;
        }
        if (alertId.isNotEmpty) _openingSosIds.add(dedupKey);
        var handedOffToRoute = false;
        try {
          IncomingSosAlert? alert;
          if (cloud?.sosAlerts != null &&
              familyId.isNotEmpty &&
              alertId.isNotEmpty) {
            try {
              alert = await cloud!.sosAlerts!.fetchAlert(familyId, alertId);
            } catch (_) {
              alert = null;
            }
          }
          if (!routeCtx.mounted) return false;
          alert ??= _fallbackSosAlert(
            link,
            familyId: familyId,
            alertId: alertId,
          );
          final pushFuture = IncomingSosAlertScreen.open(routeCtx, alert: alert);
          handedOffToRoute = true;
          unawaited(
            pushFuture.whenComplete(() {
              if (alertId.isNotEmpty) _openingSosIds.remove(dedupKey);
            }),
          );
          return true;
        } finally {
          if (!handedOffToRoute && alertId.isNotEmpty) {
            _openingSosIds.remove(dedupKey);
          }
        }

      case 'dm':
        final rawTarget = link.targetId.trim();
        final fallbackPeer = _str(link.extras['senderPersonId']);
        if (rawTarget.startsWith('dm:')) {
          unawaited(openConversation(routeCtx, rawTarget));
        } else if (rawTarget.isNotEmpty) {
          unawaited(openConversation(routeCtx, state.directKeyWith(rawTarget)));
        } else if (fallbackPeer.isNotEmpty) {
          unawaited(
            openConversation(routeCtx, state.directKeyWith(fallbackPeer)),
          );
        } else {
          unawaited(_pushPage(routeCtx, nav, const InboxHubScreen(initialTab: 1)));
        }
        return true;

      case 'message':
        final rawTarget = link.targetId.trim();
        var key = rawTarget.isNotEmpty
            ? rawTarget
            : (link.appSpace == AppSpace.clan
                ? MessageChannelType.clanBroadcast.name
                : MessageChannelType.familyChat.name);
        if (!state.hasClan &&
            (key == MessageChannelType.clanBroadcast.name ||
                (rawTarget.isEmpty && link.appSpace == AppSpace.clan))) {
          key = MessageChannelType.familyChat.name;
        }
        unawaited(openConversation(routeCtx, key));
        return true;

      case 'scholarship':
        if (!state.hasClan) return false;
        // Ban khuyến học vừa mở đợt: mở Khuyến học của dòng họ.
        nav?.popUntil((route) => route.isFirst);
        state.openNotebookModule('scholarship', space: AppSpace.clan);
        return true;

      case 'invitation':
        final invId = link.targetId.trim();
        if (invId.isNotEmpty && state.invitationById(invId) != null) {
          unawaited(openInvitation(routeCtx, invId));
        } else {
          unawaited(_pushPage(routeCtx, nav, const InboxHubScreen(initialTab: 2)));
        }
        return true;

      case 'task':
        final targetSpace = _resolveAvailableSpace(state, link.appSpace);
        nav?.popUntil((route) => route.isFirst);
        if (state.isSeniorMode) {
          if (targetSpace != state.activeSpace) {
            state.setSpace(targetSpace);
          }
          unawaited(
            _pushPage(
              routeCtx,
              nav,
              Scaffold(
                appBar: AppBar(
                  title: Text(
                    targetSpace == AppSpace.clan
                        ? routeCtx.l10n.notebookModuleClanTasks
                        : (targetSpace == AppSpace.personal
                            ? routeCtx.l10n.notebookModuleTodo
                            : routeCtx.l10n.notebookModuleChores),
                  ),
                ),
                body: AnimatedBuilder(
                  animation: state,
                  builder: (_, __) => TasksModuleView(state: state),
                ),
              ),
            ),
          );
        } else {
          state.openNotebookModule('tasks', space: targetSpace);
        }
        return true;

      case 'today':
        // Thông báo gộp việc cần nhớ trong ngày: mở màn Hôm nay.
        nav?.popUntil((route) => route.isFirst);
        state.setTabIndex(0);
        return true;

      case 'anniversary':
        final targetSpace = _resolveAvailableSpace(state, link.appSpace);
        final focusDate = _parseDateFromExtras(link.extras) ?? hubNow();
        nav?.popUntil((route) => route.isFirst);
        state.openCalendarWithIntent(
          focusDate: focusDate,
          spaceFilter: targetSpace,
        );
        if (state.isSeniorMode) {
          unawaited(
            _pushPage(
              routeCtx,
              nav,
              Scaffold(
                appBar: AppBar(title: Text(appL10n.calendarLunarSolarTitle)),
                body: const CalendarScreen(),
              ),
            ),
          );
        }
        return true;

      case 'vehicle':
        final vehicleId = link.targetId.trim();
        final vehicle =
            vehicleId.isNotEmpty ? state.vehicleById(vehicleId) : null;
        final targetSpace = _resolveAvailableSpace(
          state,
          vehicle?.spaceOwner ?? link.appSpace,
        );
        nav?.popUntil((route) => route.isFirst);
        if (vehicle != null) {
          if (targetSpace != state.activeSpace) {
            state.setSpace(targetSpace);
          }
          if (!state.isSeniorMode) {
            state.setTabIndex(2);
          }
          unawaited(openVehicle(routeCtx, vehicle.id));
        } else if (state.isSeniorMode) {
          if (targetSpace != state.activeSpace) {
            state.setSpace(targetSpace);
          }
          unawaited(
            _pushPage(
              routeCtx,
              nav,
              Scaffold(
                appBar: AppBar(title: Text(appL10n.notebookModuleVehicles)),
                body: AnimatedBuilder(
                  animation: state,
                  builder: (_, __) => const VehiclesView(),
                ),
              ),
            ),
          );
        } else {
          state.openNotebookModule('vehicles', space: targetSpace);
        }
        return true;

      case 'vault':
        final targetSpace = link.space.trim().isEmpty
            ? AppSpace.personal
            : _resolveAvailableSpace(state, link.appSpace);
        nav?.popUntil((route) => route.isFirst);
        if (state.isSeniorMode) {
          if (state.activeSpace != targetSpace) {
            state.setSpace(targetSpace);
          }
          unawaited(
            _pushPage(
              routeCtx,
              nav,
              Scaffold(
                appBar: AppBar(title: Text(appL10n.vaultSafeTitle)),
                body: const VaultScreen(),
              ),
            ),
          );
        } else {
          state.openNotebookModule('vault', space: targetSpace);
        }
        return true;

      case 'member':
        final targetSpace = _resolveAvailableSpace(state, link.appSpace);
        unawaited(
          _pushPage(
            routeCtx,
            nav,
            SettingsScreen(
              initialTab: 2,
              initialSpace: targetSpace,
            ),
          ),
        );
        return true;

      case 'medicine':
        final targetSpace = _resolveAvailableSpace(state, link.appSpace);
        nav?.popUntil((route) => route.isFirst);
        if (state.isSeniorMode) {
          if (targetSpace != state.activeSpace) {
            state.setSpace(targetSpace);
          }
        } else {
          state.openNotebookModule('health', space: targetSpace);
        }
        return true;

      case 'event':
        final targetSpace = _resolveAvailableSpace(state, link.appSpace);
        final focusDate = _parseDateFromExtras(link.extras) ?? hubNow();
        nav?.popUntil((route) => route.isFirst);
        state.openCalendarWithIntent(
          focusDate: focusDate,
          spaceFilter: targetSpace,
        );
        if (state.isSeniorMode) {
          unawaited(
            _pushPage(
              routeCtx,
              nav,
              Scaffold(
                appBar: AppBar(title: Text(appL10n.calendarLunarSolarTitle)),
                body: const CalendarScreen(),
              ),
            ),
          );
        }
        return true;

      case 'inbox':
        unawaited(_pushPage(routeCtx, nav, const InboxHubScreen(initialTab: 0)));
        return true;

      default:
        return false;
    }
  }
}
