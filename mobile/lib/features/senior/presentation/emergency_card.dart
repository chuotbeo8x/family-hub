import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/widgets/hub_components.dart';
import 'sos_screen.dart';

// Emergency card: what a passer-by or the 115 crew needs to know about the
// phone's owner. Shown on the SOS screen and from settings. The owner picks
// which private lines appear.

/// Lines of the card, in reading order. Empty values are left out.
List<({String label, String value})> emergencyCardLines(FamilyHubState state,
    {bool includeAddress = true, AppLocalizations? l10n}) {
  final p = state.userProfile;
  final cfg = state.appSettings;
  final out = <({String label, String value})>[];
  final t = l10n ?? appL10n;
  void add(String label, String value) {
    if (value.trim().isNotEmpty) out.add((label: label, value: value.trim()));
  }

  add(t.commonFullName, p.fullName);
  if (p.birthDate.trim().isNotEmpty) add(t.commonBirthDate, p.birthDate);
  if (cfg.cardShowMedical) {
    add(t.commonBloodType, p.bloodType);
    add(t.emergencyCardMedical, p.medicalNotes);
  }
  if (cfg.cardShowMedicines) {
    final today = dateOnly(hubNow());
    final seenGroups = <String>{};
    final meds = [
      for (final m
          in state.medicinesForPerson(state.actorPersonIdFor(AppSpace.family)))
        if (m.spaceOwner != AppSpace.clan &&
            !(parseDdMmYyyy(m.endDate)?.isBefore(today) ?? false) &&
            seenGroups.add(m.groupKey))
          m,
    ];
    if (meds.isNotEmpty) {
      add(t.emergencyCardMedicines,
          meds.map((m) => m.dosage.isEmpty ? m.title : '${m.title}: ${m.dosage}').join('; '));
    }
  }
  final contacts = state.sosContacts;
  if (contacts.isNotEmpty) {
    for (final c in contacts) {
      add(t.emergencyCardNotify, '${c.name} · ${c.phone}');
    }
  } else if (p.emergencyContactName.trim().isNotEmpty) {
    add(t.emergencyCardNotify, '${p.emergencyContactName} · ${p.emergencyContactPhone}');
  }
  if (includeAddress && cfg.cardShowAddress) add(t.commonHomeAddress, p.homeAddress);
  return out;
}

class EmergencyCard extends StatelessWidget {
  final bool large;

  /// Off on the SOS screen, which already shows the address in big type.
  final bool includeAddress;
  const EmergencyCard({super.key, this.large = false, this.includeAddress = true});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final lines = emergencyCardLines(state, includeAddress: includeAddress, l10n: context.l10n);
    const red = Color(0xFFB91C1C);
    final labelSize = large ? 15.0 : 13.0;
    final valueSize = large ? 22.0 : 17.0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(HubSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: HubRadius.lgAll,
        border: Border.all(color: const Color(0xFFFECACA), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.medical_information_rounded, color: red),
              const SizedBox(width: HubSpacing.xs),
              Text(context.l10n.emergencyCardHeader,
                  style: TextStyle(
                      fontSize: labelSize + 2,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: red)),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          if (lines.length <= 1)
            Text(context.l10n.emergencyCardEmpty,
                style: TextStyle(fontSize: labelSize, color: AppTheme.inkBody))
          else
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.label,
                        style: TextStyle(
                            fontSize: labelSize, color: const Color(0xFF7F1D1D))),
                    Text(l.value,
                        style: TextStyle(
                            fontSize: valueSize,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: AppTheme.inkPrimary)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

Future<void> openEmergencyCard(BuildContext context) => Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (ctx) => Scaffold(
          backgroundColor: const Color(0xFFFFF5F5),
          appBar: AppBar(
            backgroundColor: const Color(0xFFFFF5F5),
            title: Text(ctx.l10n.emergencyCardTitle),
          ),
          body: ListView(
            padding: ctx.hubUsesSplitView
                ? hubPagePadding(
                    ctx,
                    maxWidth: 600,
                    top: HubSpacing.md,
                    bottom: HubSpacing.md,
                  )
                : const EdgeInsets.all(HubSpacing.md),
            children: [
              if (!PlatformCapabilities.canCallPhoneDirect) ...[
                Container(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  margin: const EdgeInsets.only(bottom: HubSpacing.md),
                  decoration: BoxDecoration(
                    color: const Color(0xFFB91C1C),
                    borderRadius: HubRadius.lgAll,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.phone_in_talk_rounded,
                          color: Colors.white, size: 24),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Text(
                          PlatformCapabilities.sosWebCallPrompt,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: HubFontSize.body,
                            fontWeight: FontWeight.w700,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const EmergencyCard(large: true),
            ],
          ),
        ),
      ),
    );

/// Red SOS pill for the top bar in normal mode. Hold about one second to
/// open the SOS countdown (or Emergency Card on Web); a quick tap only says how to use it.
class SosHeaderButton extends StatefulWidget {
  const SosHeaderButton({super.key});

  @override
  State<SosHeaderButton> createState() => _SosHeaderButtonState();
}

class _SosHeaderButtonState extends State<SosHeaderButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _hold.reset();
        HubHaptics.medium();
        if (!PlatformCapabilities.canCallPhoneDirect) {
          openEmergencyCard(context);
        } else {
          SosScreen.open(context);
        }
      }
    });

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _release() {
    if (_hold.isAnimating && _hold.value < 1) {
      final quick = _hold.value < 0.25;
      _hold.reverse();
      if (quick) {
        showHubSnackBar(context, context.l10n.sosHoldHint,
            icon: Icons.sos_rounded, accentColor: const Color(0xFFFCA5A5));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.l10n.sosButtonSemantics,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTapDown: (_) => _hold.forward(),
          onTapUp: (_) => _release(),
          onTapCancel: _release,
          child: AnimatedBuilder(
            animation: _hold,
            builder: (ctx, _) => SizedBox(
              width: 52,
              height: 40,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 52,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: HubRadius.pillAll,
                  ),
                  alignment: Alignment.center,
                  child: const Text('SOS',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          letterSpacing: 0.5)),
                ),
                if (_hold.value > 0)
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(1),
                      child: ClipRRect(
                        borderRadius: HubRadius.pillAll,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: _hold.value,
                            child: Container(color: Colors.white.withValues(alpha: 0.35)),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
