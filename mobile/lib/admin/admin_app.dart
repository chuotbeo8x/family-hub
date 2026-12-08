/// Trang quản trị hệ thống Gia Ký (site riêng, chỉ chủ hệ thống dùng).
///
/// Chỉ xem thông tin khung: tài khoản, nhà, dòng họ, ai quản trị, gói.
/// Không xem nội dung bên trong nhà/họ.
library;

import 'package:flutter/material.dart';

import '../core/auth/auth_service.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/hub_components.dart';
import 'admin_api.dart';

const Map<String, String> planLabels = {
  'free': 'Miễn phí',
  'plus': 'Mở rộng',
};

String _planText(String plan, String until) {
  final label = planLabels[plan] ?? plan;
  return plan == 'free' || until.isEmpty ? label : '$label, đến $until';
}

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

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.auth, required this.api});
  final AuthService auth;
  final AdminApi api;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gia Ký · Quản trị hệ thống',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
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

  Widget _centered(List<Widget> children) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user == null) {
      return _centered([
        const Icon(Icons.admin_panel_settings_rounded,
            size: 56, color: AppTheme.primaryEmerald),
        const SizedBox(height: HubSpacing.sm),
        const Text(
          'Quản trị hệ thống',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: HubSpacing.xs),
        Text(
          'Chỉ dành cho chủ hệ thống Gia Ký.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.muted(context)),
        ),
        const SizedBox(height: HubSpacing.lg),
        FilledButton.icon(
          icon: const Icon(Icons.login_rounded),
          label: const Text('Đăng nhập bằng Google'),
          onPressed: _busy ? null : _signIn,
        ),
        if (_error != null) ...[
          const SizedBox(height: HubSpacing.sm),
          Text(_error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ]);
    }
    return FutureBuilder<bool>(
      future: _isAdmin,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError || snap.data != true) {
          final err = snap.error;
          return _centered([
            const Icon(Icons.block_rounded, size: 48),
            const SizedBox(height: HubSpacing.sm),
            Text(
              err is AdminFailure
                  ? err.messageVi
                  : 'Tài khoản ${user.email ?? user.uid} không có quyền quản trị hệ thống.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: HubSpacing.md),
            OutlinedButton(onPressed: _signOut, child: const Text('Đăng xuất')),
          ]);
        }
        return AdminShell(api: widget.api, user: user, onSignOut: _signOut);
      },
    );
  }
}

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
  int _tab = 0;

  static const _tabs = [
    (Icons.dashboard_outlined, 'Tổng quan'),
    (Icons.people_outline_rounded, 'Tài khoản'),
    (Icons.home_outlined, 'Nhà'),
    (Icons.account_tree_outlined, 'Dòng họ'),
    (Icons.history_rounded, 'Nhật ký'),
  ];

  Widget _page() => switch (_tab) {
        0 => OverviewPage(api: widget.api),
        1 => UsersPage(api: widget.api, selfUid: widget.user.uid),
        2 => SpacesPage(api: widget.api, kind: 'families'),
        3 => SpacesPage(api: widget.api, kind: 'clans'),
        _ => AuditPage(api: widget.api),
      };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final body = KeyedSubtree(key: ValueKey(_tab), child: _page());
    final appBar = AppBar(
      title: Text(_tabs[_tab].$2),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextButton.icon(
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Đăng xuất'),
            onPressed: widget.onSignOut,
          ),
        ),
      ],
    );
    if (wide) {
      return Scaffold(
        appBar: appBar,
        body: Row(children: [
          NavigationRail(
            selectedIndex: _tab,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              for (final t in _tabs)
                NavigationRailDestination(icon: Icon(t.$1), label: Text(t.$2)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(icon: Icon(t.$1), label: t.$2),
        ],
      ),
    );
  }
}

/// Khung chung: tải dữ liệu, xoay khi chờ, báo lỗi kèm nút Thử lại.
class _Loader extends StatefulWidget {
  const _Loader({super.key, required this.load, required this.builder});
  final Future<Map<String, dynamic>> Function() load;
  final Widget Function(
          BuildContext context, Map<String, dynamic> data, VoidCallback reload)
      builder;

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late Future<Map<String, dynamic>> _future = widget.load();

  void _reload() => setState(() {
        _future = widget.load();
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          final e = snap.error;
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(e is AdminFailure ? e.messageVi : 'Có lỗi. Thử lại.'),
              const SizedBox(height: HubSpacing.sm),
              OutlinedButton(onPressed: _reload, child: const Text('Thử lại')),
            ]),
          );
        }
        return widget.builder(context, snap.data!, _reload);
      },
    );
  }
}

