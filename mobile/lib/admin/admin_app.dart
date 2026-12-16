/// Trang quản trị hệ thống Gia Ký (site riêng, chỉ chủ hệ thống dùng).
///
/// Một ô tìm chung cho người, nhà, dòng họ. Trang chi tiết nối sang nhau:
/// người -> nhà, họ của họ; nhà -> thành viên và các dòng họ liên quan;
/// họ -> thành viên và các nhà trong họ.
///
/// Chỉ xem thông tin khung: tài khoản, nhà, dòng họ, ai quản trị, gói.
/// Không xem nội dung bên trong nhà/họ.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_build.dart';
import '../core/auth/auth_service.dart';
import '../core/cloud/app_update_policy.dart';
import '../core/l10n/app_locale.dart';
import 'admin_api.dart';
import 'admin_theme.dart';
import '../core/utils/date_format.dart';

/// Các gói, theo thứ tự hiện.
const planKeys = ['free', 'plus'];

String planLabel(String plan, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (plan) {
    'free' => t.adminPlanFree,
    'plus' => t.adminPlanPlus,
    _ => plan,
  };
}

/// Ngày giờ ISO -> "08/12/2026 10:05" (giờ máy). Rỗng thì "Chưa có".
String formatAdminTime(String iso, [AppLocalizations? l10n]) {
  final t = DateTime.tryParse(iso);
  if (t == null) return (l10n ?? appL10n).adminNoTime;
  final l = t.toLocal();
  return '${formatDdMmYyyy(l)} ${formatHhMm(l.hour, l.minute)}';
}

String _providerText(List<dynamic> providers, AppLocalizations t) {
  final names = providers.map((p) => switch (p) {
        'google.com' => 'Google',
        'password' => t.adminEmail,
        _ => p.toString(),
      });
  return names.isEmpty ? t.adminPairingCode : names.join(', ');
}

String _levelText(String level, AppLocalizations t) => switch (level) {
      'admin' => t.roleAdmin,
      'manager' => t.adminLevelManager,
      'senior' => t.adminLevelSenior,
      'viewer' => t.roleViewer,
      _ => t.roleMember,
    };

String _kindText(String kind, AppLocalizations t) =>
    kind == 'families' ? t.adminKindFamily : t.commonClan;

String _s(Object? v) => v is String ? v : '';

String _nameOr(Map<String, dynamic> m, String fallbackKey) {
  final n = _s(m['name']);
  return n.isNotEmpty ? n : _s(m[fallbackKey]);
}

// ---------------------------------------------------------------------------
// Điều hướng trong trang: một chồng các "chỗ" đang mở, hiện thành vệt
// đường dẫn ở trên. Bấm mục trái thì về gốc của mục đó.

sealed class AdminPlace {
  const AdminPlace();
  String labelIn(AppLocalizations t);
}

class OverviewPlace extends AdminPlace {
  const OverviewPlace();
  @override
  String labelIn(AppLocalizations t) => t.adminOverview;
}

/// Bộ lọc của trang Tìm.
const searchTypeKeys = [
  'all',
  'users',
  'families',
  'clans',
  'disabled',
  'noAdmin',
];

String searchTypeLabel(String type, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (type) {
    'all' => t.commonAll,
    'users' => t.adminPeople,
    'families' => t.adminKindFamily,
    'clans' => t.commonClan,
    'disabled' => t.adminLocked,
    'noAdmin' => t.adminNoAdmin,
    _ => t.adminSearch,
  };
}

class SearchPlace extends AdminPlace {
  const SearchPlace(this.query, [this.type = 'all']);
  final String query;
  final String type;
  @override
  String labelIn(AppLocalizations t) => query.isNotEmpty
      ? t.adminSearchFor(query)
      : type == 'all'
          ? t.adminSearch
          : searchTypeLabel(type, t);
}

class LoginConfigPlace extends AdminPlace {
  const LoginConfigPlace();
  @override
  String labelIn(AppLocalizations t) => t.accountSignIn;
}

class LimitsPlace extends AdminPlace {
  const LimitsPlace();
  @override
  String labelIn(AppLocalizations t) => t.adminFreeLimits;
}

class VersionPlace extends AdminPlace {
  const VersionPlace();
  @override
  String labelIn(AppLocalizations t) => t.adminAppVersion;
}

class IndexPlace extends AdminPlace {
  const IndexPlace();
  @override
  String labelIn(AppLocalizations t) => t.adminSearchIndex;
}

class AuditPlace extends AdminPlace {
  const AuditPlace();
  @override
  String labelIn(AppLocalizations t) => t.adminAuditLog;
}

class UserPlace extends AdminPlace {
  const UserPlace(this.uid, this.name);
  final String uid;
  final String name;
  @override
  String labelIn(AppLocalizations t) => name.isEmpty ? t.accountTitle : name;
}

class SpacePlace extends AdminPlace {
  const SpacePlace(this.kind, this.id, this.name);
  final String kind;
  final String id;
  final String name;
  @override
  String labelIn(AppLocalizations t) =>
      name.isEmpty ? _kindText(kind, t) : name;
}

/// Nhóm ở thanh bên; null là nhóm đầu không tiêu đề.
enum AdminSectionGroup { config, system }

String adminSectionGroupLabel(AdminSectionGroup g, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (g) {
    AdminSectionGroup.config => t.adminGroupConfig,
    AdminSectionGroup.system => t.adminGroupSystem,
  };
}

/// Một mục ở thanh bên. Thêm chức năng mới: thêm một dòng vào
/// [adminSections] (và một trang), không sửa khung. Tên mục là tên của
/// chỗ gốc ([AdminPlace.labelIn]).
class AdminSection {
  const AdminSection(this.group, this.icon, this.root);

  final AdminSectionGroup? group;
  final IconData icon;
  final AdminPlace root;
}

/// Khung trang quản trị, xem docs/quan-tri-he-thong-quy-hoach.md.
/// Mục chưa làm thì chưa thêm vào đây.
const adminSections = [
  AdminSection(null, Icons.space_dashboard_outlined, OverviewPlace()),
  AdminSection(null, Icons.search_rounded, SearchPlace('')),
  AdminSection(
      AdminSectionGroup.config, Icons.login_rounded, LoginConfigPlace()),
  AdminSection(AdminSectionGroup.config, Icons.tune_rounded, LimitsPlace()),
  AdminSection(
      AdminSectionGroup.config, Icons.system_update_rounded, VersionPlace()),
  AdminSection(
      AdminSectionGroup.system, Icons.manage_search_rounded, IndexPlace()),
  AdminSection(AdminSectionGroup.system, Icons.history_rounded, AuditPlace()),
];

typedef AdminOpen = void Function(AdminPlace place);

// ---------------------------------------------------------------------------

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.auth, required this.api});
  final AuthService auth;
  final AdminApi api;

  @override
  Widget build(BuildContext context) => MaterialApp(
        onGenerateTitle: (context) => context.l10n.adminSiteTitle,
        debugShowCheckedModeBanner: false,
        locale: kAppLocale,
        supportedLocales: kAppSupportedLocales,
        localizationsDelegates: kAppLocalizationsDelegates,
        theme: buildAdminTheme(),
        home: AdminGate(auth: auth, api: api),
      );
}

/// Chưa đăng nhập: nút Google. Đăng nhập rồi: hỏi máy chủ có quyền không.
class AdminGate extends StatefulWidget {
  const AdminGate({super.key, required this.auth, required this.api});
  final AuthService auth;
  final AdminApi api;

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  AuthUser? _user;
  Future<bool>? _isAdmin;
  String? _error;
  bool _busy = false;
  StreamSubscription<AuthUser?>? _authSub;

