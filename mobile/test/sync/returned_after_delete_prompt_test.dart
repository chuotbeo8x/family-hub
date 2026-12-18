import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/sync_conflict_prompter.dart';
import 'package:family_hub/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hộp hỏi khi mục máy này đã xoá có lại từ máy khác.

Future<T> _await<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T result;
  future.then((v) {
    result = v;
    done = true;
  });
  for (var i = 0; i < 300 && !done; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 20));
  }
  if (!done) fail('Quá lâu');
  return result;
}

Future<void> _settle() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  for (final keep in [false, true]) {
    testWidgets(
        keep
            ? 'mục đã xoá có lại: chọn Giữ lại thì mục còn cho cả nhà'
            : 'mục đã xoá có lại: chọn Xoá lần nữa thì cả nhà không còn mục',
        (t) async {
      final backend = MemoryBackend();
      FamilyHubState device(String id, MemoryKeyValueStore store) =>
          FamilyHubState(storage: store)
            ..completeOnboardingCreateNew(fullName: id, familyName: 'Nhà');
      final storeA = MemoryKeyValueStore();
      final storeB = MemoryKeyValueStore();
      final stateA = device('A', storeA);
      final stateB = device('B', storeB);
      final engineA = SyncEngine(
        state: stateA,
        remote: MemoryRemoteStore.client(backend, 'A'),
        local: storeA,
        deviceId: 'A',
      );
      final engineB = SyncEngine(
        state: stateB,
        remote: MemoryRemoteStore.client(backend, 'B'),
        local: storeB,
        deviceId: 'B',
      );
      addTearDown(() async {
        await _await(t, engineA.stop());
        await _await(t, engineB.stop());
        stateA.dispose();
        stateB.dispose();
      });
      await _await(t, engineA.start(familyId: 'F1'));
      await _await(t, engineB.start(familyId: 'F1'));

      const bill = ExpenseRecord(
        id: 'e1',
        title: 'Tiền điện',
        amount: 100,
        category: 'Khác',
        isShared: true,
        date: '16/12/2026',
      );
      stateA.addExpense(bill);
      await _await(t, engineA.flush());
      await _await(t, _settle());
      stateA.removeExpense('e1');
      await _await(t, engineA.flush());
      await _await(t, _settle());
      // B thêm lại mục cùng mã (ví dụ gửi muộn lần sửa trước đó).
      stateB.addExpense(bill.copyWith(note: 'Tháng 11'));
      await _await(t, engineB.flush());
      await _await(t, _settle());
      expect(stateA.expenses.any((e) => e.id == 'e1'), isTrue);

      final navKey = GlobalKey<NavigatorState>();
      final prompter =
          SyncConflictPrompter(navigatorKey: navKey, engines: [engineA])
            ..attach();
      addTearDown(prompter.detach);
      await t.pumpWidget(MaterialApp(
        navigatorKey: navKey,
        locale: const Locale('vi'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text('HOME')),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));

      expect(find.text('Mục bạn đã xoá có lại'), findsOneWidget);
      expect(find.textContaining('"Tiền điện"'), findsOneWidget);
      await t.tap(find.text(keep ? 'Giữ lại' : 'Xoá lần nữa'));
      await t.pump();
      await _await(t, engineA.flush());
      await _await(t, _settle());
      await _await(t, engineB.flush());
      await _await(t, _settle());

      expect(engineA.conflicts.value, isEmpty);
      expect(stateA.expenses.any((e) => e.id == 'e1'), keep);
      expect(stateB.expenses.any((e) => e.id == 'e1'), keep);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(AlertDialog), findsNothing);
    });
  }
}
