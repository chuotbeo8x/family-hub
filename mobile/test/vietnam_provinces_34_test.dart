import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_diff.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';

Widget _host(
  Widget child, {
  FamilyHubState? state,
  double textScale = 1.0,
}) {
  Widget app = MaterialApp(
    theme: AppTheme.lightTheme,
    builder: (ctx, c) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: c!,
    ),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
  if (state != null) {
    app = FamilyHubScope(state: state, child: app);
  }
  return app;
}

Future<void> _settleSync() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _SpyRemoteStore implements RemoteStore {
  _SpyRemoteStore(this._inner);
  final MemoryRemoteStore _inner;
  final List<List<RemoteOp>> appliedBatches = [];

  List<RemoteOp> get allOps => [for (final b in appliedBatches) ...b];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    appliedBatches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(
        collectionPath,
        serverOnly: serverOnly,
        filter: filter,
      );

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);
}

void main() {
  group('1. Danh mục 34 tỉnh/thành theo Nghị quyết 202/2025/QH15 & 60-NQ/TW', () {
    test('có đúng 34 đơn vị, không trùng tên, đủ 4 vùng và đúng toạ độ 7 trung tâm mới', () {
      const provinces = VietnamLocationCatalog.provinces;
      expect(provinces.length, 34);
      expect(provinces.map((p) => p.name).toSet().length, 34);

      expect(provinces.where((p) => p.region == 'Miền Bắc').length, 15);
      expect(provinces.where((p) => p.region == 'Miền Trung').length, 8);
      expect(provinces.where((p) => p.region == 'Tây Nguyên').length, 3);
      expect(provinces.where((p) => p.region == 'Miền Nam').length, 8);

      VietnamProvince byName(String name) =>
          provinces.firstWhere((p) => p.name == name);

      // 7 tỉnh có trung tâm chính trị - hành chính đặt tại tỉnh cũ sáp nhập
      expect(byName('Lào Cai').lat, closeTo(21.7168, 0.0001));
      expect(byName('Lào Cai').lng, closeTo(104.8986, 0.0001));

      expect(byName('Bắc Ninh').lat, closeTo(21.2731, 0.0001));
      expect(byName('Bắc Ninh').lng, closeTo(106.1946, 0.0001));

      expect(byName('Quảng Trị').lat, closeTo(17.4689, 0.0001));
      expect(byName('Quảng Trị').lng, closeTo(106.6223, 0.0001));

      expect(byName('Gia Lai').lat, closeTo(13.7830, 0.0001));
      expect(byName('Gia Lai').lng, closeTo(109.2197, 0.0001));

      expect(byName('Tây Ninh').lat, closeTo(10.5360, 0.0001));
      expect(byName('Tây Ninh').lng, closeTo(106.4133, 0.0001));

      expect(byName('Đồng Tháp').lat, closeTo(10.3600, 0.0001));
      expect(byName('Đồng Tháp').lng, closeTo(106.3600, 0.0001));

      expect(byName('An Giang').lat, closeTo(10.0125, 0.0001));
      expect(byName('An Giang').lng, closeTo(105.0809, 0.0001));

      expect(VietnamLocationCatalog.historicalProvinces.length, 30);
      expect(
        VietnamLocationCatalog.historicalProvinces
            .map((h) => h.oldName)
            .toSet()
            .length,
        30,
      );
      final validNewNames = provinces.map((p) => p.name).toSet();
      for (final h in VietnamLocationCatalog.historicalProvinces) {
        expect(validNewNames, contains(h.newName), reason: h.oldName);
      }
    });
  });

  group('2. Ánh xạ 63 tỉnh cũ + biến thể -> 34 tỉnh mới', () {
    test('mọi tên trong 63 tỉnh cũ và alias đều resolve & findByText đúng', () {
      const expected63 = <String, String>{
        'Hà Nội': 'Hà Nội',
        'Hải Phòng': 'Hải Phòng',
        'Hải Dương': 'Hải Phòng',
        'Quảng Ninh': 'Quảng Ninh',
        'Bắc Ninh': 'Bắc Ninh',
        'Bắc Giang': 'Bắc Ninh',
        'Hưng Yên': 'Hưng Yên',
        'Thái Bình': 'Hưng Yên',
        'Nam Định': 'Ninh Bình',
        'Ninh Bình': 'Ninh Bình',
        'Hà Nam': 'Ninh Bình',
        'Vĩnh Phúc': 'Phú Thọ',
        'Phú Thọ': 'Phú Thọ',
        'Hòa Bình': 'Phú Thọ',
        'Thái Nguyên': 'Thái Nguyên',
        'Bắc Kạn': 'Thái Nguyên',
        'Lạng Sơn': 'Lạng Sơn',
        'Lào Cai': 'Lào Cai',
        'Yên Bái': 'Lào Cai',
        'Tuyên Quang': 'Tuyên Quang',
        'Hà Giang': 'Tuyên Quang',
        'Cao Bằng': 'Cao Bằng',
        'Sơn La': 'Sơn La',
        'Điện Biên': 'Điện Biên',
        'Lai Châu': 'Lai Châu',
        'Thanh Hóa': 'Thanh Hoá',
        'Nghệ An': 'Nghệ An',
        'Hà Tĩnh': 'Hà Tĩnh',
        'Quảng Bình': 'Quảng Trị',
        'Quảng Trị': 'Quảng Trị',
        'Thừa Thiên Huế': 'Huế',
        'Đà Nẵng': 'Đà Nẵng',
        'Quảng Nam': 'Đà Nẵng',
        'Quảng Ngãi': 'Quảng Ngãi',
        'Kon Tum': 'Quảng Ngãi',
        'Bình Định': 'Gia Lai',
        'Gia Lai': 'Gia Lai',
        'Phú Yên': 'Đắk Lắk',
        'Đắk Lắk': 'Đắk Lắk',
        'Đắk Nông': 'Lâm Đồng',
        'Lâm Đồng': 'Lâm Đồng',
        'Bình Thuận': 'Lâm Đồng',
        'Khánh Hòa': 'Khánh Hoà',
        'Ninh Thuận': 'Khánh Hoà',
        'TP. Hồ Chí Minh': 'TP. Hồ Chí Minh',
        'Bình Dương': 'TP. Hồ Chí Minh',
        'Bà Rịa - Vũng Tàu': 'TP. Hồ Chí Minh',
        'Đồng Nai': 'Đồng Nai',
        'Bình Phước': 'Đồng Nai',
        'Tây Ninh': 'Tây Ninh',
        'Long An': 'Tây Ninh',
        'Tiền Giang': 'Đồng Tháp',
        'Đồng Tháp': 'Đồng Tháp',
        'Bến Tre': 'Vĩnh Long',
        'Trà Vinh': 'Vĩnh Long',
        'Vĩnh Long': 'Vĩnh Long',
        'Sóc Trăng': 'Cần Thơ',
        'Hậu Giang': 'Cần Thơ',
        'Cần Thơ': 'Cần Thơ',
        'An Giang': 'An Giang',
        'Kiên Giang': 'An Giang',
        'Bạc Liêu': 'Cà Mau',
        'Cà Mau': 'Cà Mau',
      };
      expect(expected63.length, 63);

      for (final e in expected63.entries) {
        expect(
          VietnamLocationCatalog.resolveCurrentProvinceName(e.key),
          e.value,
          reason: 'resolve(${e.key})',
        );
        expect(
          VietnamLocationCatalog.findByText(e.key)?.name,
          e.value,
          reason: 'findByText(${e.key})',
        );
        final ascii = normalizeVietnamese(e.key);
        expect(
          VietnamLocationCatalog.resolveCurrentProvinceName(ascii),
          e.value,
          reason: 'resolveAscii($ascii)',
        );
        expect(
          VietnamLocationCatalog.findByText(ascii)?.name,
          e.value,
          reason: 'findByTextAscii($ascii)',
        );
      }

      const extraAliases = <String, String>{
        'Thanh Hoá': 'Thanh Hoá',
        'Khánh Hoà': 'Khánh Hoà',
        'Hoà Bình': 'Phú Thọ',
        'Ho\u0300a Bi\u0300nh': 'Phú Thọ',
        'Thừa Thiên - Huế': 'Huế',
        'Huế': 'Huế',
        'Bà Rịa – Vũng Tàu': 'TP. Hồ Chí Minh',
        'Bà Rịa Vũng Tàu': 'TP. Hồ Chí Minh',
        'TP HCM': 'TP. Hồ Chí Minh',
        'TP.HCM': 'TP. Hồ Chí Minh',
        'TPHCM': 'TP. Hồ Chí Minh',
        'Hồ Chí Minh': 'TP. Hồ Chí Minh',
        'Sài Gòn': 'TP. Hồ Chí Minh',
      };
      for (final e in extraAliases.entries) {
        expect(
          VietnamLocationCatalog.resolveCurrentProvinceName(e.key),
          e.value,
          reason: 'alias(${e.key})',
        );
        expect(
          VietnamLocationCatalog.findByText(e.key)?.name,
          e.value,
          reason: 'findAlias(${e.key})',
        );
      }

      expect(
        VietnamLocationCatalog.findByText('Nghĩa trang Đồi Thông, Hải Dương')?.name,
        'Hải Phòng',
      );
      expect(
        VietnamLocationCatalog.findByText('Quê Nam Sách')?.name,
        'Hải Phòng',
      );
      expect(
        VietnamLocationCatalog.findByText('Nghĩa trang nhân dân, Thừa Thiên Huế')?.name,
        'Huế',
      );
      expect(
        VietnamLocationCatalog.findByText('Phủ Từ Sơn, Kinh Bắc'),
        isNull,
      );
      expect(
        VietnamLocationCatalog.resolveCurrentProvinceName('Phủ Từ Sơn, Kinh Bắc'),
        isNull,
      );
      expect(
        VietnamLocationCatalog.migrateProvinceName('  Phủ Từ Sơn, Kinh Bắc  '),
        'Phủ Từ Sơn, Kinh Bắc',
      );
      expect(VietnamLocationCatalog.migrateProvinceName('   '), '');

      final tuyenQuang = VietnamLocationCatalog.provinces
          .firstWhere((p) => p.name == 'Tuyên Quang');
      expect(
        VietnamLocationCatalog.matchedFormerProvince(tuyenQuang, 'Hà Giang'),
        'Hà Giang',
      );
      expect(
        VietnamLocationCatalog.matchedFormerProvince(tuyenQuang, 'ha giang'),
        'Hà Giang',
      );
      expect(
        VietnamLocationCatalog.matchedFormerProvince(tuyenQuang, 'Tuyên Quang'),
        isNull,
      );
      expect(
        VietnamLocationCatalog.matchedFormerProvince(tuyenQuang, ''),
        isNull,
      );

      // Tránh va chạm chuỗi con và dấu gạch nối trong findByText & matchedFormerProvince
      expect(
        VietnamLocationCatalog.findByText('Đường Nguyễn Huệ, Hải Dương')?.name,
        'Hải Phòng',
      );
      expect(
        VietnamLocationCatalog.findByText('Xã Sơn Lập, Hoà Bình')?.name,
        'Phú Thọ',
      );
      expect(
        VietnamLocationCatalog.findByText('Thôn Sơn Lâm, Bắc Giang')?.name,
        'Bắc Ninh',
      );
      expect(
        VietnamLocationCatalog.findByText('Bà Rịa Vũng Tàu')?.name,
        'TP. Hồ Chí Minh',
      );
      expect(
        VietnamLocationCatalog.findByText('Thừa Thiên - Huế')?.name,
        'Huế',
      );

      final tpHcm = VietnamLocationCatalog.provinces
          .firstWhere((p) => p.name == 'TP. Hồ Chí Minh');
      expect(
        VietnamLocationCatalog.matchedFormerProvince(tpHcm, 'Bà Rịa Vũng Tàu'),
        'Bà Rịa - Vũng Tàu',
      );
      final hue =
          VietnamLocationCatalog.provinces.firstWhere((p) => p.name == 'Huế');
      expect(
        VietnamLocationCatalog.matchedFormerProvince(hue, 'Thừa Thiên - Huế'),
        'Thừa Thiên Huế',
      );
    });
  });

  group('3. Di trú 1 lần, bảo vệ gia phả & đồng bộ server', () {
    test('loadFromStorage di trú dữ liệu cũ 1 lần và không đụng gia phả', () async {
      final store = MemoryKeyValueStore();
      await store.writeJson(
        FamilyHubState.migrationCleanSampleV1Key,
        {'done': true},
      );

      final seed = FamilyHubState(storage: MemoryKeyValueStore());
      seed.completeOnboardingCreateNew(
        fullName: 'Nguyễn Văn An',
        province: 'Bình Dương',
        familyName: 'Nhà An',
      );
      final famPid = seed.myPersonId;
      seed.createClan(name: 'Họ Nguyễn', templePlace: 'Hà Giang');
      seed.updateSpaceSettings(
        seed.spaceSettings(AppSpace.clan).copyWith(
          clanHometown: 'Xã Phương Thiện, Hà Giang',
          members: [
            SpaceMember(
              id: 'cm_an',
              personId: famPid,
              name: 'Nguyễn Văn An',
              relation: 'Cháu',
              note: 'Chi 1',
              role: 'Thành viên',
              accessLevel: SpaceAccessLevel.admin,
              province: 'Bình Dương',
            ),
          ],
        ),
      );
      seed.genealogy.addMember(
        const ClanMember(
          id: 'gm_legacy',
          name: 'Cụ Nguyễn Tổ',
          relation: 'Cụ Tổ',
          branch: 'Chi 1',
          generation: 1,
          province: 'Hà Giang',
          birthPlace: 'Hà Giang',
          burialPlace: 'Nghĩa trang Hà Giang',
          isAlive: false,
        ),
      );
      final gmSelf = seed.genealogy.findMember(famPid);
      if (gmSelf != null) {
        seed.genealogy.updateMember(gmSelf.copyWith(province: 'Hà Giang'));
      }
      // Giả lập JSON cũ trước khi nâng cấp: cả person lẫn member vẫn còn 'Bình Dương'.
      final rawJson = seed.toJson();
      final rawPersons = (rawJson['persons'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final p in rawPersons) {
        if (p['id'] == famPid) p['province'] = 'Bình Dương';
      }
      rawJson['persons'] = rawPersons;
      await store.writeJson(FamilyHubState.storageKey, rawJson);
      seed.dispose();

      final s1 = FamilyHubState(storage: store);
      await s1.loadFromStorage();

      expect(s1.userProfile.province, 'TP. Hồ Chí Minh');
      expect(s1.personForId(famPid)!.province, 'TP. Hồ Chí Minh');
      expect(
        s1.spaceSettings(AppSpace.family).members.first.province,
        'TP. Hồ Chí Minh',
      );
      expect(
        s1.spaceSettings(AppSpace.clan).members.first.province,
        'TP. Hồ Chí Minh',
      );
      // Gia phả giữ nguyên 100%
      expect(s1.genealogy.findMember('gm_legacy')!.province, 'Hà Giang');
      expect(s1.genealogy.findMember('gm_legacy')!.birthPlace, 'Hà Giang');
      expect(
        s1.genealogy.findMember('gm_legacy')!.burialPlace,
        'Nghĩa trang Hà Giang',
      );
      expect(s1.genealogy.findMember(famPid)!.province, 'Hà Giang');
      expect(
        s1.spaceSettings(AppSpace.clan).clanHometown,
        'Xã Phương Thiện, Hà Giang',
      );

      final flag =
          await store.readJson(FamilyHubState.migrationProvinces34V1Key);
      expect(flag?['done'], isTrue);

      // Mở lại lần 2 không chạy lại migration (giả lập viết tay vào storage).
      final savedAfter1 =
          await store.readJson(FamilyHubState.storageKey) ?? {};
      final profileMap =
          Map<String, dynamic>.from(savedAfter1['userProfile'] as Map);
      profileMap['province'] = 'Bình Dương';
      savedAfter1['userProfile'] = profileMap;
      await store.writeJson(FamilyHubState.storageKey, savedAfter1);
      s1.dispose();

      final s2 = FamilyHubState(storage: store);
      await s2.loadFromStorage();
      expect(s2.userProfile.province, 'Bình Dương');
      s2.dispose();
    });

    test('migrateLegacyProvinces cập nhật weather cache không ghi đè tỉnh mới và không đụng demoSaved', () async {
      final snapOld = WeatherSnapshot(
        tempC: 31,
        weatherCode: 1,
        fetchedAt: DateTime(2026, 7, 1),
      );
      final snapNew = WeatherSnapshot(
        tempC: 34,
        weatherCode: 2,
        fetchedAt: DateTime(2026, 7, 1),
      );
      final memState = FamilyHubState();
      memState.seedWeatherAndHereProvinceForTest(
        weather: {
          'Bình Dương': snapOld,
          'TP. Hồ Chí Minh': snapNew,
          'Hải Dương': snapOld,
        },
        hereProvince: 'Bình Dương',
      );
      expect(memState.migrateLegacyProvinces(notify: true), isTrue);
      expect(memState.currentWeatherPlace, 'TP. Hồ Chí Minh');
      expect(memState.provinceWeatherCacheForTest.containsKey('Bình Dương'), isFalse);
      expect(memState.provinceWeatherCacheForTest.containsKey('Hải Dương'), isFalse);
      expect(memState.provinceWeatherCacheForTest['TP. Hồ Chí Minh']?.tempC, 34);
      expect(memState.provinceWeatherCacheForTest['Hải Phòng']?.tempC, 31);
      memState.dispose();

      // demoSaved không bao giờ bị migrate, trong khi saved thật cùng lúc vẫn được migrate.
      final store = MemoryKeyValueStore();
      await store.writeJson(
        FamilyHubState.migrationCleanSampleV1Key,
        {'done': true},
      );
      final realSeed = FamilyHubState(storage: MemoryKeyValueStore());
      realSeed.completeOnboardingCreateNew(
        fullName: 'Người Thật',
        province: 'Bình Dương',
        familyName: 'Nhà Thật',
      );
      await store.writeJson(FamilyHubState.storageKey, realSeed.toJson());
      realSeed.dispose();

      final demoSeed = FamilyHubState.sample(
        storage: MemoryKeyValueStore(),
        isExploreMode: true,
      );
      final demoJson = demoSeed.toJson();
      final demoProfile =
          Map<String, dynamic>.from(demoJson['userProfile'] as Map);
      demoProfile['province'] = 'Bình Dương';
      demoJson['userProfile'] = demoProfile;
      await store.writeJson(FamilyHubState.demoStorageKey, demoJson);
      demoSeed.dispose();

      final app = FamilyHubState(storage: store);
      await app.loadFromStorage();
      expect(app.isExploreMode, isTrue);
      expect(app.userProfile.province, 'Bình Dương');
      final migratedReal = await store.readJson(FamilyHubState.storageKey);
      expect(
        (migratedReal?['userProfile'] as Map?)?['province'],
        'TP. Hồ Chí Minh',
      );
      app.dispose();
    });

    test('bảo vệ không để gia phả kéo lùi PersonRecord.province và không đổi ClanMember.province khi sync', () {
      final state = FamilyHubState();
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Minh',
        province: 'Tuyên Quang',
        familyName: 'Nhà Minh',
      );
      final pid = state.myPersonId;
      state.genealogy.addMember(
        const ClanMember(
          id: 'gm_other',
          name: 'Bác Hai',
          relation: 'Bác',
          branch: 'Chi 1',
          generation: 1,
          province: 'Hải Dương',
        ),
      );
      // Chỉnh node self trên cây về tỉnh cũ 'Hà Giang' (với suppress listener rồi kích hoạt _onGenealogyChanged)
      final selfGm = state.genealogy.findMember(pid)!;
      state.genealogy.updateMember(selfGm.copyWith(province: 'Hà Giang'));

      // _rebuildPersonRegistry(preserveExisting: false) KHÔNG kéo lùi PersonRecord về 'Hà Giang'
      expect(state.personForId(pid)!.province, 'Tuyên Quang');
      expect(state.genealogy.findMember(pid)!.province, 'Hà Giang');

      // Đồng bộ remote persons gửi 'Tuyên Quang' KHÔNG ghi đè 'Hà Giang' trên gia phả
      final personsJson = [
        for (final p in state.allPersons)
          p.id == pid
              ? p.copyWith(province: 'Tuyên Quang', fullName: 'Nguyễn Minh Mới').toJson()
              : p.toJson(),
      ];
      state.applyRemoteJson({'persons': personsJson}, scope: SyncScope.family);
      expect(state.personForId(pid)!.province, 'Tuyên Quang');
      expect(state.genealogy.findMember(pid)!.province, 'Hà Giang');
      expect(state.genealogy.findMember(pid)!.name, 'Nguyễn Minh Mới');
      state.dispose();
    });

    test('updateUserProfile, syncPersonFields, _rebuildPersonRegistry và sample m4 bảo vệ tỉnh gia phả', () {
      // 1. Sample m4 & demo_extras đồng bộ sang Hải Phòng, còn m1..m3 giữ Hải Dương trên cây
      final sample = FamilyHubState.sample(withDemoExtras: true);
      expect(sample.personForId('m4')!.province, 'Hải Phòng');
      expect(sample.genealogy.findMember('m4')!.province, 'Hải Phòng');
      expect(sample.genealogy.findMember('m1')!.province, 'Hải Dương');
      expect(sample.genealogy.findMember('m2')!.province, 'Hải Dương');
      expect(sample.genealogy.findMember('m3')!.province, 'Hải Dương');
      expect(sample.personForId('m1')!.province, 'Hải Phòng');
      expect(
        sample.scholarshipAwards.any((a) => a.achievement.contains('tỉnh Hải Phòng')),
        isTrue,
      );
      expect(
        sample.scholarshipAwards.any((a) => a.achievement.contains('tỉnh Hải Dương')),
        isFalse,
      );
      sample.dispose();

      // 2. Sau khi di trú sang TP. Hồ Chí Minh, sửa SĐT/địa chỉ/tỉnh qua updateUserProfile
      //    (cả !isClanCloudBound lẫn isClanCloudBound) không ghi đè tỉnh gia phả.
      for (final cloudBound in [false, true]) {
        final state = FamilyHubState();
        state.completeOnboardingCreateNew(
          fullName: 'Trần Văn Bình',
          province: 'TP. Hồ Chí Minh',
          familyName: 'Nhà Bình',
        );
        final famPid = state.myPersonId;
        state.createClan(name: 'Họ Trần', templePlace: 'Hà Giang');

        // Trường hợp A: node gia phả là chính famPid có tỉnh lịch sử 'Hà Giang'
        final selfGm = state.genealogy.findMember(famPid)!;
        state.genealogy.updateMember(selfGm.copyWith(province: 'Hà Giang'));
        expect(state.personForId(famPid)!.province, 'TP. Hồ Chí Minh');

        // Trường hợp B: linkedGenealogyMemberId khác myPersonId có chữ tự nhập
        const linkedId = 'gm_linked_custom';
        state.genealogy.addMember(
          const ClanMember(
            id: linkedId,
            name: 'Trần Văn Bình (Phả)',
            relation: 'Cháu',
            branch: 'Chi 1',
            generation: 2,
            province: 'Phủ Từ Sơn, Kinh Bắc',
          ),
        );
        // Thành viên mới trên cây có chữ tự nhập -> PersonRecord không mang chữ tự nhập
        expect(state.personForId(linkedId)!.province, '');
        expect(state.genealogy.findMember(linkedId)!.province, 'Phủ Từ Sơn, Kinh Bắc');

        // Thành viên mới trên cây có tỉnh cũ 'Hà Giang' -> PersonRecord chuẩn hoá về 'Tuyên Quang'
        const legacyOnlyId = 'gm_legacy_only';
        state.genealogy.addMember(
          const ClanMember(
            id: legacyOnlyId,
            name: 'Cụ Trần Tổ',
            relation: 'Cụ',
            branch: 'Chi 1',
            generation: 1,
            province: 'Hà Giang',
          ),
        );
        expect(state.personForId(legacyOnlyId)!.province, 'Tuyên Quang');
        expect(state.genealogy.findMember(legacyOnlyId)!.province, 'Hà Giang');

        if (cloudBound) {
          state.bindCloudClan(
            uid: 'u_binh',
            clanId: 'C_BINH',
            personId: linkedId,
            level: SpaceAccessLevel.admin,
          );
        }

        // Gắn linkedGenealogyMemberId và sửa SĐT / địa chỉ khẩn cấp / đổi tỉnh hiện tại
        state.updateUserProfile(
          state.userProfile.copyWith(
            phone: '0909888777',
            homeAddress: '12 Nguyễn Huệ, TP. Hồ Chí Minh',
            linkedGenealogyMemberId: linkedId,
          ),
        );
        expect(state.genealogy.findMember(famPid)!.province, 'Hà Giang');
        expect(state.genealogy.findMember(linkedId)!.province, 'Phủ Từ Sơn, Kinh Bắc');
        expect(state.personForId(famPid)!.province, 'TP. Hồ Chí Minh');

        // Đổi sang tỉnh mới 'Đồng Nai' vẫn không đè tỉnh lịch sử/tự nhập trên gia phả
        state.updateUserProfile(
          state.userProfile.copyWith(
            province: 'Đồng Nai',
            linkedGenealogyMemberId: linkedId,
          ),
        );
        expect(state.personForId(famPid)!.province, 'Đồng Nai');
        expect(state.genealogy.findMember(famPid)!.province, 'Hà Giang');
        expect(state.genealogy.findMember(linkedId)!.province, 'Phủ Từ Sơn, Kinh Bắc');

        // Sửa lại thành viên trên cây sang chữ tự nhập -> _onGenealogyChanged không kéo lùi PersonRecord
        state.genealogy.updateMember(
          state.genealogy.findMember(famPid)!.copyWith(province: 'Phủ Từ Sơn, Kinh Bắc'),
        );
        expect(state.personForId(famPid)!.province, 'Đồng Nai');
        expect(state.genealogy.findMember(famPid)!.province, 'Phủ Từ Sơn, Kinh Bắc');

        // Đồng bộ remote persons & syncPersonFields đổi tỉnh sang 'Đồng Nai'/'Đà Nẵng'
        // không đè tỉnh lịch sử 'Hà Giang' trên thành viên có nơi ở khác quê gia phả
        const otherHistId = 'gm_hist_other';
        state.syncPersonFields(
          personId: otherHistId,
          fullName: 'Cô Ba',
          province: 'TP. Hồ Chí Minh',
        );
        state.genealogy.addMember(
          const ClanMember(
            id: otherHistId,
            name: 'Cô Ba',
            relation: 'Cô',
            branch: 'Chi 1',
            generation: 2,
            province: 'Hà Giang',
          ),
        );
        expect(state.personForId(otherHistId)!.province, 'TP. Hồ Chí Minh');
        expect(state.genealogy.findMember(otherHistId)!.province, 'Hà Giang');

        state.syncPersonFields(personId: otherHistId, province: 'Đồng Nai');
        expect(state.personForId(otherHistId)!.province, 'Đồng Nai');
        expect(state.genealogy.findMember(otherHistId)!.province, 'Hà Giang');

        final remotePersons = [
          for (final p in state.allPersons)
            p.id == famPid
                ? p.copyWith(province: 'Hà Nội').toJson()
                : (p.id == otherHistId
                    ? p.copyWith(province: 'Đà Nẵng').toJson()
                    : p.toJson()),
        ];
        state.applyRemoteJson({'persons': remotePersons}, scope: SyncScope.family);
        expect(state.personForId(famPid)!.province, 'Hà Nội');
        expect(state.genealogy.findMember(famPid)!.province, 'Phủ Từ Sơn, Kinh Bắc');
        expect(state.personForId(otherHistId)!.province, 'Đà Nẵng');
        expect(state.genealogy.findMember(otherHistId)!.province, 'Hà Giang');

        state.dispose();
      }
    });

    test('sau di trú Hà Giang -> Tuyên Quang (gia phả giữ Hà Giang): updateUserProfile (myPersonId) đổi sang Hà Nội hoặc xoá rỗng vẫn giữ Hà Giang', () {
      for (final targetProvince in ['Hà Nội', '']) {
        final s = FamilyHubState();
        s.completeOnboardingCreateNew(
          fullName: 'Nguyễn An',
          province: 'Hà Giang',
          familyName: 'Nhà An',
        );
        final pid = s.myPersonId;
        expect(s.migrateLegacyProvinces(), isTrue);
        expect(s.userProfile.province, 'Tuyên Quang');
        expect(s.personForId(pid)!.province, 'Tuyên Quang');
        expect(s.genealogy.findMember(pid)!.province, 'Hà Giang');

        s.updateUserProfile(s.userProfile.copyWith(province: targetProvince));
        expect(s.userProfile.province, targetProvince);
        expect(s.personForId(pid)!.province, targetProvince);
        expect(
          s.genealogy.findMember(pid)!.province,
          'Hà Giang',
          reason: 'updateUserProfile(myPersonId) -> "$targetProvince"',
        );
        s.dispose();
      }
    });

    test('sau di trú Hà Giang -> Tuyên Quang (gia phả giữ Hà Giang): updateUserProfile (linkedGenealogyMemberId != pid) đổi sang Hà Nội hoặc xoá rỗng vẫn giữ Hà Giang', () {
      for (final targetProvince in ['Hà Nội', '']) {
        final s = FamilyHubState();
        s.completeOnboardingCreateNew(
          fullName: 'Nguyễn Bình',
          province: 'Hà Giang',
          familyName: 'Nhà Bình',
        );
        const linkedId = 'gm_linked_hg';
        s.genealogy.addMember(
          const ClanMember(
            id: linkedId,
            name: 'Nguyễn Bình (Phả)',
            relation: 'Cháu',
            branch: 'Chi 1',
            generation: 2,
            province: 'Hà Giang',
          ),
        );
        expect(s.migrateLegacyProvinces(), isTrue);
        expect(s.userProfile.province, 'Tuyên Quang');
        expect(s.genealogy.findMember(linkedId)!.province, 'Hà Giang');

        s.updateUserProfile(
          s.userProfile.copyWith(
            province: targetProvince,
            linkedGenealogyMemberId: linkedId,
          ),
        );
        expect(s.userProfile.province, targetProvince);
        expect(
          s.genealogy.findMember(linkedId)!.province,
          'Hà Giang',
          reason: 'updateUserProfile(linkedGm) -> "$targetProvince"',
        );
        s.dispose();
      }
    });

    test('sau di trú Hà Giang -> Tuyên Quang (gia phả giữ Hà Giang): updateSpaceMember (Gia đình) + syncPersonFields đổi sang Hà Nội hoặc xoá rỗng vẫn giữ Hà Giang', () {
      for (final targetProvince in ['Hà Nội', '']) {
        final s = FamilyHubState();
        s.completeOnboardingCreateNew(
          fullName: 'Nguyễn Chi',
          province: 'Hà Giang',
          familyName: 'Nhà Chi',
        );
        final pid = s.myPersonId;
        const childPid = 'p_con_hg';
        s.genealogy.addMember(
          const ClanMember(
            id: childPid,
            name: 'Nguyễn Con',
            relation: 'Con',
            branch: 'Chi chính',
            generation: 3,
            province: 'Hà Giang',
          ),
        );
        s.addSpaceMember(
          AppSpace.family,
          const SpaceMember(
            id: 'fm_con_hg',
            personId: childPid,
            name: 'Nguyễn Con',
            relation: 'Con',
            note: '',
            role: 'Thành viên',
            accessLevel: SpaceAccessLevel.member,
            province: 'Hà Giang',
          ),
        );
        expect(s.migrateLegacyProvinces(), isTrue);
        expect(s.personForId(pid)!.province, 'Tuyên Quang');
        expect(s.personForId(childPid)!.province, 'Tuyên Quang');
        expect(s.genealogy.findMember(pid)!.province, 'Hà Giang');
        expect(s.genealogy.findMember(childPid)!.province, 'Hà Giang');

        final famSelf = s
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.effectivePersonId == pid);
        expect(
          s.updateSpaceMember(
            AppSpace.family,
            famSelf.copyWith(province: targetProvince),
          ),
          isTrue,
        );
        expect(s.personForId(pid)!.province, targetProvince);
        expect(
          s.genealogy.findMember(pid)!.province,
          'Hà Giang',
          reason: 'updateSpaceMember(family) -> "$targetProvince"',
        );

        s.syncPersonFields(
          personId: childPid,
          province: targetProvince,
          allowEmptyProvince: true,
        );
        expect(s.personForId(childPid)!.province, targetProvince);
        expect(
          s.genealogy.findMember(childPid)!.province,
          'Hà Giang',
          reason: 'syncPersonFields -> "$targetProvince"',
        );
        s.dispose();
      }
    });

    test('sau di trú Hà Giang -> Tuyên Quang (gia phả giữ Hà Giang): applyRemoteJson (persons) đổi sang Hà Nội hoặc xoá rỗng vẫn giữ Hà Giang', () {
      for (final targetProvince in ['Hà Nội', '']) {
        final s = FamilyHubState();
        s.completeOnboardingCreateNew(
          fullName: 'Nguyễn Dũng',
          province: 'Hà Giang',
          familyName: 'Nhà Dũng',
        );
        final pid = s.myPersonId;
        expect(s.migrateLegacyProvinces(), isTrue);
        expect(s.personForId(pid)!.province, 'Tuyên Quang');
        expect(s.genealogy.findMember(pid)!.province, 'Hà Giang');

        final remotePersons = [
          for (final p in s.allPersons)
            p.id == pid
                ? p.copyWith(province: targetProvince).toJson()
                : p.toJson(),
        ];
        s.applyRemoteJson({'persons': remotePersons}, scope: SyncScope.family);
        expect(s.personForId(pid)!.province, targetProvince);
        expect(s.userProfile.province, targetProvince);
        expect(
          s.genealogy.findMember(pid)!.province,
          'Hà Giang',
          reason: 'applyRemoteJson(persons) -> "$targetProvince"',
        );
        s.dispose();
      }
    });

    test('tỉnh hiện hành chuẩn Tuyên Quang trên cả hồ sơ và gia phả vẫn cập nhật sang Hà Nội khi !isClanCloudBound', () {
      // 1. updateUserProfile (nhánh myPersonId trùng node gia phả)
      final s1 = FamilyHubState();
      s1.completeOnboardingCreateNew(
        fullName: 'Nguyễn Chuẩn',
        province: 'Tuyên Quang',
        familyName: 'Nhà Chuẩn',
      );
      final pid1 = s1.myPersonId;
      expect(s1.isClanCloudBound, isFalse);
      expect(s1.userProfile.province, 'Tuyên Quang');
      expect(s1.genealogy.findMember(pid1)!.province, 'Tuyên Quang');

      s1.updateUserProfile(s1.userProfile.copyWith(province: 'Hà Nội'));
      expect(s1.userProfile.province, 'Hà Nội');
      expect(s1.personForId(pid1)!.province, 'Hà Nội');
      expect(s1.genealogy.findMember(pid1)!.province, 'Hà Nội');
      s1.dispose();

      // 2. updateUserProfile (nhánh linkedGenealogyMemberId != myPersonId)
      final s2 = FamilyHubState();
      s2.completeOnboardingCreateNew(
        fullName: 'Trần Chuẩn',
        province: 'Tuyên Quang',
        familyName: 'Nhà Trần Chuẩn',
      );
      const linkedId = 'gm_linked_tq';
      s2.genealogy.addMember(
        const ClanMember(
          id: linkedId,
          name: 'Trần Chuẩn (Phả)',
          relation: 'Cháu',
          branch: 'Chi 1',
          generation: 2,
          province: 'Tuyên Quang',
        ),
      );
      expect(s2.isClanCloudBound, isFalse);
      s2.updateUserProfile(
        s2.userProfile.copyWith(
          province: 'Hà Nội',
          linkedGenealogyMemberId: linkedId,
        ),
      );
      expect(s2.genealogy.findMember(linkedId)!.province, 'Hà Nội');
      s2.dispose();

      // 3. updateSpaceMember (Gia đình) + syncPersonFields & applyRemoteJson
      final s3 = FamilyHubState();
      s3.completeOnboardingCreateNew(
        fullName: 'Lê Chuẩn',
        province: 'Tuyên Quang',
        familyName: 'Nhà Lê Chuẩn',
      );
      final pid3 = s3.myPersonId;
      final famSelf = s3
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.effectivePersonId == pid3);
      expect(
        s3.updateSpaceMember(
          AppSpace.family,
          famSelf.copyWith(province: 'Hà Nội'),
        ),
        isTrue,
      );
      expect(s3.genealogy.findMember(pid3)!.province, 'Hà Nội');

      final remotePersons = [
        for (final p in s3.allPersons)
          p.id == pid3 ? p.copyWith(province: 'Đà Nẵng').toJson() : p.toJson(),
      ];
      s3.applyRemoteJson({'persons': remotePersons}, scope: SyncScope.family);
      expect(s3.genealogy.findMember(pid3)!.province, 'Đà Nẵng');
      s3.dispose();
    });

    test('isClanCloudBound: updateUserProfile (linkedGenealogyMemberId != pid) đổi nơi ở vẫn giữ nguyên tỉnh trên cây họ', () {
      for (final initialGmProvince in ['Tuyên Quang', '']) {
        final s = FamilyHubState();
        s.completeOnboardingCreateNew(
          fullName: 'Trần Minh',
          province: 'Tuyên Quang',
          familyName: 'Nhà Minh',
        );
        const linkedId = 'gm_clan_linked';
        s.genealogy.addMember(
          ClanMember(
            id: linkedId,
            name: 'Trần Minh (Phả)',
            relation: 'Cháu',
            branch: 'Chi 1',
            generation: 2,
            province: initialGmProvince,
          ),
        );
        s.bindCloudClan(
          uid: 'u_minh',
          clanId: 'C_MINH',
          personId: linkedId,
          level: SpaceAccessLevel.admin,
        );
        expect(s.isClanCloudBound, isTrue);

        s.updateUserProfile(
          s.userProfile.copyWith(
            fullName: 'Trần Minh Mới',
            province: 'Hà Nội',
            linkedGenealogyMemberId: linkedId,
          ),
        );
        expect(s.userProfile.province, 'Hà Nội');
        expect(s.personForId(s.myPersonId)!.province, 'Hà Nội');
        expect(s.genealogy.findMember(linkedId)!.name, 'Trần Minh Mới');
        expect(
          s.genealogy.findMember(linkedId)!.province,
          initialGmProvince,
          reason: 'isClanCloudBound không đồng bộ tỉnh sang linkedGm (ban đầu="$initialGmProvince")',
        );
        s.dispose();
      }
    });

    test('SyncEngine: máy cũ nâng cấp (có shadow cũ) đẩy TP. Hồ Chí Minh lên server, giữ nguyên gia phả', () async {
      final backend = MemoryBackend();
      const fid = 'F_UPG';
      const cid = 'C_UPG';

      final oldState = FamilyHubState(storage: MemoryKeyValueStore());
      oldState.completeOnboardingCreateNew(
        fullName: 'Anh Hải',
        province: 'Bình Dương',
        familyName: 'Nhà Hải',
      );
      final famPid = oldState.myPersonId;
      oldState.createClan(name: 'Họ Hải', templePlace: 'Hà Giang');
      oldState.updateSpaceSettings(
        oldState.spaceSettings(AppSpace.clan).copyWith(
          clanHometown: 'Hà Giang',
        ),
      );
      final clanMember = oldState.genealogy.findMember(famPid)!;
      oldState.genealogy.updateMember(clanMember.copyWith(province: 'Hà Giang'));
      // Ép PersonRecord về 'Bình Dương' giống dữ liệu trước khi nâng cấp
      final oldJson = oldState.toJson();
      final oldPersons = (oldJson['persons'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final p in oldPersons) {
        if (p['id'] == famPid) p['province'] = 'Bình Dương';
      }
      oldJson['persons'] = oldPersons;
      oldState.dispose();

      final store = MemoryKeyValueStore();
      await store.writeJson(
        FamilyHubState.migrationCleanSampleV1Key,
        {'done': true},
      );
      await store.writeJson(FamilyHubState.storageKey, oldJson);

      // Seed server và shadow cũ với 'Bình Dương' đúng định dạng diffForScope
      final famSeedRemote = MemoryRemoteStore.client(backend, 'OLD');
      final tmpState = FamilyHubState()..applyRemoteJson(oldJson);
      final famCfg = SyncSpaceConfig.family(tmpState);
      final famSpaceProj = famCfg.project(oldJson);
      await store.writeJson('sync_shadow_$fid', famSpaceProj);
      await famSeedRemote.apply(
        diffForScope(
          before: const {},
          after: famSpaceProj,
          scope: SyncScope.family,
          basePath: 'families/$fid',
          routes: famCfg.routes,
        ),
        deviceId: 'OLD',
      );

      final clanCfg = SyncSpaceConfig.clan(tmpState, clanSide: () => 'noi');
      final clanSpaceProj = clanCfg.project(oldJson);
      await store.writeJson('sync_shadow_$cid', clanSpaceProj);
      await famSeedRemote.apply(
        diffForScope(
          before: const {},
          after: clanSpaceProj,
          scope: SyncScope.clan,
          basePath: 'clans/$cid',
          routes: clanCfg.routes,
        ),
        deviceId: 'OLD',
      );
      tmpState.dispose();

      // Mở app sau nâng cấp
      final upgraded = FamilyHubState(storage: store);
      await upgraded.loadFromStorage();
      upgraded.bindCloudIdentity(
        uid: 'u1',
        personId: famPid,
        level: SpaceAccessLevel.admin,
        familyId: fid,
      );
      upgraded.bindCloudClan(
        uid: 'u1',
        clanId: cid,
        personId: famPid,
        level: SpaceAccessLevel.admin,
      );
      expect(upgraded.personForId(famPid)!.province, 'TP. Hồ Chí Minh');
      expect(upgraded.genealogy.findMember(famPid)!.province, 'Hà Giang');

      final famRemote = MemoryRemoteStore.client(backend, 'A');
      final famEngine = SyncEngine(
        state: upgraded,
        remote: famRemote,
        local: store,
        deviceId: 'A',
      );
      await famEngine.startSpace(fid);
      await _settleSync();

      final clanRemote = MemoryRemoteStore.client(backend, 'A');
      final clanEngine = SyncEngine(
        state: upgraded,
        remote: clanRemote,
        local: store,
        deviceId: 'A',
        space: SyncSpaceConfig.clan(upgraded, clanSide: () => 'noi'),
      );
      await clanEngine.startSpace(cid);
      await _settleSync();

      final srvPersons = await famRemote.fetchAll('families/$fid/persons');
      expect(srvPersons[famPid]?['province'], 'TP. Hồ Chí Minh');
      final srvFamSettings =
          await famRemote.fetchAll('families/$fid/spaceSettings');
      final srvFamMembers = ((srvFamSettings['value']?['value']
          as Map?)?['members'] as List?) ?? [];
      expect((srvFamMembers.first as Map)['province'], 'TP. Hồ Chí Minh');

      final srvClanPersons =
          await clanRemote.fetchAll('clans/$cid/clanPersons');
      expect(srvClanPersons[famPid]?['province'], 'Hà Giang');
      expect(upgraded.genealogy.findMember(famPid)!.province, 'Hà Giang');

      await famEngine.stop();
      await clanEngine.stop();
      upgraded.dispose();
    });

    test('SyncEngine: máy mới đăng nhập server cũ (Bình Dương) di trú 1 lần & đẩy TP. Hồ Chí Minh không đụng gia phả', () async {
      final backend = MemoryBackend();
      const fid = 'F_LEGACY';
      const cid = 'C_LEGACY';
      final seedRemote = MemoryRemoteStore.client(backend, 'LEGACY');

      final legacyState = FamilyHubState(storage: MemoryKeyValueStore());
      legacyState.completeOnboardingCreateNew(
        fullName: 'Chú Ba',
        province: 'Bình Dương',
        familyName: 'Nhà Ba',
      );
      final famPid = legacyState.myPersonId;
      legacyState.createClan(name: 'Họ Ba', templePlace: 'Hà Giang');
      legacyState.updateSpaceSettings(
        legacyState.spaceSettings(AppSpace.clan).copyWith(
          clanHometown: 'Hà Giang',
          members: [
            SpaceMember(
              id: 'clan_mem_ba',
              personId: famPid,
              name: 'Chú Ba',
              relation: 'Chú',
              note: 'Chi 1',
              role: 'Admin',
              accessLevel: SpaceAccessLevel.admin,
              province: 'Bình Dương',
            ),
          ],
        ),
      );
      final legacyJson = legacyState.toJson();
      final legacyPersons = (legacyJson['persons'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final p in legacyPersons) {
        if (p['id'] == famPid) p['province'] = 'Bình Dương';
      }
      legacyJson['persons'] = legacyPersons;
      final legacyGen = Map<String, dynamic>.from(legacyJson['genealogy'] as Map);
      final legacyGenMembers = (legacyGen['members'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final m in legacyGenMembers) {
        if (m['id'] == famPid) m['province'] = 'Hà Giang';
      }
      legacyGen['members'] = legacyGenMembers;
      legacyJson['genealogy'] = legacyGen;

      final famCfg = SyncSpaceConfig.family(legacyState);
      final famProj = famCfg.project(legacyJson);
      await seedRemote.apply(
        diffForScope(
          before: const {},
          after: famProj,
          scope: SyncScope.family,
          basePath: 'families/$fid',
          routes: famCfg.routes,
        ),
        deviceId: 'LEGACY',
      );

      final clanCfg = SyncSpaceConfig.clan(legacyState, clanSide: () => 'noi');
      final clanProj = clanCfg.project(legacyJson);
      await seedRemote.apply(
        diffForScope(
          before: const {},
          after: clanProj,
          scope: SyncScope.clan,
          basePath: 'clans/$cid',
          routes: clanCfg.routes,
        ),
        deviceId: 'LEGACY',
      );
      legacyState.dispose();

      // Máy mới chưa có shadow
      final newStore = MemoryKeyValueStore();
      final newDevice = FamilyHubState(storage: newStore);
      await newDevice.loadFromStorage(enableFirstRunOnboarding: true);
      newDevice.bindCloudIdentity(
        uid: 'u_ba',
        personId: famPid,
        level: SpaceAccessLevel.admin,
        familyId: fid,
      );
      newDevice.bindCloudClan(
        uid: 'u_ba',
        clanId: cid,
        personId: famPid,
        level: SpaceAccessLevel.admin,
      );

      final famRemote = MemoryRemoteStore.client(backend, 'NEW');
      final famEngine = SyncEngine(
        state: newDevice,
        remote: famRemote,
        local: newStore,
        deviceId: 'NEW',
      );
      await famEngine.startSpace(fid);
      await _settleSync();

      final clanRemote = MemoryRemoteStore.client(backend, 'NEW');
      final clanEngine = SyncEngine(
        state: newDevice,
        remote: clanRemote,
        local: newStore,
        deviceId: 'NEW',
        space: SyncSpaceConfig.clan(newDevice, clanSide: () => 'noi'),
      );
      await clanEngine.startSpace(cid);
      await _settleSync();

      expect(newDevice.userProfile.province, 'TP. Hồ Chí Minh');
      expect(newDevice.personForId(famPid)?.province, 'TP. Hồ Chí Minh');
      expect(
        newDevice.spaceSettings(AppSpace.family).members.first.province,
        'TP. Hồ Chí Minh',
      );
      expect(
        newDevice.spaceSettings(AppSpace.clan).members.first.province,
        'TP. Hồ Chí Minh',
      );
      expect(newDevice.genealogy.findMember(famPid)?.province, 'Hà Giang');
      expect(newDevice.spaceSettings(AppSpace.clan).clanHometown, 'Hà Giang');

      final srvPersons = await famRemote.fetchAll('families/$fid/persons');
      expect(srvPersons[famPid]?['province'], 'TP. Hồ Chí Minh');
      final srvFamSettings =
          await famRemote.fetchAll('families/$fid/spaceSettings');
      final srvFamMembers = ((srvFamSettings['value']?['value']
          as Map?)?['members'] as List?) ?? [];
      expect((srvFamMembers.first as Map)['province'], 'TP. Hồ Chí Minh');

      final srvClanPersons =
          await clanRemote.fetchAll('clans/$cid/clanPersons');
      expect(srvClanPersons[famPid]?['province'], 'Hà Giang');
      final srvClanSettings =
          await clanRemote.fetchAll('clans/$cid/spaceSettings');
      final srvClanMap = srvClanSettings['value']?['value'] as Map? ?? {};
      expect(srvClanMap['clanHometown'], 'Hà Giang');
      expect(
        ((srvClanMap['members'] as List).first as Map)['province'],
        'TP. Hồ Chí Minh',
      );

      expect(
        (await newStore.readJson('migration_provinces34_sync_family_$fid'))?['done'],
        isTrue,
      );
      expect(
        (await newStore.readJson('migration_provinces34_sync_clan_$cid'))?['done'],
        isTrue,
      );

      await famEngine.stop();
      await clanEngine.stop();
      newDevice.dispose();
    });

    test('SyncEngine: member/senior vào server cũ không ghi route cấm quyền và không báo lỗi quyền', () async {
      for (final level in ['member', 'senior']) {
        final backend = MemoryBackend();
        const fid = 'F_PERM';
        final seedRemote = MemoryRemoteStore.client(backend, 'ADMIN');

        final adminSeed = FamilyHubState(storage: MemoryKeyValueStore());
        adminSeed.completeOnboardingCreateNew(
          fullName: 'Quản trị',
          province: 'Bình Dương',
          familyName: 'Nhà Thử',
        );
        final pid = adminSeed.myPersonId;
        final famCfg = SyncSpaceConfig.family(adminSeed);
        final proj = famCfg.project(adminSeed.toJson());
        await seedRemote.apply(
          diffForScope(
            before: const {},
            after: proj,
            scope: SyncScope.family,
            basePath: 'families/$fid',
            routes: famCfg.routes,
          ),
          deviceId: 'ADMIN',
        );
        adminSeed.dispose();

        final store = MemoryKeyValueStore();
        final clientState = FamilyHubState(storage: store);
        await clientState.loadFromStorage(enableFirstRunOnboarding: true);
        clientState.bindCloudIdentity(
          uid: 'u_$level',
          personId: pid,
          level: level == 'senior'
              ? SpaceAccessLevel.viewer
              : SpaceAccessLevel.member,
          familyId: fid,
          cloudLevel: level,
        );

        final spyRemote =
            _SpyRemoteStore(MemoryRemoteStore.client(backend, level));
        final engine = SyncEngine(
          state: clientState,
          remote: spyRemote,
          local: store,
          deviceId: level,
        );
        await engine.startSpace(fid);
        await _settleSync();

        expect(engine.isPermissionDenied, isFalse, reason: level);
        expect(engine.status.value, SyncStatus.synced, reason: level);

        final sentCols =
            spyRemote.allOps.map((op) => op.path.split('/').last).toSet();
        expect(sentCols, isNot(contains('spaceSettings')), reason: level);

        final srvPersons = await spyRemote.fetchAll('families/$fid/persons');
        final srvSettings =
            await spyRemote.fetchAll('families/$fid/spaceSettings');
        final srvMemberProv = (((srvSettings['value']?['value']
                as Map?)?['members'] as List)
            .first as Map)['province'];
        expect(srvMemberProv, 'Bình Dương', reason: level);

        if (level == 'member') {
          expect(sentCols, contains('persons'));
          expect(srvPersons[pid]?['province'], 'TP. Hồ Chí Minh');
        } else {
          expect(sentCols, isNot(contains('persons')));
          expect(srvPersons[pid]?['province'], 'Bình Dương');
        }

        await engine.stop();
        clientState.dispose();
      }
    });

    test('SyncEngine: mất mạng lúc startSpace rồi có mạng lại retry di trú 1 lần và đẩy TP. Hồ Chí Minh không chạm clanPersons', () async {
      final backend = MemoryBackend();
      const fid = 'F_OFFLINE_RETRY';
      const cid = 'C_OFFLINE_RETRY';
      final seedRemote = MemoryRemoteStore.client(backend, 'LEGACY');

      final legacyState = FamilyHubState(storage: MemoryKeyValueStore());
      legacyState.completeOnboardingCreateNew(
        fullName: 'Cô Tư',
        province: 'Bình Dương',
        familyName: 'Nhà Tư',
      );
      final famPid = legacyState.myPersonId;
      legacyState.createClan(name: 'Họ Tư', templePlace: 'Hà Giang');
      final legacyJson = legacyState.toJson();
      final legacyPersons = (legacyJson['persons'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final p in legacyPersons) {
        if (p['id'] == famPid) p['province'] = 'Bình Dương';
      }
      legacyJson['persons'] = legacyPersons;
      final legacyGen = Map<String, dynamic>.from(legacyJson['genealogy'] as Map);
      final legacyGenMembers = (legacyGen['members'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final m in legacyGenMembers) {
        if (m['id'] == famPid) m['province'] = 'Hà Giang';
      }
      legacyGen['members'] = legacyGenMembers;
      legacyJson['genealogy'] = legacyGen;

      final famCfg = SyncSpaceConfig.family(legacyState);
      await seedRemote.apply(
        diffForScope(
          before: const {},
          after: famCfg.project(legacyJson),
          scope: SyncScope.family,
          basePath: 'families/$fid',
          routes: famCfg.routes,
        ),
        deviceId: 'LEGACY',
      );
      final clanCfg = SyncSpaceConfig.clan(legacyState, clanSide: () => 'noi');
      await seedRemote.apply(
        diffForScope(
          before: const {},
          after: clanCfg.project(legacyJson),
          scope: SyncScope.clan,
          basePath: 'clans/$cid',
          routes: clanCfg.routes,
        ),
        deviceId: 'LEGACY',
      );
      legacyState.dispose();

      final newStore = MemoryKeyValueStore();
      final client = FamilyHubState(storage: newStore);
      await client.loadFromStorage(enableFirstRunOnboarding: true);
      client.bindCloudIdentity(
        uid: 'u_tu',
        personId: famPid,
        level: SpaceAccessLevel.admin,
        familyId: fid,
      );

      final famRemote = MemoryRemoteStore.client(backend, 'OFFLINE_CLIENT');
      famRemote.offline = true;
      final spyFamRemote = _SpyRemoteStore(famRemote);
      final engine = SyncEngine(
        state: client,
        remote: spyFamRemote,
        local: newStore,
        deviceId: 'OFFLINE_CLIENT',
        pullRetryInterval: const Duration(milliseconds: 25),
      );
      await engine.startSpace(fid);
      await _settleSync();

      // Lúc đang offline: chưa pull, chưa chạy migration sync
      expect(engine.status.value, SyncStatus.offline);
      expect(
        await newStore.readJson('migration_provinces34_sync_family_$fid'),
        isNull,
      );

      // Có mạng trở lại -> timer retry tự pull, di trú 1 lần và push TP. Hồ Chí Minh
      famRemote.offline = false;
      for (var i = 0; i < 40 && engine.status.value != SyncStatus.synced; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await _settleSync();
      }

      expect(engine.status.value, SyncStatus.synced);
      expect(client.userProfile.province, 'TP. Hồ Chí Minh');
      expect(client.personForId(famPid)?.province, 'TP. Hồ Chí Minh');
      expect(
        (await newStore.readJson('migration_provinces34_sync_family_$fid'))?['done'],
        isTrue,
      );

      final srvPersons = await seedRemote.fetchAll('families/$fid/persons');
      expect(srvPersons[famPid]?['province'], 'TP. Hồ Chí Minh');
      final srvClanPersons = await seedRemote.fetchAll('clans/$cid/clanPersons');
      expect(srvClanPersons[famPid]?['province'], 'Hà Giang');
      expect(
        spyFamRemote.allOps.any((op) => op.path.contains('clanPersons')),
        isFalse,
      );

      await engine.stop();
      client.dispose();
    });

    test('SyncEngine: Dòng họ với vai trò member không phải admin khi server cũ còn Bình Dương không lỗi quyền', () async {
      final backend = MemoryBackend();
      const cid = 'C_MEMBER_PERM';
      final seedRemote = MemoryRemoteStore.client(backend, 'ADMIN');

      final adminSeed = FamilyHubState(storage: MemoryKeyValueStore());
      adminSeed.completeOnboardingCreateNew(
        fullName: 'Bác Trưởng',
        province: 'Bình Dương',
        familyName: 'Nhà Trưởng',
      );
      final adminPid = adminSeed.myPersonId;
      adminSeed.createClan(name: 'Họ Nguyễn', templePlace: 'Hà Giang');
      adminSeed.updateSpaceSettings(
        adminSeed.spaceSettings(AppSpace.clan).copyWith(
          clanHometown: 'Hà Giang',
          members: [
            SpaceMember(
              id: 'cm_admin',
              personId: adminPid,
              name: 'Bác Trưởng',
              relation: 'Trưởng họ',
              note: 'Chi 1',
              role: 'Admin',
              accessLevel: SpaceAccessLevel.admin,
              province: 'Bình Dương',
            ),
            const SpaceMember(
              id: 'cm_member',
              personId: 'p_clan_mem',
              name: 'Cháu Năm',
              relation: 'Cháu',
              note: 'Chi 1',
              role: 'Thành viên',
              accessLevel: SpaceAccessLevel.member,
              province: 'Bình Dương',
            ),
          ],
        ),
      );
      adminSeed.genealogy.addMember(
        const ClanMember(
          id: 'p_clan_mem',
          name: 'Cháu Năm',
          relation: 'Cháu',
          branch: 'Chi 1',
          generation: 3,
          province: 'Hà Giang',
        ),
      );

      final clanCfg = SyncSpaceConfig.clan(adminSeed, clanSide: () => 'noi');
      await seedRemote.apply(
        diffForScope(
          before: const {},
          after: clanCfg.project(adminSeed.toJson()),
          scope: SyncScope.clan,
          basePath: 'clans/$cid',
          routes: clanCfg.routes,
        ),
        deviceId: 'ADMIN',
      );
      adminSeed.dispose();

      final store = MemoryKeyValueStore();
      final memberState = FamilyHubState(storage: store);
      await memberState.loadFromStorage(enableFirstRunOnboarding: true);
      memberState.bindCloudClan(
        uid: 'u_nam',
        clanId: cid,
        personId: 'p_clan_mem',
        level: SpaceAccessLevel.member,
      );

      final spyRemote =
          _SpyRemoteStore(MemoryRemoteStore.client(backend, 'CLAN_MEM'));
      final engine = SyncEngine(
        state: memberState,
        remote: spyRemote,
        local: store,
        deviceId: 'CLAN_MEM',
        space: SyncSpaceConfig.clan(memberState, clanSide: () => 'noi'),
      );
      await engine.startSpace(cid);
      await _settleSync();

      expect(engine.isPermissionDenied, isFalse);
      expect(engine.status.value, SyncStatus.synced);

      final sentCols =
          spyRemote.allOps.map((op) => op.path.split('/').last).toSet();
      expect(sentCols, isNot(contains('spaceSettings')));
      expect(sentCols, isNot(contains('clanPersons')));

      final srvSettings = await seedRemote.fetchAll('clans/$cid/spaceSettings');
      final srvMembers = ((srvSettings['value']?['value']
          as Map?)?['members'] as List?) ?? [];
      expect((srvMembers.last as Map)['province'], 'Bình Dương');
      final srvClanPersons = await seedRemote.fetchAll('clans/$cid/clanPersons');
      expect(srvClanPersons['p_clan_mem']?['province'], 'Hà Giang');

      await engine.stop();
      memberState.dispose();
    });
  });

  group('4. HubProvincePicker chế độ thường (34 tỉnh mới)', () {
    testWidgets('chỉ liệt kê 34 tỉnh, tìm Hà Giang hiện Tuyên Quang (gồm Hà Giang cũ) và chuẩn hoá value cũ', (tester) async {
      String picked = 'Hà Giang';
      await tester.pumpWidget(_host(
        StatefulBuilder(
          builder: (context, setState) => HubProvincePicker(
            value: picked,
            onChanged: (v) => setState(() => picked = v),
          ),
        ),
      ));

      // Value cũ 'Hà Giang' tự chuẩn hoá hiển thị thành 'Tuyên Quang'
      expect(find.text('Tuyên Quang'), findsOneWidget);
      expect(find.text('Hà Giang'), findsNothing);

      await tester.tap(find.byType(HubProvincePicker));
      await tester.pumpAndSettle();

      // Mở ra ở chế độ thường: không có nhóm Tỉnh cũ và không có mục 'Hà Giang (nay là Tuyên Quang)'
      expect(find.text('Tỉnh cũ (trước 7/2025)'), findsNothing);
      expect(find.textContaining('nay là Tuyên Quang'), findsNothing);
      expect(find.text('Hà Nội'), findsOneWidget);

      // Gõ tìm 'Hà Giang' -> hiện 'Tuyên Quang (gồm Hà Giang cũ)', chọn trả về 'Tuyên Quang'
      await tester.enterText(find.byType(TextField).last, 'Hà Giang');
      await tester.pumpAndSettle();
      expect(find.text('Tuyên Quang (gồm Hà Giang cũ)'), findsOneWidget);
      expect(find.textContaining('Dùng "'), findsNothing);

      await tester.tap(find.text('Tuyên Quang (gồm Hà Giang cũ)'));
      await tester.pumpAndSettle();
      expect(picked, 'Tuyên Quang');

      // Tìm alias 'Sài Gòn' -> hiện 'TP. Hồ Chí Minh'
      await tester.tap(find.byType(HubProvincePicker));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Sài Gòn');
      await tester.pumpAndSettle();
      expect(find.text('TP. Hồ Chí Minh'), findsOneWidget);
      await tester.tap(find.text('TP. Hồ Chí Minh'));
      await tester.pumpAndSettle();
      expect(picked, 'TP. Hồ Chí Minh');

      // Tìm tên tỉnh cũ không dấu gạch nối 'Bà Rịa Vũng Tàu' -> hiện 'TP. Hồ Chí Minh (gồm Bà Rịa - Vũng Tàu cũ)'
      await tester.tap(find.byType(HubProvincePicker));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Bà Rịa Vũng Tàu');
      await tester.pumpAndSettle();
      expect(
        find.text('TP. Hồ Chí Minh (gồm Bà Rịa - Vũng Tàu cũ)'),
        findsOneWidget,
      );
      await tester.tap(find.text('TP. Hồ Chí Minh (gồm Bà Rịa - Vũng Tàu cũ)'));
      await tester.pumpAndSettle();
      expect(picked, 'TP. Hồ Chí Minh');
    });
  });

  group('5. HubProvincePicker chế độ gia phả (tỉnh cũ + nhập tự do)', () {
    testWidgets('hiện nhóm Tỉnh cũ, giữ nguyên tỉnh cũ khi chọn và hỗ trợ nhập tự do', (tester) async {
      String picked = '';
      await tester.pumpWidget(_host(
        StatefulBuilder(
          builder: (context, setState) => HubProvincePicker(
            label: 'Quê quán, nơi ở',
            value: picked,
            includeLegacyProvinces: true,
            allowCustomText: true,
            onChanged: (v) => setState(() => picked = v),
          ),
        ),
      ));

      await tester.tap(find.byType(HubProvincePicker));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'Hà Giang');
      await tester.pumpAndSettle();
      expect(find.text('Tuyên Quang (gồm Hà Giang cũ)'), findsOneWidget);
      expect(find.text('Tỉnh cũ (trước 7/2025)'), findsOneWidget);
      expect(find.text('Hà Giang (nay là Tuyên Quang)'), findsOneWidget);
      expect(find.text('Dùng "Hà Giang"'), findsNothing);

      await tester.tap(find.text('Hà Giang (nay là Tuyên Quang)'));
      await tester.pumpAndSettle();
      expect(picked, 'Hà Giang');

      // Mở lại và gõ tên địa danh tự do
      await tester.tap(find.byType(HubProvincePicker));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Phủ Từ Sơn, Kinh Bắc');
      await tester.pumpAndSettle();
      expect(find.text('Dùng "Phủ Từ Sơn, Kinh Bắc"'), findsOneWidget);

      await tester.tap(find.text('Dùng "Phủ Từ Sơn, Kinh Bắc"'));
      await tester.pumpAndSettle();
      expect(picked, 'Phủ Từ Sơn, Kinh Bắc');
      // Trường đóng hiện đúng chữ tự nhập thay vì placeholder
      expect(find.text('Phủ Từ Sơn, Kinh Bắc'), findsOneWidget);
      expect(find.text('Chọn tỉnh, thành phố'), findsNothing);

      // Tìm 'Thừa Thiên - Huế' (có gạch nối) -> hiện 'Thừa Thiên Huế (nay là Huế)' và chọn giữ nguyên 'Thừa Thiên Huế'
      await tester.tap(find.byType(HubProvincePicker));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Thừa Thiên - Huế');
      await tester.pumpAndSettle();
      expect(find.text('Thừa Thiên Huế (nay là Huế)'), findsOneWidget);
      await tester.tap(find.text('Thừa Thiên Huế (nay là Huế)'));
      await tester.pumpAndSettle();
      expect(picked, 'Thừa Thiên Huế');
    });

    testWidgets('form gia phả GenealogyDualView dùng includeLegacyProvinces và allowCustomText', (tester) async {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);
      await tester.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: GenealogyDualView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.person_add_alt_1_rounded));
      await tester.pumpAndSettle();

      final pickerFinder = find.byType(HubProvincePicker);
      await tester.ensureVisible(pickerFinder);
      final picker = tester.widget<HubProvincePicker>(pickerFinder);
      expect(picker.includeLegacyProvinces, isTrue);
      expect(picker.allowCustomText, isTrue);
    });
  });

  group('6. Chế độ Người cao tuổi (390x844, textScale 1.6)', () {
    testWidgets('không RenderFlex overflow và nút Bỏ chọn nằm trên 1 dòng', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      String normalVal = 'Hà Nội';
      String legacyVal = 'Phủ Từ Sơn, Kinh Bắc';
      await tester.pumpWidget(_host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatefulBuilder(
              builder: (context, setState) => HubProvincePicker(
                value: normalVal,
                onChanged: (v) => setState(() => normalVal = v),
              ),
            ),
            const SizedBox(height: 12),
            StatefulBuilder(
              builder: (context, setState) => HubProvincePicker(
                label: 'Quê quán, nơi ở',
                value: legacyVal,
                includeLegacyProvinces: true,
                allowCustomText: true,
                onChanged: (v) => setState(() => legacyVal = v),
              ),
            ),
          ],
        ),
        textScale: 1.6,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Mở chế độ thường (tìm 'Hà Giang')
      await tester.tap(
        find.descendant(
          of: find.byType(HubProvincePicker).first,
          matching: find.byType(InkWell),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final clearFinder = find.text('Bỏ chọn');
      expect(clearFinder, findsOneWidget);
      final clearText = tester.widget<Text>(clearFinder);
      expect(clearText.maxLines, 1);
      expect(clearText.softWrap, isFalse);

      final clearBox = tester.getSize(clearFinder);
      final effectiveStyle =
          DefaultTextStyle.of(tester.element(clearFinder))
              .style
              .merge(clearText.style);
      final tp = TextPainter(
        text: TextSpan(
          text: 'Bỏ chọn',
          style: effectiveStyle,
        ),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(1.6),
      )..layout(maxWidth: clearBox.width + 2);
      expect(tp.computeLineMetrics().length, 1);
      expect(clearBox.height, lessThanOrEqualTo(tp.height * 1.1));

      await tester.enterText(find.byType(TextField).last, 'Hà Giang');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Đóng sheet thường
      await tester.tap(find.text('Bỏ chọn'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Mở chế độ gia phả (tìm 'Bà Rịa' rồi nhập tự do)
      await tester.tap(
        find.descendant(
          of: find.byType(HubProvincePicker).last,
          matching: find.byType(InkWell),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Bà Rịa');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField).last, 'Xã Đông Sơn, Hải Dương cũ');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('showHubSelectSheet với clearLabel dài không overflow và giữ 1 dòng ở 390x844, textScale 1.6', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const longClear = 'Không có (người đứng đầu)';
      const sheetTitle = 'Chọn cha trên gia phả';
      HubSelectPickResult<String>? picked;

      await tester.pumpWidget(_host(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              picked = await showHubSelectSheet<String>(
                context: context,
                title: sheetTitle,
                options: const [
                  HubSelectOption(value: 'p1', label: 'Cụ Tổ'),
                  HubSelectOption(value: 'p2', label: 'Ông Hai'),
                ],
                selectedValue: 'p1',
                allowClear: true,
                clearLabel: longClear,
              );
            },
            child: const Text('Mở bảng chọn'),
          ),
        ),
        textScale: 1.6,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mở bảng chọn'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final clearFinder = find.text(longClear);
      expect(clearFinder, findsOneWidget);
      final clearText = tester.widget<Text>(clearFinder);
      expect(clearText.maxLines, 1);
      expect(clearText.softWrap, isFalse);

      final btnFinder = find.ancestor(
        of: clearFinder,
        matching: find.byType(TextButton),
      );
      expect(btnFinder, findsOneWidget);
      final btnSize = tester.getSize(btnFinder);
      expect(btnSize.width, lessThanOrEqualTo(390 * 0.45 + 0.01));

      final titleSize = tester.getSize(find.text(sheetTitle));
      expect(titleSize.width, greaterThanOrEqualTo(120));

      final clearBox = tester.getSize(clearFinder);
      final effectiveStyle =
          DefaultTextStyle.of(tester.element(clearFinder))
              .style
              .merge(clearText.style);
      final tp = TextPainter(
        text: TextSpan(text: longClear, style: effectiveStyle),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(1.6),
      )..layout();
      expect(tp.computeLineMetrics().length, 1);
      expect(clearBox.height, lessThanOrEqualTo(tp.height * 1.1));

      await tester.tap(clearFinder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(picked, isNotNull);
      expect(picked!.value, isNull);
    });
  });

  group('7. Không emoji và bỏ cấp huyện ở gợi ý / dữ liệu mẫu', () {
    test('tên tỉnh/thành không chứa emoji, mẫu và khuyến học bỏ cấp huyện', () {
      final emojiRe = RegExp(
        r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
        unicode: true,
      );
      for (final p in VietnamLocationCatalog.provinces) {
        expect(emojiRe.hasMatch(p.name), isFalse, reason: p.name);
        expect(emojiRe.hasMatch(p.region), isFalse, reason: p.region);
        for (final f in p.formerProvinces) {
          expect(emojiRe.hasMatch(f), isFalse, reason: f);
        }
      }
      for (final h in VietnamLocationCatalog.historicalProvinces) {
        expect(emojiRe.hasMatch(h.oldName), isFalse, reason: h.oldName);
        expect(emojiRe.hasMatch(h.newName), isFalse, reason: h.newName);
      }

      final sampleSpaces = SpaceSettings.createSampleDefaults();
      expect(
        sampleSpaces[AppSpace.clan]!.clanHometown,
        'Xã Đông Sơn, Hà Nội',
      );
      expect(
        sampleSpaces[AppSpace.family]!.members.any((m) => m.province == 'Hải Dương'),
        isFalse,
      );
      expect(
        sampleSpaces[AppSpace.clan]!.members.any((m) => m.province == 'Hải Dương'),
        isFalse,
      );

      final huyenCat =
          scholarshipCategories.firstWhere((c) => c.id == 'hsg_huyen');
      expect(scholarshipCategoryLabel(huyenCat.id), 'Học sinh giỏi cấp xã / phường');
      expect(scholarshipCategoryLabel(huyenCat.id), isNot(contains('huyện')));
    });

    testWidgets('gợi ý địa chỉ nhà (115) và quê quán Nhà thờ tổ không còn chữ Huyện', (tester) async {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);

      // 1. Kiểm tra hint địa chỉ nhà (SOS)
      await tester.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SettingsScreen(initialTab: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('SOS'), 250);
      await tester.tap(find.text('SOS'));
      await tester.pumpAndSettle();

      final homeAddrField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Địa chỉ nhà (đọc cho 115)'),
      );
      expect(
        homeAddrField.decoration?.hintText,
        'Số nhà, đường hoặc thôn, xã/phường, tỉnh/thành phố',
      );
      expect(homeAddrField.decoration?.hintText, isNot(contains('Huyện')));
      expect(homeAddrField.decoration?.hintText, isNot(contains('huyện')));

      // Đóng form SOS
      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pumpAndSettle();

      // 2. Kiểm tra hint Quê quán / Địa chỉ Nhà thờ tổ
      await tester.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.lightTheme,
            home: const SettingsScreen(initialTab: 2, initialSpace: AppSpace.clan),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final editBtn = find.text('Sửa thông tin dòng họ');
      await tester.scrollUntilVisible(
        editBtn,
        250,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      final clanHomeField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Quê quán / Địa chỉ Nhà thờ tổ'),
      );
      expect(
        clanHomeField.decoration?.hintText,
        'Thôn/xóm, xã/phường, tỉnh/thành phố',
      );
      expect(clanHomeField.decoration?.hintText, isNot(contains('Huyện')));
      expect(clanHomeField.decoration?.hintText, isNot(contains('huyện')));
    });
  });
}