  @override
  void initState() {
    super.initState();
    _setUser(widget.auth.currentUser);
    _authSub = widget.auth.userChanges.listen((u) {
      if (mounted && u?.uid != _user?.uid) setState(() => _setUser(u));
    });
  }

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    super.dispose();
  }

  void _setUser(AuthUser? u) {
    _user = (u == null || u.uid.isEmpty) ? null : u;
    _isAdmin = _user == null
        ? null
        : widget.api.run('whoAmI').then((r) => r['isAdmin'] == true);
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final u = await widget.auth.signInWithGoogle();
      if (mounted) setState(() => _setUser(u));
    } on AuthCancelled {
      // Không làm gì.
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.messageVi);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await widget.auth.signOut();
    if (mounted) setState(() => _setUser(null));
  }

  Widget _card(List<Widget> children) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: AdminPanel(
                padded: true,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final user = _user;
    if (user == null) {
      return _card([
        const Row(children: [AdminLogo(size: 44)]),
        const SizedBox(height: 20),
        Text(context.l10n.adminSystemAdmin, style: text.headlineSmall),
        const SizedBox(height: 4),
        Text(context.l10n.adminOwnerOnly, style: text.bodySmall),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _signIn,
          child: Text(context.l10n.adminSignInWithGoogle),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AdminColors.dangerFg)),
        ],
      ]);
    }
    return FutureBuilder<bool>(
      future: _isAdmin,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        }
        if (snap.hasError || snap.data != true) {
          final err = snap.error;
          return _card([
            const Row(children: [AdminLogo(size: 44)]),
            const SizedBox(height: 20),
            Text(
              err is AdminFailure
                  ? err.messageVi
                  : context.l10n.adminNoPermission(user.email ?? user.uid),
            ),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: _signOut, child: Text(context.l10n.accountSignOut)),
          ]);
        }
        return AdminShell(api: widget.api, user: user, onSignOut: _signOut);
      },
    );
  }
}

// ---------------------------------------------------------------------------

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.api,
    required this.user,
    required this.onSignOut,
  });
  final AdminApi api;
  final AuthUser user;
  final VoidCallback onSignOut;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final _search = TextEditingController();
  final _scaffold = GlobalKey<ScaffoldState>();
  List<AdminPlace> _stack = const [OverviewPlace()];
  int _gen = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reset(AdminPlace root) {
    _scaffold.currentState?.closeDrawer();
    setState(() {
      _stack = [root];
      _gen++;
    });
  }

  void _open(AdminPlace p) => setState(() {
        _stack = [..._stack, p];
        _gen++;
      });

  void _replace(AdminPlace p) => setState(() {
        _stack = [..._stack.sublist(0, _stack.length - 1), p];
        _gen++;
      });

  void _back(int depth) => setState(() {
        _stack = _stack.sublist(0, depth + 1);
        _gen++;
      });

  void _runSearch() => _reset(SearchPlace(_search.text.trim()));

  Widget _page(AdminPlace p) => switch (p) {
        OverviewPlace() => OverviewPage(api: widget.api, open: _open),
        SearchPlace(:final query, :final type) => SearchPage(
            api: widget.api,
            query: query,
            type: type,
            open: _open,
            replace: _replace,
          ),
        AuditPlace() => AuditPage(api: widget.api),
        LoginConfigPlace() => LoginConfigPage(api: widget.api),
        LimitsPlace() => LimitsPage(api: widget.api),
        VersionPlace() => VersionPage(api: widget.api),
        IndexPlace() => IndexPage(api: widget.api),
        UserPlace(:final uid) => UserDetailPage(
            api: widget.api,
            uid: uid,
            selfUid: widget.user.uid,
            open: _open,
            onDeleted: () => _back(_stack.length - 2),
          ),
        SpacePlace(:final kind, :final id) =>
          SpaceDetailPage(api: widget.api, kind: kind, id: id, open: _open),
      };

  Widget _sidebar() {
    final t = context.l10n;
    final root = _stack.first;
    Widget item(IconData icon, String label, AdminPlace place, bool on) =>
        _NavItem(
            icon: icon, label: label, selected: on, onTap: () => _reset(place));
    return Container(
      width: 232,
      color: AdminColors.sidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Row(children: [
              const AdminLogo(),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.appName,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Colors.white)),
                    Text(t.adminSystemAdmin,
                        style: const TextStyle(
                            fontSize: 12.5, color: AdminColors.sidebarText)),
                  ],
                ),
              ),
            ]),
          ),
          for (var i = 0; i < adminSections.length; i++) ...[
            if (adminSections[i].group != null &&
                (i == 0 ||
                    adminSections[i - 1].group != adminSections[i].group))
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 16, 6),
                child: Text(adminSectionGroupLabel(adminSections[i].group!, t),
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF98A2B3))),
              ),
            item(
                adminSections[i].icon,
                adminSections[i].root.labelIn(t),
                adminSections[i].root,
                root.runtimeType == adminSections[i].root.runtimeType),
          ],
          const Spacer(),
          const Divider(color: Color(0x33FFFFFF)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(children: [
              Expanded(
                child: Text(
                  widget.user.email ?? widget.user.uid,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, color: AdminColors.sidebarText),
                ),
              ),
              IconButton(
                tooltip: context.l10n.accountSignOut,
                color: Colors.white,
                icon: const Icon(Icons.logout_rounded, size: 18),
                onPressed: widget.onSignOut,
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _topBar(bool wide) => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          color: AdminColors.surface,
          border: Border(bottom: BorderSide(color: AdminColors.border)),
        ),
        child: Row(children: [
          if (!wide) ...[
            IconButton(
              tooltip: context.l10n.adminMenu,
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => _scaffold.currentState?.openDrawer(),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: TextField(
                  key: const ValueKey('admin_search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: context.l10n.adminSearchHint,
                    prefixIcon: Icon(Icons.search_rounded,
                        size: 18, color: AdminColors.muted),
                    prefixIconConstraints:
                        BoxConstraints(minWidth: 38, minHeight: 36),
                    fillColor: AdminColors.canvas,
                  ),
                  onSubmitted: (_) => _runSearch(),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _crumbs() {
    if (_stack.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < _stack.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.chevron_right_rounded,
                    size: 16, color: AdminColors.muted),
              ),
            if (i == _stack.length - 1)
              Text(_stack[i].labelIn(context.l10n),
                  style:
                      const TextStyle(fontSize: 13, color: AdminColors.muted))
            else
              AdminLink(_stack[i].labelIn(context.l10n),
                  style: const TextStyle(fontSize: 13), onTap: () => _back(i)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final content = ListView(
      key: ValueKey('page_$_gen'),
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 40),
      children: [
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_crumbs(), _page(_stack.last)],
            ),
          ),
        ),
      ],
    );
    return Scaffold(
      key: _scaffold,
      drawer: wide ? null : Drawer(child: _sidebar()),
      body: Row(children: [
        if (wide) _sidebar(),
        Expanded(
          child: Column(children: [
            _topBar(wide),
            Expanded(child: content),
          ]),
        ),
      ]),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          color: selected ? AdminColors.selected : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            hoverColor: const Color(0x14FFFFFF),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(children: [
                Icon(icon,
                    size: 18,
                    color: selected ? Colors.white : AdminColors.sidebarText),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color:
                            selected ? Colors.white : AdminColors.sidebarText,
                      )),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Dùng chung cho các trang.

/// Tải dữ liệu, xoay khi chờ, báo lỗi kèm nút Thử lại.
class _Loader extends StatefulWidget {
  const _Loader({required this.load, required this.builder});
  final Future<Map<String, dynamic>> Function() load;
  final Widget Function(
          BuildContext context, Map<String, dynamic> data, VoidCallback reload)
      builder;

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late Future<Map<String, dynamic>> _future = widget.load();
  int _gen = 0;

  // Tải lại: các bảng con (tải theo trang) cũng làm mới theo.
  void _reload() {
    setState(() {
      _future = widget.load();
      _gen++;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          if (snap.hasError) {
            final e = snap.error;
            return AdminPanel(
              padded: true,
              child: Row(children: [
                Expanded(
                    child: Text(e is AdminFailure
                        ? e.messageVi
                        : context.l10n.adminLoadFailed)),
                OutlinedButton(
                    onPressed: _reload, child: Text(context.l10n.commonRetry)),
              ]),
            );
          }
          return KeyedSubtree(
            key: ValueKey(_gen),
            child: widget.builder(context, snap.data!, _reload),
          );
        },
      );
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    this.subtitle,
    this.badges = const [],
    this.actions = const [],
  });
  final String title;
  final Widget? subtitle;
  final List<Widget> badges;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(title,
                        style: Theme.of(context).textTheme.headlineSmall),
                    ...badges,
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  subtitle!,
                ],
              ],
            ),
            if (actions.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ),
      );
}

