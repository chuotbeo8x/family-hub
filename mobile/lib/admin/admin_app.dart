/// Trang quản trị hệ thống Gia Ký (site riêng, chỉ chủ hệ thống dùng).
///
/// Một ô tìm chung cho người, nhà, dòng họ. Trang chi tiết nối sang nhau:
/// người -> nhà, họ của họ; nhà -> thành viên và các dòng họ liên quan;
/// họ -> thành viên và các nhà trong họ.
///
/// Chỉ xem thông tin khung: tài khoản, nhà, dòng họ, ai quản trị, gói.
/// Không xem nội dung bên trong nhà/họ.
library;

import 'package:flutter/material.dart';

import '../core/app_build.dart';
import '../core/auth/auth_service.dart';
import '../core/cloud/app_update_policy.dart';
import '../core/l10n/app_locale.dart';
import 'admin_api.dart';
import 'admin_theme.dart';

const Map<String, String> planLabels = {
  'free': 'Miễn phí',
  'plus': 'Mở rộng',
};

/// Ngày giờ ISO -> "08/12/2026 10:05" (giờ máy). Rỗng thì "Chưa có".
String formatAdminTime(String iso) {
  final t = DateTime.tryParse(iso);
  if (t == null) return 'Chưa có';
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}

String _providerText(List<dynamic> providers) {
  final names = providers.map((p) => switch (p) {
        'google.com' => 'Google',
        'password' => 'Email',
        _ => p.toString(),
      });
  return names.isEmpty ? 'Mã ghép máy' : names.join(', ');
}

String _levelText(String level) => switch (level) {
      'admin' => 'Quản trị',
      'manager' => 'Quản lý',
      'senior' => 'Ông/Bà',
      'viewer' => 'Chỉ xem',
      _ => 'Thành viên',
    };

String _kindText(String kind) => kind == 'families' ? 'Nhà' : 'Dòng họ';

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
  String get label;
}

class OverviewPlace extends AdminPlace {
  const OverviewPlace();
  @override
  String get label => 'Tổng quan';
}

/// Bộ lọc của trang Tìm.
const Map<String, String> searchTypes = {
  'all': 'Tất cả',
  'users': 'Người',
  'families': 'Nhà',
  'clans': 'Dòng họ',
  'disabled': 'Đang khoá',
  'noAdmin': 'Chưa có quản trị',
};

class SearchPlace extends AdminPlace {
  const SearchPlace(this.query, [this.type = 'all']);
  final String query;
  final String type;
  @override
  String get label => query.isNotEmpty
      ? 'Tìm "$query"'
      : type == 'all'
          ? 'Tìm'
          : searchTypes[type] ?? 'Tìm';
}

class LoginConfigPlace extends AdminPlace {
  const LoginConfigPlace();
  @override
  String get label => 'Đăng nhập';
}

class LimitsPlace extends AdminPlace {
  const LimitsPlace();
  @override
  String get label => 'Giới hạn miễn phí';
}

class VersionPlace extends AdminPlace {
  const VersionPlace();
  @override
  String get label => 'Phiên bản app';
}

class IndexPlace extends AdminPlace {
  const IndexPlace();
  @override
  String get label => 'Dữ liệu tìm kiếm';
}

class AuditPlace extends AdminPlace {
  const AuditPlace();
  @override
  String get label => 'Nhật ký';
}

class UserPlace extends AdminPlace {
  const UserPlace(this.uid, this.name);
  final String uid;
  final String name;
  @override
  String get label => name.isEmpty ? 'Tài khoản' : name;
}

class SpacePlace extends AdminPlace {
  const SpacePlace(this.kind, this.id, this.name);
  final String kind;
  final String id;
  final String name;
  @override
  String get label => name.isEmpty ? _kindText(kind) : name;
}

/// Một mục ở thanh bên. Thêm chức năng mới: thêm một dòng vào
/// [adminSections] (và một trang), không sửa khung.
class AdminSection {
  const AdminSection(this.group, this.label, this.icon, this.root);