Widget _pagePad(List<Widget> children) => ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );

/// Chạy lệnh có ghi; xong báo [done], lỗi báo câu của máy chủ.
Future<bool> _act(
    BuildContext context, Future<void> Function() run, String done) async {
  try {
    await run();
    if (context.mounted) showHubSnackBar(context, done);
    return true;
  } on AdminFailure catch (e) {
    if (context.mounted) showHubSnackBar(context, e.messageVi);
    return false;
  }
}

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('overview'),
        builder: (context, d, reload) {
          Widget stat(String label, Object? value, IconData icon) => SizedBox(
                width: 200,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: AppTheme.primaryEmerald),
                        const SizedBox(height: 8),
                        Text('${value ?? 0}',
                            style: const TextStyle(
                                fontSize: 28, fontWeight: FontWeight.w800)),
                        Text(label,
                            style: TextStyle(color: AppTheme.muted(context))),
                      ],
                    ),
                  ),
                ),
              );
          return _pagePad([
            Wrap(spacing: 12, runSpacing: 12, children: [
              stat('Tài khoản', d['users'], Icons.person_outline_rounded),
              stat('Hoạt động 7 ngày', d['activeUsers7d'], Icons.bolt_rounded),
              stat('Đang khoá', d['disabledUsers'], Icons.lock_outline_rounded),
              stat('Nhà', d['families'], Icons.home_outlined),
              stat('Dòng họ', d['clans'], Icons.account_tree_outlined),
            ]),
            const SizedBox(height: 24),
            const Text('Cấu hình',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                key: const ValueKey('admin_qr_switch'),
                title: const Text('Web chỉ đăng nhập bằng QR'),
                subtitle: const Text(
                    'Bật: trang web chỉ hiện mã QR, quét bằng app để vào. Tắt: web có đăng nhập Google, email như thường.'),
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
            ),
          ]);
        },
      );
}

class UsersPage extends StatefulWidget {
  const UsersPage({super.key, required this.api, required this.selfUid});
  final AdminApi api;
  final String selfUid;

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _q = TextEditingController();
  int _gen = 0;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: TextField(
            controller: _q,
            decoration: const InputDecoration(
              labelText: 'Tìm theo tên hoặc email',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onSubmitted: (_) => setState(() => _gen++),
          ),
        ),
        Expanded(
          child: _Loader(
            key: ValueKey('users_$_gen'),
            load: () => widget.api.run('searchUsers', {'query': _q.text}),
            builder: (context, d, reload) {
              final users = asMapList(d['users']);
              if (users.isEmpty) {
                return const Center(child: Text('Không có tài khoản nào.'));
              }
              return _pagePad([
                if (d['total'] is int && d['total'] > users.length)
                  Text(
                      'Hiện ${users.length} trên ${d['total']}. Gõ thêm để lọc.'),
                for (final u in users)
                  Card(
                    child: ListTile(
                      leading: Icon(u['disabled'] == true
                          ? Icons.lock_rounded
                          : Icons.person_rounded),
                      title: Text((u['name'] as String?)?.isNotEmpty == true
                          ? u['name'] as String
                          : (u['email'] as String? ?? u['uid'] as String)),
                      subtitle: Text(
                          '${u['email']}\nHoạt động: ${formatAdminTime(u['lastActiveAt'] as String? ?? '')}'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        await Navigator.of(context)
                            .push(MaterialPageRoute<void>(
                          builder: (_) => UserDetailPage(
                            api: widget.api,
                            uid: u['uid'] as String,
                            selfUid: widget.selfUid,
                          ),
                        ));
                        reload();
                      },
                    ),
                  ),
              ]);
            },
          ),
        ),
      ]);
}

