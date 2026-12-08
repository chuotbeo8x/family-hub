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

import '../core/auth/auth_service.dart';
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

class SearchPlace extends AdminPlace {
  const SearchPlace(this.query);
  final String query;
  @override
  String get label => query.isEmpty ? 'Tìm' : 'Tìm "$query"';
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

  void _back(int depth) => setState(() {
        _stack = _stack.sublist(0, depth + 1);
        _gen++;
      });

  void _runSearch() => _reset(SearchPlace(_search.text.trim()));

  Widget _page(AdminPlace p) => switch (p) {
        OverviewPlace() => OverviewPage(api: widget.api, open: _open),
        SearchPlace(:final query) =>
          SearchPage(api: widget.api, query: query, open: _open),
        AuditPlace() => AuditPage(api: widget.api),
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
          item(Icons.space_dashboard_outlined, 'Tổng quan',
              const OverviewPlace(), root is OverviewPlace),
          item(Icons.search_rounded, 'Tìm', const SearchPlace(''),
              root is SearchPlace),
          item(Icons.history_rounded, 'Nhật ký', const AuditPlace(),
              root is AuditPlace),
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
                Text(label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : AdminColors.sidebarText,
                    )),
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

  void _reload() {
    setState(() {
      _future = widget.load();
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
          return widget.builder(context, snap.data!, _reload);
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
          final stats = [
            ('Tài khoản', d['users']),
            ('Hoạt động 7 ngày', d['activeUsers7d']),
            ('Đang khoá', d['disabledUsers']),
            ('Nhà', d['families']),
            ('Dòng họ', d['clans']),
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
                            Text('${stats[i].$2 ?? 0}',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w600,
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
                title: 'Cấu hình',
                padded: true,
                child: Row(children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Web chỉ đăng nhập bằng QR',
                            style: TextStyle(fontWeight: FontWeight.w500)),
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
              _gap,
              AdminPanel(
                title: 'Người mới hoạt động',
                trailing: AdminLink('Xem tất cả',
                    onTap: () => open(const SearchPlace(''))),
                child: _Loader(
                  load: () => api.run('search', {'query': ''}),
                  builder: (context, s, _) => _UsersTable(
                      users: asMapList(s['users']).take(8).toList(),
                      open: open),
                ),
              ),
            ],
          );
        },
      );
}

// ---------------------------------------------------------------------------

class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    required this.api,
    required this.query,
    required this.open,
  });
  final AdminApi api;
  final String query;
  final AdminOpen open;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('search', {'query': query}),
        builder: (context, d, _) {
          final users = asMapList(d['users']);
          final fams = asMapList(d['families']);
          final clans = asMapList(d['clans']);
          String count(String label, int shown, Object? total) {
            final t = total is int ? total : shown;
            return t > shown ? '$label ($shown trên $t)' : '$label ($t)';
          }

          Widget spaces(String kind, List<Map<String, dynamic>> list) =>
              AdminTable(
                columns: const [
                  AdminColumn('Tên', flex: 3),
                  AdminColumn('Số người', flex: 1),
                  AdminColumn('Mã', flex: 2, minWidth: 560),
                ],
                empty: 'Không có kết quả.',
                rows: [
                  for (final s in list)
                    [
                      _cell(_nameOr(s, 'id')),
                      _muted('${s['memberCount'] ?? 0}'),
                      Text(_s(s['id']),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: adminMonoStyle),
                    ],
                ],
                onTap: (i) => open(
                    SpacePlace(kind, _s(list[i]['id']), _s(list[i]['name']))),
              );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageHeader(
                title: query.isEmpty ? 'Tìm' : 'Kết quả cho "$query"',
                subtitle: Text(
                  query.isEmpty
                      ? 'Gõ vào ô tìm ở trên. Không dấu cũng được.'
                      : 'Tìm theo tên, email hoặc mã, không cần dấu.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              AdminPanel(
                title: count('Người', users.length, d['userTotal']),
                child: _UsersTable(users: users, open: open),
              ),
              _gap,
              AdminPanel(
                title: count('Nhà', fams.length, d['familyTotal']),
                child: spaces('families', fams),
              ),
              _gap,
              AdminPanel(
                title: count('Dòng họ', clans.length, d['clanTotal']),
                child: spaces('clans', clans),
              ),
            ],
          );
        },
      );
}

/// Bảng người: tên, email, nhà, họ (bấm sang được), lần hoạt động cuối.
class _UsersTable extends StatelessWidget {
  const _UsersTable({required this.users, required this.open});
  final List<Map<String, dynamic>> users;
  final AdminOpen open;

