import 'package:flutter/material.dart';
import '../../../core/utils/prayer_fill.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/media/media_refs.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

/// Filter value for every category; not shown, so it stays as it is.
const _kAllCategories = 'Tất cả'; // l10n-ignore: filter value

/// Module "Nếp Nhà" — Kho bài viết văn cúng, gia phong, kinh nghiệm & ký ức lưu truyền.
class HeritageModuleView extends StatefulWidget {
  final FamilyHubState state;
  final String? initialCategory;
  final bool showAllSpaces;
  final bool embedded;

  const HeritageModuleView({
    super.key,
    required this.state,
    this.initialCategory,
    this.showAllSpaces = false,
    this.embedded = false,
  });

  static void openArticleReader(
    BuildContext context,
    FamilyHubState state,
    HeritageArticle article, {
    double initialFontSize = 16.5,
  }) {
    HubHaptics.selection();
    openHubItemDetail<void>(
      context,
      (_) => HeritageArticleReaderPage(
        state: state,
        articleId: article.id,
        initialFontSize: initialFontSize,
      ),
      maxWidth: 820,
    );
  }

  static void openArticleEditor(
    BuildContext context,
    FamilyHubState state, {
    HeritageArticle? existing,
  }) {
    final writableSpaces = [
      for (final s in const [AppSpace.clan, AppSpace.family, AppSpace.personal])
        if (state.canEditHeritage(s)) s,
    ];
    if (existing != null && !state.canEditHeritage(existing.spaceOwner)) {
      return;
    }
    if (existing == null && writableSpaces.isEmpty) {
      return;
    }
    final articleId = existing?.id ??
        state.newUniqueId(
          'her',
          state.heritageArticles.map((a) => a.id),
        );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    AppSpace spaceOwner = existing?.spaceOwner ??
        (state.canEditHeritage(state.activeSpace)
            ? state.activeSpace
            : writableSpaces.first);
    List<String> authorIds = HubMemberPicker.resolveInitialIds(
      state,
      spaceOwner,
      existingIds:
          existing?.authorId != null ? [existing!.authorId!] : const [],
      legacyName: existing?.author ?? state.actingDisplayName,
      includeDeceased: true,
    );
    String authorText = existing != null
        ? state.resolveMemberName(existing.authorId, existing.author)
        : state.actingDisplayName;
    final summaryCtrl = TextEditingController(text: existing?.summary ?? '');
    final contentCtrl = TextEditingController(text: existing?.content ?? '');
    String category = existing?.category ?? 'Văn cúng'; // l10n-ignore: saved value
    // Photos in order (an old book's pages, several pictures).
    final photos = <String>[...?existing?.photos];
    // Which occasions this văn khấn is read at (assigned here, never guessed).
    final occasions = <String>[...?existing?.occasions];

    List<Widget> metaFields(BuildContext pageCtx, StateSetter setFormState) => [
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<String>(
              label: pageCtx.l10n.heritageCategory,
              value: category,
              options: [
                for (final c in kHeritageCategories)
                  HubSelectOption(value: c, label: heritageCategoryLabel(c, pageCtx.l10n)),
              ],
              onChanged: (v) => setFormState(() => category = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<AppSpace>(
              label: pageCtx.l10n.vaultStorageSpace,
              value: spaceOwner,
              options: [
                for (final s in writableSpaces)
                  switch (s) {
                    AppSpace.clan => HubSelectOption(
                        value: AppSpace.clan,
                        label: pageCtx.l10n.commonClan,
                        icon: Icons.account_tree_rounded,
                        color: AppTheme.primaryAmber,
                      ),
                    AppSpace.family => HubSelectOption(
                        value: AppSpace.family,
                        label: pageCtx.l10n.commonFamily,
                        icon: Icons.home_rounded,
                        color: AppTheme.primaryEmerald,
                      ),
                    AppSpace.personal => HubSelectOption(
                        value: AppSpace.personal,
                        label: pageCtx.l10n.commonPersonal,
                        icon: Icons.person_rounded,
                        color: AppTheme.accentIndigo,
                      ),
                  },
              ],
              onChanged: (v) => setFormState(() => spaceOwner = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: spaceOwner,
              label: pageCtx.l10n.heritageAuthor,
              includeDeceased: true,
              allowClear: true,
              selectedIds: authorIds,
              fallbackSelectedText: authorText,
              onSelected: (picked) {
                setFormState(() {
                  authorIds = picked.map((c) => c.id).toList();
                  authorText = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: summaryCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.heritageSummary,
                alignLabelWithHint: true,
              ),
            ),
    ];
    List<Widget> occasionsBlock(BuildContext pageCtx, StateSetter setFormState) => [
        if (category == 'Văn cúng') ...[ // l10n-ignore: saved value
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: pageCtx.l10n.heritageOccasions,
            children: [
              Text(
                pageCtx.l10n.heritageOccasionsHint,
                style: HubText.caption(pageCtx),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubMultiChips<String>(
                label: '',
                values: {...occasions.where(prayerOccasionLabels.containsKey)},
                options: [
                  for (final e in prayerOccasionLabels.entries) HubSelectOption(value: e.key, label: e.value),
                ],
                onChanged: (v) => setFormState(() {
                  occasions.removeWhere(prayerOccasionLabels.containsKey);
                  occasions.addAll(v);
                }),
              ),
              for (final o in occasions.where((o) => o.contains(':')))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_note_outlined),
                  title: Text(state.occasionLabel(o)),
                  subtitle: Text(pageCtx.l10n.heritageThisOccasionOnly),
                  trailing: IconButton(
                    tooltip: pageCtx.l10n.commonRemove,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setFormState(() => occasions.remove(o)),
                  ),
                ),
              const SizedBox(height: HubSpacing.xs),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: Text(pageCtx.l10n.heritageAssignOccasion),
                onPressed: () async {
                  final pick = await showHubSelectSheet<String>(
                    context: pageCtx,
                    title: pageCtx.l10n.heritagePickOccasion,
                    selectedValue: null,
                    searchable: true,
                    options: [
                      for (final m in state.genealogy.members)
                        if (!m.isAlive && m.deathLunarDay != null)
                          HubSelectOption(
                            value: 'anniv:${m.id}',
                            label: pageCtx.l10n.commonAnniversaryShort(m.name),
                            subtitle: m.deathAnniversaryLunar,
                            group: pageCtx.l10n.heritageAnniversaryGroup,
                            icon: Icons.local_florist_outlined,
                          ),
                      for (final e in state.customEvents)
                        HubSelectOption(
                          value: 'event:${e.id}',
                          label: e.title,
                          subtitle: e.lunarLabel,
                          group: pageCtx.l10n.heritageEventGroup,
                          icon: Icons.event_outlined,
                        ),
                    ],
                  );
                  final v = pick?.value;
                  if (v != null && !occasions.contains(v)) {
                    setFormState(() => occasions.add(v));
                  }
                },
              ),
            ],
          ),
        ],
    ];
    List<Widget> placeholderChips(BuildContext pageCtx) => [
            Text(pageCtx.l10n.heritageInsertPlaceholder,
                style: HubText.caption(pageCtx)),
            const SizedBox(height: HubSpacing.xxs),
            Wrap(
              spacing: HubSpacing.xs,
              runSpacing: HubSpacing.xs,
              children: [
                for (final ph in prayerPlaceholders)
                  ActionChip(
                    label: Text(ph),
                    onPressed: () {
                      final sel = contentCtrl.selection;
                      final text = contentCtrl.text;
                      final at = sel.isValid ? sel.start : text.length;
                      final insert = '{$ph}';
                      contentCtrl.value = TextEditingValue(
                        text: text.replaceRange(
                            at, sel.isValid ? sel.end : at, insert),
                        selection: TextSelection.collapsed(
                            offset: at + insert.length),
                      );
                    },
                  ),
              ],
            ),
    ];
    Widget photosSection(BuildContext pageCtx, StateSetter setFormState) =>
        HubFormSection(
          title: pageCtx.l10n.heritagePhotosOptional,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: hubButtonLabel(pageCtx.l10n.commonAddPhoto),
                    onPressed: photos.length >= _kMaxPhotos
                        ? null
                        : () async {
                            final spaceScope =
                                spaceOwner == AppSpace.clan ? 'clan' : 'family';
                            final spaceId = spaceOwner == AppSpace.clan
                                ? state.cloudClanId
                                : (spaceOwner == AppSpace.family
                                    ? state.cloudFamilyId
                                    : null);
                            final added =
                                await MediaPickHelper.pickAndStageMultiImages(
                              pageCtx,
                              state: state,
                              spaceScope: spaceScope,
                              spaceId: spaceId,
                              category: 'heritage',
                              recordId: articleId,
                              fieldName: 'imagePaths',
                              maxCount: _kMaxPhotos - photos.length,
                            );
                            if (added.isNotEmpty) {
                              setFormState(() => photos.addAll(added));
                            }
                          },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: hubButtonLabel(pageCtx.l10n.vaultTakePhoto),
                    onPressed: photos.length >= _kMaxPhotos
                        ? null
                        : () async {
                            final spaceScope =
                                spaceOwner == AppSpace.clan ? 'clan' : 'family';
                            final spaceId = spaceOwner == AppSpace.clan
                                ? state.cloudClanId
                                : (spaceOwner == AppSpace.family
                                    ? state.cloudFamilyId
                                    : null);
                            final ref = await MediaPickHelper.pickAndStageImage(
                              pageCtx,
                              state: state,
                              source: ImageSource.camera,
                              spaceScope: spaceScope,
                              spaceId: spaceId,
                              category: 'heritage',
                              recordId: articleId,
                              fieldName: 'imagePaths',
                            );
                            if (ref != null) {
                              setFormState(() => photos.add(ref));
                            }
                          },
                  ),
                ),
              ],
            ),
            if (photos.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.xs),
              Text(
                pageCtx.l10n.heritagePhotoCount(photos.length, _kMaxPhotos),
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
              ),
              const SizedBox(height: HubSpacing.xs),
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: HubSpacing.xs),
                  itemBuilder: (_, i) => SizedBox(
                    width: 110,
                    child: Column(
                      children: [
                        Expanded(
                          child: HubRemoteImage(
                            pathOrRef: photos[i],
                            width: 110,
                            fit: BoxFit.cover,
                            borderRadius: HubRadius.smAll,
                            fallback: Container(
                              width: 110,
                              color: AppTheme.divider(context),
                              child: const Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton(
                              tooltip: pageCtx.l10n.heritageMoveEarlier,
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(Icons.chevron_left_rounded, size: 20),
                              onPressed: i == 0
                                  ? null
                                  : () => setFormState(
                                      () => photos.insert(i - 1, photos.removeAt(i))),
                            ),
                            IconButton(
                              tooltip: pageCtx.l10n.commonRemovePhoto,
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              color: AppTheme.loveRoseDark,
                              icon: const Icon(Icons.close_rounded, size: 20),
                              onPressed: () => setFormState(() => photos.removeAt(i)),
                            ),
                            IconButton(
                              tooltip: pageCtx.l10n.heritageMoveLater,
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(Icons.chevron_right_rounded, size: 20),
                              onPressed: i == photos.length - 1
                                  ? null
                                  : () => setFormState(
                                      () => photos.insert(i + 1, photos.removeAt(i))),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.heritageNewArticle : context.l10n.heritageEditArticle,
      saveLabel: context.l10n.heritageSaveArticle,
      accentColor: AppTheme.primaryAmberDark,
      deleteLabel: context.l10n.heritageDeleteArticle,
      onDelete:
          (existing == null || !state.canDeleteHeritage(existing.spaceOwner))
              ? null
              : () => state.removeHeritageArticle(existing.id),
      onSave: (pageCtx, setFormState) async {
        if (!state.canEditHeritage(spaceOwner)) return false;
        if (titleCtrl.text.trim().isEmpty || contentCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.heritageNeedTitleBody);
          return false;
        }
        final now = hubNow();
        final dateStr =
            formatDdMmYyyy(now);
        final autoSummary = summaryCtrl.text.trim().isNotEmpty
            ? summaryCtrl.text.trim()
            : contentCtrl.text
                .trim()
                .replaceAll('\n', ' ')
                .substring(0, contentCtrl.text.trim().length.clamp(0, 110));
        final chosenAuthorId = authorIds.isNotEmpty ? authorIds.first : null;
        final resolvedAuthor = chosenAuthorId != null
            ? state.resolveMemberName(chosenAuthorId, authorText)
            : authorText.trim();

        final resolvedPhotos = await _syncPhotosToTargetSpace(
          context: pageCtx,
          state: state,
          articleId: articleId,
          targetSpace: spaceOwner,
          photos: photos,
        );
        final keep = category == 'Văn cúng' ? occasions : const <String>[]; // l10n-ignore: saved value
        if (existing == null) {
          state.addHeritageArticle(HeritageArticle(
            id: articleId,
            occasions: keep,
            title: titleCtrl.text.trim(),
            category: category,
            author: resolvedAuthor,
            authorId: chosenAuthorId,
            summary: autoSummary,
            content: contentCtrl.text.trim(),
            updatedAt: dateStr,
            imagePath: resolvedPhotos.isEmpty ? null : resolvedPhotos.first,
            imagePaths: resolvedPhotos,
            spaceOwner: spaceOwner,
          ));
        } else {
          state.updateHeritageArticle(existing.copyWith(
            title: titleCtrl.text.trim(),
            category: category,
            author: resolvedAuthor,
            authorId: chosenAuthorId,
            clearAuthorId: chosenAuthorId == null,
            summary: autoSummary,
            content: contentCtrl.text.trim(),
            updatedAt: dateStr,
            imagePath: resolvedPhotos.isEmpty ? null : resolvedPhotos.first,
            clearImage: resolvedPhotos.isEmpty,
            imagePaths: resolvedPhotos.isEmpty ? null : resolvedPhotos,
            spaceOwner: spaceOwner,
            occasions: keep,
          ));
        }
        // One văn khấn per occasion: take it off any other.
        for (final o in keep) {
          state.assignPrayer(articleId, o);
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.heritageArticleInfo,
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.heritageArticleTitle,
                alignLabelWithHint: true,
              ),
            ),
            ...metaFields(pageCtx, setFormState),
          ],
        ),
        ...occasionsBlock(pageCtx, setFormState),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.heritageContent,
          children: [
            TextField(
              controller: contentCtrl,
              minLines: 12,
              maxLines: 26,
              decoration: const InputDecoration(
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            ...placeholderChips(pageCtx),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        photosSection(pageCtx, setFormState),
      ],
      // Màn rộng (web, máy tính): trang viết toàn màn, chữ to, khung nội dung
      // cao hết màn; thông tin, dịp và ảnh ở cột phải.
      wideBuilder: (pageCtx, setFormState) => (
        main: [
          ...placeholderChips(pageCtx),
          const SizedBox(height: HubSpacing.sm),
          // Trang giấy: tiêu đề và nội dung trên nền trắng, chữ to dễ đọc.
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(pageCtx).colorScheme.surface,
                    borderRadius: HubRadius.lgAll,
                    border: Border.all(color: AppTheme.divider(pageCtx)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      HubSpacing.xl,
                      HubSpacing.lg,
                      HubSpacing.xl,
                      HubSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: titleCtrl,
                          minLines: 1,
                          maxLines: 2,
                          style: HubText.title(pageCtx).copyWith(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                          decoration: InputDecoration(
                            hintText: pageCtx.l10n.heritageArticleTitle,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: HubSpacing.sm,
                          ),
                          child: Divider(
                            height: 1,
                            color: AppTheme.divider(pageCtx),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: contentCtrl,
                            expands: true,
                            minLines: null,
                            maxLines: null,
                            textAlignVertical: TextAlignVertical.top,
                            keyboardType: TextInputType.multiline,
                            style: const TextStyle(fontSize: 18, height: 1.6),
                            decoration: InputDecoration(
                              hintText: pageCtx.l10n.heritageContentHint,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        side: [
          HubFormSection(
            title: pageCtx.l10n.heritageArticleInfo,
            children: [
              ...metaFields(pageCtx, setFormState).skip(1),
            ],
          ),
          ...occasionsBlock(pageCtx, setFormState),
          const SizedBox(height: HubSpacing.md),
          photosSection(pageCtx, setFormState),
        ],
      ),
    );
  }

  static Future<List<String>> _syncPhotosToTargetSpace({
    required BuildContext context,
    required FamilyHubState state,
    required String articleId,
    required AppSpace targetSpace,
    required List<String> photos,
  }) async {
    if (photos.isEmpty) return const [];
    final media = MediaPickHelper.resolveMedia(context, state);
    final isClan = targetSpace == AppSpace.clan;
    final isFamily = targetSpace == AppSpace.family;
    final targetSpaceId = isClan
        ? (state.isClanCloudBound ? state.cloudClanId : null)
        : (isFamily && state.isCloudBound ? state.cloudFamilyId : null);
    final expectedPrefix = (targetSpaceId != null && targetSpaceId.isNotEmpty)
        ? '${isClan ? 'clans' : 'families'}/$targetSpaceId/media/heritage/$articleId/'
        : null;

    final out = <String>[];
    for (final raw in photos) {
      final ref = raw.trim();
      if (ref.isEmpty) continue;
      if (expectedPrefix != null) {
        if (isStorageRef(ref) &&
            extractStoragePath(ref).startsWith(expectedPrefix)) {
          out.add(ref);
          continue;
        }
        try {
          final copied = await media.copyOrReuploadRef(
            ref,
            targetSpaceScope: isClan ? 'clan' : 'family',
            targetSpaceId: targetSpaceId!,
            targetCategory: 'heritage',
            targetRecordId: articleId,
            fieldName: 'imagePaths',
            isExploreMode: state.isExploreMode,
          );
          out.add(copied);
          continue;
        } catch (_) {}
      } else if (isStorageRef(ref)) {
        try {
          final local = await media.copyOrReuploadRef(
            ref,
            targetSpaceScope: isClan ? 'clan' : 'family',
            targetSpaceId: '',
            targetCategory: 'heritage',
            targetRecordId: articleId,
            fieldName: 'imagePaths',
            isExploreMode: true,
          );
          out.add(local);
          continue;
        } catch (_) {}
      }
      out.add(ref);
    }
    return out;
  }

  @override
  State<HeritageModuleView> createState() => _HeritageModuleViewState();
}

class _HeritageModuleViewState extends State<HeritageModuleView> {
  late String _categoryFilter;
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedArticleId;

  @override
  void initState() {
    super.initState();
    _categoryFilter = widget.initialCategory ?? _kAllCategories;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _catColor(String cat) {
    switch (cat) {
      case 'Văn cúng': // l10n-ignore: saved value
        return AppTheme.primaryAmberDark;
      case 'Gia phong': // l10n-ignore: saved value
        return AppTheme.primaryEmeraldDark;
      case 'Kinh nghiệm': // l10n-ignore: saved value
        return AppTheme.accentSky;
      case 'Ký ức': // l10n-ignore: saved value
        return AppTheme.accentViolet;
      default:
        return AppTheme.primaryAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final raw = widget.showAllSpaces
            ? state.heritageArticles
            : state.heritageArticlesForSpace();
        final q = _searchCtrl.text.trim();

        final articles = raw.where((a) {
          if (_categoryFilter != _kAllCategories && a.category != _categoryFilter) {
            return false;
          }
          if (q.isNotEmpty) {
            return matchesVietnameseQuery(a.title, q) ||
                matchesVietnameseQuery(a.summary, q) ||
                matchesVietnameseQuery(a.content, q) ||
                matchesVietnameseQuery(a.author, q);
          }
          return true;
        }).toList();

        final canEdit = state.canEditHeritage();
        final selectedArticle =
            articles.where((a) => a.id == _selectedArticleId).firstOrNull ??
                articles.firstOrNull;

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            final isSplit = !widget.embedded && isWide;
            final showFab = !widget.embedded && !isWide;
            final showInlineAdd = widget.embedded || isWide;

            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: showFab && canEdit
                  ? FloatingActionButton.extended(
                      icon: const Icon(Icons.edit_note_rounded),
                      label: Text(context.l10n.heritageWriteNew),
                      onPressed: () =>
                          HeritageModuleView.openArticleEditor(context, state),
                    )
                  : null,
              body: HubListDetail(
                forceSinglePane: widget.embedded,
                listBuilder: (listCtx, split) => ListView(
                  padding: hubPagePadding(
                    listCtx,
                    top: 12,
                    bottom: showFab ? HubSpacing.fabSafe : HubSpacing.xl,
                    availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                  ),
                  children: [
                    if (showInlineAdd && canEdit) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.heritageWriteNew),
                          onPressed: () =>
                              HeritageModuleView.openArticleEditor(listCtx, state),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.sm),
                    ],
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: context.l10n.heritageSearch,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: context.l10n.heritageClearSearch,
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final cat in [_kAllCategories, ...kHeritageCategories])
                            Padding(
                              padding: const EdgeInsets.only(right: HubSpacing.xs),
                              child: ChoiceChip(
                                label: Text(cat == _kAllCategories
                                    ? context.l10n.commonAll
                                    : heritageCategoryLabel(cat, context.l10n)),
                                selected: _categoryFilter == cat,
                                onSelected: (_) =>
                                    setState(() => _categoryFilter = cat),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!widget.showAllSpaces &&
                        state.activeSpace == AppSpace.clan &&
                        q.isEmpty)
                      Builder(builder: (_) {
                        final occ = state.clanOccasions();
                        if (occ.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: HubSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SectionHeader(title: context.l10n.heritageUpcomingOccasions),
                              const SizedBox(height: HubSpacing.xs),
                              HubListGroup(children: [
                                for (final o in occ.take(4))
                                  HubListRow(
                                    icon: Icons.local_fire_department_outlined,
                                    iconColor: AppTheme.primaryAmber,
                                    title: o.item.title,
                                    subtitle: [
                                      '${o.item.date.day}/${o.item.date.month}${o.item.lunarLabel != null ? ' (${o.item.lunarLabel})' : ''}',
                                      o.keepers.isEmpty
                                          ? context.l10n.heritageRitesUnassigned
                                          : context.l10n.heritageKeepers(o.keepers),
                                      o.prayer == null
                                          ? context.l10n.heritageNoPrayer
                                          : context.l10n.heritagePrayerLine(o.prayer!.title),
                                    ].join(' · '),
                                    trailing: o.prayer == null
                                        ? null
                                        : const Icon(Icons.chevron_right_rounded),
                                    onTap: o.prayer == null
                                        ? null
                                        : () {
                                            if (split) {
                                              setState(() {
                                                _categoryFilter = _kAllCategories;
                                                _searchCtrl.clear();
                                                _selectedArticleId = o.prayer!.id;
                                              });
                                            } else {
                                              HeritageModuleView.openArticleReader(
                                                listCtx,
                                                state,
                                                o.prayer!,
                                              );
                                            }
                                          },
                                  ),
                              ]),
                            ],
                          ),
                        );
                      }),
                    const SizedBox(height: HubSpacing.sm),
                    if (articles.isEmpty)
                      SoftSurfaceCard(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          context.l10n.heritageNoArticlesShort,
                          style: TextStyle(color: AppTheme.muted(listCtx)),
                        ),
                      )
                    else
                      ...articles.map((art) {
                        final c = _catColor(art.category);
                        final authorName =
                            state.resolveMemberName(art.authorId, art.author);
                        final isSelected =
                            split && selectedArticle?.id == art.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                          child: SoftSurfaceCard(
                            padding: const EdgeInsets.all(HubSpacing.md),
                            color: isSelected
                                ? AppTheme.tintSurface(listCtx, c)
                                : null,
                            border: isSelected
                                ? Border.all(
                                    color: c.withValues(alpha: 0.75),
                                    width: 1.5,
                                  )
                                : null,
                            onTap: split
                                ? () => setState(() => _selectedArticleId = art.id)
                                : () => HeritageModuleView.openArticleReader(
                                      listCtx,
                                      state,
                                      art,
                                    ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Row 1: Category + Pin (keep title on its own full-width row!)
                                Row(
                                  children: [
                                    StatusPill(
                                      label: heritageCategoryLabel(art.category, context.l10n),
                                      backgroundColor: c.withValues(alpha: 0.14),
                                      textColor: c,
                                      fontSize: HubFontSize.caption,
                                    ),
                                    if (art.pinned) ...[
                                      const SizedBox(width: HubSpacing.xs),
                                      Icon(Icons.push_pin_rounded,
                                          size: 15, color: c),
                                    ],
                                    if (art.photos.isNotEmpty) ...[
                                      const SizedBox(width: HubSpacing.xs),
                                      Icon(Icons.photo_outlined,
                                          size: 15,
                                          color: AppTheme.muted(listCtx)),
                                      const SizedBox(width: 2),
                                      Text(
                                        context.l10n.heritagePhotos(art.photos.length),
                                        style: TextStyle(
                                          fontSize: HubFontSize.caption,
                                          color: AppTheme.muted(listCtx),
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    Text(
                                      art.updatedAt,
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        color: AppTheme.muted(listCtx),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: HubSpacing.xs),
                                // Row 2: Full-width non-truncated article title
                                Text(
                                  art.title,
                                  style: TextStyle(
                                    fontSize: HubFontSize.body,
                                    fontWeight: FontWeight.w700,
                                    height: 1.35,
                                    color: AppTheme.ink(listCtx),
                                  ),
                                ),
                                if (art.summary.isNotEmpty) ...[
                                  const SizedBox(height: HubSpacing.xs),
                                  Text(
                                    art.summary,
                                    style: TextStyle(
                                      fontSize: HubFontSize.small,
                                      height: 1.45,
                                      color: AppTheme.muted(listCtx),
                                    ),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                if (authorName.isNotEmpty) ...[
                                  const SizedBox(height: HubSpacing.xs),
                                  Text(
                                    context.l10n.heritageAuthorLine(authorName),
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w600,
                                      color: c,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                ),
                detailPane: isSplit
                    ? (selectedArticle == null
                        ? HubEmptyState(
                            icon: Icons.auto_stories_rounded,
                            color: AppTheme.primaryAmberDark,
                            title: context.l10n.heritageNoArticles,
                            subtitle: canEdit
                                ? context.l10n.heritageNoArticlesHint
                                : context.l10n.heritageNoMatchHint,
                            actionLabel: canEdit ? context.l10n.heritageWriteNew : null,
                            onAction: canEdit
                                ? () => HeritageModuleView.openArticleEditor(
                                    context, state)
                                : null,
                          )
                        : HeritageArticleReaderBody(
                            key: ValueKey(selectedArticle.id),
                            state: state,
                            articleId: selectedArticle.id,
                            embeddedInSplit: true,
                          ))
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}

/// Book-like full-screen Article Reader with live A-/A+ font sizing (great for Văn khấn & Senior readers).
class HeritageArticleReaderPage extends StatefulWidget {
  final FamilyHubState state;
  final String articleId;
  final double initialFontSize;

  const HeritageArticleReaderPage({
    super.key,
    required this.state,
    required this.articleId,
    this.initialFontSize = 16.5,
  });

  @override
  State<HeritageArticleReaderPage> createState() =>
      _HeritageArticleReaderPageState();
}

class _HeritageArticleReaderPageState extends State<HeritageArticleReaderPage> {
  late double _fontSize;

  bool _isPrayer = false;

  @override
  void initState() {
    super.initState();
    _fontSize = widget.initialFontSize;
    final found = widget.state.heritageArticles
        .where((a) => a.id == widget.articleId)
        .toList();
    // Prayer mode (DEC-015): the screen stays on while reading aloud.
    _isPrayer = found.isNotEmpty &&
        (found.first.category == 'Văn cúng' || // l10n-ignore: saved value
            hasPrayerPlaceholders(found.first.content));
    if (_isPrayer) NativeActionsService.keepScreenOn(true);
  }

  @override
  void dispose() {
    if (_isPrayer) NativeActionsService.keepScreenOn(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final found = widget.state.heritageArticles
            .where((a) => a.id == widget.articleId)
            .toList();
        if (found.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: Text(context.l10n.notebookModuleHeritage)),
            body: Center(child: Text(context.l10n.heritageArticleGone)),
          );
        }
        final article = found.first;
        final canEdit = widget.state.canEditHeritage(article.spaceOwner);

        return Scaffold(
          bottomNavigationBar: !_isPrayer
              ? null
              : SafeArea(
                  top: false,
                  child: Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(
                        horizontal: HubSpacing.md),
                    child: Row(
                      children: [
                        const Icon(Icons.text_decrease_rounded, size: 20),
                        Expanded(
                          child: Slider(
                            value: _fontSize,
                            min: 14,
                            max: 34,
                            label: context.l10n.heritageFontSize,
                            onChanged: (v) => setState(() => _fontSize = v),
                          ),
                        ),
                        const Icon(Icons.text_increase_rounded, size: 26),
                      ],
                    ),
                  ),
                ),
          appBar: AppBar(
            leading: hubDetailLeading(context),
            title: Text(heritageCategoryLabel(article.category, context.l10n)),
            actions: [
              IconButton(
                tooltip: context.l10n.heritageSmallerText,
                icon: const Text('A-',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.body)),
                onPressed: () => setState(
                    () => _fontSize = (_fontSize - 1.5).clamp(14.0, 34.0)),
              ),
              IconButton(
                tooltip: context.l10n.heritageLargerText,
                icon: const Text('A+',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.body)),
                onPressed: () => setState(
                    () => _fontSize = (_fontSize + 1.5).clamp(14.0, 34.0)),
              ),
              if (canEdit)
                IconButton(
                  tooltip: article.pinned ? context.l10n.heritageUnpin : context.l10n.heritagePinTop,
                  icon: Icon(
                    article.pinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                  ),
                  onPressed: () =>
                      widget.state.togglePinHeritageArticle(article.id),
                ),
              if (canEdit)
                IconButton(
                  tooltip: context.l10n.commonEdit,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => HeritageModuleView.openArticleEditor(
                    context,
                    widget.state,
                    existing: article,
                  ),
                ),
            ],
          ),
          body: SafeArea(
            child: HeritageArticleReaderBody(
              state: widget.state,
              articleId: widget.articleId,
              fontSize: _fontSize,
              embeddedInSplit: false,
              onDeleted: () {
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ),
        );
      },
    );
  }
}

/// Shared body for reading a Nếp Nhà article (used both full-screen and inside split detail pane).
class HeritageArticleReaderBody extends StatefulWidget {
  final FamilyHubState state;
  final String articleId;
  final double initialFontSize;
  final double? fontSize;
  final bool embeddedInSplit;
  final VoidCallback? onDeleted;

  const HeritageArticleReaderBody({
    super.key,
    required this.state,
    required this.articleId,
    this.initialFontSize = 16.5,
    this.fontSize,
    this.embeddedInSplit = false,
    this.onDeleted,
  });

  @override
  State<HeritageArticleReaderBody> createState() =>
      _HeritageArticleReaderBodyState();
}

class _HeritageArticleReaderBodyState extends State<HeritageArticleReaderBody> {
  late double _localFontSize;

  @override
  void initState() {
    super.initState();
    _localFontSize = widget.initialFontSize;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final found = widget.state.heritageArticles
            .where((a) => a.id == widget.articleId)
            .toList();
        if (found.isEmpty) {
          return Center(child: Text(context.l10n.heritageArticleGone));
        }
        final article = found.first;
        final authorName =
            widget.state.resolveMemberName(article.authorId, article.author);
        final canEdit = widget.state.canEditHeritage(article.spaceOwner);
        final canDelete = widget.state.canDeleteHeritage(article.spaceOwner);
        final fontSize = widget.fontSize ?? _localFontSize;

        return ListView(
          padding: widget.embeddedInSplit
              ? hubPagePadding(
                  context,
                  top: HubSpacing.lg,
                  bottom: HubSpacing.xl,
                  availableWidth: HubLayoutScope.availableWidthOf(context),
                )
              : const EdgeInsets.fromLTRB(20, HubSpacing.sm, 20, 40),
          children: [
            if (widget.embeddedInSplit)
              Row(
                children: [
                  StatusPill(
                    label:
                        '${heritageCategoryLabel(article.category, context.l10n)} • ${article.spaceOwner.shortLabel}',
                    backgroundColor: HubColors.warning(context).tint,
                    textColor: HubColors.warning(context).onTint,
                    fontSize: HubFontSize.caption,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: context.l10n.heritageSmallerText,
                    icon: const Text('A-',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.body)),
                    onPressed: () => setState(() => _localFontSize =
                        (_localFontSize - 1.5).clamp(14.0, 34.0)),
                  ),
                  IconButton(
                    tooltip: context.l10n.heritageLargerText,
                    icon: const Text('A+',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.body)),
                    onPressed: () => setState(() => _localFontSize =
                        (_localFontSize + 1.5).clamp(14.0, 34.0)),
                  ),
                  if (canEdit)
                    IconButton(
                      tooltip: article.pinned ? context.l10n.heritageUnpin : context.l10n.heritagePinTop,
                      icon: Icon(
                        article.pinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                      ),
                      onPressed: () =>
                          widget.state.togglePinHeritageArticle(article.id),
                    ),
                  if (canEdit)
                    IconButton(
                      tooltip: context.l10n.commonEdit,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => HeritageModuleView.openArticleEditor(
                        context,
                        widget.state,
                        existing: article,
                      ),
                    ),
                ],
              )
            else
              StatusPill(
                label: '${heritageCategoryLabel(article.category, context.l10n)} • ${article.spaceOwner.shortLabel}',
                backgroundColor: HubColors.warning(context).tint,
                textColor: HubColors.warning(context).onTint,
                fontSize: HubFontSize.caption,
              ),
            const SizedBox(height: HubSpacing.sm),
            Text(
              article.title,
              style: TextStyle(
                fontSize: (fontSize + 5).clamp(20.0, 30.0),
                fontWeight: FontWeight.w800,
                height: 1.3,
                letterSpacing: -0.3,
                color: AppTheme.ink(context),
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              '${authorName.isNotEmpty ? '$authorName • ' : ''}'
              '${article.editedBy.isNotEmpty && article.editedBy != authorName ? context.l10n.heritageUpdatedBy(article.updatedAt, article.editedBy) : context.l10n.heritageUpdated(article.updatedAt)}',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
              ),
            ),
            if (article.photos.any((f) => f.trim().isNotEmpty)) ...[
              const SizedBox(height: HubSpacing.md),
              HeritagePhotos(
                paths: [
                  for (final f in article.photos)
                    if (f.trim().isNotEmpty) f
                ],
              ),
            ],
            const Divider(height: 28),
            SelectableText.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.75,
                  color: AppTheme.ink(context),
                ),
                children: [
                  // Placeholders filled with today's context (DEC-015).
                  for (final part in fillPrayer(
                    article.content,
                    prayerValues(
                      now: hubNow(),
                      householder: widget.state.userProfile.fullName,
                      address: widget.state.userProfile.homeAddress,
                    ),
                  ))
                    TextSpan(
                      text: part.text,
                      style: part.filled
                          ? const TextStyle(fontWeight: FontWeight.w700)
                          : (part.missing
                              ? TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.onTintAmber(context),
                                  backgroundColor:
                                      AppTheme.tintAmber(context),
                                )
                              : null),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: hubButtonLabel(context.l10n.commonCopy),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text: '${article.title}\n\n${article.content}',
                        ),
                      );
                      if (!context.mounted) return;
                      showHubSnackBar(context, context.l10n.heritageCopied);
                    },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: hubButtonLabel(context.l10n.commonShare),
                    onPressed: () => NativeActionsService.shareTextContent(
                      subject: article.title,
                      text: '${article.title}\n\n${article.content}',
                    ),
                  ),
                ),
              ],
            ),
            if (canDelete) ...[
              const SizedBox(height: HubSpacing.sm),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.loveRoseDark,
                  side: BorderSide(
                    color: AppTheme.loveRose.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size(double.infinity, 48),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(context.l10n.heritageDeleteArticle),
                onPressed: () async {
                  deleteWithUndo(
                    context,
                    state: widget.state,
                    message: context.l10n.heritageDeleted,
                    delete: () => widget.state.removeHeritageArticle(article.id),
                  );
                  widget.onDeleted?.call();
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Most photos one article keeps.
const _kMaxPhotos = 10;

/// An article's photos: one fills the width; several swipe sideways with
/// "2/5". Tap one to see it full screen and zoom in.
class HeritagePhotos extends StatefulWidget {
  final List<String> paths;
  const HeritagePhotos({super.key, required this.paths});

  @override
  State<HeritagePhotos> createState() => _HeritagePhotosState();
}

class _HeritagePhotosState extends State<HeritagePhotos> {
  int _page = 0;

  void _open(int start) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _PhotoViewer(paths: widget.paths, start: start),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final paths = widget.paths;
    if (paths.length == 1) {
      return HubClickable(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(0),
        child: HubRemoteImage(
          pathOrRef: paths.first,
          width: double.infinity,
          fit: BoxFit.cover,
          borderRadius: BorderRadius.circular(18),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 260,
          child: PageView.builder(
            itemCount: paths.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: HubClickable(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _open(i),
                child: HubRemoteImage(
                  pathOrRef: paths[i],
                  fit: BoxFit.cover,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: HubSpacing.xs),
        Text(
          context.l10n.heritagePhotoPager(_page + 1, paths.length),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
        ),
      ],
    );
  }
}

class _PhotoViewer extends StatefulWidget {
  final List<String> paths;
  final int start;
  const _PhotoViewer({required this.paths, required this.start});

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late int _page = widget.start;
  late final _ctrl = PageController(initialPage: widget.start);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('${_page + 1}/${widget.paths.length}'),
        ),
        body: PageView.builder(
          controller: _ctrl,
          itemCount: widget.paths.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (_, i) => InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: HubRemoteImage(
                pathOrRef: widget.paths[i],
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      );
}