const _gap = SizedBox(height: 16);

void _toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Chạy lệnh có ghi; xong báo [done], lỗi báo câu của máy chủ.
Future<bool> _act(
    BuildContext context, Future<void> Function() run, String done) async {
  try {
    await run();
    if (context.mounted) _toast(context, done);
    return true;
  } on AdminFailure catch (e) {
    if (context.mounted) _toast(context, e.messageVi);
    return false;
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Text(message),
      ),
      actions: [
        OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.commonCancel)),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: AdminColors.dangerFg)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

final _dangerOutline = OutlinedButton.styleFrom(
  foregroundColor: AdminColors.dangerFg,
  side: const BorderSide(color: AdminColors.dangerFg),
);

AdminBadge _planBadge(String plan, String until, AppLocalizations t) =>
    plan == 'plus'
        ? AdminBadge(
            until.isEmpty
                ? planLabel('plus', t)
                : t.adminPlanUntil(planLabel('plus', t), until),
            tone: AdminTone.warn)
        : AdminBadge(planLabel(plan, t));

Widget _muted(String s) => Text(s,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(color: AdminColors.muted, fontSize: 13.5));

Widget _cell(String s) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis);

// ---------------------------------------------------------------------------

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.api, required this.open});
  final AdminApi api;
  final AdminOpen open;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('overview'),
        builder: (context, d, reload) {
          int n(String k) => (d[k] as num?)?.toInt() ?? 0;
          final stats = [
            (context.l10n.accountTitle, n('users')),
            (context.l10n.adminActive7d, n('activeUsers7d')),
            (context.l10n.adminLocked, n('disabledUsers')),
            (context.l10n.adminKindFamily, n('families')),
            (context.l10n.commonClan, n('clans')),
          ];
          final todo = [
            if (d['indexStale'] == true)
              (
                context.l10n.adminIndexStale,
                context.l10n.adminRebuild,
                const IndexPlace() as AdminPlace,
                AdminTone.warn,
              ),
            if (n('spacesWithoutAdmin') > 0)
              (
                context.l10n.adminSpacesWithoutAdmin(n('spacesWithoutAdmin')),
                context.l10n.commonView,
                const SearchPlace('', 'noAdmin'),
                AdminTone.danger,
              ),
            if (n('disabledUsers') > 0)
              (
                context.l10n.adminLockedAccountsCount(n('disabledUsers')),
                context.l10n.commonView,
                const SearchPlace('', 'disabled'),
                AdminTone.neutral,
              ),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageHeader(title: context.l10n.adminOverview),
              AdminPanel(
                child: LayoutBuilder(builder: (context, c) {
                  final perRow = c.maxWidth >= 700 ? 5 : 2;
                  final w = c.maxWidth / perRow;
                  return Wrap(children: [
                    for (var i = 0; i < stats.length; i++)
                      Container(
                        width: w,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        decoration: BoxDecoration(
                          border: Border(
                            left: i % perRow == 0
                                ? BorderSide.none
                                : const BorderSide(color: AdminColors.border),
                            top: i < perRow
                                ? BorderSide.none
                                : const BorderSide(color: AdminColors.border),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(stats[i].$1,
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: 6),
                            Text(_count(stats[i].$2),
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                )),
                          ],
                        ),
                      ),
                  ]);
                }),
              ),
              _gap,
              AdminPanel(
                title: context.l10n.adminToDo,
                child: todo.isEmpty
                    ? Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(context.l10n.adminNothingToDo,
                            style: TextStyle(color: AdminColors.muted)),
                      )
                    : Column(children: [
                        for (var i = 0; i < todo.length; i++) ...[
                          if (i > 0) const Divider(),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            child: Row(children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: switch (todo[i].$4) {
                                    AdminTone.danger => AdminColors.dangerFg,
                                    AdminTone.warn => AdminColors.warnFg,
                                    _ => AdminColors.muted,
                                  },
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(todo[i].$1)),
                              const SizedBox(width: 12),
                              AdminLink(todo[i].$2,
                                  onTap: () => open(todo[i].$3)),
                            ]),
                          ),
                        ],
                      ]),
              ),
            ],
          );
        },
      );
}

/// 1240 -> "1.240".
String _count(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

// ---------------------------------------------------------------------------

/// Bảng tải theo trang: trang đầu, rồi "Tải thêm" theo con trỏ máy chủ trả.
/// Máy chủ trả `{items, total, next}`.
class AdminPagedTable extends StatefulWidget {
  const AdminPagedTable({
    super.key,
    required this.load,
    required this.columns,
    required this.row,
    this.onTap,
    this.trailing,
    this.empty,
  });
  final Future<Map<String, dynamic>> Function(String? cursor) load;
  final List<AdminColumn> columns;
  final List<Widget> Function(Map<String, dynamic> item) row;
  final void Function(Map<String, dynamic> item)? onTap;
  final Widget? Function(Map<String, dynamic> item)? trailing;
  /// Câu khi không có dòng nào; null thì "Không có kết quả.".
  final String? empty;

  @override
  State<AdminPagedTable> createState() => _AdminPagedTableState();
}

class _AdminPagedTableState extends State<AdminPagedTable> {
  final List<Map<String, dynamic>> _items = [];
  String? _next;
  int _total = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _more(first: true);
  }

  Future<void> _more({bool first = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.load(first ? null : _next);
      if (!mounted) return;
      setState(() {
        _items.addAll(asMapList(r['items']));
        _total = (r['total'] as num?)?.toInt() ?? _items.length;
        _next = r['next'] as String?;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is AdminFailure
            ? e.messageVi
            : context.l10n.adminLoadFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty && _loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AdminTable(
        columns: widget.columns,
        empty: widget.empty ?? context.l10n.adminNoResults,
        rows: [for (final it in _items) widget.row(it)],
        onTap: widget.onTap == null ? null : (i) => widget.onTap!(_items[i]),
        trailing:
            widget.trailing == null ? null : (i) => widget.trailing!(_items[i]),
      ),
      if (_items.isNotEmpty || _error != null) ...[
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: Row(children: [
            Expanded(
              child: Text(
                _error ??
                    context.l10n
                        .adminShowingOf(_count(_items.length), _count(_total)),
                style: TextStyle(
                    fontSize: 13,
                    color: _error == null
                        ? AdminColors.muted
                        : AdminColors.dangerFg),
              ),
            ),
            if (_next != null || _error != null)
              OutlinedButton(
                onPressed: _loading ? null : () => _more(first: _items.isEmpty),
                child: Text(_loading
                    ? context.l10n.adminLoading
                    : _error != null
                        ? context.l10n.commonRetry
                        : context.l10n.adminLoadMore),
              ),
          ]),
        ),
      ],
    ]);
  }
}