class UserDetailPage extends StatelessWidget {
  const UserDetailPage({
    super.key,
    required this.api,
    required this.uid,
    required this.selfUid,
  });
  final AdminApi api;
  final String uid;
  final String selfUid;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tài khoản')),
        body: _Loader(
          load: () => api.run('getUser', {'uid': uid}),
          builder: (context, d, reload) {
            final u = asMap(d['user']);
            final disabled = u['disabled'] == true;
            final isSelf = uid == selfUid;
            Widget space(String label, Object? raw) {
              final s = asMap(raw);
              return ListTile(
                leading: Icon(label == 'Nhà'
                    ? Icons.home_outlined
                    : Icons.account_tree_outlined),
                title: Text(label),
                subtitle: Text(s.isEmpty
                    ? 'Chưa vào'
                    : '${s['name']} · ${_levelText(s['level'] as String? ?? '')}'),
              );
            }

            return _pagePad([
              Card(
                child: Column(children: [
                  ListTile(
                    title: Text(u['name'] as String? ?? ''),
                    subtitle: Text(u['email'] as String? ?? ''),
                    trailing:
                        disabled ? const Chip(label: Text('Đang khoá')) : null,
                  ),
                  ListTile(
                    title: const Text('Đăng nhập bằng'),
                    subtitle: Text(_providerText(
                        u['providers'] as List<dynamic>? ?? const [])),
                  ),
                  ListTile(
                    title: const Text('Tạo lúc · Hoạt động gần nhất'),
                    subtitle: Text(
                        '${formatAdminTime(u['createdAt'] as String? ?? '')} · ${formatAdminTime(u['lastActiveAt'] as String? ?? '')}'),
                  ),
                  ListTile(
                    title: const Text('Mã tài khoản'),
                    subtitle: SelectableText(uid),
                  ),
                  space('Nhà', d['family']),
                  space('Dòng họ', d['clan']),
                ]),
              ),
              const SizedBox(height: 16),
              if (isSelf)
                const Text(
                    'Đây là tài khoản của bạn: không khoá, không xoá ở đây.')
              else
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    icon: Icon(disabled
                        ? Icons.lock_open_rounded
                        : Icons.lock_outline_rounded),
                    label: Text(disabled ? 'Mở khoá' : 'Khoá tài khoản'),
                    onPressed: () async {
                      final ok = disabled ||
                          await showHubDialog(
                            context: context,
                            title: 'Khoá tài khoản này?',
                            message:
                                'Người này bị đăng xuất khỏi mọi máy và không đăng nhập lại được cho tới khi mở khoá.',
                            confirmLabel: 'Khoá',
                          );
                      if (!ok || !context.mounted) return;
                      if (await _act(
                          context,
                          () => api.run('setUserDisabled',
                              {'uid': uid, 'disabled': !disabled}),
                          disabled ? 'Đã mở khoá.' : 'Đã khoá.')) {
                        reload();
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.devices_rounded),
                    label: const Text('Đăng xuất mọi máy'),
                    onPressed: () => _act(
                        context,
                        () => api.run('revokeSessions', {'uid': uid}),
                        'Đã đăng xuất mọi máy.'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      side: BorderSide(
                          color: Theme.of(context).colorScheme.error),
                    ),
                    icon: const Icon(Icons.person_remove_outlined),
                    label: const Text('Xoá tài khoản'),
                    onPressed: () async {
                      final ok = await showHubDialog(
                        context: context,
                        title: 'Xoá hẳn tài khoản này?',
                        message:
                            'Người này rời nhà và họ, mất dữ liệu riêng (Két, thiết bị) và tài khoản đăng nhập. Không hoàn tác được.',
                        confirmLabel: 'Xoá',
                        danger: true,
                      );
                      if (!ok || !context.mounted) return;
                      final done = await _act(
                          context,
                          () => api.run('deleteUser', {'uid': uid}),
                          'Đã xoá tài khoản.');
                      if (done && context.mounted) Navigator.of(context).pop();
                    },
                  ),
                ]),
            ]);
          },
        ),
      );
}

class SpacesPage extends StatelessWidget {
  const SpacesPage({super.key, required this.api, required this.kind});
  final AdminApi api;

