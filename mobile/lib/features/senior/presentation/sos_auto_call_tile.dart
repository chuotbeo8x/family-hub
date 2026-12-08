import 'package:flutter/material.dart';

import '../../../core/services/sos_service.dart';
import '../../../core/theme/app_theme.dart';

/// Dòng "Tự gọi khi bấm SOS" trong thiết lập SOS: cho biết máy đã cho quyền
/// gọi thẳng chưa, và nút bật lại. Máy đã chặn hẳn thì mở Cài đặt Android.
/// Chỉ hiện trên máy gọi thẳng được (Android).
class SosAutoCallTile extends StatefulWidget {
  const SosAutoCallTile({super.key});

  @override
  State<SosAutoCallTile> createState() => _SosAutoCallTileState();
}

class _SosAutoCallTileState extends State<SosAutoCallTile>
    with WidgetsBindingObserver {
  bool? _granted;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Quay lại từ Cài đặt Android thì xem lại.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final g = await SosService.hasCallPermission();
    if (mounted) setState(() => _granted = g);
  }

  Future<void> _enable() async {
    if (_blocked) {
      await SosService.openAppSettings();
      return;
    }
    final r = await SosService.requestCallPermissionState();
    if (!mounted) return;
    setState(() {
      _granted = r == CallPermissionState.granted;
      _blocked = r == CallPermissionState.blocked;
    });
    if (r == CallPermissionState.blocked) {
      await SosService.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!SosService.supportsDirectCall || _granted == null) {
      return const SizedBox.shrink();
    }
    final on = _granted!;
    return ListTile(
      key: const ValueKey('sos_auto_call_tile'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        on ? Icons.phone_forwarded_rounded : Icons.dialpad_rounded,
        color: on ? AppTheme.primaryEmerald : AppTheme.muted(context),
      ),
      title: Text(
          on ? 'Tự gọi khi bấm SOS: Đã bật' : 'Tự gọi khi bấm SOS: Chưa bật'),
      subtitle: Text(on
          ? 'Đếm ngược xong là máy tự gọi, không phải bấm thêm.'
          : _blocked
              ? 'Máy đã chặn quyền gọi. Bấm Mở cài đặt, chọn Quyền, rồi bật Điện thoại.'
              : 'Hiện máy chỉ mở sẵn số, người dùng phải tự bấm nút gọi.'),
      trailing: on
          ? null
          : OutlinedButton(
              onPressed: _enable,
              child: Text(_blocked ? 'Mở cài đặt' : 'Bật'),
            ),
    );
  }
}