// Cột và dòng dùng chung cho bảng người, bảng nhà/họ.

List<AdminColumn> _userColumns(AppLocalizations t) => [
      AdminColumn(t.commonName, flex: 3),
      AdminColumn(t.adminEmail, flex: 4, minWidth: 620),
      AdminColumn(t.adminKindFamily, flex: 3, minWidth: 480),
      AdminColumn(t.commonClan, flex: 3, minWidth: 760),
      AdminColumn(t.adminActivity, flex: 3, minWidth: 860),
    ];

List<Widget> _userRow(
    Map<String, dynamic> u, AdminOpen open, AppLocalizations t) {
  Widget space(String kind) {
    final id = _s(u[kind == 'families' ? 'familyId' : 'clanId']);
    final name = _s(u[kind == 'families' ? 'familyName' : 'clanName']);
    if (id.isEmpty) return _muted(t.adminNotJoined);
    return AdminLink(name.isEmpty ? id : name,
        onTap: () => open(SpacePlace(kind, id, name)));
  }

  return [
    Row(children: [
      Flexible(
          child: Text(_nameOr(u, 'email').ifEmpty(_s(u['uid'])),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500))),
      if (u['plan'] == 'plus') ...[
        const SizedBox(width: 8),
        const AdminBadge('Plus', tone: AdminTone.ok),
      ],
      if (u['disabled'] == true) ...[
        const SizedBox(width: 8),
        AdminBadge(t.adminLocked, tone: AdminTone.danger),
      ],
    ]),
    _muted(_s(u['email'])),
    space('families'),
    space('clans'),
    _muted(formatAdminTime(_s(u['lastActiveAt']), t)),
  ];
}

void Function(Map<String, dynamic>) _openUser(AdminOpen open) =>
    (u) => open(UserPlace(_s(u['uid']), _s(u['name'])));

List<AdminColumn> _spaceColumns(AppLocalizations t) => [
      AdminColumn(t.commonName, flex: 4),
      AdminColumn(t.commonKind, flex: 2, minWidth: 520),
      AdminColumn(t.adminMemberCount, flex: 2),
      AdminColumn(t.adminPlan, flex: 3, minWidth: 640),
    ];

List<Widget> _spaceRow(Map<String, dynamic> s, AppLocalizations t) => [
      Row(children: [
        Flexible(
            child: Text(_nameOr(s, 'id'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500))),
        if (s['adminCount'] == 0) ...[
          const SizedBox(width: 8),
          AdminBadge(t.adminNoAdmin, tone: AdminTone.danger),
        ],
      ]),
      _muted(_kindText(_s(s['kind']), t)),
      _muted('${s['memberCount'] ?? 0}'),
      Align(
        alignment: Alignment.centerLeft,
        child:
            _planBadge(_s(s['plan']).ifEmpty('free'), _s(s['planUntil']), t),
      ),
    ];

void Function(Map<String, dynamic>) _openSpace(AdminOpen open) =>
    (s) => open(SpacePlace(_s(s['kind']), _s(s['id']), _s(s['name'])));

// ---------------------------------------------------------------------------