  /// 'families' hoặc 'clans'.
  final String kind;

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => api.run('listSpaces', {'kind': kind}),
        builder: (context, d, reload) {
          final spaces = asMapList(d['spaces']);
          if (spaces.isEmpty) {
            return Center(
                child: Text(kind == 'families'
                    ? 'Chưa có nhà nào.'
                    : 'Chưa có dòng họ nào.'));
          }
          return _pagePad([
            for (final s in spaces)
              Card(
                child: ListTile(
                  title: Text(s['name'] as String? ?? s['id'] as String),
                  subtitle: Text(
                    '${s['memberCount']} người · Quản trị: ${asMapList(s['admins']).map((a) => a['name']).join(', ').ifEmpty('chưa có')}\nGói: ${_planText(s['plan'] as String? ?? 'free', s['planUntil'] as String? ?? '')}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SpaceDetailPage(
                          api: api, kind: kind, id: s['id'] as String),
                    ));
                    reload();
                  },
                ),
              ),
          ]);
        },
      );
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class SpaceDetailPage extends StatelessWidget {
  const SpaceDetailPage({
    super.key,
    required this.api,
    required this.kind,
    required this.id,
  });
  final AdminApi api;
  final String kind;
  final String id;

  Future<void> _changePlan(
      BuildContext context, Map<String, dynamic> d, VoidCallback reload) async {
    var plan = d['plan'] as String? ?? 'free';
    var until = d['planUntil'] as String? ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Đổi gói'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final e in planLabels.entries)
              ListTile(
                leading: Icon(
                  plan == e.key
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: plan == e.key ? AppTheme.primaryEmerald : null,
                ),
                title: Text(e.value),
                onTap: () => set(() => plan = e.key),
              ),
            if (plan != 'free')
              ListTile(
                leading: const Icon(Icons.event_rounded),
                title: Text(until.isEmpty ? 'Không hạn' : 'Đến $until'),
                trailing: TextButton(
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
              ),
          ]),
          actions: [
            TextButton(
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(kind == 'families' ? 'Nhà' : 'Dòng họ')),
        body: _Loader(
          load: () => api.run('getSpace', {'kind': kind, 'id': id}),
          builder: (context, d, reload) {
            final members = asMapList(d['members']);
            return _pagePad([
              Card(
                child: Column(children: [
                  ListTile(
                    title: Text(d['name'] as String? ?? ''),
                    subtitle: SelectableText('Mã: $id'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.workspace_premium_outlined),
                    title: const Text('Gói'),
                    subtitle: Text(_planText(d['plan'] as String? ?? 'free',
                        d['planUntil'] as String? ?? '')),
                    trailing: OutlinedButton(
                      onPressed: () => _changePlan(context, d, reload),
                      child: const Text('Đổi gói'),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              Text('Thành viên (${members.length})',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final m in members)
                Card(
                  child: ListTile(
                    title: Text((m['name'] as String?)?.isNotEmpty == true
                        ? m['name'] as String
                        : m['uid'] as String),
                    subtitle: Text(_levelText(m['level'] as String? ?? '')),
                    trailing: m['level'] == 'admin'
                        ? null
                        : IconButton(
                            tooltip: 'Thêm',
                            icon: const Icon(Icons.more_vert_rounded),
                            onPressed: () async {
                              final c = await showHubActionSheet<String>(
                                context: context,
                                title: m['name'] as String?,
                                actions: const [
                                  HubSheetAction('admin', 'Trao quyền quản trị',
                                      Icons.admin_panel_settings_outlined),
                                ],
                              );
                              if (c != 'admin' || !context.mounted) return;
                              final ok = await showHubDialog(
                                context: context,
                                title: 'Cho ${m['name']} làm quản trị?',
                                message:
                                    'Dùng khi quản trị cũ không còn dùng app. Người này sẽ có toàn quyền trong ${kind == 'families' ? 'nhà' : 'họ'}.',
                                confirmLabel: 'Trao quyền',
                              );
                              if (!ok || !context.mounted) return;
                              if (await _act(
                                  context,
                                  () => api.run('setSpaceAdmin', {
                                        'kind': kind,
                                        'id': id,
                                        'uid': m['uid'],
                                      }),
                                  'Đã trao quyền quản trị.')) {
                                reload();
                              }
                            },
                          ),
                  ),
                ),
            ]);
          },
        ),
      );
}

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
        builder: (context, d, reload) {
          final entries = asMapList(d['entries']);
          if (entries.isEmpty) {
            return const Center(child: Text('Chưa có thao tác nào.'));
          }
          return _pagePad([
            for (final e in entries)
              Card(
                child: ListTile(
                  title: Text(actionText(e['action'] as String? ?? '')),
                  subtitle: Text(
                      '${e['target']}${asMap(e['detail']).isEmpty ? '' : ' · ${asMap(e['detail'])}'}\n${formatAdminTime(DateTime.fromMillisecondsSinceEpoch((e['atMs'] as num?)?.toInt() ?? 0).toIso8601String())}'),
                  isThreeLine: true,
                ),
              ),
          ]);
        },
      );
}
