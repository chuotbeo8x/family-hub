import 'package:family_hub/core/sync/sync_merge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('syncMergeEdited', () {
    test('máy này không sửa gì: lấy bản server', () {
      final m = syncMergeEdited(
        local: {'title': 'A', 'amount': 1},
        shadow: {'title': 'A', 'amount': 1},
        remote: {'title': 'A', 'amount': 2},
        remoteNewer: false,
      );
      expect(m.value, {'title': 'A', 'amount': 2});
      expect(m.localLost, isFalse);
      expect(m.localKept, isFalse);
    });

    test('hai máy sửa hai ô khác nhau: giữ cả hai', () {
      final m = syncMergeEdited(
        local: {'title': 'A', 'note': 'ghi chú mới', 'amount': 1},
        shadow: {'title': 'A', 'note': '', 'amount': 1},
        remote: {'title': 'A', 'note': '', 'amount': 2},
        remoteNewer: true,
      );
      expect(m.value, {'title': 'A', 'note': 'ghi chú mới', 'amount': 2});
      expect(m.localLost, isFalse);
      expect(m.localKept, isTrue);
    });

    test('cùng một ô, máy khác sửa sau: lấy bản máy khác và báo', () {
      final m = syncMergeEdited(
        local: {'amount': 7},
        shadow: {'amount': 5},
        remote: {'amount': 6},
        remoteNewer: true,
      );
      expect(m.value, {'amount': 6});
      expect(m.localLost, isTrue);
    });

    test('cùng một ô, không biết giờ hoặc máy này sửa sau: giữ bản máy này',
        () {
      final m = syncMergeEdited(
        local: {'amount': 7},
        shadow: {'amount': 5},
        remote: {'amount': 6},
        remoteNewer: false,
      );
      expect(m.value, {'amount': 7});
      expect(m.localLost, isFalse);
      expect(m.localKept, isTrue);
    });

    test('cùng một ô, hai bên sửa giống nhau: không báo, không cần gửi', () {
      final m = syncMergeEdited(
        local: {'amount': 6},
        shadow: {'amount': 5},
        remote: {'amount': 6},
        remoteNewer: true,
      );
      expect(m.value, {'amount': 6});
      expect(m.localLost, isFalse);
      expect(m.localKept, isFalse);
    });

    test('ô máy này bỏ đi vẫn bỏ sau khi trộn', () {
      final m = syncMergeEdited(
        local: {'title': 'A'},
        shadow: {'title': 'A', 'tag': 'x'},
        remote: {'title': 'B', 'tag': 'x'},
        remoteNewer: true,
      );
      expect(m.value, {'title': 'B'});
    });

    test('ô danh sách là một ô: không trộn từng phần tử', () {
      final m = syncMergeEdited(
        local: {
          'ids': ['a', 'b', 'c'],
        },
        shadow: {
          'ids': ['a', 'b'],
        },
        remote: {
          'ids': ['a'],
        },
        remoteNewer: false,
      );
      expect(m.value, {
        'ids': ['a', 'b', 'c'],
      });
    });

    test('ô đếm bỏ qua: luôn theo server', () {
      final m = syncMergeEdited(
        local: {'left': 8, 'title': 'A'},
        shadow: {'left': 10, 'title': 'A'},
        remote: {'left': 9, 'title': 'A'},
        remoteNewer: false,
        skipFields: {'left'},
      );
      expect(m.value, {'left': 9, 'title': 'A'});
    });

    test('giá trị không phải bản ghi: cả giá trị là một ô', () {
      expect(
        syncMergeEdited(
          local: 3,
          shadow: 1,
          remote: 2,
          remoteNewer: false,
        ).value,
        3,
      );
      final m = syncMergeEdited(
        local: 3,
        shadow: 1,
        remote: 2,
        remoteNewer: true,
      );
      expect(m.value, 2);
      expect(m.localLost, isTrue);
    });
  });

  group('syncRemoteIsNewer', () {
    final t = DateTime.utc(2026, 12, 11, 1);
    test('server ghi sau lần sửa trên máy', () {
      expect(syncRemoteIsNewer('2026-12-11T01:00:01.000Z', t), isTrue);
    });
    test('server ghi trước lần sửa trên máy', () {
      expect(syncRemoteIsNewer('2026-12-11T00:59:59.000Z', t), isFalse);
    });
    test('thiếu giờ: coi máy này sửa sau', () {
      expect(syncRemoteIsNewer(null, t), isFalse);
      expect(syncRemoteIsNewer('2026-12-11T01:00:01.000Z', null), isFalse);
      expect(syncRemoteIsNewer('không phải giờ', t), isFalse);
    });
  });

  test('syncItemLabel lấy tên mục', () {
    expect(syncItemLabel({'title': ' Tiền điện '}), 'Tiền điện');
    expect(syncItemLabel({'name': 'Bà nội'}), 'Bà nội');
    expect(syncItemLabel({'amount': 1}), '');
    expect(syncItemLabel('x'), '');
  });
}