class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    required this.api,
    required this.query,
    required this.type,
    required this.open,
    required this.replace,
  });
  final AdminApi api;
  final String query;
  final String type;
  final AdminOpen open;

  /// Đổi bộ lọc: thay trang hiện tại, không chồng thêm.
  final AdminOpen replace;

  Widget _filters(AppLocalizations t) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final key in searchTypeKeys)
            _FilterChip(
              label: searchTypeLabel(key, t),
              selected: key == type,
              onTap: () => replace(SearchPlace(query, key)),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final header = _PageHeader(
      title: query.isEmpty ? context.l10n.adminSearch : context.l10n.adminResultsFor(query),
      subtitle: Text(
        query.isEmpty
            ? context.l10n.adminSearchHelpEmpty
            : context.l10n.adminSearchHelp,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
    if (type != 'all') {
      final users = type == 'users' || type == 'disabled';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          _filters(context.l10n),
          AdminPanel(
            child: AdminPagedTable(
              load: (cursor) => api.run('search', {
                'query': query,
                'type': type,
                if (cursor != null) 'cursor': cursor,
              }),
              columns: users
                  ? _userColumns(context.l10n)
                  : _spaceColumns(context.l10n),
              row: users
                  ? (u) => _userRow(u, open, context.l10n)
                  : (s) => _spaceRow(s, context.l10n),
              onTap: users ? _openUser(open) : _openSpace(open),
            ),
          ),
        ],
      );
    }
    return _Loader(
      load: () => api.run('search', {'query': query, 'type': 'all'}),
      builder: (context, d, _) {
        Widget section(String key, String label, bool users) {
          final page = asMap(d[key]);
          final items = asMapList(page['items']);
          final total = (page['total'] as num?)?.toInt() ?? items.length;
          return AdminPanel(
            title: '$label (${_count(total)})',
            trailing: total > items.length
                ? AdminLink(context.l10n.commonViewAll,
                    onTap: () => replace(SearchPlace(query, key)))
                : null,
            child: AdminTable(
              columns: users
                  ? _userColumns(context.l10n)
                  : _spaceColumns(context.l10n),
              empty: context.l10n.adminNoResults,
              rows: [
                for (final it in items)
                  users
                      ? _userRow(it, open, context.l10n)
                      : _spaceRow(it, context.l10n),
              ],
              onTap: (i) =>
                  (users ? _openUser(open) : _openSpace(open))(items[i]),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            _filters(context.l10n),
            section('users', context.l10n.adminPeople, true),
            _gap,
            section('families', context.l10n.adminKindFamily, false),
            _gap,
            section('clans', context.l10n.commonClan, false),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? AdminColors.ink : AdminColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
              color: selected ? AdminColors.ink : AdminColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: selected ? Colors.white : AdminColors.ink,
                )),
          ),
        ),
      );
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

// ---------------------------------------------------------------------------

class UserDetailPage extends StatelessWidget {
  const UserDetailPage({
    super.key,
    required this.api,
    required this.uid,
    required this.selfUid,
    required this.open,
    required this.onDeleted,
  });
  final AdminApi api;
  final String uid;
  final String selfUid;
  final AdminOpen open;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('getUser', {'uid': uid}),
        builder: (context, d, reload) {
          final u = asMap(d['user']);
          final disabled = u['disabled'] == true;
          final isSelf = uid == selfUid;

          Future<void> toggleLock() async {
            final ok = disabled ||
                await _confirm(
                  context,
                  title: context.l10n.adminLockConfirmTitle,
                  message:
                      context.l10n.adminLockConfirmBody,
                  confirmLabel: context.l10n.commonLock,
                );
            if (!ok || !context.mounted) return;
            if (await _act(
                context,
                () => api.run(
                    'setUserDisabled', {'uid': uid, 'disabled': !disabled}),
                disabled ? context.l10n.adminUnlocked : context.l10n.adminLockedDone)) {
              reload();
            }
          }

          Future<void> delete() async {
            final ok = await _confirm(
              context,
              title: context.l10n.adminDeleteConfirmTitle,
              message:
                  context.l10n.adminDeleteConfirmBody,
              confirmLabel: context.l10n.commonDelete,
              danger: true,
            );
            if (!ok || !context.mounted) return;
            if (await _act(context, () => api.run('deleteUser', {'uid': uid}),
                context.l10n.adminAccountDeleted)) {
              onDeleted();
            }
          }

          Future<void> changeUserPlan() async {
            final picked = await _pickPlanDialog(
              context,
              title: context.l10n.adminChangeAccountPlan,
              note:
                  context.l10n.adminAccountPlanNote,
              initialPlan: _s(d['plan']).ifEmpty('free'),
              initialUntil: _s(d['planUntil']),
            );
            if (picked == null || !context.mounted) return;
            if (await _act(
                context,
                () => api.run('setUserPlan', {
                      'uid': uid,
                      'plan': picked.plan,
                      'until': picked.until,
                    }),
                context.l10n.adminAccountPlanChanged)) {
              reload();
            }
          }

          Widget belongRow(String kind, Map<String, dynamic> s) {
            final spPlan = _s(s['plan']);
            return Row(children: [
              Flexible(
                child: AdminLink(_nameOr(s, 'id'),
                    onTap: () =>
                        open(SpacePlace(kind, _s(s['id']), _s(s['name'])))),
              ),
              const SizedBox(width: 8),
              AdminBadge(_levelText(_s(s['level']), context.l10n)),
              if (spPlan.isNotEmpty) ...[
                const SizedBox(width: 6),
                _planBadge(spPlan, _s(s['planUntil']), context.l10n),
              ],
            ]);
          }

          Widget belong(String kind, Object? raw) {
            final s = asMap(raw);
            if (s.isEmpty) return _muted(context.l10n.adminNotJoined);
            return belongRow(kind, s);
          }

          final families = asMapList(d['families']);
          final familyList = families.isNotEmpty
              ? families
              : (asMap(d['family']).isNotEmpty ? [asMap(d['family'])] : const <Map<String, dynamic>>[]);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageHeader(
                title: _nameOr(u, 'email').ifEmpty(context.l10n.adminNoName),
                subtitle: Text(_s(u['email']).ifEmpty(context.l10n.adminNoEmail),
                    style: Theme.of(context).textTheme.bodySmall),
                badges: [
                  _planBadge(_s(d['plan']).ifEmpty('free'),
                      _s(d['planUntil']), context.l10n),
                  if (disabled)
                    AdminBadge(context.l10n.adminLocked, tone: AdminTone.danger)
                  else
                    AdminBadge(context.l10n.adminActive, tone: AdminTone.ok),
                  if (d['sysAdmin'] == true)
                    AdminBadge(context.l10n.adminSystemAdmin),
                ],
                actions: [
                  OutlinedButton(
                    onPressed: changeUserPlan,
                    child: Text(context.l10n.adminChangeAccountPlan),
                  ),
                  if (!isSelf) ...[
                    OutlinedButton(
                      onPressed: toggleLock,
                      child: Text(disabled ? context.l10n.adminUnlock : context.l10n.adminLockAccount),
                    ),
                    OutlinedButton(
                      onPressed: () => _act(
                          context,
                          () => api.run('revokeSessions', {'uid': uid}),
                          context.l10n.adminSignedOutAllDevices),
                      child: Text(context.l10n.adminSignOutAllDevices),
                    ),
                    OutlinedButton(
                      style: _dangerOutline,
                      onPressed: delete,
                      child: Text(context.l10n.accountDelete),
                    ),
                  ],
                ],
              ),
              if (isSelf)
                Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                      context.l10n.adminOwnAccountNote,
                      style: TextStyle(color: AdminColors.muted)),
                ),
              AdminPanel(
                title: context.l10n.adminBelongsTo,
                padded: true,
                child: Column(children: [
                  AdminField(
                    context.l10n.adminKindFamily,
                    familyList.isEmpty
                        ? _muted(context.l10n.adminNotJoined)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var i = 0; i < familyList.length; i++) ...[
                                if (i > 0) const SizedBox(height: 6),
                                belongRow('families', familyList[i]),
                              ],
                            ],
                          ),
                  ),
                  AdminField(context.l10n.commonClan, belong('clans', d['clan'])),
                ]),
              ),
              _gap,
              AdminPanel(
                title: context.l10n.accountTitle,
                padded: true,
                child: Column(children: [
                  AdminField(
                      context.l10n.adminSignsInWith,
                      Text(_providerText(
                          u['providers'] as List<dynamic>? ?? const [],
                          context.l10n))),
                  AdminField(
                      context.l10n.adminCreatedAt, Text(formatAdminTime(_s(u['createdAt']), context.l10n))),
                  AdminField(context.l10n.adminLastActive,
                      Text(formatAdminTime(_s(u['lastActiveAt']), context.l10n))),
                  AdminField(context.l10n.adminAccountId,
                      SelectableText(uid, style: adminMonoStyle)),
                ]),
              ),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------------------

Future<({String plan, String until})?> _pickPlanDialog(
  BuildContext context, {
  required String title,
  String? note,
  required String initialPlan,
  required String initialUntil,
}) async {
  var plan = initialPlan.isEmpty ? 'free' : initialPlan;
  var until = initialUntil;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (note != null) ...[
              Text(note,
                  style: const TextStyle(
                      fontSize: 13, color: AdminColors.muted)),
              const SizedBox(height: 8),
            ],
            RadioGroup<String>(
              groupValue: plan,
              onChanged: (v) => set(() => plan = v ?? plan),
              child: Column(children: [
                for (final key in planKeys)
                  RadioListTile<String>(
                    value: key,
                    contentPadding: EdgeInsets.zero,
                    activeColor: AdminColors.ink,
                    title: Text(planLabel(key, ctx.l10n)),
                  ),
              ]),
            ),
            if (plan != 'free')
              Row(children: [
                Expanded(
                    child: Text(until.isEmpty
                        ? context.l10n.adminNoEndDate
                        : context.l10n.adminUntilDate(until))),
                OutlinedButton(
                  child: Text(context.l10n.commonChooseDay),
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: ctx,
                      firstDate: now,
                      lastDate: DateTime(now.year + 10),
                      initialDate: DateTime.tryParse(until) ??
                          DateTime(now.year + 1, now.month, now.day),
                    );
                    if (picked != null) {
                      set(() => until =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
                    }
                  },
                ),
              ]),
          ]),
        ),
        actions: [
          OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.l10n.commonCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.l10n.commonSave)),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  return (plan: plan, until: plan == 'free' ? '' : until);
}

class SpaceDetailPage extends StatelessWidget {
  const SpaceDetailPage({
    super.key,
    required this.api,
    required this.kind,
    required this.id,
    required this.open,
  });
  final AdminApi api;
  final String kind;
  final String id;
  final AdminOpen open;