  /// Tên nhóm; null là nhóm đầu không tiêu đề.
  final String? group;
  final String label;
  final IconData icon;
  final AdminPlace root;
}

/// Khung trang quản trị, xem docs/quan-tri-he-thong-quy-hoach.md.
/// Mục chưa làm thì chưa thêm vào đây.
const adminSections = [
  AdminSection(
      null, 'Tổng quan', Icons.space_dashboard_outlined, OverviewPlace()),
  AdminSection(null, 'Tìm', Icons.search_rounded, SearchPlace('')),
  AdminSection(
      'Cấu hình', 'Đăng nhập', Icons.login_rounded, LoginConfigPlace()),
  AdminSection('Cấu hình', 'Giới hạn miễn phí', Icons.tune_rounded,
      LimitsPlace()),
  AdminSection('Cấu hình', 'Phiên bản app', Icons.system_update_rounded,
      VersionPlace()),
  AdminSection('Hệ thống', 'Dữ liệu tìm kiếm', Icons.manage_search_rounded,
      IndexPlace()),
  AdminSection('Hệ thống', 'Nhật ký', Icons.history_rounded, AuditPlace()),
];

typedef AdminOpen = void Function(AdminPlace place);

// ---------------------------------------------------------------------------

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.auth, required this.api});
  final AuthService auth;
  final AdminApi api;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gia Ký · Quản trị hệ thống',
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

  @override
  void initState() {
    super.initState();
    _setUser(widget.auth.currentUser);
    widget.auth.userChanges.listen((u) {
      if (mounted && u?.uid != _user?.uid) setState(() => _setUser(u));
    });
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
        Text('Quản trị hệ thống', style: text.headlineSmall),
        const SizedBox(height: 4),
        Text('Chỉ dành cho chủ hệ thống Gia Ký.', style: text.bodySmall),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _signIn,
          child: const Text('Đăng nhập bằng Google'),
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
                  : 'Tài khoản ${user.email ?? user.uid} không có quyền quản trị hệ thống.',
            ),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: _signOut, child: const Text('Đăng xuất')),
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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Row(children: [
              AdminLogo(),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Gia Ký',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Colors.white)),
                    Text('Quản trị hệ thống',
                        style: TextStyle(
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
                child: Text(adminSections[i].group!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF98A2B3))),
              ),
            item(
                adminSections[i].icon,
                adminSections[i].label,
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
                tooltip: 'Đăng xuất',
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
              tooltip: 'Mục',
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
                  decoration: const InputDecoration(
                    hintText: 'Tìm người, nhà, dòng họ: tên, email hoặc mã',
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
              Text(_stack[i].label,
                  style:
                      const TextStyle(fontSize: 13, color: AdminColors.muted))
            else
              AdminLink(_stack[i].label,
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
                        : 'Không tải được. Kiểm tra mạng rồi thử lại.')),
                OutlinedButton(
                    onPressed: _reload, child: const Text('Thử lại')),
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
            child: const Text('Huỷ')),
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

AdminBadge _planBadge(String plan, String until) => plan == 'plus'
    ? AdminBadge(
        until.isEmpty
            ? planLabels['plus']!
            : '${planLabels['plus']} đến $until',
        tone: AdminTone.warn)
    : AdminBadge(planLabels[plan] ?? plan);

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
            ('Tài khoản', n('users')),
            ('Hoạt động 7 ngày', n('activeUsers7d')),
            ('Đang khoá', n('disabledUsers')),
            ('Nhà', n('families')),
            ('Dòng họ', n('clans')),
          ];
          final todo = [
            if (d['indexStale'] == true)
              (
                'Dữ liệu tìm kiếm chưa dựng hoặc bị lệch. Ô tìm và các con số có thể thiếu.',
                'Dựng lại',
                const IndexPlace() as AdminPlace,
                AdminTone.warn,
              ),
            if (n('spacesWithoutAdmin') > 0)
              (
                '${n('spacesWithoutAdmin')} nhà hoặc họ chưa có quản trị.',
                'Xem',
                const SearchPlace('', 'noAdmin'),
                AdminTone.danger,
              ),
            if (n('disabledUsers') > 0)
              (
                '${n('disabledUsers')} tài khoản đang khoá.',
                'Xem',
                const SearchPlace('', 'disabled'),
                AdminTone.neutral,
              ),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _PageHeader(title: 'Tổng quan'),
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
                title: 'Cần xử lý',
                child: todo.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Không có việc gì cần xử lý.',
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
    this.empty = 'Không có kết quả.',
  });
  final Future<Map<String, dynamic>> Function(String? cursor) load;
  final List<AdminColumn> columns;
  final List<Widget> Function(Map<String, dynamic> item) row;
  final void Function(Map<String, dynamic> item)? onTap;
  final Widget? Function(Map<String, dynamic> item)? trailing;
  final String empty;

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
            : 'Không tải được. Kiểm tra mạng rồi thử lại.';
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
        empty: widget.empty,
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
                    'Đang xem ${_count(_items.length)} trên ${_count(_total)}',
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
                    ? 'Đang tải'
                    : _error != null
                        ? 'Thử lại'
                        : 'Tải thêm'),
              ),
          ]),
        ),
      ],
    ]);
  }
}

