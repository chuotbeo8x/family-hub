import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/theme/app_theme.dart';

/// One colour per spouse of the same person, so a man with two wives shows
/// "Vợ cả" and "Vợ hai" (and the children of each) in different colours,
/// the same on the tree and in the person's details.
({Color tint, Color onTint}) spouseColors(BuildContext context, int index) =>
    switch (index % 4) {
      0 => (tint: AppTheme.tintRose(context), onTint: AppTheme.onTintRose(context)),
      1 => (tint: AppTheme.tintIndigo(context), onTint: AppTheme.onTintIndigo(context)),
      2 => (tint: AppTheme.tintSky(context), onTint: AppTheme.onTintSky(context)),
      _ => (tint: AppTheme.tintAmber(context), onTint: AppTheme.onTintAmber(context)),
    };

/// "Vợ cả", "Vợ hai"… for the [index]-th spouse when there are [count];
/// plain "Vợ" / "Chồng" when there is only one.
String spouseOrdinal(int index, int count, {required bool female, AppLocalizations? l10n}) {
  final t = l10n ?? appL10n;
  if (!female) return count < 2 ? t.spouseHusband : t.spouseHusbandNth(index + 1);
  if (count < 2) return t.spouseWife;
  final names = [t.spouseWifeFirst, t.spouseWifeSecond, t.spouseWifeThird, t.spouseWifeFourth];
  return index < names.length ? names[index] : t.spouseWifeNth(index + 1);
}