  Future<void> _changePlan(
      BuildContext context, Map<String, dynamic> d, VoidCallback reload) async {
    final picked = await _pickPlanDialog(
      context,
      title: context.l10n
          .adminSpacePlanTitle(_kindText(kind, context.l10n).toLowerCase()),
      note: context.l10n
          .adminSpacePlanNote(_kindText(kind, context.l10n).toLowerCase()),
      initialPlan: _s(d['plan']).ifEmpty('free'),
      initialUntil: _s(d['planUntil']),
    );
    if (picked == null || !context.mounted) return;
    if (await _act(
        context,
        () => api.run('setSpacePlan', {
              'kind': kind,
              'id': id,
              'plan': picked.plan,
              'until': picked.until,
            }),
        context.l10n.adminPlanChanged)) {
      reload();
    }
  }

  Future<void> _grantAdmin(
      BuildContext context, Map<String, dynamic> m, VoidCallback reload) async {
    final ok = await _confirm(
      context,
      title: context.l10n.adminGrantAdminTitle(_nameOr(m, 'uid')),
      message: kind == 'families'
          ? context.l10n.adminGrantAdminFamilyNote
          : context.l10n.adminGrantAdminClanNote,
      confirmLabel: context.l10n.adminGrant,
    );
    if (!ok || !context.mounted) return;
    if (await _act(
        context,
        () =>
            api.run('setSpaceAdmin', {'kind': kind, 'id': id, 'uid': m['uid']}),
        context.l10n.adminAdminGranted)) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('getSpace', {'kind': kind, 'id': id}),
        builder: (context, d, reload) {
          final memberCount = (d['memberCount'] as num?)?.toInt() ?? 0;
          final admins = (d['adminCount'] as num?)?.toInt() ?? 0;
          final related = asMapList(d['related']);
          final otherKind = kind == 'families' ? 'clans' : 'families';
          final plan = _s(d['plan']).ifEmpty('free');
          final planSource = _s(d['planSource']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageHeader(
                title: _s(d['name']).ifEmpty(_kindText(kind, context.l10n)),
                subtitle: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: context.l10n
                          .adminKindAndIdPrefix(_kindText(kind, context.l10n)),
                      style: Theme.of(context).textTheme.bodySmall),
                  TextSpan(text: id, style: adminMonoStyle),
                ])),
                badges: [
                  _planBadge(plan, _s(d['planUntil']), context.l10n),
                  if (plan == 'plus' && planSource == 'account')
                    AdminBadge(context.l10n.adminPlanFromAccount)
                  else if (plan == 'plus' && planSource == 'manual')
                    AdminBadge(context.l10n.adminPlanOverride),
                  if (admins == 0)
                    AdminBadge(context.l10n.adminNoAdmin,
                        tone: AdminTone.danger),
                ],
                actions: [
                  OutlinedButton(
                    onPressed: () => _changePlan(context, d, reload),
                    child: Text(context.l10n.adminChangePlan),
                  ),
                ],
              ),
              AdminPanel(
                title: context.l10n.adminMembersTitle(_count(memberCount)),
                child: AdminPagedTable(
                  load: (cursor) => api.run('spaceMembers', {
                    'kind': kind,
                    'id': id,
                    if (cursor != null) 'cursor': cursor,
                  }),
                  columns: [
                    AdminColumn(context.l10n.commonName, flex: 3),
                    AdminColumn(context.l10n.adminEmail, flex: 4, minWidth: 600),
                    AdminColumn(context.l10n.adminRole, flex: 2),
                  ],
                  empty: context.l10n.adminNoMembers,
                  row: (m) => [
                    AdminLink(_nameOr(m, 'uid'),
                        onTap: () =>
                            open(UserPlace(_s(m['uid']), _s(m['name'])))),
                    _muted(_s(m['email'])),
                    m['level'] == 'admin'
                        ? AdminBadge(context.l10n.roleAdmin, tone: AdminTone.ok)
                        : _muted(_levelText(_s(m['level']), context.l10n)),
                  ],
                  trailing: (m) => m['level'] == 'admin'
                      ? null
                      : PopupMenuButton<String>(
                          tooltip: context.l10n.commonAdd,
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(28, 24),
                            fixedSize: const Size(28, 24),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.more_vert_rounded,
                              size: 18, color: AdminColors.muted),
                          onSelected: (_) => _grantAdmin(context, m, reload),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                                value: 'admin',
                                child: Text(context.l10n.adminGrantAdmin)),
                          ],
                        ),
                ),
              ),
              _gap,
              AdminPanel(
                title: kind == 'families'
                    ? context.l10n.adminRelatedClans(_count(related.length))
                    : context.l10n
                        .adminFamiliesInClan(_count(related.length)),
                child: AdminTable(
                  columns: [
                    AdminColumn(context.l10n.commonName, flex: 3),
                    AdminColumn(
                        kind == 'families'
                            ? context.l10n.adminFamilyPeopleInClan
                            : context.l10n.adminClanPeopleInFamily,
                        flex: 3),
                  ],
                  empty: kind == 'families'
                      ? context.l10n.adminNoRelatedClans
                      : context.l10n.adminNoRelatedFamilies,
                  footer: d['relatedCapped'] == true
                      ? context.l10n.adminRelatedCapped
                      : null,
                  rows: [
                    for (final r in related)
                      [
                        AdminLink(_nameOr(r, 'id'),
                            onTap: () => open(SpacePlace(
                                otherKind, _s(r['id']), _s(r['name'])))),
                        _muted(context.l10n
                            .commonPeopleCount((r['count'] as num?)?.toInt() ?? 0)),
                      ],
                  ],
                ),
              ),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------------------

class AuditPage extends StatelessWidget {
  const AuditPage({super.key, required this.api});
  final AdminApi api;