  @override
  Widget build(BuildContext context) {
    Widget space(String kind, Map<String, dynamic> u) {
      final id = _s(u[kind == 'families' ? 'familyId' : 'clanId']);
      final name = _s(u[kind == 'families' ? 'familyName' : 'clanName']);
      if (id.isEmpty) return _muted('Chưa vào');
      return AdminLink(name.isEmpty ? id : name,
          onTap: () => open(SpacePlace(kind, id, name)));
    }

    return AdminTable(
      columns: const [
        AdminColumn('Tên', flex: 3),
        AdminColumn('Email', flex: 4, minWidth: 620),
        AdminColumn('Nhà', flex: 3, minWidth: 480),
        AdminColumn('Dòng họ', flex: 3, minWidth: 760),
        AdminColumn('Hoạt động', flex: 3, minWidth: 860),
      ],
      empty: 'Không có kết quả.',
      rows: [
        for (final u in users)
          [
            Row(children: [
              Flexible(child: _cell(_nameOr(u, 'email').ifEmpty(_s(u['uid'])))),
              if (u['disabled'] == true) ...[
                const SizedBox(width: 8),
                const AdminBadge('Đang khoá', tone: AdminTone.danger),
              ],
            ]),
            _muted(_s(u['email'])),
            space('families', u),
            space('clans', u),
            _muted(formatAdminTime(_s(u['lastActiveAt']))),
          ],
      ],
      onTap: (i) => open(UserPlace(_s(users[i]['uid']), _s(users[i]['name']))),
    );
  }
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

          Widget belong(String kind, Object? raw) {
            final s = asMap(raw);
            if (s.isEmpty) return _muted('Chưa vào');
            return Row(children: [
              Flexible(
                child: AdminLink(_nameOr(s, 'id'),
                    onTap: () =>
                        open(SpacePlace(kind, _s(s['id']), _s(s['name'])))),
              ),
              const SizedBox(width: 8),
              AdminBadge(_levelText(_s(s['level']))),
            ]);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageHeader(
                title: _nameOr(u, 'email').ifEmpty('Chưa đặt tên'),
                subtitle: Text(_s(u['email']).ifEmpty('Không có email'),
                    style: Theme.of(context).textTheme.bodySmall),
                badges: [
                  if (disabled)
                    const AdminBadge('Đang khoá', tone: AdminTone.danger)
                  else
                    const AdminBadge('Hoạt động', tone: AdminTone.ok),
                  if (d['sysAdmin'] == true)
                    const AdminBadge('Quản trị hệ thống'),
                ],
                actions: isSelf
                    ? const []
                    : [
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
                  AdminField('Nhà', belong('families', d['family'])),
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
    var plan = _s(d['plan']).ifEmpty('free');
    var until = _s(d['planUntil']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Đổi gói'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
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
    if (ok != true || !context.mounted) return;
    if (await _act(
        context,
        () => api.run('setSpacePlan',
            {'kind': kind, 'id': id, 'plan': plan, 'until': until}),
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
          final members = asMapList(d['members']);
          final related = asMapList(d['related']);
          final otherKind = kind == 'families' ? 'clans' : 'families';
          final admins = members.where((m) => m['level'] == 'admin').length;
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
                  _planBadge(_s(d['plan']).ifEmpty('free'), _s(d['planUntil'])),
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
                title: 'Thành viên (${members.length})',
                child: AdminTable(
                  columns: const [
                    AdminColumn('Tên', flex: 3),
                    AdminColumn('Email', flex: 4, minWidth: 600),
                    AdminColumn('Vai trò', flex: 2),
                  ],
                  empty: 'Chưa có thành viên.',
                  rows: [
                    for (final m in members)
                      [
                        AdminLink(_nameOr(m, 'uid'),
                            onTap: () =>
                                open(UserPlace(_s(m['uid']), _s(m['name'])))),
                        _muted(_s(m['email'])),
                        m['level'] == 'admin'
                            ? const AdminBadge('Quản trị', tone: AdminTone.ok)
                            : _muted(_levelText(_s(m['level']))),
                      ],
                  ],
                  trailing: (i) => members[i]['level'] == 'admin'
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
                          onSelected: (_) =>
                              _grantAdmin(context, members[i], reload),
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
        'setSpacePlan' => 'Đổi gói',
        _ => a,
      };

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('auditLog'),
        builder: (context, d, _) {
          final entries = asMapList(d['entries']);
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
                child: AdminTable(
                  columns: const [
                    AdminColumn('Lúc', flex: 2),
                    AdminColumn('Thao tác', flex: 2),
                    AdminColumn('Đối tượng', flex: 3, minWidth: 520),
                    AdminColumn('Chi tiết', flex: 3, minWidth: 760),
                  ],
                  empty: 'Chưa có thao tác nào.',
                  rows: [
                    for (final e in entries)
                      [
                        _muted(formatAdminTime(
                            DateTime.fromMillisecondsSinceEpoch(
                                    (e['atMs'] as num?)?.toInt() ?? 0)
                                .toIso8601String())),
                        _cell(actionText(_s(e['action']))),
                        Text(_s(e['target']),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: adminMonoStyle),
                        _muted(detail(e)),
                      ],
                  ],
                ),
              ),
            ],
          );
        },
      );
}
