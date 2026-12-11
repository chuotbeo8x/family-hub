// DEC-012: ready-made checklists that become a plan in one tap.

import '../l10n/app_locale.dart';
import 'settings_models.dart';

class PlanTemplate {
  final String id;
  final String title;
  final int days;
  final List<String> steps;

  /// Spaces the template is offered in.
  final Set<AppSpace> spaces;

  /// Per step: days before the event (end date). Empty: spread evenly.
  final List<int> daysBefore;
  const PlanTemplate(this.id, this.title, this.days, this.steps,
      {this.spaces = const {AppSpace.family}, this.daysBefore = const []});
}

/// Templates offered in [space].
List<PlanTemplate> planTemplatesFor(AppSpace space, [AppLocalizations? l10n]) =>
    [for (final t in planTemplatesIn(l10n)) if (t.spaces.contains(space)) t];

/// Built-in templates in the app language ([l10n] when given).
List<PlanTemplate> planTemplatesIn([AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return [
    PlanTemplate('gio', t.planTplGioTitle, 7, [
      t.planTplGioStep1,
      t.planTplGioStep2,
      t.planTplGioStep3,
      t.planTplGioStep4,
      t.planTplGioStep5,
      t.planTplGioStep6,
      t.planTplGioStep7,
      t.planTplGioStep8,
      t.planTplGioStep9,
      t.planTplGioStep10,
    ], daysBefore: [7, 5, 2, 2, 1, 1, 0, 0, 0, 0]),
    PlanTemplate('tet', t.planTplTetTitle, 21, [
      t.planTplTetStep1,
      t.planTplTetStep2,
      t.planTplTetStep3,
      t.planTplTetStep4,
      t.planTplTetStep5,
      t.planTplTetStep6,
      t.planTplTetStep7,
      t.planTplTetStep8,
      t.planTplTetStep9,
      t.planTplTetStep10,
    ]),
    PlanTemplate('dulich', t.planTplDulichTitle, 10, spaces: {AppSpace.family}, [
      t.planTplDulichStep1,
      t.planTplDulichStep2,
      t.planTplDulichStep3,
      t.planTplDulichStep4,
      t.planTplDulichStep5,
      t.planTplDulichStep6,
      t.planTplDulichStep7,
      t.planTplDulichStep8,
    ]),
    PlanTemplate('khambenh', t.planTplKhambenhTitle, 3, [
      t.planTplKhambenhStep1,
      t.planTplKhambenhStep2,
      t.planTplKhambenhStep3,
      t.planTplKhambenhStep4,
      t.planTplKhambenhStep5,
      t.planTplKhambenhStep6,
      t.planTplKhambenhStep7,
      t.planTplKhambenhStep8,
    ]),
    PlanTemplate('dulich1', t.planTplDulich1Title, 7, spaces: {AppSpace.personal}, [
      t.planTplDulich1Step1,
      t.planTplDulich1Step2,
      t.planTplDulich1Step3,
      t.planTplDulich1Step4,
      t.planTplDulich1Step5,
      t.planTplDulich1Step6,
    ]),
    PlanTemplate('kham1', t.planTplKham1Title, 3, spaces: {AppSpace.personal}, [
      t.planTplKham1Step1,
      t.planTplKham1Step2,
      t.planTplKham1Step3,
      t.planTplKham1Step4,
      t.planTplKham1Step5,
      t.planTplKham1Step6,
    ]),
    PlanTemplate('gioto', t.planTplGiotoTitle, 30, spaces: {AppSpace.clan}, [
      t.planTplGiotoStep1,
      t.planTplGiotoStep2,
      t.planTplGiotoStep3,
      t.planTplGiotoStep4,
      t.planTplGiotoStep5,
      t.planTplGiotoStep6,
      t.planTplGiotoStep7,
      t.planTplGiotoStep8,
      t.planTplGiotoStep9,
      t.planTplGiotoStep10,
    ]),
    PlanTemplate('tamo', t.planTplTamoTitle, 14, spaces: {AppSpace.clan}, [
      t.planTplTamoStep1,
      t.planTplTamoStep2,
      t.planTplTamoStep3,
      t.planTplTamoStep4,
      t.planTplTamoStep5,
      t.planTplTamoStep6,
    ]),
    PlanTemplate('tusua', t.planTplTusuaTitle, 60, spaces: {AppSpace.clan}, [
      t.planTplTusuaStep1,
      t.planTplTusuaStep2,
      t.planTplTusuaStep3,
      t.planTplTusuaStep4,
      t.planTplTusuaStep5,
      t.planTplTusuaStep6,
      t.planTplTusuaStep7,
      t.planTplTusuaStep8,
    ]),
    PlanTemplate('khuyenhoc', t.planTplKhuyenhocTitle, 30, spaces: {AppSpace.clan}, [
      t.planTplKhuyenhocStep1,
      t.planTplKhuyenhocStep2,
      t.planTplKhuyenhocStep3,
      t.planTplKhuyenhocStep4,
      t.planTplKhuyenhocStep5,
      t.planTplKhuyenhocStep6,
    ]),
  ];
}

/// Built-in templates in the app language.
List<PlanTemplate> get planTemplates => planTemplatesIn();
