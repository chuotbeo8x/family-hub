import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/member_picker.dart';

/// Module "Nếp Nhà" — Kho bài viết văn cúng, gia phong, kinh nghiệm & ký ức lưu truyền.
class HeritageModuleView extends StatefulWidget {
  final FamilyHubState state;
  final String? initialCategory;
  final bool showAllSpaces;

  const HeritageModuleView({
    super.key,
    required this.state,
    this.initialCategory,
    this.showAllSpaces = false,
  });

  static void openArticleReader(
    BuildContext context,
    FamilyHubState state,
    HeritageArticle article, {
    double initialFontSize = 16.5,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HeritageArticleReaderPage(
          state: state,
          articleId: article.id,
          initialFontSize: initialFontSize,
        ),
      ),
    );
  }

  static void openArticleEditor(
    BuildContext context,
    FamilyHubState state, {
    HeritageArticle? existing,
  }) {
    final picker = ImagePicker();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    AppSpace spaceOwner = existing?.spaceOwner ?? state.activeSpace;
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
    String category = existing?.category ?? 'Văn cúng';
    String? imagePath = existing?.imagePath;

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Viết bài Nếp Nhà mới' : 'Chỉnh sửa bài viết',
      saveLabel: 'Lưu bài',
      accentColor: const Color(0xFFB45309),
      deleteLabel: 'Xóa bài viết này',
      onDelete: (existing == null || !state.canDeleteRecords(spaceOwner))
          ? null
          : () => state.removeHeritageArticle(existing.id),
      onSave: (pageCtx, setFormState) {
        if (titleCtrl.text.trim().isEmpty || contentCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tiêu đề và nội dung bài viết.'),
            ),
          );
          return false;
        }
        final now = DateTime.now();
        final dateStr =
            '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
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

        if (existing == null) {
          state.addHeritageArticle(HeritageArticle(
            id: 'her_${now.millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            category: category,
            author: resolvedAuthor,
            authorId: chosenAuthorId,
            summary: autoSummary,
            content: contentCtrl.text.trim(),
            updatedAt: dateStr,
            imagePath: imagePath,
            spaceOwner: spaceOwner,
          ));
        } else {
          state.updateHeritageArticle(existing.copyWith(
            title: titleCtrl.text.trim(),
            category: category,
            author: resolvedAuthor,
            authorId: chosenAuthorId,
            summary: autoSummary,
            content: contentCtrl.text.trim(),
            updatedAt: dateStr,
            imagePath: imagePath,
            clearImage: imagePath == null,
            spaceOwner: spaceOwner,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin bài viết',
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Tiêu đề bài viết *',
                hintText:
                    'VD: Văn khấn ngày Giỗ, Kinh nghiệm làm cỗ, Gia huấn...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Chuyên mục'),
                    items: const [
                      DropdownMenuItem(
                          value: 'Văn cúng', child: Text('Văn cúng')),
                      DropdownMenuItem(
                          value: 'Gia phong', child: Text('Gia phong')),
                      DropdownMenuItem(
                          value: 'Kinh nghiệm', child: Text('Kinh nghiệm')),
                      DropdownMenuItem(value: 'Ký ức', child: Text('Ký ức')),
                    ],
                    onChanged: (v) {
                      if (v != null) setFormState(() => category = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<AppSpace>(
                    initialValue: spaceOwner,
                    decoration: const InputDecoration(labelText: 'Không gian'),
                    items: const [
                      DropdownMenuItem(
                          value: AppSpace.clan, child: Text('Dòng họ')),
                      DropdownMenuItem(
                          value: AppSpace.family, child: Text('Gia đình')),
                      DropdownMenuItem(
                          value: AppSpace.personal, child: Text('Cá nhân')),
                    ],
                    onChanged: (v) {
                      if (v != null) setFormState(() => spaceOwner = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            HubMemberPicker(
              state: state,
              space: spaceOwner,
              label: 'Người biên soạn / Nguồn truyền lại',
              helperText:
                  'Có thể chọn thành viên hiện tại hoặc tiền nhân trên Gia phả.',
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
            const SizedBox(height: 14),
            TextField(
              controller: summaryCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Tóm tắt ngắn (tùy chọn)',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Nội dung chi tiết',
          children: [
            TextField(
              controller: contentCtrl,
              minLines: 12,
              maxLines: 26,
              decoration: const InputDecoration(
                hintText:
                    'Viết nội dung bài văn khấn, lời răn dạy, kinh nghiệm hoặc ký ức của dòng họ...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Ảnh minh họa (tùy chọn)',
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Chọn ảnh'),
                    onPressed: () async {
                      try {
                        final f = await picker.pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                        );
                        if (f != null) setFormState(() => imagePath = f.path);
                      } catch (_) {}
                    },
                  ),
                ),
                if (imagePath != null) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.loveRoseDark,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Bỏ ảnh'),
                    onPressed: () => setFormState(() => imagePath = null),
                  ),
                ],
              ],
            ),
            if (imagePath != null && File(imagePath!).existsSync()) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(
                  File(imagePath!),
                  height: 170,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  @override
  State<HeritageModuleView> createState() => _HeritageModuleViewState();
}

class _HeritageModuleViewState extends State<HeritageModuleView> {
  late String _categoryFilter;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _categoryFilter = widget.initialCategory ?? 'Tất cả';
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _catColor(String cat) {
    switch (cat) {
      case 'Văn cúng':
        return const Color(0xFFB45309);
      case 'Gia phong':
        return AppTheme.primaryEmeraldDark;
      case 'Kinh nghiệm':
        return AppTheme.accentSky;
      case 'Ký ức':
        return AppTheme.accentViolet;
      default:
        return AppTheme.primaryAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final raw = widget.showAllSpaces
        ? state.heritageArticles
        : state.heritageArticlesForSpace();
    final q = _searchCtrl.text.trim().toLowerCase();

    final articles = raw.where((a) {
      if (_categoryFilter != 'Tất cả' && a.category != _categoryFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        return a.title.toLowerCase().contains(q) ||
            a.summary.toLowerCase().contains(q) ||
            a.content.toLowerCase().contains(q) ||
            a.author.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final canEdit = state.canEditHeritage();

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Viết bài mới'),
              backgroundColor: const Color(0xFFB45309),
              foregroundColor: Colors.white,
              onPressed: () =>
                  HeritageModuleView.openArticleEditor(context, state),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 92),
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Tìm bài văn cúng, gia phong, kinh nghiệm...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cat in const [
                  'Tất cả',
                  'Văn cúng',
                  'Gia phong',
                  'Kinh nghiệm',
                  'Ký ức',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(cat),
                      selected: _categoryFilter == cat,
                      onSelected: (_) => setState(() => _categoryFilter = cat),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (articles.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Chưa có bài viết nào trong chuyên mục này. Bấm "Viết bài mới" để lưu lại văn khấn, gia huấn hoặc kinh nghiệm quý.',
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            )
          else
            ...articles.map((art) {
              final c = _catColor(art.category);
              final authorName =
                  state.resolveMemberName(art.authorId, art.author);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () =>
                      HeritageModuleView.openArticleReader(context, state, art),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Row 1: Category + Pin (keep title on its own full-width row!)
                      Row(
                        children: [
                          StatusPill(
                            label: art.category,
                            backgroundColor: c.withValues(alpha: 0.14),
                            textColor: c,
                            fontSize: 11,
                          ),
                          if (art.pinned) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.push_pin_rounded, size: 15, color: c),
                          ],
                          const Spacer(),
                          Text(
                            art.updatedAt,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.muted(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Row 2: Full-width non-truncated article title
                      Text(
                        art.title,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          height: 1.35,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      if (art.summary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          art.summary,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: AppTheme.muted(context),
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (authorName.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Biên soạn: $authorName',
                          style: TextStyle(
                            fontSize: 12,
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

  @override
  void initState() {
    super.initState();
    _fontSize = widget.initialFontSize;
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
            appBar: AppBar(title: const Text('Nếp Nhà')),
            body: const Center(child: Text('Bài viết đã được xóa.')),
          );
        }
        final article = found.first;
        final authorName =
            widget.state.resolveMemberName(article.authorId, article.author);
        final canEdit = widget.state.canEditHeritage(article.spaceOwner);
        final canDelete = widget.state.canDeleteRecords(article.spaceOwner);

        return Scaffold(
          appBar: AppBar(
            title: Text(article.category),
            actions: [
              IconButton(
                tooltip: 'Giảm cỡ chữ',
                icon: const Text('A-',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                onPressed: () => setState(
                    () => _fontSize = (_fontSize - 1.5).clamp(14.0, 28.0)),
              ),
              IconButton(
                tooltip: 'Tăng cỡ chữ',
                icon: const Text('A+',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                onPressed: () => setState(
                    () => _fontSize = (_fontSize + 1.5).clamp(14.0, 28.0)),
              ),
              if (canEdit)
                IconButton(
                  tooltip: article.pinned ? 'Bỏ ghim' : 'Ghim lên đầu',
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
                  tooltip: 'Chỉnh sửa',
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
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                StatusPill(
                  label:
                      '${article.category} • ${article.spaceOwner.shortLabel}',
                  backgroundColor: const Color(0xFFFEF3C7),
                  textColor: AppTheme.primaryAmberDark,
                  fontSize: 12,
                ),
                const SizedBox(height: 12),
                Text(
                  article.title,
                  style: TextStyle(
                    fontSize: (_fontSize + 5).clamp(20.0, 30.0),
                    fontWeight: FontWeight.w900,
                    height: 1.3,
                    letterSpacing: -0.3,
                    color: AppTheme.ink(context),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${authorName.isNotEmpty ? "$authorName • " : ""}Cập nhật ${article.updatedAt}',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.muted(context),
                  ),
                ),
                if (article.imagePath != null &&
                    File(article.imagePath!).existsSync()) ...[
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.file(
                      File(article.imagePath!),
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const Divider(height: 28),
                SelectableText(
                  article.content,
                  style: TextStyle(
                    fontSize: _fontSize,
                    height: 1.75,
                    color: AppTheme.ink(context),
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
                        label: const Text('Sao chép'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: '${article.title}\n\n${article.content}',
                            ),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text('Đã sao chép nội dung bài viết.'),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFB45309),
                          minimumSize: const Size(0, 48),
                        ),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('Chia sẻ'),
                        onPressed: () => NativeActionsService.shareTextContent(
                          subject: article.title,
                          text: '${article.title}\n\n${article.content}',
                        ),
                      ),
                    ),
                  ],
                ),
                if (canDelete) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.loveRoseDark,
                      side: BorderSide(
                        color: AppTheme.loveRose.withValues(alpha: 0.45),
                      ),
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Xóa bài viết này'),
                    onPressed: () async {
                      final ok = await confirmDeleteDialog(
                        context,
                        title: 'Xóa bài viết Nếp Nhà?',
                        message:
                            'Bài viết "${article.title}" sẽ bị xóa vĩnh viễn. Bạn chắc chắn muốn xóa?',
                      );
                      if (!ok) return;
                      widget.state.removeHeritageArticle(article.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
