part of '../app_state.dart';

/// Yêu cầu mở thẳng một mục ở tab khác.
extension FamilyHubDeepLinks on FamilyHubState {
  CalendarNavIntent? get pendingCalendarIntent => _pendingCalendarIntent;

  CalendarNavIntent? consumeCalendarNavIntent() {
    final intent = _pendingCalendarIntent;
    _pendingCalendarIntent = null;
    return intent;
  }

  /// Module id ('health', 'finance', 'tasks'…) the Sổ tay tab should open.
  String? get pendingNotebookModule => _pendingNotebookModule;

  String? consumeNotebookModule() {
    final id = _pendingNotebookModule;
    _pendingNotebookModule = null;
    return id;
  }
}
