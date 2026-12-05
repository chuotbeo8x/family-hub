import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';

void main() {
  group('Genealogy State Tests', () {
    test('initializes with seed clan members across 3 generations', () {
      final state = GenealogyState.sample();
      expect(state.members.length, greaterThanOrEqualTo(5));
      expect(state.members.first.name, 'Nguyễn Khắc Khởi');
      expect(state.members.first.generation, 1);
    });

    test('adds new clan member dynamically and updates hierarchy', () {
      final state = GenealogyState.sample();
      final initialCount = state.members.length;

      state.addMember(const ClanMember(
        id: 'new_m',
        name: 'Nguyễn Bá An',
        relation: 'Cháu đích tôn',
        branch: 'Chi 2 (Thứ)',
        generation: 4,
        isAlive: true,
      ));

      expect(state.members.length, initialCount + 1);
      final added = state.findMember('new_m');
      expect(added?.name, 'Nguyễn Bá An');
      expect(added?.generation, 4);
    });

    test('T5-M1: nextMemberId sinh mã mới duy nhất có hậu tố ngẫu nhiên', () {
      final state = GenealogyState.sample();
      final ids = <String>{};
      final re = RegExp(r'^m_\d+_[0-9a-z]{5}$');
      for (var i = 0; i < 100; i++) {
        final id = state.nextMemberId();
        expect(id, matches(re));
        expect(state.findMember(id), isNull);
        expect(ids.add(id), isTrue);
      }
    });
  });
}