  static String actionText(String a, [AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (a) {
      'setConfig' => t.adminActionSetConfig,
      'disableUser' => t.adminLockAccount,
      'enableUser' => t.adminActionEnableUser,
      'revokeSessions' => t.adminSignOutAllDevices,
      'deleteUser' => t.accountDelete,
      'setSpaceAdmin' => t.adminGrantAdmin,
      'setUserPlan' => t.adminChangeAccountPlan,
      'setSpacePlan' => t.adminActionSetSpacePlan,
      'rebuildIndex' => t.adminActionRebuildIndex,
      'setLimits' => t.adminActionSetLimits,
      'setVersionPolicy' => t.adminActionSetVersionPolicy,
      'recountUsage' => t.adminActionRecountUsage,
      'recountAllUsage' => t.adminActionRecountAllUsage,
      _ => a,
    };
  }

  @override
  Widget build(BuildContext context) {
    String detail(Map<String, dynamic> e) {
      final m = asMap(e['detail']);
      return m.entries.map((x) => '${x.key}: ${x.value}').join(', ');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PageHeader(
          title: context.l10n.adminAuditLog,
          subtitle: Text(context.l10n.adminAuditHelp,
              style: Theme.of(context).textTheme.bodySmall),
        ),
        AdminPanel(
          child: AdminPagedTable(
            load: (cursor) => api.run('auditLog', {
              if (cursor != null) 'cursor': cursor,
            }),
            columns: [
              AdminColumn(context.l10n.adminWhen, flex: 2),
              AdminColumn(context.l10n.adminAction, flex: 2),
              AdminColumn(context.l10n.adminTarget, flex: 3, minWidth: 520),
              AdminColumn(context.l10n.adminDetail, flex: 3, minWidth: 760),
            ],
            empty: context.l10n.adminNoActions,
            row: (e) => [
              _muted(formatAdminTime(
                  DateTime.fromMillisecondsSinceEpoch(
                          (e['atMs'] as num?)?.toInt() ?? 0)
                      .toIso8601String(),
                  context.l10n)),
              _cell(actionText(_s(e['action']), context.l10n)),
              Text(_s(e['target']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adminMonoStyle),
              _muted(detail(e)),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class LoginConfigPage extends StatelessWidget {
  const LoginConfigPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('getConfig'),
        builder: (context, d, reload) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PageHeader(title: context.l10n.accountSignIn),
            AdminPanel(
              title: context.l10n.adminPlatformWeb,
              padded: true,
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.l10n.adminQrOnly,
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      SizedBox(height: 2),
                      Text(
                        context.l10n.adminQrOnlyHelp,
                        style:
                            TextStyle(fontSize: 13, color: AdminColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Switch(
                  key: const ValueKey('admin_qr_switch'),
                  value: d['qrLoginOnly'] == true,
                  onChanged: (v) async {
                    final ok = await _act(
                      context,
                      () => api.run('setConfig', {'qrLoginOnly': v}),
                      v
                          ? context.l10n.adminQrOnlyOn
                          : context.l10n.adminQrOnlyOff,
                    );
                    if (ok) reload();
                  },
                ),
              ]),
            ),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------

/// Tên dễ hiểu cho từng con số giới hạn (khớp `DEFAULT_LIMITS` ở máy chủ).
const Map<String, List<String>> limitKeys = {
  'free': _spaceLimitKeys,
  'plus': _spaceLimitKeys,
  'account': [
    'familiesCreated',
    'clansCreated',
    'vaultDocs',
    'vaultStorageMb',
  ],
};

const _spaceLimitKeys = [
  'familyMembers',
  'familyStorageMb',
  'clanMembers',
  'clanPersons',
  'clanStorageMb',
  'familyGenerations',
];

String limitLabel(String key, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (key) {
    'familyMembers' => t.adminLimitFamilyMembers,
    'familyStorageMb' => t.adminLimitFamilyStorageMb,
    'clanMembers' => t.adminLimitClanMembers,
    'clanPersons' => t.adminLimitClanPersons,
    'clanStorageMb' => t.adminLimitClanStorageMb,
    'familyGenerations' => t.adminLimitFamilyGenerations,
    'familiesCreated' => t.adminLimitFamiliesCreated,
    'clansCreated' => t.adminLimitClansCreated,
    'vaultDocs' => t.adminLimitVaultDocs,
    'vaultStorageMb' => t.adminLimitVaultStorageMb,
    _ => key,
  };
}

String _limitGroupTitle(String group, AppLocalizations t) => switch (group) {
      'free' => t.adminLimitGroupFree,
      'plus' => t.adminLimitGroupPlus,
      _ => t.adminLimitGroupAccount,
    };

/// Kiểm một ô số: số nguyên từ -1 (không giới hạn) trở lên. Sai thì trả câu báo.
String? limitInputError(String raw, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  final v = int.tryParse(raw.trim());
  if (v == null) return t.adminEnterWholeNumber;
  if (v < -1) return t.adminLimitMinError;
  if (v > 10000000) return t.adminNumberTooBig;
  return null;
}

Map<String, Map<String, int>> _limitGroups(Object? raw) => {
      for (final g in asMap(raw).entries)
        g.key: {
          for (final e in asMap(g.value).entries)
            if (e.value is num) e.key: (e.value as num).toInt(),
        },
    };

class LimitsPage extends StatelessWidget {
  const LimitsPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('getLimits'),
        builder: (context, d, reload) => _LimitsForm(
          api: api,
          limits: _limitGroups(d['limits']),
          defaults: _limitGroups(d['defaults']),
          onSaved: reload,
        ),
      );
}

class _LimitsForm extends StatefulWidget {
  const _LimitsForm({
    required this.api,
    required this.limits,
    required this.defaults,
    required this.onSaved,
  });
  final AdminApi api;
  final Map<String, Map<String, int>> limits;
  final Map<String, Map<String, int>> defaults;
  final VoidCallback onSaved;

  @override
  State<_LimitsForm> createState() => _LimitsFormState();
}

class _LimitsFormState extends State<_LimitsForm> {
  late final Map<String, Map<String, TextEditingController>> _ctrl = {
    for (final g in limitKeys.entries)
      g.key: {
        for (final key in g.value)
          key: TextEditingController(
              text: '${widget.limits[g.key]?[key] ?? widget.defaults[g.key]?[key] ?? ''}'),
      },
  };
  bool _saving = false;
  bool _showErrors = false;

  // Đếm lại số đã dùng (nhà, rồi họ, rồi tài khoản), từng đợt.
  bool _counting = false;
  String? _countNote;

  @override
  void dispose() {
    for (final g in _ctrl.values) {
      for (final c in g.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  bool get _valid => _ctrl.values
      .every((g) => g.values.every((c) => limitInputError(c.text) == null));

  Future<void> _save() async {
    if (!_valid) {
      setState(() => _showErrors = true);
      return;
    }
    setState(() => _saving = true);
    final limits = {
      for (final g in _ctrl.entries)
        g.key: {for (final e in g.value.entries) e.key: int.parse(e.value.text.trim())},
    };
    final ok = await _act(
      context,
      () => widget.api.run('setLimits', {'limits': limits}),
      context.l10n.adminLimitsSaved,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  Future<void> _recountAll() async {
    setState(() {
      _counting = true;
      _countNote = null;
    });
    var stage = 'families';
    var cursor = '';
    try {
      while (mounted) {
        final r = await widget.api
            .run('recountAllUsage', {'stage': stage, 'cursor': cursor});
        if (r['done'] == true) {
          if (mounted) setState(() => _countNote = context.l10n.adminRecountDone);
          break;
        }
        stage = r['stage'] as String? ?? stage;
        cursor = r['cursor'] as String? ?? '';
        if (mounted) {
          setState(() => _countNote = switch (stage) {
                'families' => context.l10n.adminCountingFamilies,
                'clans' => context.l10n.adminCountingClans,
                _ => context.l10n.adminCountingAccounts,
              });
        }
      }
    } on AdminFailure catch (e) {
      if (mounted) setState(() => _countNote = e.messageVi);
    } catch (_) {
      if (mounted) {
        setState(() => _countNote = context.l10n.adminRecountLost);
      }
    } finally {
      if (mounted) setState(() => _counting = false);
    }
  }

  Widget _row(String group, String key, String label) {
    final c = _ctrl[group]![key]!;
    final def = widget.defaults[group]?[key];
    final t = context.l10n;
    final err = _showErrors ? limitInputError(c.text, t) : null;
    return AdminField(
      label,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 140,
          child: TextField(
            key: ValueKey('limit_${group}_$key'),
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: InputDecoration(isDense: true, errorText: err),
            onChanged: (_) {
              if (_showErrors) setState(() {});
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _muted(key == 'familyGenerations'
                ? t.adminLimitDefaultUnused('${def ?? '-'}')
                : t.adminLimitDefault('${def ?? '-'}')),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PageHeader(
            title: context.l10n.adminFreeLimits,
            subtitle: Text(
              context.l10n.adminLimitsHelp,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            actions: [
              FilledButton(
                key: const ValueKey('limits_save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? context.l10n.adminSaving : context.l10n.commonSave),
              ),
            ],
          ),
          for (final g in limitKeys.entries) ...[
            AdminPanel(
              title: _limitGroupTitle(g.key, context.l10n),
              padded: true,
              child: Column(children: [
                for (final key in g.value)
                  _row(g.key, key, limitLabel(key, context.l10n)),
              ]),
            ),
            _gap,
          ],
          AdminPanel(
            title: context.l10n.adminUsage,
            padded: true,
            child: Row(children: [
              Expanded(
                child: Text(
                  _countNote ??
                      context.l10n.adminUsageHelp,
                  style:
                      const TextStyle(fontSize: 13, color: AdminColors.muted),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: _counting ? null : _recountAll,
                child: Text(_counting ? context.l10n.adminCounting : context.l10n.adminRecountAll),
              ),
            ]),
          ),
        ],
      );
}

// ---------------------------------------------------------------------------

/// Ô số bản tối thiểu: số nguyên từ 0 (0 = không buộc cập nhật).
String? minBuildInputError(String raw, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  final v = int.tryParse(raw.trim());
  if (v == null) return t.adminEnterWholeNumber;
  if (v < 0) return t.adminMinBuildMinError;
  if (v > 2100000000) return t.adminNumberTooBig;
  return null;
}

String _platformLabel(UpdatePlatform p, AppLocalizations t) => switch (p) {
      UpdatePlatform.android => t.adminPlatformAndroid,
      UpdatePlatform.web => t.adminPlatformWeb,
    };

class VersionPage extends StatelessWidget {
  const VersionPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('getVersionPolicy'),
        builder: (context, d, reload) => _VersionForm(
          api: api,
          minBuild: asMap(d['minBuild']),
          // Trang quản trị build cùng lúc với trang web của app, nên số bản
          // của chính nó là bản web mới nhất.
          webBuild: kAppBuildNumber,
          onSaved: reload,
        ),
      );
}

class _VersionForm extends StatefulWidget {
  const _VersionForm({
    required this.api,
    required this.minBuild,
    required this.webBuild,
    required this.onSaved,
  });
  final AdminApi api;
  final Map<String, dynamic> minBuild;
  final int webBuild;
  final VoidCallback onSaved;

  @override
  State<_VersionForm> createState() => _VersionFormState();
}

class _VersionFormState extends State<_VersionForm> {
  late final Map<UpdatePlatform, TextEditingController> _ctrl = {
    for (final p in UpdatePlatform.values)
      p: TextEditingController(
          text: '${minBuildFor({'minBuild': widget.minBuild}, p)}'),
  };
  bool _saving = false;
  bool _showErrors = false;

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = context.l10n;
    if (!_ctrl.values.every((c) => minBuildInputError(c.text, t) == null)) {
      setState(() => _showErrors = true);
      return;
    }
    final next = {
      for (final e in _ctrl.entries) e.key: int.parse(e.value.text.trim()),
    };
    final raised = [
      for (final e in next.entries)
        if (e.value > minBuildFor({'minBuild': widget.minBuild}, e.key))
          _platformLabel(e.key, t),
    ];
    final web = widget.webBuild;
    final webTooHigh = next[UpdatePlatform.web]! > web;
    if (raised.isNotEmpty) {
      final ok = await _confirm(
        context,
        title: t.adminForceUpdateTitle,
        message: [
          t.adminForceUpdateOldBuilds(raised.join(', ')),
          if (webTooHigh) t.adminForceUpdateWebTooHigh('$web'),
          t.adminForceUpdateAndroidNote,
        ].join('\n\n'),
        confirmLabel: t.commonSave,
        danger: webTooHigh,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    final ok = await _act(
      context,
      () => widget.api.run('setVersionPolicy', {
        'minBuild': {for (final e in next.entries) e.key.name: e.value},
      }),
      t.adminVersionSaved,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  Widget _row(UpdatePlatform p) {
    final c = _ctrl[p]!;
    final t = context.l10n;
    final err = _showErrors ? minBuildInputError(c.text, t) : null;
    final web = widget.webBuild;
    return AdminField(
      _platformLabel(p, t),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 140,
          child: TextField(
            key: ValueKey('min_build_${p.name}'),
            controller: c,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(isDense: true, errorText: err),
            onChanged: (_) {
              if (_showErrors) setState(() {});
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _muted(p == UpdatePlatform.web
                ? t.adminLatestWebBuild('$web')
                : t.adminPlayBuildHint),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PageHeader(
            title: context.l10n.adminAppVersion,
            subtitle: Text(
              context.l10n.adminVersionHelp,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            actions: [
              FilledButton(
                key: const ValueKey('version_save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? context.l10n.adminSaving : context.l10n.commonSave),
              ),
            ],
          ),
          AdminPanel(
            title: context.l10n.adminMinBuild,
            padded: true,
            child: Column(children: [
              for (final p in UpdatePlatform.values) _row(p),
            ]),
          ),
        ],
      );
}

// ---------------------------------------------------------------------------

/// Dựng lại bảng chỉ mục từng đợt (500 người, 100 nhà/họ mỗi đợt).
/// Dừng giữa chừng thì bấm "Chạy tiếp" để làm tiếp từ đợt đang dở.
class IndexPage extends StatefulWidget {
  const IndexPage({super.key, required this.api});
  final AdminApi api;

  @override
  State<IndexPage> createState() => _IndexPageState();
}

class _IndexPageState extends State<IndexPage> {
  String _stage = 'users';
  String _cursor = '';
  final Map<String, int> _done = {'users': 0, 'families': 0, 'clans': 0};
  bool _running = false;
  bool _finished = false;
  String? _error;

  Future<void> _run({bool restart = false}) async {
    if (restart) {
      _stage = 'users';
      _cursor = '';
      _done.updateAll((_, __) => 0);
      _finished = false;
    }
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      while (mounted) {
        final r = await widget.api
            .run('rebuildIndex', {'stage': _stage, 'cursor': _cursor});
        final n = (r['processed'] as num?)?.toInt() ?? 0;
        if (!mounted) return;
        setState(() {
          _done[_stage] = (_done[_stage] ?? 0) + n;
          _stage = r['stage'] as String? ?? _stage;
          _cursor = r['cursor'] as String? ?? '';
          _finished = r['done'] == true;
        });
        if (_finished) break;
      }
    } on AdminFailure catch (e) {
      if (mounted) setState(() => _error = e.messageVi);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.adminIndexLost);
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final started = _done.values.any((v) => v > 0) || _running;
    final paused = started && !_running && !_finished;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PageHeader(
          title: context.l10n.adminSearchIndex,
          subtitle: Text(
            context.l10n.adminIndexHelp,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          actions: [
            if (paused)
              FilledButton(onPressed: _run, child: Text(context.l10n.adminContinueRun)),
            OutlinedButton(
              onPressed: _running ? null : () => _run(restart: true),
              child: Text(context.l10n.adminRebuildFromStart),
            ),
          ],
        ),
        AdminPanel(
          title: _running
              ? context.l10n.adminBuilding
              : _finished
                  ? context.l10n.adminDone
                  : started
                      ? context.l10n.adminPaused
                      : context.l10n.adminNotRunYet,
          padded: true,
          child: Column(children: [
            AdminField(context.l10n.adminPeople, Text(_count(_done['users']!))),
            AdminField(context.l10n.adminKindFamily, Text(_count(_done['families']!))),
            AdminField(context.l10n.commonClan, Text(_count(_done['clans']!))),
            if (_running) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 3),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!,
                  style: const TextStyle(color: AdminColors.dangerFg)),
            ],
          ]),
        ),
      ],
    );
  }
}
