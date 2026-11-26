import 'package:flutter/material.dart';

class ClanMember {
  final String id;
  final String name;
  final String relation; // 'Tổ phụ', 'Trưởng chi', 'Thứ chi', 'Con', 'Cháu', 'Dâu/Rể'
  final String branch; // 'Chi 1', 'Chi 2', 'Đại tôn'
  final int generation; // Đời 1, Đời 2, Đời 3...
  final bool isAlive;
  final String? deathAnniversaryLunar; // e.g. "15/08 Âm"
  final String? solarEquivalent; // e.g. "25/09/2026"
  final String phone;
  final List<String> childrenIds;

  const ClanMember({
    required this.id,
    required this.name,
    required this.relation,
    required this.branch,
    required this.generation,
    this.isAlive = true,
    this.deathAnniversaryLunar,
    this.solarEquivalent,
    this.phone = '',
    this.childrenIds = const [],
  });
}

class GenealogyState extends ChangeNotifier {
  final List<ClanMember> _members = [
    const ClanMember(
      id: 'm1',
      name: 'Nguyễn Khắc Khởi',
      relation: 'Cụ Khởi Tổ',
      branch: 'Đại Tôn',
      generation: 1,
      isAlive: false,
      deathAnniversaryLunar: '03/03 Âm',
      solarEquivalent: '19/04/2026',
      childrenIds: ['m2', 'm3'],
    ),
    const ClanMember(
      id: 'm2',
      name: 'Nguyễn Khắc Trưởng',
      relation: 'Cụ Trưởng Chi',
      branch: 'Chi 1 (Trưởng)',
      generation: 2,
      isAlive: false,
      deathAnniversaryLunar: '15/05 Âm',
      solarEquivalent: '29/06/2026',
      childrenIds: ['m4'],
    ),
    const ClanMember(
      id: 'm3',
      name: 'Nguyễn Bá Thứ',
      relation: 'Cụ Thứ Chi',
      branch: 'Chi 2 (Thứ)',
      generation: 2,
      isAlive: false,
      deathAnniversaryLunar: '15/08 Âm',
      solarEquivalent: '25/09/2026',
      childrenIds: ['m5'],
    ),
    const ClanMember(
      id: 'm4',
      name: 'Nguyễn Khắc Tuấn',
      relation: 'Bác Trưởng Chi 1',
      branch: 'Chi 1 (Trưởng)',
      generation: 3,
      isAlive: true,
      phone: '0912345678',
      childrenIds: [],
    ),
    const ClanMember(
      id: 'm5',
      name: 'Nguyễn Bá Hải',
      relation: 'Tôi (Chủ hộ)',
      branch: 'Chi 2 (Thứ)',
      generation: 3,
      isAlive: true,
      phone: '0987654321',
      childrenIds: [],
    ),
  ];

  List<ClanMember> get members => List.unmodifiable(_members);

  void addMember(ClanMember member) {
    _members.add(member);
    notifyListeners();
  }

  ClanMember? findMember(String id) {
    try {
      return _members.firstWhere((m) => m.id === id);
    } catch (_) {
      return null;
    }
  }
}