// Cột và dòng dùng chung cho bảng người, bảng nhà/họ.

const _userColumns = [
  AdminColumn('Tên', flex: 3),
  AdminColumn('Email', flex: 4, minWidth: 620),
  AdminColumn('Nhà', flex: 3, minWidth: 480),
  AdminColumn('Dòng họ', flex: 3, minWidth: 760),
  AdminColumn('Hoạt động', flex: 3, minWidth: 860),
];

List<Widget> _userRow(Map<String, dynamic> u, AdminOpen open) {
  Widget space(String kind) {
    final id = _s(u[kind == 'families' ? 'familyId' : 'clanId']);
    final name = _s(u[kind == 'families' ? 'familyName' : 'clanName']);
    if (id.isEmpty) return _muted('Chưa vào');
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
        const AdminBadge('Đang khoá', tone: AdminTone.danger),
      ],
    ]),
    _muted(_s(u['email'])),
    space('families'),
    space('clans'),
    _muted(formatAdminTime(_s(u['lastActiveAt']))),
  ];
}

void Function(Map<String, dynamic>) _openUser(AdminOpen open) =>
    (u) => open(UserPlace(_s(u['uid']), _s(u['name'])));

const _spaceColumns = [
  AdminColumn('Tên', flex: 4),
  AdminColumn('Loại', flex: 2, minWidth: 520),
  AdminColumn('Số người', flex: 2),
  AdminColumn('Gói', flex: 3, minWidth: 640),
];

List<Widget> _spaceRow(Map<String, dynamic> s) => [
      Row(children: [
        Flexible(
            child: Text(_nameOr(s, 'id'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500))),
        if (s['adminCount'] == 0) ...[
          const SizedBox(width: 8),
          const AdminBadge('Chưa có quản trị', tone: AdminTone.danger),
        ],
      ]),
      _muted(_kindText(_s(s['kind']))),
      _muted('${s['memberCount'] ?? 0}'),
      Align(
        alignment: Alignment.centerLeft,
        child: _planBadge(_s(s['plan']).ifEmpty('free'), _s(s['planUntil'])),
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

  Widget _filters() => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in searchTypes.entries)
            _FilterChip(
              label: e.value,
              selected: e.key == type,
              onTap: () => replace(SearchPlace(query, e.key)),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final header = _PageHeader(
      title: query.isEmpty ? 'Tìm' : 'Kết quả cho "$query"',
      subtitle: Text(
        query.isEmpty
            ? 'Gõ vào ô tìm ở trên: tên, email hoặc mã. Không dấu cũng được.'
            : 'Tìm theo tên, email hoặc mã, không cần dấu.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
    if (type != 'all') {
      final users = type == 'users' || type == 'disabled';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          _filters(),
          AdminPanel(
            child: AdminPagedTable(
              load: (cursor) => api.run('search', {
                'query': query,
                'type': type,
                if (cursor != null) 'cursor': cursor,
              }),
              columns: users ? _userColumns : _spaceColumns,
              row: users ? (u) => _userRow(u, open) : _spaceRow,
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
                ? AdminLink('Xem tất cả',
                    onTap: () => replace(SearchPlace(query, key)))
                : null,
            child: AdminTable(
              columns: users ? _userColumns : _spaceColumns,
              empty: 'Không có kết quả.',
              rows: [
                for (final it in items)
                  users ? _userRow(it, open) : _spaceRow(it),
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
            _filters(),
            section('users', 'Người', true),
            _gap,
            section('families', 'Nhà', false),
            _gap,
            section('clans', 'Dòng họ', false),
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
                  title: 'Khoá tài khoản này?',
                  message:
                      'Người này bị đăng xuất khỏi mọi máy và không đăng nhập lại được cho tới khi mở khoá.',
                  confirmLabel: 'Khoá',
                );
            if (!ok || !context.mounted) return;
            if (await _act(
                context,
                () => api.run(
                    'setUserDisabled', {'uid': uid, 'disabled': !disabled}),
                disabled ? 'Đã mở khoá.' : 'Đã khoá.')) {
              reload();
            }
          }

          Future<void> delete() async {
            final ok = await _confirm(
              context,
              title: 'Xoá hẳn tài khoản này?',
              message:
                  'Người này rời nhà và họ, mất dữ liệu riêng (Két, thiết bị) và tài khoản đăng nhập. Không hoàn tác được.',
              confirmLabel: 'Xoá',
              danger: true,
            );
            if (!ok || !context.mounted) return;
            if (await _act(context, () => api.run('deleteUser', {'uid': uid}),
                'Đã xoá tài khoản.')) {
              onDeleted();
            }
          }

          Future<void> changeUserPlan() async {
            final picked = await _pickPlanDialog(
              context,
              title: 'Đổi gói tài khoản',
              note:
                  'Gói áp dụng cho tài khoản này; mọi Nhà và Dòng họ mà tài khoản làm quản trị sẽ tự động hưởng gói theo.',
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
                'Đã đổi gói tài khoản và đồng bộ Nhà/Họ quản trị.')) {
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
              AdminBadge(_levelText(_s(s['level']))),
              if (spPlan.isNotEmpty) ...[
                const SizedBox(width: 6),
                _planBadge(spPlan, _s(s['planUntil'])),
              ],
            ]);
          }

          Widget belong(String kind, Object? raw) {
            final s = asMap(raw);
            if (s.isEmpty) return _muted('Chưa vào');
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
                title: _nameOr(u, 'email').ifEmpty('Chưa đặt tên'),
                subtitle: Text(_s(u['email']).ifEmpty('Không có email'),
                    style: Theme.of(context).textTheme.bodySmall),
                badges: [
                  _planBadge(_s(d['plan']).ifEmpty('free'), _s(d['planUntil'])),
                  if (disabled)
                    const AdminBadge('Đang khoá', tone: AdminTone.danger)
                  else
                    const AdminBadge('Hoạt động', tone: AdminTone.ok),
                  if (d['sysAdmin'] == true)
                    const AdminBadge('Quản trị hệ thống'),
                ],
                actions: [
                  OutlinedButton(
                    onPressed: changeUserPlan,
                    child: const Text('Đổi gói tài khoản'),
                  ),
                  if (!isSelf) ...[
                    OutlinedButton(
                      onPressed: toggleLock,
                      child: Text(disabled ? 'Mở khoá' : 'Khoá tài khoản'),
                    ),
                    OutlinedButton(
                      onPressed: () => _act(
                          context,
                          () => api.run('revokeSessions', {'uid': uid}),
                          'Đã đăng xuất mọi máy.'),
                      child: const Text('Đăng xuất mọi máy'),
                    ),
                    OutlinedButton(
                      style: _dangerOutline,
                      onPressed: delete,
                      child: const Text('Xoá tài khoản'),
                    ),
                  ],
                ],
              ),
              if (isSelf)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                      'Đây là tài khoản của bạn: không khoá, không xoá ở đây.',
                      style: TextStyle(color: AdminColors.muted)),
                ),
              AdminPanel(
                title: 'Thuộc về',
                padded: true,
                child: Column(children: [
                  AdminField(
                    'Nhà',
                    familyList.isEmpty
                        ? _muted('Chưa vào')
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
                  AdminField('Dòng họ', belong('clans', d['clan'])),
                ]),
              ),
              _gap,
              AdminPanel(
                title: 'Tài khoản',
                padded: true,
                child: Column(children: [
                  AdminField(
                      'Đăng nhập bằng',
                      Text(_providerText(
                          u['providers'] as List<dynamic>? ?? const []))),
                  AdminField(
                      'Tạo lúc', Text(formatAdminTime(_s(u['createdAt'])))),
                  AdminField('Hoạt động gần nhất',
                      Text(formatAdminTime(_s(u['lastActiveAt'])))),
                  AdminField('Mã tài khoản',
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
                for (final e in planLabels.entries)
                  RadioListTile<String>(
                    value: e.key,
                    contentPadding: EdgeInsets.zero,
                    activeColor: AdminColors.ink,
                    title: Text(e.value),
                  ),
              ]),
            ),
            if (plan != 'free')
              Row(children: [
                Expanded(
                    child: Text(until.isEmpty ? 'Không hạn' : 'Đến $until')),
                OutlinedButton(
                  child: const Text('Chọn ngày'),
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
              child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Lưu')),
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
      title: 'Đổi gói riêng cho ${_kindText(kind).toLowerCase()}',
      note:
          'Mặc định gói ăn theo tài khoản quản trị. Chỉ dùng ở đây khi cần ghi đè riêng cho ${_kindText(kind).toLowerCase()} này.',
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
        'Đã đổi gói.')) {
      reload();
    }
  }

  Future<void> _grantAdmin(
      BuildContext context, Map<String, dynamic> m, VoidCallback reload) async {
    final ok = await _confirm(
      context,
      title: 'Cho ${_nameOr(m, 'uid')} làm quản trị?',
      message:
          'Dùng khi quản trị cũ không còn dùng app. Người này sẽ có toàn quyền trong ${kind == 'families' ? 'nhà' : 'họ'}.',
      confirmLabel: 'Trao quyền',
    );
    if (!ok || !context.mounted) return;
    if (await _act(
        context,
        () =>
            api.run('setSpaceAdmin', {'kind': kind, 'id': id, 'uid': m['uid']}),
        'Đã trao quyền quản trị.')) {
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
                title: _s(d['name']).ifEmpty(_kindText(kind)),
                subtitle: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${_kindText(kind)}, mã ',
                      style: Theme.of(context).textTheme.bodySmall),
                  TextSpan(text: id, style: adminMonoStyle),
                ])),
                badges: [
                  _planBadge(plan, _s(d['planUntil'])),
                  if (plan == 'plus' && planSource == 'account')
                    const AdminBadge('Theo tài khoản quản trị')
                  else if (plan == 'plus' && planSource == 'manual')
                    const AdminBadge('Ghi đè riêng'),
                  if (admins == 0)
                    const AdminBadge('Chưa có quản trị',
                        tone: AdminTone.danger),
                ],
                actions: [
                  OutlinedButton(
                    onPressed: () => _changePlan(context, d, reload),
                    child: const Text('Đổi gói'),
                  ),
                ],
              ),
              AdminPanel(
                title: 'Thành viên (${_count(memberCount)})',
                child: AdminPagedTable(
                  load: (cursor) => api.run('spaceMembers', {
                    'kind': kind,
                    'id': id,
                    if (cursor != null) 'cursor': cursor,
                  }),
                  columns: const [
                    AdminColumn('Tên', flex: 3),
                    AdminColumn('Email', flex: 4, minWidth: 600),
                    AdminColumn('Vai trò', flex: 2),
                  ],
                  empty: 'Chưa có thành viên.',
                  row: (m) => [
                    AdminLink(_nameOr(m, 'uid'),
                        onTap: () =>
                            open(UserPlace(_s(m['uid']), _s(m['name'])))),
                    _muted(_s(m['email'])),
                    m['level'] == 'admin'
                        ? const AdminBadge('Quản trị', tone: AdminTone.ok)
                        : _muted(_levelText(_s(m['level']))),
                  ],
                  trailing: (m) => m['level'] == 'admin'
                      ? null
                      : PopupMenuButton<String>(
                          tooltip: 'Thêm',
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(28, 24),
                            fixedSize: const Size(28, 24),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.more_vert_rounded,
                              size: 18, color: AdminColors.muted),
                          onSelected: (_) => _grantAdmin(context, m, reload),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'admin',
                                child: Text('Trao quyền quản trị')),
                          ],
                        ),
                ),
              ),
              _gap,
              AdminPanel(
                title: kind == 'families'
                    ? 'Dòng họ liên quan (${related.length})'
                    : 'Các nhà trong họ (${related.length})',
                child: AdminTable(
                  columns: [
                    const AdminColumn('Tên', flex: 3),
                    AdminColumn(
                        kind == 'families'
                            ? 'Người của nhà này trong họ'
                            : 'Người của họ trong nhà này',
                        flex: 3),
                  ],
                  empty: kind == 'families'
                      ? 'Chưa ai trong nhà này vào dòng họ nào.'
                      : 'Chưa ai trong họ này vào nhà nào.',
                  footer: d['relatedCapped'] == true
                      ? 'Tính trên 5.000 người đầu.'
                      : null,
                  rows: [
                    for (final r in related)
                      [
                        AdminLink(_nameOr(r, 'id'),
                            onTap: () => open(SpacePlace(
                                otherKind, _s(r['id']), _s(r['name'])))),
                        _muted('${r['count'] ?? 0} người'),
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

  static String actionText(String a) => switch (a) {
        'setConfig' => 'Đổi cấu hình',
        'disableUser' => 'Khoá tài khoản',
        'enableUser' => 'Mở khoá tài khoản',
        'revokeSessions' => 'Đăng xuất mọi máy',
        'deleteUser' => 'Xoá tài khoản',
        'setSpaceAdmin' => 'Trao quyền quản trị',
        'setUserPlan' => 'Đổi gói tài khoản',
        'setSpacePlan' => 'Đổi gói nhà/họ',
        'rebuildIndex' => 'Dựng lại dữ liệu tìm kiếm',
        'setLimits' => 'Đổi giới hạn miễn phí',
        'setVersionPolicy' => 'Đổi bản tối thiểu',
        'recountUsage' => 'Đếm lại số đã dùng',
        'recountAllUsage' => 'Đếm lại số đã dùng (tất cả)',
        _ => a,
      };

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
          title: 'Nhật ký',
          subtitle: Text('Mọi thao tác ở trang này, mới nhất ở trên.',
              style: Theme.of(context).textTheme.bodySmall),
        ),
        AdminPanel(
          child: AdminPagedTable(
            load: (cursor) => api.run('auditLog', {
              if (cursor != null) 'cursor': cursor,
            }),
            columns: const [
              AdminColumn('Lúc', flex: 2),
              AdminColumn('Thao tác', flex: 2),
              AdminColumn('Đối tượng', flex: 3, minWidth: 520),
              AdminColumn('Chi tiết', flex: 3, minWidth: 760),
            ],
            empty: 'Chưa có thao tác nào.',
            row: (e) => [
              _muted(formatAdminTime(DateTime.fromMillisecondsSinceEpoch(
                      (e['atMs'] as num?)?.toInt() ?? 0)
                  .toIso8601String())),
              _cell(actionText(_s(e['action']))),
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
            const _PageHeader(title: 'Đăng nhập'),
            AdminPanel(
              title: 'Trang web',
              padded: true,
              child: Row(children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Web chỉ đăng nhập bằng QR',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      SizedBox(height: 2),
                      Text(
                        'Bật: trang web chỉ hiện mã QR, quét bằng app để vào. Tắt: web có đăng nhập Google, email như thường.',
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
                          ? 'Đã bật chỉ đăng nhập bằng QR.'
                          : 'Đã tắt chỉ đăng nhập bằng QR.',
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
const Map<String, Map<String, String>> limitLabels = {
  'free': {
    'familyMembers': 'Người dùng mỗi nhà',
    'familyStorageMb': 'Ảnh mỗi nhà (MB)',
    'clanMembers': 'Người dùng mỗi họ',
    'clanPersons': 'Người trên gia phả mỗi họ',
    'clanStorageMb': 'Ảnh mỗi họ (MB)',
    'familyGenerations': 'Số đời sơ đồ của nhà',
  },
  'plus': {
    'familyMembers': 'Người dùng mỗi nhà',
    'familyStorageMb': 'Ảnh mỗi nhà (MB)',
    'clanMembers': 'Người dùng mỗi họ',
    'clanPersons': 'Người trên gia phả mỗi họ',
    'clanStorageMb': 'Ảnh mỗi họ (MB)',
    'familyGenerations': 'Số đời sơ đồ của nhà',
  },
  'account': {
    'familiesCreated': 'Số nhà được tạo',
    'clansCreated': 'Số họ được tạo',
    'vaultDocs': 'Giấy tờ Két',
    'vaultStorageMb': 'Dung lượng Két (MB)',
  },
};

const Map<String, String> _limitGroupTitles = {
  'free': 'Nhà, họ miễn phí',
  'plus': 'Nhà, họ đã bật gói',
  'account': 'Mỗi tài khoản',
};

/// Kiểm một ô số: số nguyên từ -1 (không giới hạn) trở lên. Sai thì trả câu báo.
String? limitInputError(String raw) {
  final v = int.tryParse(raw.trim());
  if (v == null) return 'Nhập số nguyên';
  if (v < -1) return 'Nhỏ nhất là -1 (không giới hạn)';
  if (v > 10000000) return 'Số quá lớn';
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
    for (final g in limitLabels.entries)
      g.key: {
        for (final key in g.value.keys)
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
      'Đã lưu. Số mới có hiệu lực ngay.',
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
          if (mounted) setState(() => _countNote = 'Đã đếm lại xong.');
          break;
        }
        stage = r['stage'] as String? ?? stage;
        cursor = r['cursor'] as String? ?? '';
        if (mounted) {
          setState(() => _countNote = 'Đang đếm ${switch (stage) {
                'families' => 'nhà',
                'clans' => 'dòng họ',
                _ => 'tài khoản',
              }}…');
        }
      }
    } on AdminFailure catch (e) {
      if (mounted) setState(() => _countNote = e.messageVi);
    } catch (_) {
      if (mounted) {
        setState(() => _countNote = 'Mất kết nối giữa chừng. Bấm đếm lại.');
      }
    } finally {
      if (mounted) setState(() => _counting = false);
    }
  }

  Widget _row(String group, String key, String label) {
    final c = _ctrl[group]![key]!;
    final def = widget.defaults[group]?[key];
    final err = _showErrors ? limitInputError(c.text) : null;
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
                ? 'Mặc định ${def ?? '-'} · app chưa dùng số này'
                : 'Mặc định ${def ?? '-'}'),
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
            title: 'Giới hạn miễn phí',
            subtitle: Text(
              'Đổi số rồi bấm Lưu, có hiệu lực ngay, không cần cập nhật app. -1 là không giới hạn.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            actions: [
              FilledButton(
                key: const ValueKey('limits_save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Đang lưu…' : 'Lưu'),
              ),
            ],
          ),
          for (final g in limitLabels.entries) ...[
            AdminPanel(
              title: _limitGroupTitles[g.key],
              padded: true,
              child: Column(children: [
                for (final e in g.value.entries) _row(g.key, e.key, e.value),
              ]),
            ),
            _gap,
          ],
          AdminPanel(
            title: 'Số đã dùng',
            padded: true,
            child: Row(children: [
              Expanded(
                child: Text(
                  _countNote ??
                      'Máy chủ tự đếm khi có thay đổi. Đếm lại khi mới bật giới hạn hoặc thấy số lệch.',
                  style:
                      const TextStyle(fontSize: 13, color: AdminColors.muted),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: _counting ? null : _recountAll,
                child: Text(_counting ? 'Đang đếm…' : 'Đếm lại tất cả'),
              ),
            ]),
          ),
        ],
      );
}

// ---------------------------------------------------------------------------

/// Ô số bản tối thiểu: số nguyên từ 0 (0 = không buộc cập nhật).
String? minBuildInputError(String raw) {
  final v = int.tryParse(raw.trim());
  if (v == null) return 'Nhập số nguyên';
  if (v < 0) return 'Nhỏ nhất là 0 (không buộc)';
  if (v > 2100000000) return 'Số quá lớn';
  return null;
}

const Map<UpdatePlatform, String> _platformLabels = {
  UpdatePlatform.android: 'App Android',
  UpdatePlatform.web: 'Trang web',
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
    if (!_ctrl.values.every((c) => minBuildInputError(c.text) == null)) {
      setState(() => _showErrors = true);
      return;
    }
    final next = {
      for (final e in _ctrl.entries) e.key: int.parse(e.value.text.trim()),
    };
    final raised = [
      for (final e in next.entries)
        if (e.value > minBuildFor({'minBuild': widget.minBuild}, e.key))
          _platformLabels[e.key]!,
    ];
    final web = widget.webBuild;
    final webTooHigh = next[UpdatePlatform.web]! > web;
    if (raised.isNotEmpty) {
      final ok = await _confirm(
        context,
        title: 'Buộc cập nhật?',
        message: [
          'Ai đang dùng bản cũ hơn số mới (${raised.join(', ')}) sẽ không vào được app tới khi cập nhật.',
          if (webTooHigh)
            'Trang web mới nhất mới là bản $web: đặt cao hơn thì mọi người dùng web bị chặn.',
          'Chỉ đặt số Android khi bản đó đã lên Google Play.',
        ].join('\n\n'),
        confirmLabel: 'Lưu',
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
      'Đã lưu. App đang mở cũng nhận số mới ngay.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  Widget _row(UpdatePlatform p) {
    final c = _ctrl[p]!;
    final err = _showErrors ? minBuildInputError(c.text) : null;
    final web = widget.webBuild;
    return AdminField(
      _platformLabels[p]!,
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
                ? 'Bản web mới nhất: $web'
                : 'Bản trên Google Play: xem Play Console'),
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
            title: 'Phiên bản app',
            subtitle: Text(
              'Máy đang chạy bản thấp hơn số này sẽ phải cập nhật mới dùng tiếp. '
              '0 là không buộc. Số bản là số sau dấu + trong mobile/pubspec.yaml (1.0.0+5 là bản 5).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            actions: [
              FilledButton(
                key: const ValueKey('version_save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Đang lưu…' : 'Lưu'),
              ),
            ],
          ),
          AdminPanel(
            title: 'Bản tối thiểu',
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
        setState(() => _error = 'Mất kết nối giữa chừng. Bấm Chạy tiếp.');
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
          title: 'Dữ liệu tìm kiếm',
          subtitle: Text(
            'Bảng riêng để tìm và đếm nhanh. Tự cập nhật khi có thay đổi. Dựng lại khi mới cài, hoặc khi Tổng quan báo lệch.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          actions: [
            if (paused)
              FilledButton(onPressed: _run, child: const Text('Chạy tiếp')),
            OutlinedButton(
              onPressed: _running ? null : () => _run(restart: true),
              child: const Text('Dựng lại từ đầu'),
            ),
          ],
        ),
        AdminPanel(
          title: _running
              ? 'Đang dựng'
              : _finished
                  ? 'Đã xong'
                  : started
                      ? 'Đang dừng'
                      : 'Chưa chạy lần nào trong phiên này',
          padded: true,
          child: Column(children: [
            AdminField('Người', Text(_count(_done['users']!))),
            AdminField('Nhà', Text(_count(_done['families']!))),
            AdminField('Dòng họ', Text(_count(_done['clans']!))),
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
