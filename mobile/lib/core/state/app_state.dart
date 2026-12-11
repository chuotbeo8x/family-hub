import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../auth/auth_service.dart' show AuthUser;
import '../media/cloud_media_service.dart';
import '../media/remote_image_fetcher.dart';
import '../media/media_compress_service.dart';
import '../media/media_local_cache.dart';
import '../media/media_refs.dart';
import '../media/media_upload_queue.dart';
import '../media/memory_storage_backend.dart';
import '../notifications/local_alarm_service.dart';
import '../platform/platform_capabilities.dart';
import '../security/pin_guard.dart';
import '../security/vault_crypto_service.dart';
import '../security/vault_key_storage.dart';
import '../services/location_weather_service.dart';
import '../storage/local_database.dart';
import '../l10n/app_locale.dart';
import '../sync/clan_permissions.dart';
import '../sync/cloud_member_info.dart';
import '../sync/genealogy_projection.dart';
import '../sync/sync_diff.dart' show mergeUndo;
import '../sync/sync_routes.dart';
import '../theme/seasonal_theme.dart';
import '../utils/hub_clock.dart';
import '../utils/kinship_resolver.dart';
import '../utils/lunar_calendar.dart';
import '../utils/money_format.dart';
import '../utils/vietnamese_utils.dart';
import '../../features/genealogy/data/branch_merge.dart';
import 'plan_templates.dart';
import '../../features/genealogy/data/genealogy_state.dart';
import 'care_models.dart';
import 'clan_fund_models.dart';
import 'extra_module_models.dart';
import 'identity_models.dart';
import 'kitchen_models.dart';
import 'tools_models.dart';
import 'inbox_models.dart';
import 'settings_models.dart';

export 'care_models.dart';
export 'clan_fund_models.dart';
export 'extra_module_models.dart';
export 'identity_models.dart';
export 'kitchen_models.dart';
export 'tools_models.dart';
export 'inbox_models.dart';
export 'plan_templates.dart';
export 'settings_models.dart';
export '../services/location_weather_service.dart';
export '../theme/seasonal_theme.dart';
export '../utils/kinship_resolver.dart';
export '../utils/vietnamese_utils.dart';

part 'demo_extras.dart';
part 'app_state/models_care.dart';
part 'app_state/models_money.dart';
part 'app_state/models_vault.dart';
part 'app_state/models_vehicle.dart';
part 'app_state/models_study.dart';
part 'app_state/models_calendar.dart';
part 'app_state/models_notes.dart';
part 'app_state/vault.dart';
part 'app_state/vaccines.dart';
part 'app_state/vehicles.dart';
part 'app_state/shared_notes.dart';
part 'app_state/exams.dart';
part 'app_state/senior_contacts.dart';
part 'app_state/sos.dart';
part 'app_state/calendar.dart';
part 'app_state/clan_fund.dart';
part 'app_state/tools.dart';
part 'app_state/finances.dart';
part 'app_state/loans.dart';
part 'app_state/kitchen.dart';
part 'app_state/medicine.dart';
part 'app_state/scholarship_review.dart';
part 'app_state/media_promote.dart';
part 'app_state/scholarship.dart';
part 'app_state/appliances.dart';
part 'app_state/vehicle_care.dart';
part 'app_state/urgent.dart';
part 'app_state/study.dart';
part 'app_state/health.dart';
part 'app_state/invitations.dart';
part 'app_state/messaging.dart';
part 'app_state/inbox.dart';
part 'app_state/care_engine.dart';
part 'app_state/heritage.dart';
part 'app_state/plans.dart';
part 'app_state/tasks.dart';

AppSpace _parseSpace(dynamic raw, AppSpace fallback) {
  if (raw is String) {
    final lower = raw.toLowerCase();
    for (final s in AppSpace.values) {
      if (s.name == lower) return s;
    }
  }
  return fallback;
}

String spaceToOwnerCode(AppSpace space) {
  switch (space) {
    case AppSpace.personal:
      return 'PERSONAL';
    case AppSpace.family:
      return 'FAMILY';
    case AppSpace.clan:
      return 'CLAN';
  }
}

AppSpace ownerCodeToSpace(String code) {
  switch (code.toUpperCase()) {
    case 'PERSONAL':
      return AppSpace.personal;
    case 'CLAN':
      return AppSpace.clan;
    default:
      return AppSpace.family;
  }
}

/// Central SQLite-persisted application state for Family Hub & Clan OS (Phase 1).
class FamilyHubState extends ChangeNotifier {
  static const String storageKey = 'family_hub_state_v1';
  static const String demoStorageKey = 'family_hub_demo';

  /// Cài đặt riêng của máy (giao diện, cỡ chữ, mùa lễ, quyền vị trí): giữ lại
  /// khi đăng xuất để máy không hỏi lại những gì đã chọn (L-002).
  static const String devicePrefsKey = 'family_hub_device_prefs_v1';
  static const String migrationCleanSampleV1Key =
      'family_hub_migration_clean_sample_v1';
  static const String migrationProvinces34V1Key =
      'family_hub_migration_provinces34_v1';

  String get _activeStorageKey => isExploreMode ? demoStorageKey : storageKey;

  final LocalAlarmService alarmService;
  final LocalKeyValueStore storage;
  final VaultCryptoService cryptoService;
  final GenealogyState genealogy;

  bool _hydrated = false;
  bool get isHydrated => _hydrated;

  bool _notificationPermissionRequested = false;
  void Function()? onNotificationPermissionGranted;
  VoidCallback? onAppSettingsChanged;
  CloudMediaService? mediaService;
  CloudMediaService? _fallbackMediaService;
  void Function(String spaceScope, String spaceId)? onClearSpaceMediaCache;
  Future<void> Function()? onClearAllMediaCache;
  Future<void> Function(VaultDocument doc)? onVaultDocumentUpserted;
  Future<void> Function(String docId)? onVaultDocumentDeleted;

  CloudMediaService get activeMediaService =>
      mediaService ?? ensureMediaService();

  CloudMediaService ensureMediaService() {
    final existing = mediaService;
    if (existing != null) return existing;
    return _fallbackMediaService ??= CloudMediaService(
      storage: MemoryStorageBackend()..offline = true,
      cache: storage is MemoryKeyValueStore
          ? MemoryMediaLocalCache()
          : createPlatformMediaLocalCache(),
      queue: MediaUploadQueue(store: MemoryKeyValueStore()),
    );
  }

  bool get isSeniorAccount => _authAccount.cloudLevel == 'senior';

  bool get canEditMyAvatar {
    if (isSeniorAccount) return false;
    if (!isCloudBound &&
        isClanCloudBound &&
        currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return false;
    }
    return true;
  }

  int _stateRevision = 0;
  int get stateRevision => _stateRevision;

  // Revision-keyed memoization caches for hot calendar & CareEngine queries
  int _careCacheRevision = -1;
  String? _careCacheDayKey;
  List<CareSuggestion>? _careCache;

  int _calendarCacheRevision = -1;
  final Map<String, List<UnifiedCalendarItem>> _calendarCache = {};

  void _invalidateComputedCaches() {
    _stateRevision++;
    _careCache = null;
    _careCacheRevision = -1;
    _calendarCache.clear();
    _calendarCacheRevision = -1;
  }

  FamilyHubState({
    LocalAlarmService? alarmService,
    LocalKeyValueStore? storage,
    VaultCryptoService? cryptoService,
    GenealogyState? genealogy,
    this.mediaService,
  })  : alarmService = alarmService ?? MockLocalAlarmService(),
        storage = storage ?? MemoryKeyValueStore(),
        cryptoService = cryptoService ??
            VaultCryptoService(
              keyStorage: (storage == null || storage is MemoryKeyValueStore)
                  ? MemoryVaultKeyStorage()
                  : null,
            ),
        genealogy = genealogy ?? GenealogyState() {
    this.genealogy.addListener(_onGenealogyChanged);
    this.genealogy.actorName = () => actingDisplayName;
    _initDefaultSpaceInstances();
    _rebuildPersonRegistry();
  }

  /// Creates a workspace pre-populated with Vietnamese sample data for tests
  /// and "Dùng thử" explore mode.
  factory FamilyHubState.sample({
    LocalAlarmService? alarmService,
    LocalKeyValueStore? storage,
    VaultCryptoService? cryptoService,
    GenealogyState? genealogy,
    bool? withDemoExtras,
    bool isExploreMode = false,
  }) {
    final state = FamilyHubState(
      alarmService: alarmService,
      storage: storage,
      cryptoService: cryptoService,
      genealogy: genealogy ?? GenealogyState.sample(),
    );
    state._loadSampleSeed(
      withDemoExtras: withDemoExtras,
      isExploreMode: isExploreMode,
    );
    return state;
  }

  void _loadSampleSeed({
    bool? withDemoExtras,
    bool isExploreMode = false,
  }) {
    _authAccount = AuthAccount.sample(isExploreMode: isExploreMode);
    _appSettings = const AppSettings.sample();
    _userProfile = const UserProfileSettings.sample();
    _spaceSettings
      ..clear()
      ..addAll(SpaceSettings.createSampleDefaults());
    _clanEnabled = true;
    _spaceInstances.clear();
    _activeSpaceInstanceIds
      ..[AppSpace.personal] = 'personal_default'
      ..[AppSpace.family] = 'family_default'
      ..[AppSpace.clan] = 'clan_default';
    _persons.clear();

    _tasks
      ..clear()
      ..addAll([
        HouseholdTask(
          id: 'task_1',
          title: 'Thay lõi lọc nước RO số 1, 2, 3 ở bếp',
          assignee: 'Nguyễn Hùng',
          assigneeIds: const ['fm1'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng tháng',
          category: 'Việc nhà',
          note:
              'Mua bộ lõi Karofi chính hãng, nhớ xả nước 15 phút sau khi thay.',
          spaceOwner: AppSpace.family,
        ),
        HouseholdTask(
          id: 'task_2',
          title: 'Tổng vệ sinh phòng khách & giặt rèm cửa cuối tuần',
          assignee: 'Nguyễn Hùng, Trần Thị Mai',
          assigneeIds: const ['fm1', 'fm2'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng tuần',
          category: 'Việc nhà',
          note: 'Chia nhau lau quạt trần và hút bụi ghế sofa.',
          spaceOwner: AppSpace.family,
        ),
        HouseholdTask(
          id: 'task_5',
          title: 'Chuẩn bị thực đơn ăn dặm & mua trái cây cho Bé Bắp',
          assignee: 'Trần Thị Mai',
          assigneeIds: const ['fm2'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng ngày',
          category: 'Việc nhà',
          note: 'Ưu tiên bơ sáp, chuối chín và sữa chua không đường.',
          spaceOwner: AppSpace.family,
        ),
        HouseholdTask(
          id: 'task_3',
          title: 'Đọc 20 trang sách & đi bộ 30 phút buổi tối',
          assignee: 'Nguyễn Hùng',
          assigneeIds: const ['self'],
          dueDate: _todayDdMmYyyy(),
          recurrence: 'Hằng ngày',
          category: 'Cá nhân',
          note: 'Duy trì thói quen sức khoẻ cá nhân.',
          spaceOwner: AppSpace.personal,
        ),
        const HouseholdTask(
          id: 'task_4',
          title: 'Kiểm tra & dọn dẹp bàn thờ tổ trước ngày giỗ Chi 2',
          assignee: 'Nguyễn Khắc Cường, Nguyễn Hùng',
          assigneeIds: ['cm1', 'cm3'],
          dueDate: '02/12/2026',
          recurrence: 'Một lần',
          category: 'Việc họ',
          note: 'Chuẩn bị hương, hoa cúc vàng, chè khô và trầu cau mới.',
          spaceOwner: AppSpace.clan,
        ),
      ]);

    _plans
      ..clear()
      ..addAll(const [
        FamilyPlan(
          id: 'plan_1',
          title: 'Kế hoạch du lịch Đà Nẵng – Hội An dịp hè cho cả nhà',
          startDate: '12/06/2027',
          endDate: '16/06/2027',
          leader: 'Trần Thị Mai',
          leaderId: 'fm2',
          budgetVnd: 22000000,
          spentVnd: 6500000,
          note:
              'Ưu tiên khách sạn gần biển Mỹ Khê có hồ bơi cho Bé Bắp và ông bà nghỉ thoải mái.',
          spaceOwner: AppSpace.family,
          steps: [
            PlanStep(
                id: 'ps_1',
                title: 'Đặt vé máy bay khứ hồi cho cả gia đình',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'fm1',
                done: true),
            PlanStep(
                id: 'ps_2',
                title: 'Chốt phòng khách sạn 4 đêm gần biển Mỹ Khê',
                assignee: 'Trần Thị Mai',
                assigneeId: 'fm2',
                done: false),
            PlanStep(
                id: 'ps_3',
                title: 'Chuẩn bị thuốc men, kem chống nắng & đồ bơi cho bé',
                assignee: 'Trần Thị Mai',
                assigneeId: 'fm2',
                done: false),
          ],
        ),
        FamilyPlan(
          id: 'plan_2',
          title: 'Lo Lễ Giỗ Tổ Đại Tộc & họp họ 2026',
          startDate: '05/11/2026',
          endDate: '03/12/2026',
          leader: 'Nguyễn Khắc Cường',
          leaderId: 'cm1',
          budgetVnd: 18000000,
          spentVnd: 5000000,
          note:
              'Dự kiến 12 mâm cỗ tại Nhà thờ Tổ Đông Sơn, mời đủ 3 chi về họp mặt và trao Quỹ Khuyến học.',
          spaceOwner: AppSpace.clan,
          steps: [
            PlanStep(
                id: 'ps_c1',
                title: 'Gửi giấy mời & xác nhận số lượng các chi tham dự',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'cm3',
                done: true),
            PlanStep(
                id: 'ps_c2',
                title: 'Đặt thực phẩm & phân công bếp nấu 12 mâm cỗ',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: false),
            PlanStep(
                id: 'ps_c3',
                title:
                    'In danh sách Sổ Vàng & chuẩn bị phong bì Quỹ Khuyến học',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: false),
          ],
        ),
        FamilyPlan(
          id: 'plan_clan_2',
          title: 'Tu sửa mái và sân Nhà thờ Tổ',
          startDate: '15/01/2027',
          endDate: '15/03/2027',
          leader: 'Nguyễn Khắc Cường',
          leaderId: 'cm1',
          budgetVnd: 120000000,
          spentVnd: 0,
          note:
              'Mái ngói dột hai gian bên, sân lát gạch bị lún. Làm xong trước Thanh minh.',
          spaceOwner: AppSpace.clan,
          steps: [
            PlanStep(
                id: 'ps_t1',
                title: 'Khảo sát hiện trạng, chụp ảnh',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: true),
            PlanStep(
                id: 'ps_t2',
                title: 'Xin báo giá ít nhất 2 nơi',
                assignee: 'Nguyễn Minh Tuấn',
                assigneeId: 'cm2',
                done: false),
            PlanStep(
                id: 'ps_t3',
                title: 'Họp họ thống nhất hạng mục và mở đợt quỹ',
                assignee: 'Nguyễn Khắc Cường',
                assigneeId: 'cm1',
                done: false),
            PlanStep(
                id: 'ps_t4',
                title: 'Xem ngày khởi công, làm lễ xin phép tổ tiên',
                assignee: 'Nguyễn Khắc Cường',
                assigneeId: 'cm1',
                done: false),
            PlanStep(
                id: 'ps_t5',
                title: 'Nghiệm thu, báo cáo chi phí',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'cm3',
                done: false),
          ],
        ),
        FamilyPlan(
          id: 'plan_3',
          title: 'Kế hoạch hoàn thành chứng chỉ chuyên môn & quỹ dự phòng',
          startDate: '01/12/2026',
          endDate: '30/03/2027',
          leader: 'Nguyễn Hùng',
          leaderId: 'self',
          budgetVnd: 6000000,
          spentVnd: 2000000,
          note:
              'Mỗi tuần dành 4 buổi tối ôn tập, trích 2 triệu/tháng vào quỹ học tập.',
          spaceOwner: AppSpace.personal,
          steps: [
            PlanStep(
                id: 'ps_p1',
                title: 'Đăng ký khoá học & tải giáo trình ôn luyện',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'self',
                done: true),
            PlanStep(
                id: 'ps_p2',
                title: 'Hoàn thành 3 đề thi thử đạt trên 85%',
                assignee: 'Nguyễn Hùng',
                assigneeId: 'self',
                done: false),
          ],
        ),
      ]);

    _heritageArticles
      ..clear()
      ..addAll(const [
        HeritageArticle(
          id: 'her_1',
          title: 'Văn khấn Ngày Giỗ Gia Tiên (Bản chuẩn Đại Tộc Nguyễn Văn)',
          category: 'Văn cúng',
          author: 'Bác Cả Nguyễn Khắc Cường biên soạn',
          summary:
              'Bài văn khấn trang trọng dùng trong các ngày giỗ cụ tổ, ông bà tại nhà thờ họ và tại gia.',
          updatedAt: '20/11/2026',
          pinned: true,
          spaceOwner: AppSpace.clan,
          occasions: ['Giỗ'],
          content: '''Nam mô A Di Đà Phật! (3 lần)

Con lạy chín phương Trời, mười phương Chư Phật, Chư Phật mười phương.
Con kính lạy Đức Hoàng Thiên Hậu Thổ chư vị Tôn thần.
Con kính lạy ngài Đông Trù Tư mệnh Táo phủ Thần quân.
Con kính lạy các ngài Thần linh, Thổ địa cai quản trong xứ này.
Con kính lạy Tổ tiên nội ngoại họ Nguyễn Văn chư vị chân linh.

Hôm nay là {Ngày Âm lịch hôm nay}, năm {Năm Can Chi}, nhằm ngày Chính kỵ của ... (húy danh cụ/ông/bà).
Tín chủ (chúng) con là: {Họ tên gia chủ} cùng toàn thể con cháu trong gia tộc, cư ngụ tại: {Địa chỉ nhà}.

Nhân ngày húy nhật, nhớ ơn sâu nghĩa nặng công đức sinh thành dưỡng dục, chúng con thành tâm sắm sửa lễ vật, hương hoa trà quả, thắp nén tâm hương dâng lên trước án.

Cúi xin chân linh các cụ Tổ tiên, ông bà thương xót con cháu, giáng lâm trước án, chứng giám lòng thành, thụ hưởng lễ vật. Phù hộ độ trì cho toàn thể con cháu trong họ mạnh khỏe bình an, gia đạo hưng thịnh, con cháu hiếu thảo học hành tấn tới, mọi sự hanh thông.

Chúng con lễ bạc tâm thành, cúi xin chứng giám!
Nam mô A Di Đà Phật! (3 lần)''',
        ),
        HeritageArticle(
          id: 'her_2',
          title: 'Quy ước xưng hô, lễ nghi & nếp tổ chức Giỗ Họ hàng năm',
          category: 'Gia phong',
          author: 'Hội đồng Gia tộc Chi 1 & Chi 2',
          summary:
              'Những điều con cháu cần nhớ về thứ bậc vai vế theo đời, cách thưa gửi và tinh thần đoàn kết khi họp họ.',
          updatedAt: '15/11/2026',
          pinned: true,
          spaceOwner: AppSpace.clan,
          content: '''1. Về thứ bậc xưng hô trong họ:
- Trong họ luôn giữ nếp gọi theo vai vế đời (không phân biệt tuổi tác chênh lệch), kính trên nhường dưới để giữ tôn ti trật tự.
- Con cháu đi xa về quê dịp lễ Tết, Giỗ Tổ cần vào Nhà thờ Tổ thắp hương trình báo trước rồi mới sang thăm hỏi các bác, các chú.

2. Về lễ vật & tổ chức cỗ giỗ:
- Tổ chức gọn gàng, ấm cúng, tránh phô trương lãng phí; đề cao sự sum vầy để các thế hệ trẻ biết mặt, nhớ tên nhau.
- Các cháu đạt thành tích học tập xuất sắc trong năm nộp giấy khen trước ngày Giỗ Tổ 10 ngày để Ban Khuyến học ghi tên vào Sổ Vàng.

3. Lời dặn của các cụ:
"Anh em hòa thuận là phúc lớn nhất của dòng họ. Dù đi đâu làm gì cũng nhớ ngày giỗ Tổ và giữ chữ tín, chữ hiếu."''',
        ),
        HeritageArticle(
          id: 'her_3',
          title: 'Ký ức Nhà thờ Tổ Đông Sơn & hành trình lập nghiệp của Chi 2',
          category: 'Ký ức',
          author: 'Ông Nguyễn Minh Tuấn ghi chép',
          summary:
              'Ghi lại dấu mốc dựng lại mái ngói Nhà thờ Tổ năm 1998 và những câu chuyện xưa của Cụ Tổ Đời 1.',
          updatedAt: '10/11/2026',
          pinned: false,
          spaceOwner: AppSpace.clan,
          content:
              '''Ngôi Nhà thờ Tổ tại xã Đông Sơn được các cụ xây dựng từ những năm đầu thế kỷ XX với ba gian gỗ xoan ngâm bùn bền chắc qua nhiều mùa bão lũ.

Năm 1998, con cháu cả hai chi cùng nhau góp công, góp của lợp lại toàn bộ mái ngói mũi hài và lát sân gạch Bát Tràng đỏ như ngày nay. Bức hoành phi "Đức Lưu Quang" treo chính giữa gian thờ được Cụ Khởi Tổ thỉnh về với mong ước con cháu đời sau luôn sống ngay thẳng, đức độ.

Mỗi dịp Thanh minh và Giỗ Tổ tháng Chạp, sân gạch trước nhà thờ lại rộn rã tiếng cười của ba, bốn thế hệ quây quần bên nồi bánh chưng và mâm cơm họ.''',
        ),
        HeritageArticle(
          id: 'her_4',
          title: 'Văn khấn Rằm & Mùng 1 hằng tháng tại gia',
          category: 'Văn cúng',
          author: 'Trần Thị Mai sưu tầm',
          summary:
              'Bài khấn ngắn gọn, dễ đọc cho các ngày Sóc (Mùng 1) và Vọng (Ngày Rằm) tại bàn thờ gia đình.',
          updatedAt: '18/11/2026',
          pinned: true,
          spaceOwner: AppSpace.family,
          occasions: ['Rằm'],
          content: '''Nam mô A Di Đà Phật! (3 lần)

Con kính lạy chín phương Trời, mười phương Chư Phật, Chư Phật mười phương.
Con kính lạy ngài Bản cảnh Thành hoàng, ngài Bản xứ Thổ địa, ngài Bản gia Táo quân cùng chư vị Tôn thần.
Con kính lạy Tổ tiên, Ông Bà nội ngoại hai bên gia tộc.

Hôm nay là {Ngày Âm lịch hôm nay}, năm {Năm Can Chi}.
Tín chủ con là: {Họ tên gia chủ} cùng gia đình, ngụ tại: {Địa chỉ nhà}.

Thành tâm sửa biện hương hoa, lễ vật, trà quả, đốt nén hương thơm dâng lên trước án. Cúi xin chư vị Tôn thần và Gia tiên chứng giám lòng thành, thụ hưởng lễ vật, phù hộ độ trì cho toàn gia chúng con luôn mạnh khỏe, bình an, công việc thuận lợi, con cái chăm ngoan học giỏi, gia đình hòa thuận ấm êm.

Nam mô A Di Đà Phật! (3 lần)''',
        ),
        HeritageArticle(
          id: 'her_5',
          title: 'Kinh nghiệm chuẩn bị 5 mâm cỗ giỗ tại nhà gọn nhẹ & đủ vị',
          category: 'Kinh nghiệm',
          author: 'Trần Thị Mai chia sẻ',
          summary:
              'Định lượng thực phẩm thực tế, thứ tự sơ chế từ tối hôm trước để sáng hôm sau làm cỗ không bị cập rập.',
          updatedAt: '08/11/2026',
          pinned: false,
          spaceOwner: AppSpace.family,
          content:
              '''Thực đơn chuẩn 5 mâm (mỗi mâm 6 người) dễ làm, ai cũng thích:
1. Gà ta luộc lá chanh: 3 con (~2kg/con), chia đĩa đều 5 mâm + 1 đĩa cúng riêng.
2. Nem rán truyền thống: 70–75 chiếc (cuốn sẵn từ tối hôm trước, chiên sơ 1 lần, gần ăn chiên giòn lại).
3. Bò sốt vang hoặc thịt đông/giò lụa: 1,5 kg bắp bò hầm sẵn từ tối hôm trước càng mềm thơm.
4. Canh bóng thập cẩm hoặc canh măng móng giò: ninh nước dùng xương từ sáng sớm.
5. Nộm su hào cà rốt tai heo + rau xào thập cẩm cho đỡ ngán.
6. Xôi gấc / xôi đỗ xanh: 1,5 kg gạo nếp cái hoa vàng (ngâm từ tối hôm trước).

Mẹo nhỏ: Chuẩn bị sẵn đĩa, bát, đũa và gia vị chấm ra bàn phụ từ tối hôm trước giúp sáng hôm sau tiết kiệm hơn 1 tiếng đồng hồ.''',
        ),
      ]);

    _careLastContactedIso
      ..clear()
      ..addAll({
        'fm5': hubNow().subtract(const Duration(days: 6)).toIso8601String(),
        'cm1': hubNow().subtract(const Duration(days: 15)).toIso8601String(),
        'cm2': hubNow().subtract(const Duration(days: 7)).toIso8601String(),
      });

    _loveMessages
      ..clear()
      ..add(
        const LoveMessage(
          id: 'lm_1',
          sender: 'Con Trai (Hùng)',
          recipient: 'Bà Nguyễn Thị Hoa',
          message:
              'Mẹ ơi mẹ nhớ giữ ấm và ăn cơm đúng giờ nhé ạ. Tối con xong việc con gọi mẹ nha!',
          timestampLabel: 'Hôm nay, 08:30',
        ),
      );

    _savedNotifications
      ..clear()
      ..addAll(const [
        HubNotification(
          id: 'notif_seed_clan_1',
          space: AppSpace.clan,
          priority: NotificationPriority.p2Reminder,
          category: NotificationCategory.anniversary,
          title: 'Trưởng họ thông báo họp trù bị Giỗ Tổ Đại Tộc',
          body:
              'Bác Cả Nguyễn Khắc Cường đã ghim lịch họp & mở đăng ký số lượng mâm cỗ.',
          createdAtIso: '2026-11-26T08:00:00.000',
          timeLabel: 'Hôm nay, 08:00',
          actionType: NotificationActionType.openRsvp,
          actionTargetId: 'inv_1',
          actionLabel: 'Trả lời lời mời',
        ),
        HubNotification(
          id: 'notif_seed_fam_1',
          space: AppSpace.family,
          priority: NotificationPriority.p3Social,
          category: NotificationCategory.message,
          title: 'Trần Thị Mai vừa nhắn trong Góc Gia Đình',
          body: 'Anh ơi chiều nay nhớ mua sữa cho Bắp 420k quỹ gia đình nhé!',
          createdAtIso: '2026-11-26T09:15:00.000',
          timeLabel: 'Hôm nay, 09:15',
          actionType: NotificationActionType.openMessages,
          actionTargetId: 'familyChat',
          actionLabel: 'Xem tin nhắn',
        ),
      ]);

    _familyMessages
      ..clear()
      ..addAll(const [
        FamilyMessage(
          id: 'fmsg_1',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm6',
          senderName: 'Trần Thị Mai',
          recipientName: 'Cả nhà',
          content:
              'Anh ơi chiều nay tan làm nhớ mua sữa cho Bắp 420k quỹ gia đình nhé!',
          createdAtIso: '2026-11-26T09:15:00.000',
          timeLabel: 'Hôm nay, 09:15',
          isPinned: true,
          readByPersonIds: ['m6'],
          reactions: {
            '❤️': ['m5'],
          },
          detectedExpenseAmount: 420000,
          detectedExpenseTitle: 'Mua sữa cho Bắp',
        ),
        FamilyMessage(
          id: 'fmsg_2',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm5',
          senderName: 'Nguyễn Hùng',
          recipientName: 'Cả nhà',
          content:
              'Cuối tuần này mình mời Ông Bà sang ăn lẩu gà lá é lúc 11h30 nhé cả nhà.',
          createdAtIso: '2026-11-26T07:40:00.000',
          timeLabel: 'Hôm nay, 07:40',
          readByPersonIds: ['m5', 'm6'],
          reactions: {
            '👍': ['m6', 'm8'],
          },
          linkedEventId: 'inv_2',
        ),
        FamilyMessage(
          id: 'cmsg_1',
          channel: MessageChannelType.clanBroadcast,
          senderPersonId: 'm4',
          senderName: 'Bác Cả Nguyễn Khắc Cường',
          recipientName: 'Toàn thể Đại Tộc',
          content:
              'Kính báo bà con các Chi: Lễ Giỗ Tổ Đại Tộc tổ chức tập trung tại Nhà thờ Tổ Đông Sơn. Đề nghị các hộ xác nhận số người tham dự trước ngày 02/12 để Ban Trị sự đặt đủ mâm cỗ chu đáo.',
          createdAtIso: '2026-11-26T08:00:00.000',
          timeLabel: 'Hôm nay, 08:00',
          isPinned: true,
          readByPersonIds: ['m4', 'p_tuan'],
          reactions: {
            '🙏': ['m5', 'p_tuan'],
          },
          linkedEventId: 'inv_1',
        ),
        FamilyMessage(
          id: 'smsg_1',
          channel: MessageChannelType.seniorMailbox,
          senderPersonId: 'm5',
          senderName: 'Nguyễn Hùng',
          recipientName: 'Ông Bà Nội',
          content:
              'Bố mẹ nhớ uống thuốc huyết áp sau bữa sáng nhé, cuối tuần con đưa Bé Bắp sang chơi ạ!',
          createdAtIso: '2026-11-26T07:15:00.000',
          timeLabel: 'Hôm nay, 07:15',
          readByPersonIds: ['m5'],
          reactions: {
            '❤️': ['p_hoa'],
          },
        ),
        FamilyMessage(
          id: 'smsg_1_r1',
          channel: MessageChannelType.seniorMailbox,
          senderPersonId: 'p_hoa',
          senderName: 'Bà Nguyễn Thị Hoa',
          recipientName: 'Nguyễn Hùng',
          content: 'Mẹ uống rồi con ạ. Cuối tuần nhớ đưa cháu sang nhé.',
          createdAtIso: '2026-11-26T07:45:00.000',
          timeLabel: 'Hôm nay, 07:45',
          readByPersonIds: ['p_hoa'],
          threadRootId: 'smsg_1',
        ),
        FamilyMessage(
          id: 'fmsg_2_r1',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm6',
          senderName: 'Trần Thị Mai',
          recipientName: 'Nguyễn Hùng',
          content: 'Dạ được anh, để em đặt gà ở chợ.',
          createdAtIso: '2026-11-26T08:05:00.000',
          timeLabel: 'Hôm nay, 08:05',
          readByPersonIds: ['m6', 'm5'],
          threadRootId: 'fmsg_2',
        ),
        FamilyMessage(
          id: 'fmsg_2_r2',
          channel: MessageChannelType.familyChat,
          senderPersonId: 'm8',
          senderName: 'Nguyễn Minh An',
          recipientName: 'Nguyễn Hùng',
          content: 'Con về kịp ạ, con mua thêm rau.',
          createdAtIso: '2026-11-26T08:30:00.000',
          timeLabel: 'Hôm nay, 08:30',
          readByPersonIds: ['m8'],
          threadRootId: 'fmsg_2',
        ),
        FamilyMessage(
          id: 'dmsg_1',
          channel: MessageChannelType.direct,
          senderPersonId: 'm6',
          senderName: 'Trần Thị Mai',
          recipientName: 'Nguyễn Hùng',
          content: 'Anh nhớ mang giấy tờ xe khi đi đăng kiểm nhé.',
          createdAtIso: '2026-11-26T10:05:00.000',
          timeLabel: 'Hôm nay, 10:05',
          readByPersonIds: ['m6'],
          participantIds: ['m5', 'm6'],
        ),
      ]);

    _invitations
      ..clear()
      ..addAll(const [
        EventInvitation(
          id: 'inv_1',
          eventKey: 'ev_4@2026',
          title: 'Lễ Giỗ Tổ Đại Tộc',
          eventDateIso: '2026-12-03T10:00:00.000',
          dateLabel: 'Thứ Năm 03/12/2026 · 25/10 âm',
          space: AppSpace.clan,
          hostPersonId: 'm4',
          hostName: 'Nguyễn Khắc Cường',
          inviteeIds: ['p_tuan', 'm5'],
          deadlineIso: '2026-12-02T00:00:00.000',
          seatsPerTable: 6,
          note: 'Tập trung tại Nhà thờ Tổ Đông Sơn lúc 10:00.',
          messageId: 'cmsg_1',
          createdAtIso: '2026-11-26T08:00:00.000',
        ),
        EventInvitation(
          id: 'inv_2',
          eventKey: 'ev_2',
          title: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
          eventDateIso: '2026-11-29T11:30:00.000',
          dateLabel: 'Chủ Nhật 29/11/2026 · 21/10 âm',
          space: AppSpace.family,
          hostPersonId: 'm5',
          hostName: 'Nguyễn Hùng',
          inviteeIds: ['m6', 'm8', 'p_hoa'],
          deadlineIso: '2026-11-28T00:00:00.000',
          seatsPerTable: 6,
          note: 'Lẩu gà lá é, đón Ông Bà lúc 10:00.',
          messageId: 'fmsg_2',
          createdAtIso: '2026-11-26T07:40:00.000',
        ),
      ]);

    _eventRsvps
      ..clear()
      ..addAll(const [
        EventRsvp(
          id: 'rsvp_1',
          eventId: 'inv_1',
          eventTitle: 'Lễ Giỗ Tổ Đại Tộc',
          space: AppSpace.clan,
          personId: 'm4',
          personName: 'Bác Cả Nguyễn Khắc Cường',
          status: RsvpStatus.going,
          adultsCount: 4,
          childrenCount: 1,
          note: 'Chi 1 có mặt từ 07:30 chuẩn bị lễ vật',
          updatedAtIso: '2026-11-26T08:10:00.000',
        ),
        EventRsvp(
          id: 'rsvp_2',
          eventId: 'inv_1',
          eventTitle: 'Lễ Giỗ Tổ Đại Tộc',
          space: AppSpace.clan,
          personId: 'p_tuan',
          personName: 'Nguyễn Minh Tuấn',
          status: RsvpStatus.going,
          adultsCount: 2,
          childrenCount: 2,
          note: 'Phụ trách mang Sổ Vàng Khuyến Học',
          updatedAtIso: '2026-11-26T08:30:00.000',
        ),
        EventRsvp(
          id: 'rsvp_3',
          eventId: 'inv_2',
          eventTitle: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
          space: AppSpace.family,
          personId: 'm6',
          personName: 'Trần Thị Mai',
          status: RsvpStatus.going,
          adultsCount: 2,
          childrenCount: 2,
          note: 'Đặt sẵn gà ta và lá é tươi',
          updatedAtIso: '2026-11-26T08:45:00.000',
        ),
      ]);

    _medicineDoses
      ..clear()
      ..addAll(const [
        MedicineDose(
          alarmId: 101,
          title: 'Thuốc Uống Sáng',
          timeLabel: '08:00',
          dosage: '1 viên Amlodipine 5mg (Huyết áp) - Sau ăn sáng',
          memberName: 'Bố Dũng / Ông Nội',
          spaceOwner: AppSpace.family,
        ),
        MedicineDose(
          alarmId: 102,
          title: 'Thuốc Uống Tối',
          timeLabel: '20:00',
          dosage: '1 viên Canxi & Vitamin D3 - Sau ăn tối',
          memberName: 'Mẹ Hoa / Bà Nội',
          memberIds: ['fm5'],
          spaceOwner: AppSpace.family,
        ),
        MedicineDose(
          alarmId: 103,
          title: 'Vitamin Tổng Hợp & Omega 3',
          timeLabel: '07:30',
          dosage: '1 viên sau bữa sáng',
          memberName: 'Nguyễn Hùng',
          memberIds: ['fm1'],
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _dishes
      ..clear()
      ..addAll(const [
        KitchenDish(
            id: 'd_cakho',
            name: 'Cá kho tộ',
            ingredients: ['Cá basa', 'Nước màu', 'Hành khô', 'Ớt']),
        KitchenDish(
            id: 'd_raumuong',
            name: 'Rau muống luộc',
            ingredients: ['Rau muống', 'Chanh']),
        KitchenDish(
            id: 'd_canhchua',
            name: 'Canh chua',
            ingredients: ['Cá', 'Cà chua', 'Dứa', 'Dọc mùng', 'Me']),
        KitchenDish(
            id: 'd_garang',
            name: 'Gà rang gừng',
            ingredients: ['Thịt gà', 'Gừng', 'Hành khô']),
        KitchenDish(
            id: 'd_dauphu',
            name: 'Đậu phụ sốt cà chua',
            ingredients: ['Đậu phụ', 'Cà chua', 'Hành lá']),
        KitchenDish(
            id: 'd_suon',
            name: 'Sườn xào chua ngọt',
            ingredients: ['Sườn non', 'Cà chua', 'Dứa']),
        KitchenDish(
            id: 'd_canhbi',
            name: 'Canh bí xanh tôm',
            ingredients: ['Bí xanh', 'Tôm']),
        KitchenDish(
            id: 'd_bo',
            name: 'Thịt bò xào ớt chuông',
            ingredients: ['Thịt bò', 'Ớt chuông', 'Tỏi']),
        KitchenDish(
            id: 'd_canhcua',
            name: 'Canh cua mồng tơi',
            ingredients: ['Cua đồng xay', 'Rau mồng tơi']),
        KitchenDish(
            id: 'd_tomrim',
            name: 'Tôm rim thịt',
            ingredients: ['Tôm', 'Thịt ba chỉ']),
        KitchenDish(
            id: 'd_caichip',
            name: 'Cải chíp xào nấm',
            ingredients: ['Cải chíp', 'Nấm hương']),
        KitchenDish(
            id: 'd_lauga',
            name: 'Lẩu gà lá é',
            ingredients: ['Gà ta', 'Lá é', 'Bún', 'Nấm']),
      ]);

    final monday = weekStartOf(hubNow());
    const week = [
      ['Cá kho tộ', 'Rau muống luộc', 'Canh chua'],
      ['Gà rang gừng', 'Đậu phụ sốt cà chua'],
      ['Sườn xào chua ngọt', 'Canh bí xanh tôm'],
      ['Thịt bò xào ớt chuông', 'Canh cua mồng tơi'],
      ['Tôm rim thịt', 'Cải chíp xào nấm'],
      ['Lẩu gà lá é'],
      <String>[],
    ];
    _menu
      ..clear()
      ..addAll({
        for (var i = 0; i < 7; i++)
          if (week[i].isNotEmpty)
            menuDayKey(monday.add(Duration(days: i))): {
              'toi': [...week[i]]
            },
      });
    _mealSlots
      ..clear()
      ..add('toi');

    _shoppingList
      ..clear()
      ..addAll(const [
        ShoppingItem(
          id: 'sh_1',
          name: 'Trứng gà ta',
          quantity: '1 vỉ',
          category: 'Thịt cá trứng',
          boughtBy: 'Bố Hùng',
          bought: true,
          addedBy: 'Trần Thị Mai',
        ),
        ShoppingItem(
          id: 'sh_2',
          name: 'Cua đồng xay',
          quantity: '500g',
          category: 'Thịt cá trứng',
          addedBy: 'Trần Thị Mai',
        ),
        ShoppingItem(
          id: 'sh_3',
          name: 'Thịt bò thăn',
          quantity: '300g',
          category: 'Thịt cá trứng',
          addedBy: 'Trần Thị Mai',
        ),
        ShoppingItem(
          id: 'sh_4',
          name: 'Rau mồng tơi',
          quantity: '2 bó',
          category: 'Rau củ quả',
          addedBy: 'Nguyễn Hùng',
        ),
      ]);

    _expenses
      ..clear()
      ..addAll(const [
        ExpenseRecord(
          id: 'inc_1',
          title: 'Đóng góp Quỹ sinh hoạt tháng 11 (Hùng & Mai)',
          amount: 24000000,
          category: 'Ngân sách',
          isShared: true,
          isIncome: true,
          date: '01/11',
          note: 'Quỹ cố định đầu tháng của 2 vợ chồng',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_1',
          title: 'Đi chợ & Bỉm sữa Bé Bắp',
          amount: 520000,
          category: 'Sinh hoạt',
          isShared: true,
          date: 'Hôm nay',
          note: 'Siêu thị WinMart gần nhà',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_2',
          title: 'Tiền điện & Nước tháng 11',
          amount: 1450000,
          category: 'Hóa đơn',
          isShared: true,
          date: 'Hôm qua',
          note: 'Thanh toán qua App ngân hàng',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_3',
          title: 'Cafe sáng gặp bạn bè',
          amount: 45000,
          category: 'Cá nhân',
          isShared: false,
          date: '24/11',
          note: 'Chi tiêu cá nhân riêng tư',
          spaceOwner: AppSpace.personal,
        ),
        ExpenseRecord(
          id: 'exp_4',
          title: 'Đóng Quỹ Khuyến Học Đại Tộc',
          amount: 1000000,
          category: 'Dòng họ',
          isShared: true,
          date: '20/11',
          note: 'Chuyển khoản Bác Cả Trưởng Họ',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'clan_inc_1',
          title: 'Thu đóng góp Quỹ Họ & Khuyến Học năm 2026',
          amount: 32000000,
          category: 'Đóng góp theo đinh/hộ',
          isShared: false,
          isIncome: true,
          date: '10/11',
          note: 'Tổng hợp đóng góp của 16 hộ gia đình Chi 1 & Chi 2',
          spaceOwner: AppSpace.clan,
        ),
        ExpenseRecord(
          id: 'clan_exp_1',
          title: 'Sắm lễ & tu sửa đèn điện nhà thờ họ',
          amount: 3500000,
          category: 'Tu sửa từ đường',
          isShared: false,
          date: '18/11',
          note: 'Bác Cả và chú Tuấn nghiệm thu',
          spaceOwner: AppSpace.clan,
        ),
        ExpenseRecord(
          id: 'exp_oct_1',
          title: 'Đi chợ cả tháng 10',
          amount: 6400000,
          category: 'Sinh hoạt',
          isShared: true,
          date: '20/10',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'exp_oct_2',
          title: 'Điện, nước, internet tháng 10',
          amount: 3100000,
          category: 'Hóa đơn',
          isShared: true,
          date: '15/10',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
        ExpenseRecord(
          id: 'inc_oct_1',
          title: 'Đóng góp Quỹ sinh hoạt tháng 10',
          amount: 24000000,
          category: 'Ngân sách',
          isShared: true,
          isIncome: true,
          date: '01/10',
          familyId: 'fam-100',
          spaceOwner: AppSpace.family,
        ),
      ]);

    _recurringBills
      ..clear()
      ..addAll(const [
        RecurringBill(
          id: 'bill_1',
          title: 'Tiền Điện EVN Hộ Gia Đình',
          estimatedAmount: 1200000,
          dueDayOfMonth: 15,
          paidThisMonth: true,
          spaceOwner: AppSpace.family,
        ),
        RecurringBill(
          id: 'bill_2',
          title: 'Internet Cáp Quang & Truyền Hình',
          estimatedAmount: 265000,
          dueDayOfMonth: 28,
          paidThisMonth: false,
          spaceOwner: AppSpace.family,
        ),
        RecurringBill(
          id: 'bill_3',
          title: 'Phí Quản Lý & Gửi Xe Chung Cư',
          estimatedAmount: 1650000,
          dueDayOfMonth: 5,
          paidThisMonth: false,
          spaceOwner: AppSpace.family,
        ),
        RecurringBill(
          id: 'bill_4',
          title: 'Gói cước Di động & Lưu trữ cá nhân',
          estimatedAmount: 199000,
          dueDayOfMonth: 26,
          paidThisMonth: false,
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _categoryBudgets
      ..clear()
      ..addAll({
        AppSpace.family.name: {'Sinh hoạt': 8000000, 'Hóa đơn': 3500000},
      });

    _loans
      ..clear()
      ..addAll(const [
        LoanRecord(
          id: 'loan_1',
          title: 'Khoản vay mua Căn hộ A12',
          lender: 'Vietcombank',
          originalAmount: 900000000,
          remainingAmount: 640000000,
          monthlyPayment: 8500000,
          dueDate: '05/12/2026',
          note:
              'Lãi suất ưu đãi 7.8%/năm, tự động trích nợ ngày 05 hàng tháng.',
          spaceOwner: AppSpace.family,
        ),
        LoanRecord(
          id: 'loan_2',
          title: 'Trả góp Laptop học tập Cháu Minh',
          lender: '0% Thẻ tín dụng',
          originalAmount: 19200000,
          remainingAmount: 9600000,
          monthlyPayment: 1600000,
          dueDate: '15/12/2026',
          note: 'Kỳ hạn 12 tháng, còn 6 kỳ cuối.',
          spaceOwner: AppSpace.family,
        ),
        LoanRecord(
          id: 'loan_3',
          title: 'Trả góp Đồng hồ thể thao cá nhân',
          lender: 'Thẻ tín dụng cá nhân',
          originalAmount: 9000000,
          remainingAmount: 3000000,
          monthlyPayment: 1500000,
          dueDate: '27/11/2026',
          note: 'Còn 2 kỳ thanh toán nữa là tất toán.',
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _medicalVisits
      ..clear()
      ..add(
        const MedicalVisit(
          id: 'mv_1',
          personId: 'fm5',
          personName: 'Bà Nguyễn Thị Hoa',
          date: '12/11/2026',
          place: 'BV Bạch Mai, khoa Tim mạch',
          diagnosis: 'Tăng huyết áp độ 1, ổn định',
          note: 'Uống thuốc đều, ăn nhạt, tái khám sau 1 tháng',
          nextVisit: '12/12/2026',
        ),
      );

    _medicineStocks
      ..clear()
      ..addAll([
        MedicineStock(
          alarmId: 101,
          pillsLeft: 30,
          perDay: 1,
          countedAtIso: DateTime(2026, 11, 1).toIso8601String(),
        ),
        MedicineStock(
          alarmId: 102,
          pillsLeft: 60,
          perDay: 1,
          countedAtIso: DateTime(2026, 11, 20).toIso8601String(),
        ),
      ]);

    _vitals
      ..clear()
      ..addAll(const [
        VitalReading(
            id: 'vt_1',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'bp',
            value: 132,
            value2: 84,
            atIso: '2026-11-22T07:00:00.000'),
        VitalReading(
            id: 'vt_2',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'bp',
            value: 128,
            value2: 80,
            atIso: '2026-11-25T07:00:00.000'),
        VitalReading(
            id: 'vt_3',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'bp',
            value: 146,
            value2: 92,
            atIso: '2026-11-28T07:00:00.000'),
        VitalReading(
            id: 'vt_4',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'sugar',
            value: 6.1,
            atIso: '2026-11-27T06:30:00.000'),
        VitalReading(
            id: 'vt_5',
            personId: 'fm5',
            personName: 'Bà Nguyễn Thị Hoa',
            kind: 'weight',
            value: 52,
            atIso: '2026-11-20T06:30:00.000'),
      ]);

    _dietTags
      ..clear()
      ..addAll({
        'fm5': ['Ăn nhạt', 'Kiêng mỡ'],
        'fm4': ['Dị ứng tôm'],
      });

    _classSchedules
      ..clear()
      ..addAll(const [
        ClassSchedule(
          id: 'cls_1',
          personId: 'fm3',
          personName: 'Nguyễn Minh An',
          subject: 'Tiếng Anh',
          weekdays: [2, 4],
          time: '17:30',
          place: 'Trung tâm Apollo Cầu Giấy',
          driver: 'Trần Thị Mai',
          driverId: 'fm2',
          monthlyFee: 2400000,
        ),
        ClassSchedule(
          id: 'cls_2',
          personId: 'fm3',
          personName: 'Nguyễn Minh An',
          subject: 'Bơi',
          weekdays: [7],
          time: '08:00',
          place: 'Bể bơi Thủ Lệ',
          driver: 'Nguyễn Hùng',
          driverId: 'fm1',
        ),
      ]);

    _maintenanceLogs
      ..clear()
      ..addAll(const [
        MaintenanceLog(
            id: 'mt_1',
            vehicleId: 'veh_1',
            kind: 'Thay dầu',
            km: 31500,
            nextKm: 34500,
            date: '20/08/2026',
            cost: 1200000,
            note: 'Mazda Giải Phóng'),
        MaintenanceLog(
            id: 'mt_2',
            vehicleId: 'veh_2',
            kind: 'Thay dầu',
            km: 18500,
            nextKm: 21500,
            date: '02/11/2026',
            cost: 150000),
      ]);

    _appliances
      ..clear()
      ..addAll(const [
        HomeAppliance(
          id: 'ap_1',
          name: 'Điều hoà phòng khách',
          brand: 'Daikin 12000BTU',
          boughtDate: '10/05/2025',
          warrantyUntil: '10/05/2027',
          repairerName: 'Anh Tuấn điện lạnh',
          repairerPhone: '0912345678',
        ),
        HomeAppliance(
          id: 'ap_2',
          name: 'Máy giặt',
          brand: 'LG 9kg',
          boughtDate: '01/03/2023',
          warrantyUntil: '01/03/2025',
          repairerName: 'Chú Bình sửa máy giặt',
          repairerPhone: '0987654321',
        ),
      ]);

    _scholarshipSubmissions
      ..clear()
      ..add(
        const ScholarshipSubmission(
          id: 'ss_1',
          studentName: 'Nguyễn Minh An',
          personId: 'm8',
          category: 'hsg_huyen',
          achievement: 'môn Toán',
          schoolYear: '2025–2026',
          roundId: 'sr_2025',
          submittedBy: 'Trần Thị Mai',
          submittedById: 'm6',
          submittedAtIso: '2026-11-24T20:00:00.000',
        ),
      );

    _studentProfiles
      ..clear()
      ..add(
        const StudentProfile(
          personId: 'fm3',
          school: 'THCS Nghĩa Tân',
          className: '7A3',
          teacherName: 'Cô Phạm Thu Hà',
          teacherPhone: '0983111222',
        ),
      );

    _termResults
      ..clear()
      ..addAll(const [
        TermResult(
          id: 'tr_1',
          personId: 'fm3',
          schoolYear: '2025–2026',
          term: 'Học kỳ I',
          average: 8.4,
          rating: 'Tốt',
          note: 'Toán 9,0; Văn 7,8; Anh 8,6',
        ),
        TermResult(
          id: 'tr_2',
          personId: 'fm3',
          schoolYear: '2025–2026',
          term: 'Cả năm',
          average: 8.7,
          rating: 'Tốt',
          note: 'Học sinh giỏi cấp phường môn Toán',
        ),
      ]);

    _schoolFees
      ..clear()
      ..add(
        const SchoolFee(
          id: 'sf_1',
          personId: 'fm3',
          title: 'Học phí tiếng Anh Apollo',
          amount: 2400000,
          dueDate: '05/12/2026',
          repeat: 'monthly',
        ),
      );

    _scholarshipRounds
      ..clear()
      ..addAll(const [
        ScholarshipRound(
          id: 'sr_2024',
          schoolYear: '2024–2025',
          deadline: '01/03/2026',
          awardDate: '10/03/2026',
          closed: true,
        ),
        ScholarshipRound(
          id: 'sr_2025',
          schoolYear: '2025–2026',
          deadline: '28/02/2027',
          awardDate: '10/03/2027',
          fundCampaignId: 'fund_khuyenhoc',
        ),
      ]);

    _fundCampaigns
      ..clear()
      ..addAll(const [
        FundCampaign(
          id: 'fund_gioto',
          title: 'Giỗ Tổ 2027',
          goal: 20000000,
          deadline: '10/03/2027',
          mode: 'household',
          perUnit: 500000,
          createdAt: '2026-11-01T08:00:00.000',
        ),
        FundCampaign(
          id: 'fund_khuyenhoc',
          title: 'Khuyến học 2026',
          goal: 10000000,
          deadline: '31/12/2026',
          mode: 'free',
          createdAt: '2026-10-15T08:00:00.000',
        ),
      ]);

    _fundEntries
      ..clear()
      ..addAll(const [
        FundEntry(
          id: 'fe_1',
          campaignId: 'fund_gioto',
          kind: 'in',
          personName: 'Bác Cả Nguyễn Khắc Cường',
          amount: 1000000,
          units: 2,
          atIso: '2026-11-05T09:00:00.000',
          confirmedBy: 'Thủ quỹ',
        ),
        FundEntry(
          id: 'fe_2',
          campaignId: 'fund_gioto',
          kind: 'in',
          personName: 'Chú Tuấn',
          amount: 500000,
          units: 1,
          atIso: '2026-11-12T19:30:00.000',
          confirmedBy: 'Thủ quỹ',
        ),
        FundEntry(
          id: 'fe_3',
          campaignId: 'fund_gioto',
          kind: 'in',
          personName: 'Cô Lan',
          amount: 500000,
          units: 1,
          atIso: '2026-11-26T21:10:00.000',
          confirmed: false,
          note: 'Chuyển khoản qua mã QR',
        ),
        FundEntry(
          id: 'fe_4',
          campaignId: 'fund_gioto',
          kind: 'out',
          personName: 'Thủ quỹ',
          amount: 300000,
          note: 'Đặt cọc mâm lễ',
          atIso: '2026-11-20T10:00:00.000',
        ),
        FundEntry(
          id: 'fe_5',
          campaignId: 'fund_khuyenhoc',
          kind: 'in',
          personName: 'Anh Nguyễn Văn Nam',
          amount: 2000000,
          atIso: '2026-10-20T08:00:00.000',
          confirmedBy: 'Thủ quỹ',
        ),
      ]);

    _fundAccount = const FundAccount(
      bankBin: '970436',
      accountNo: '0011004567890',
      accountName: 'NGUYEN KHAC CUONG',
    );

    _vaultDocs
      ..clear()
      ..addAll(const [
        VaultDocument(
          id: 'v1',
          title: 'Căn Cước Công Dân (Nguyễn Hùng)',
          type: 'CCCD',
          encryptedSize: '1.2 MB · đã khoá',
          updatedAt: '12/10/2026',
          spaceOwner: 'PERSONAL',
          note: 'Số CCCD: 03008800**** • Cấp tại Cục CSQLHC về TTXH',
          expiryDate: '15/01/2027',
        ),
        VaultDocument(
          id: 'v6',
          title: 'Hộ chiếu Trần Thị Mai',
          type: 'Hộ chiếu',
          encryptedSize: '900 KB · đã khoá',
          updatedAt: '02/02/2020',
          spaceOwner: 'FAMILY',
          note: 'Cần làm lại trước chuyến đi Tết',
          expiryDate: '20/12/2026',
        ),
        VaultDocument(
          id: 'v2',
          title: 'Căn Cước Công Dân (Trần Thị Mai)',
          type: 'CCCD',
          encryptedSize: '1.1 MB · đã khoá',
          updatedAt: '12/10/2026',
          spaceOwner: 'FAMILY',
          note: 'Lưu bản chụp 2 mặt trong Két giấy tờ gia đình',
        ),
        VaultDocument(
          id: 'v3',
          title: 'Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12',
          type: 'Sổ Đỏ',
          encryptedSize: '4.8 MB · đã khoá',
          updatedAt: '05/08/2026',
          spaceOwner: 'FAMILY',
          note: 'Bản gốc cất trong két sắt tại phòng ngủ chính',
        ),
        VaultDocument(
          id: 'v4',
          title: 'Thẻ BHYT & Sổ Bệnh Án Ông Nội',
          type: 'BHYT',
          encryptedSize: '850 KB · đã khoá',
          updatedAt: '19/11/2026',
          spaceOwner: 'FAMILY',
          note:
              'Hồ sơ khám tim mạch BV Bạch Mai • Có uỷ quyền khẩn cấp cho người thân',
        ),
        VaultDocument(
          id: 'v5',
          title: 'Giấy tờ đất & Bản sao Sắc phong nhà thờ họ',
          type: 'Sắc phong',
          encryptedSize: '3.4 MB · đã khoá',
          updatedAt: '01/11/2026',
          spaceOwner: 'CLAN',
          note: 'Bản lưu trữ điện tử do Ban quản trị dòng họ bảo quản',
        ),
      ]);

    _vaultAuditLogs
      ..clear()
      ..add(
        const VaultAuditEntry(
          timestamp: 'Hôm nay 08:00',
          action: 'Tạo Két giấy tờ bảo mật trên thiết bị',
        ),
      );

    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: 'Trần Thị Mai',
      grantedToRelation: 'Vợ (Quản trị Quỹ)',
      active: false,
      expiresAt: hubNow().add(const Duration(hours: 24)),
    );

    _vaccines
      ..clear()
      ..addAll(const [
        VaccineShot(
          id: 'vac_1',
          memberName: 'Bé Bắp (18 tháng)',
          memberIds: ['fm4'],
          name: '6 trong 1 (Mũi nhắc lại 18 tháng)',
          scheduledDate: '12/09/2026',
          clinicNote: 'VNVC Trường Chinh • Không sốt sau tiêm',
          completed: true,
          spaceOwner: AppSpace.family,
        ),
        VaccineShot(
          id: 'vac_2',
          memberName: 'Bé Bắp (18 tháng)',
          memberIds: ['fm4'],
          name: 'Viêm não Nhật Bản (Mũi 2)',
          scheduledDate: '20/10/2026',
          clinicNote: 'VNVC Trường Chinh',
          completed: true,
          spaceOwner: AppSpace.family,
        ),
        VaccineShot(
          id: 'vac_3',
          memberName: 'Bé Bắp (18 tháng)',
          memberIds: ['fm4'],
          name: 'Sởi - Quai bị - Rubella (MMR II)',
          scheduledDate: '10/12/2026',
          clinicNote: 'Dự kiến đặt lịch sáng Thứ 5',
          completed: false,
          spaceOwner: AppSpace.family,
        ),
        VaccineShot(
          id: 'vac_4',
          memberName: 'Nguyễn Hùng',
          name: 'Tiêm phòng Cúm mùa hàng năm',
          scheduledDate: '28/11/2026',
          clinicNote: 'Phòng tiêm chủng gần cơ quan',
          completed: false,
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _vehicles
      ..clear()
      ..addAll(const [
        VehicleRecord(
          id: 'veh_1',
          name: 'Mazda 3 Luxury',
          plate: '30G-882.91',
          driver: 'Bố Hùng',
          driverId: 'fm1',
          odometerKm: 34200,
          inspectionDue: '16/12/2026',
          insuranceDue: '01/03/2027',
          maintenanceNote:
              'Thay dầu định kỳ mốc 35,000 km tại Mazda Giải Phóng.',
          spaceOwner: AppSpace.family,
        ),
        VehicleRecord(
          id: 'veh_2',
          name: 'Honda Lead 125',
          plate: '29D2-514.20',
          driver: 'Mẹ Mai',
          driverId: 'fm2',
          kind: 'moto',
          odometerKm: 18900,
          inspectionDue: '',
          insuranceDue: '15/05/2027',
          maintenanceNote: 'Vừa thay dầu máy & dầu láp ở mốc 18,500 km.',
          spaceOwner: AppSpace.family,
        ),
        VehicleRecord(
          id: 'veh_3',
          name: 'Honda SH 150i (Đi làm)',
          plate: '29E1-776.12',
          driver: 'Nguyễn Hùng',
          driverId: 'fm1',
          kind: 'moto',
          odometerKm: 14500,
          inspectionDue: '',
          insuranceDue: '30/11/2026',
          maintenanceNote: 'Bảo dưỡng định kỳ 15,000 km.',
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _sharedNotes
      ..clear()
      ..addAll(const [
        SharedNote(
          id: 'note_1',
          title: 'Mật Khẩu Wifi & Khoá Cửa Thông Minh',
          content:
              '• Wifi phòng khách: ToAmHungMai_5G / Pass: HungMai2026@\n• Mã cửa từ (Khách khẩn cấp): *#889922#',
          updatedBy: 'Nguyễn Hùng',
          spaceOwner: 'FAMILY',
          pinned: true,
          isSensitive: true,
        ),
        SharedNote(
          id: 'note_2',
          title: 'Số điện thoại Thợ Sửa Điện Nước & Bác Sĩ Nhi',
          content:
              '• Anh Toàn (Điện nước chung cư): 0988.112.334\n• BS. Minh (Phòng khám Nhi gần nhà): 0912.667.889',
          updatedBy: 'Trần Thị Mai',
          spaceOwner: 'FAMILY',
        ),
        SharedNote(
          id: 'note_3',
          title: 'Ghi chú cá nhân công việc',
          content: 'Chuẩn bị tài liệu kiểm tra sức khoẻ định kỳ tháng 12.',
          updatedBy: 'Nguyễn Hùng',
          spaceOwner: 'PERSONAL',
          pinned: true,
        ),
        SharedNote(
          id: 'note_4',
          title: 'Quy ước cúng giỗ & họp mặt cuối năm Đại Tộc',
          content:
              '• Giỗ tổ hàng năm tổ chức tập trung tại nhà thờ họ.\n• Mức đóng góp Quỹ Khuyến Học tuỳ tâm từ 500k/hộ.',
          updatedBy: 'Bác Cả Nguyễn Khắc Cường',
          spaceOwner: 'CLAN',
          pinned: true,
        ),
      ]);

    _examSchedules
      ..clear()
      ..add(
        const ExamSchedule(
          id: 'ex_1',
          studentName: 'Nguyễn Minh An',
          memberIds: ['fm3'],
          title: 'Thi học kỳ I',
          subject: 'Toán, Tiếng Anh',
          time: '07:30',
          examDate: '18/12/2026',
          notes: 'Ôn tập chương Hình học tam giác & Unit 4-6',
          spaceOwner: AppSpace.family,
        ),
      );

    _scholarshipAwards
      ..clear()
      ..addAll(const [
        ScholarshipAward(
          id: 'sch_1',
          studentName: 'Nguyễn Minh An',
          memberIds: ['m8'],
          category: 'hsg_huyen',
          achievement: 'môn Toán',
          schoolYear: '2024–2025',
          rewardAmount: 300000,
          claimed: true,
          spaceOwner: AppSpace.clan,
          roundId: 'sr_2024',
        ),
        ScholarshipAward(
          id: 'sch_2',
          studentName: 'Nguyễn Khắc Bảo',
          category: 'dai_hoc',
          achievement: 'Đại học Bách khoa Hà Nội',
          schoolYear: '2024–2025',
          rewardAmount: 1000000,
          claimed: true,
          spaceOwner: AppSpace.clan,
          roundId: 'sr_2024',
        ),
      ]);

    _seniorContacts
      ..clear()
      ..addAll(const [
        SeniorContact(
          id: 'sc_1',
          name: 'Nguyễn Hùng',
          relation: 'Con Trai',
          phone: '0987654321',
        ),
        SeniorContact(
          id: 'sc_2',
          name: 'Trần Thị Mai',
          relation: 'Con Dâu',
          phone: '0909112233',
        ),
      ]);

    _customEvents
      ..clear()
      ..addAll(const [
        CustomCalendarEvent(
          id: 'ev_4',
          title: 'Lễ Giỗ Tổ Đại Tộc',
          solarDate: SolarDate(day: 3, month: 12, year: 2026),
          lunarLabel: '25/10',
          isClanAnniversary: true,
          branch: 'Dòng họ',
          note: 'Nhà thờ Tổ Đông Sơn, 10:00',
          spaceOwner: AppSpace.clan,
          lunarDay: 25,
          lunarMonth: 10,
          repeatYearlyLunar: true,
        ),
        CustomCalendarEvent(
          id: 'ev_1',
          title: 'Họp trù bị Ban Trị Sự Dòng Họ',
          solarDate: SolarDate(day: 26, month: 11, year: 2026),
          lunarLabel: '17/10 Âm lịch • 19:30',
          isClanAnniversary: false,
          branch: 'Đại Tôn',
          note: 'Thống nhất lịch tu bổ nhà thờ họ & Quỹ Khuyến Học 2027',
          spaceOwner: AppSpace.clan,
        ),
        CustomCalendarEvent(
          id: 'ev_2',
          title: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
          solarDate: SolarDate(day: 29, month: 11, year: 2026),
          lunarLabel: '20/10 Âm lịch • 11:30',
          isClanAnniversary: false,
          branch: 'Gia Đình',
          note: 'Chuẩn bị lẩu gà lá é và đón Ông Bà lúc 10h sáng',
          spaceOwner: AppSpace.family,
        ),
        CustomCalendarEvent(
          id: 'ev_3',
          title: 'Khám sức khoẻ tổng quát định kỳ',
          solarDate: SolarDate(day: 27, month: 11, year: 2026),
          lunarLabel: '18/10 Âm lịch • 08:00',
          isClanAnniversary: false,
          branch: 'Cá Nhân',
          note: 'Nhịn ăn sáng trước khi xét nghiệm máu',
          spaceOwner: AppSpace.personal,
        ),
      ]);

    _initDefaultSpaceInstances();
    if (withDemoExtras ?? FamilyHubState.withDemoExtras) {
      _suppressGenealogyListener = true;
      _addDemoExtras();
      _suppressGenealogyListener = false;
    }
    _rebuildPersonRegistry();
    if (!isExploreMode) _scheduleInitialAlarms();
  }

  /// Add the large extra sample (demo_extras.dart) to a fresh state. The
  /// unit tests turn it off (test/flutter_test_config.dart) so they keep
  /// checking the small hand-written sample.
  static bool withDemoExtras = true;

  bool _suppressGenealogyListener = false;

  void _onGenealogyChanged() {
    if (_suppressGenealogyListener) return;
    _rebuildPersonRegistry();
    _invalidateComputedCaches();
    _persist();
    notifyListeners();
    if (!isExploreMode && !_localChanges.isClosed) _localChanges.add(null);
  }

  Timer? _persistDebounceTimer;

  @override
  void dispose() {
    _persistDebounceTimer?.cancel();
    genealogy.removeListener(_onGenealogyChanged);
    _localChanges.close();
    super.dispose();
  }

  /// Hydrates all state from local storage on app startup.
  /// When [enableFirstRunOnboarding] is true and no saved DB exists yet,
  /// enters the Onboarding Wizard so real users can create their own family or redeem an invite.
  Future<void> loadFromStorage({
    bool enableFirstRunOnboarding = false,
    String? signedInEmail,
  }) async {
    var migrationDone = true;
    var provincesMigrationDone = true;
    try {
      await alarmService.initialize();
      migrationDone =
          (await storage.readJson(migrationCleanSampleV1Key))?['done'] == true;
      provincesMigrationDone =
          (await storage.readJson(migrationProvinces34V1Key))?['done'] == true;
      var saved = await storage.readJson(storageKey);

      if (!migrationDone) {
        await alarmService.cancelAll().catchError((Object _) {});
        if (saved != null) {
          final rawAuth =
              saved['authAccount'] is Map ? saved['authAccount'] as Map : null;
          final hasCloudLink = (rawAuth?['cloudUid'] is String &&
                  (rawAuth!['cloudUid'] as String).isNotEmpty) ||
              (rawAuth?['cloudFamilyId'] is String &&
                  (rawAuth!['cloudFamilyId'] as String).isNotEmpty) ||
              (rawAuth?['cloudClanId'] is String &&
                  (rawAuth!['cloudClanId'] as String).isNotEmpty) ||
              (rawAuth?['familyId'] is String &&
                  (rawAuth!['familyId'] as String).isNotEmpty);
          final wasExplore = rawAuth?['isExploreMode'] == true;
          final wasNotOnboarded = rawAuth?['onboardingCompleted'] == false;
          if (!hasCloudLink && (wasExplore || wasNotOnboarded)) {
            await storage.deleteKey(storageKey);
            saved = null;
          }
        }
      }

      final demoSaved = await storage.readJson(demoStorageKey);
      if (demoSaved != null) {
        if ((!migrationDone || !provincesMigrationDone) && saved != null) {
          _applyJson(saved);
          if (_authAccount.isExploreMode) {
            _authAccount = _authAccount.copyWith(isExploreMode: false);
          }
          var changedRealSaved = false;
          if (!migrationDone) {
            _cleanLegacySampleOnUpgrade(signedInEmail: signedInEmail);
            changedRealSaved = true;
          }
          if (!provincesMigrationDone) {
            _rebuildPersonRegistry(preserveExisting: true);
            if (migrateLegacyProvinces(notify: false)) {
              changedRealSaved = true;
            }
          }
          if (changedRealSaved) {
            await storage.writeJson(storageKey, toJson());
          }
          _clearToEmptyState();
        }
        _applyJson(demoSaved);
        _authAccount = _authAccount.copyWith(
          isExploreMode: true,
          onboardingCompleted: true,
        );
      } else if (saved != null) {
        _applyJson(saved);
        if (_authAccount.isExploreMode) {
          _authAccount = _authAccount.copyWith(isExploreMode: false);
        }
        var changedRealSaved = false;
        if (!migrationDone) {
          _cleanLegacySampleOnUpgrade(signedInEmail: signedInEmail);
          changedRealSaved = true;
        }
        if (!provincesMigrationDone) {
          _rebuildPersonRegistry(preserveExisting: true);
          if (migrateLegacyProvinces(notify: false)) {
            changedRealSaved = true;
          }
        }
        if (changedRealSaved) {
          await storage.writeJson(storageKey, toJson());
        }
      } else if (enableFirstRunOnboarding) {
        _authAccount = _authAccount.copyWith(
          onboardingCompleted: false,
          isExploreMode: false,
        );
      }
      if (saved == null) {
        final devicePrefs = await storage.readJson(devicePrefsKey);
        if (devicePrefs != null) applyDevicePrefsJson(devicePrefs);
      }

      if (!migrationDone) {
        await storage.writeJson(migrationCleanSampleV1Key, {'done': true});
      }
      if (!provincesMigrationDone) {
        await storage.writeJson(migrationProvinces34V1Key, {'done': true});
      }

      if (_appSettings.launchInSeniorMode) {
        _isSeniorMode = true;
      }
      if (_appSettings.defaultStartupSpace != null) {
        _activeSpace = _appSettings.defaultStartupSpace!;
      }
      final egoTarget = myPersonId;
      if (egoTarget.isNotEmpty &&
          genealogy.members.any((m) => m.id == egoTarget)) {
        _suppressGenealogyListener = true;
        genealogy.setEgoMember(egoTarget);
        _suppressGenealogyListener = false;
      }
      _rebuildPersonRegistry(preserveExisting: true);
    } catch (_) {
      // Keep default empty state if storage is unavailable
    } finally {
      _hydrated = true;
      if (!isExploreMode) {
        if (!migrationDone) {
          await _rescheduleAllRealAlarms();
        } else {
          await _scheduleInitialAlarms();
        }
      }
      _invalidateComputedCaches();
      notifyListeners();
    }
  }

  void _cleanLegacySampleOnUpgrade({String? signedInEmail}) {
    const sampleEmail = 'hung.nguyen@familyhub.vn';
    const sampleHometowns = {
      'Xã Đông Sơn, Huyện Chương Mỹ, Hà Nội',
      'Xã Đông Sơn, Hà Nội',
    };
    const sampleHeadName = 'Bác Cả Nguyễn Khắc Cường';
    const sampleBranch = 'Chi 2';
    const samplePreface =
        'Cây có cội, nước có nguồn. Cuốn gia phả ghi lại công đức tổ tiên để con cháu đời sau biết cội rễ và gắn kết yêu thương.';

    final replacementEmail = signedInEmail?.trim() ?? '';
    if (_authAccount.email == sampleEmail) {
      _authAccount = _authAccount.copyWith(email: replacementEmail);
    }
    if (_userProfile.email == sampleEmail) {
      _userProfile = _userProfile.copyWith(email: replacementEmail);
    }
    if (_emergencyGrant.grantedToName == 'Trần Thị Mai' ||
        _emergencyGrant.grantedToName == 'Trần Thị Mai (Vợ)') {
      _emergencyGrant = EmergencyBreakGlassGrant(
        grantedToName: '',
        grantedToRelation: '',
        active: false,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    SpaceSettings cleanSpace(SpaceSettings s) => s.copyWith(
          clanHometown: sampleHometowns.contains(s.clanHometown) ? '' : null,
          clanHeadName: s.clanHeadName == sampleHeadName ? '' : null,
          clanBranch: s.clanBranch == sampleBranch ? '' : null,
          genealogyBookPreface:
              s.genealogyBookPreface == samplePreface ? '' : null,
        );
    for (final sp in AppSpace.values) {
      final cur = _spaceSettings[sp];
      if (cur != null) _spaceSettings[sp] = cleanSpace(cur);
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      _spaceInstances[i] = inst.copyWith(settings: cleanSpace(inst.settings));
    }
    _suppressGenealogyListener = true;
    genealogy.clearHistory();
    _suppressGenealogyListener = false;
  }

  Future<void> _rescheduleAllRealAlarms() async {
    if (isExploreMode) return;
    await _scheduleInitialAlarms();
    for (final t in List<HouseholdTask>.from(_tasks)) {
      await _scheduleTaskReminder(t);
    }
    for (final ev in List<CustomCalendarEvent>.from(_customEvents)) {
      await _scheduleEventReminder(ev);
    }
    for (final doc in List<VaultDocument>.from(_vaultDocs)) {
      await _scheduleVaultDocReminders(doc);
    }
  }

  /// Xin quyền thông báo đúng lúc khi người dùng đặt nhắc thuốc/nhắc giờ hoặc
  /// bật công tắc thông báo; tuyệt đối không gọi trong [loadFromStorage],
  /// [applyRemoteJson], hoặc ở bản Dùng thử ([isExploreMode]).
  Future<bool> requestNotificationPermissionIfNeeded({
    bool force = false,
  }) async {
    if (isExploreMode) return false;
    try {
      if (await alarmService.hasNotificationPermission()) {
        _notificationPermissionRequested = true;
        return true;
      }
      if (!force && _notificationPermissionRequested) return false;
      _notificationPermissionRequested = true;
      final granted = await alarmService.requestNotificationPermission();
      if (granted) {
        onNotificationPermissionGranted?.call();
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  void _clearToEmptyState() {
    _careCache = null;
    _careCacheRevision = -1;
    _careCacheDayKey = null;
    _calendarCache.clear();
    _calendarCacheRevision = -1;
    _directLineCache = null;
    _directLineRev = -1;
    _inboxCacheRevision = -1;
    _inboxCacheTimeKey = null;
    _cachedInboxNotifications = null;

    _activeSpace = AppSpace.family;
    _isSeniorMode = false;
    _currentTabIndex = 0;
    _backendUrl = 'http://10.0.2.2:3000';
    _actingMemberId = null;
    _notificationPermissionRequested = false;
    _securityUnlockedUntil = null;
    _pendingCalendarIntent = null;
    _pendingNotebookModule = null;
    _hereWeather = null;
    _hereProvince = null;
    _lastLocationRefresh = null;
    _lastUserLat = null;
    _lastUserLng = null;
    _provinceWeather.clear();

    _authAccount = const AuthAccount();
    _accountPhotoUrl = null;
    _accountEpoch++;
    _accountPhotoImport = null;
    _cloudSessionExpired = false;
    _appSettings = const AppSettings();
    _userProfile = const UserProfileSettings();
    _clanEnabled = false;
    _spaceSettings
      ..clear()
      ..addAll(SpaceSettings.createDefaults());
    _spaceInstances.clear();
    _activeSpaceInstanceIds
      ..clear()
      ..[AppSpace.personal] = 'personal_default'
      ..[AppSpace.family] = 'family_default'
      ..[AppSpace.clan] = 'clan_default';
    _initDefaultSpaceInstances();
    _persons.clear();
    _spaceInvites.clear();
    _claimRequests.clear();

    _suppressGenealogyListener = true;
    genealogy.loadFromJson({
      'egoMemberId': '',
      'members': const <Map<String, dynamic>>[],
      'edges': const <Map<String, dynamic>>[],
      'history': const <Map<String, dynamic>>[],
    });
    _suppressGenealogyListener = false;

    _mergeSnapshots.clear();
    _treeChanges.clear();
    _tasks.clear();
    _plans.clear();
    _heritageArticles.clear();
    _careLastContactedIso.clear();
    _careSnoozedUntilIso.clear();
    _careMutedPersonIds.clear();
    _loveMessages.clear();
    _savedNotifications.clear();
    _readNotificationIds.clear();
    _archivedNotificationIds.clear();
    _snoozedNotificationUntilIso.clear();
    _familyMessages.clear();
    _invitations.clear();
    _eventRsvps.clear();
    _medicineDoses.clear();
    _medTakes.clear();
    _dishes.clear();
    _menu.clear();
    _mealSlots
      ..clear()
      ..add('toi');
    _shoppingList.clear();
    _expenses.clear();
    _recurringBills.clear();
    _categoryBudgets.clear();
    _loans.clear();
    _medicalVisits.clear();
    _medicineStocks.clear();
    _vitals.clear();
    _dietTags.clear();
    _classSchedules.clear();
    _maintenanceLogs.clear();
    _appliances.clear();
    _scholarshipSubmissions.clear();
    _studentProfiles.clear();
    _termResults.clear();
    _schoolFees.clear();
    _applianceRepairs.clear();
    _scholarshipRounds.clear();
    _splits.clear();
    _wheelOptions.clear();
    _fundCampaigns.clear();
    _fundEntries.clear();
    _fundAccount = const FundAccount();
    _vaultDocs.clear();
    _vaultAuditLogs.clear();
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: '',
      grantedToRelation: '',
      active: false,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    _vaccines.clear();
    _vehicles.clear();
    _sharedNotes.clear();
    _examSchedules.clear();
    _scholarshipAwards.clear();
    _seniorContacts.clear();
    _sosLog.clear();
    _customEvents.clear();
  }

  Future<void> _persist() async {
    try {
      await storage.writeJson(_activeStorageKey, toJson());
    } catch (_) {}
  }

  /// Coalesces rapid consecutive mutations (300ms window) on SQLite to keep UI 60fps.
  void _schedulePersist() {
    if (storage is MemoryKeyValueStore) {
      unawaited(_persist());
      return;
    }
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_persist()),
    );
  }

  Future<void> flushPersistence() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    await _persist();
  }

  void _commit() {
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
    if (!isExploreMode && !_localChanges.isClosed) _localChanges.add(null);
  }

  // ==================== ĐỒNG BỘ ====================
  final StreamController<void> _localChanges =
      StreamController<void>.broadcast();

  /// Phát sau mỗi lần dữ liệu đổi trên máy này (mỗi `_commit`).
  /// Bộ đồng bộ nghe để gửi lên server.
  Stream<void> get localChanges => _localChanges.stream;

  /// Ghi dữ liệu nhận từ máy khác. [partial] chỉ chứa các khoá cần thay;
  /// khoá khác giữ nguyên. Có lưu xuống máy nhưng không phát
  /// [localChanges], nên không sinh thao tác gửi ngược.
  ///
  /// Dữ liệu hỏng (đọc lỗi) thì trả lại như cũ rồi ném lỗi tiếp cho bên gọi.
  void applyRemoteJson(
    Map<String, dynamic> partial, {
    SyncScope? scope,
    bool preserveLocalSelfAvatar = false,
  }) {
    final now = toJson();
    final hasVirtualGenealogy = partial.keys.any(clanVirtualRoutes.containsKey);
    final hasRealKeys =
        partial.keys.any((k) => !clanVirtualRoutes.containsKey(k));
    final hasMessageChange = partial.containsKey('familyMessages') ||
        partial.containsKey('directMessages');
    final familyMessagesBefore =
        hasMessageChange ? List<FamilyMessage>.from(_familyMessages) : null;
    final backup = jsonDecode(jsonEncode({
      for (final k in partial.keys)
        if (now.containsKey(k)) k: now[k],
      // Khoá ảo clanPersons/clanEdges/treeEdits không nằm trong toJson();
      // lưu kèm genealogy để hoàn tác trọn vẹn nếu lô dữ liệu lỗi giữa chừng.
      if (hasVirtualGenealogy && now.containsKey('genealogy'))
        'genealogy': now['genealogy'],
    })) as Map<String, dynamic>;
    final genealogyBefore =
        (hasVirtualGenealogy || partial.containsKey('genealogy'))
            ? genealogy.takeSnapshot()
            : null;
    final alarmsBefore = _alarmSnapshot(partial.keys);
    final hasPersons = partial.containsKey('persons');
    final personsBefore = hasPersons
        ? Map<String, PersonRecord>.from(_persons)
        : const <String, PersonRecord>{};
    final selfIdBefore = myPersonId;
    final selfBefore =
        (hasPersons && selfIdBefore.isNotEmpty) ? _persons[selfIdBefore] : null;
    try {
      if (hasRealKeys) {
        _applyJson(
          partial,
          partial: true,
          protectFundEntries: true,
          remoteScope: scope,
        );
      }
      if (hasVirtualGenealogy) {
        _applyRemoteVirtualGenealogy(partial);
      }
    } catch (_) {
      try {
        if (genealogyBefore != null) {
          _suppressGenealogyListener = true;
          try {
            genealogy.restoreSnapshot(genealogyBefore);
          } finally {
            _suppressGenealogyListener = false;
          }
        }
        final rollback = Map<String, dynamic>.from(backup);
        if (genealogyBefore != null) rollback.remove('genealogy');
        if (hasMessageChange) rollback.remove('familyMessages');
        if (rollback.isNotEmpty) {
          _applyJson(rollback, partial: true, rebuildPersons: hasRealKeys);
        }
        if (familyMessagesBefore != null) {
          _familyMessages
            ..clear()
            ..addAll(familyMessagesBefore);
        }
      } catch (_) {}
      _invalidateComputedCaches();
      rethrow;
    }
    if (hasPersons) {
      _syncProfileAndMembersFromRemotePersons(
        personsBefore: personsBefore,
        selfBefore: selfBefore,
        preserveLocalSelfAvatar: preserveLocalSelfAvatar,
      );
    }
    _reconcileAlarms(alarmsBefore, partial.keys);
    // Giữ bản sao cài đặt trong SpaceInstance khớp, kẻo mở lại app thì
    // bản cũ ghi đè lên cài đặt vừa nhận.
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
  }

  static bool _touchesNonClanMember(
    RelationEdge edge,
    Map<String, ClanMember> byId,
    String clanSide,
  ) {
    final fromMember = byId[edge.from];
    if (fromMember != null && !isClanSide(fromMember.side, clanSide)) {
      return true;
    }
    final toMember = byId[edge.to];
    if (toMember != null && !isClanSide(toMember.side, clanSide)) {
      return true;
    }
    return false;
  }

  void _applyRemoteVirtualGenealogy(Map<String, dynamic> partial) {
    List<Map<String, dynamic>>? parseList(String key) {
      if (!partial.containsKey(key) || partial[key] == null) return null;
      final raw = partial[key];
      if (raw is! List) {
        throw FormatException('Expected List for $key');
      }
      return [
        for (final item in raw)
          item is Map
              ? Map<String, dynamic>.from(item)
              : throw FormatException('Expected Map item in $key'),
      ];
    }

    final persons = parseList('clanPersons');
    final edges = parseList('clanEdges');
    final edits = parseList('treeEdits');
    final clanSide = spaceSettings(AppSpace.clan).clanSide;

    final Set<String> removedPersons;
    if (persons != null) {
      final incomingIds = <String>{
        for (final p in persons)
          if (p['id'] is String && (p['id'] as String).isNotEmpty)
            p['id'] as String,
      };
      removedPersons = {
        for (final m in genealogy.members)
          if (isClanSide(m.side, clanSide) && !incomingIds.contains(m.id)) m.id,
      };
    } else {
      removedPersons = const {};
    }

    final Set<String> removedEdges;
    if (edges != null) {
      final byId = {for (final m in genealogy.members) m.id: m};
      final incomingEdgeIds = <String>{
        for (final e in edges) edgeDocId(e),
      };
      removedEdges = {
        for (final e in genealogy.edges)
          if (!_touchesNonClanMember(e, byId, clanSide) &&
              !incomingEdgeIds.contains(edgeDocId(e.toJson())))
            edgeDocId(e.toJson()),
      };
    } else {
      removedEdges = const {};
    }

    _suppressGenealogyListener = true;
    try {
      genealogy.mergeRemote(
        persons: persons,
        edges: edges,
        edits: edits,
        removedPersons: removedPersons,
        removedEdges: removedEdges,
        clanSide: clanSide,
      );
      final clanPid = myClanPersonId;
      if (isClanCloudBound &&
          genealogy.egoMemberId.isEmpty &&
          clanPid.isNotEmpty &&
          genealogy.findMember(clanPid) != null) {
        genealogy.setEgoMember(clanPid);
      }
    } finally {
      _suppressGenealogyListener = false;
    }
  }

  static bool _personProfileFieldsChanged(PersonRecord a, PersonRecord b) =>
      a.fullName != b.fullName ||
      a.nickname != b.nickname ||
      a.gender != b.gender ||
      a.birthDate != b.birthDate ||
      a.phone != b.phone ||
      a.province != b.province;

  static bool _shouldPreserveGenealogyProvince({
    required String gmProvince,
    required String? prevProvince,
    required String nextProvince,
  }) {
    final trimmedGm = gmProvince.trim();
    if (trimmedGm.isEmpty) return false;
    final resolvedGm =
        VietnamLocationCatalog.resolveCurrentProvinceName(trimmedGm);
    // Giữ nguyên nếu gia phả đang lưu chữ tự nhập (resolvedGm == null)
    // hoặc tên tỉnh lịch sử trước 7/2025 / khác chuẩn (trimmedGm != resolvedGm).
    if (resolvedGm == null || trimmedGm != resolvedGm) {
      return true;
    }
    if (prevProvince == null ||
        prevProvince.trim() == nextProvince.trim() ||
        resolvedGm == nextProvince.trim()) {
      return true;
    }
    final resolvedPrev =
        VietnamLocationCatalog.resolveCurrentProvinceName(prevProvince);
    if (resolvedPrev != resolvedGm) {
      return true;
    }
    return false;
  }

  void _syncProfileAndMembersFromRemotePersons({
    required Map<String, PersonRecord> personsBefore,
    required PersonRecord? selfBefore,
    bool preserveLocalSelfAvatar = false,
  }) {
    final pid = myPersonId;
    if (pid.isNotEmpty) {
      final selfAfter = _persons[pid];
      if (selfAfter != null) {
        final profileFieldsChanged = selfBefore == null ||
            _personProfileFieldsChanged(selfBefore, selfAfter);
        final avatarChanged = !preserveLocalSelfAvatar &&
            !_isClanStorageRef(selfAfter.avatarPath) &&
            ((selfBefore != null &&
                    selfBefore.avatarPath != selfAfter.avatarPath) ||
                (selfAfter.avatarPath != null &&
                    _userProfile.avatarPath != selfAfter.avatarPath) ||
                (selfAfter.avatarPath == null &&
                    _isFamilyStorageRef(_userProfile.avatarPath)));
        if (profileFieldsChanged || avatarChanged) {
          _userProfile = _userProfile.copyWith(
            fullName: profileFieldsChanged && selfAfter.fullName.isNotEmpty
                ? selfAfter.fullName
                : null,
            nickname: profileFieldsChanged ? selfAfter.nickname : null,
            gender: profileFieldsChanged
                ? (selfAfter.gender == PersonGender.other
                    ? null
                    : selfAfter.gender)
                : null,
            clearGender:
                profileFieldsChanged && selfAfter.gender == PersonGender.other,
            birthDate:
                profileFieldsChanged ? (selfAfter.birthDate ?? '') : null,
            phone: profileFieldsChanged ? selfAfter.phone : null,
            province: profileFieldsChanged ? selfAfter.province : null,
            avatarPath: avatarChanged ? selfAfter.avatarPath : null,
            clearAvatar: avatarChanged && selfAfter.avatarPath == null,
          );
          if (profileFieldsChanged && selfAfter.fullName.isNotEmpty) {
            _authAccount =
                _authAccount.copyWith(displayName: selfAfter.fullName);
          }
        }
      }
    }

    final changedIds = <String>{
      for (final p in _persons.values)
        if (personsBefore[p.id] == null ||
            personsBefore[p.id]!.fullName != p.fullName ||
            personsBefore[p.id]!.phone != p.phone ||
            personsBefore[p.id]!.province != p.province ||
            personsBefore[p.id]!.birthDate != p.birthDate ||
            personsBefore[p.id]!.avatarPath != p.avatarPath)
          p.id,
    };
    if (changedIds.isEmpty) return;

    final fam = _spaceSettings[AppSpace.family];
    if (fam != null) {
      var listChanged = false;
      final updatedMembers = fam.members.map((m) {
        final targetPid = m.effectivePersonId;
        if (!changedIds.contains(targetPid)) return m;
        final p = _persons[targetPid];
        if (p == null) return m;
        final nextName = p.fullName.isNotEmpty ? p.fullName : m.name;
        final nextPhone = p.phone;
        final nextProvince = p.province;
        final nextBirthDate = p.birthDate;
        final allowAvatar = !(preserveLocalSelfAvatar && targetPid == pid) &&
            !_isClanStorageRef(p.avatarPath) &&
            (p.avatarPath != null ||
                personsBefore[targetPid]?.avatarPath != null ||
                _isFamilyStorageRef(m.avatarPath));
        final nextAvatar = allowAvatar ? p.avatarPath : m.avatarPath;
        if (m.name == nextName &&
            m.phone == nextPhone &&
            m.province == nextProvince &&
            m.birthDate == nextBirthDate &&
            m.avatarPath == nextAvatar) {
          return m;
        }
        listChanged = true;
        return m.copyWith(
          name: nextName,
          phone: nextPhone,
          province: nextProvince,
          birthDate: nextBirthDate,
          clearBirthDate: nextBirthDate == null,
          avatarPath: nextAvatar,
          clearAvatar: nextAvatar == null,
        );
      }).toList();
      if (listChanged) {
        _spaceSettings[AppSpace.family] = fam.copyWith(members: updatedMembers);
      }
    }

    for (final id in changedIds) {
      final p = _persons[id];
      final gm = p == null ? null : genealogy.findMember(id);
      if (p != null && gm != null) {
        final allowPhone = id != pid || _userProfile.sharePhoneWithClan;
        final nextGender = p.gender == PersonGender.male
            ? 'male'
            : (p.gender == PersonGender.female ? 'female' : gm.gender);
        final nextName = p.fullName.isNotEmpty ? p.fullName : gm.name;
        final nextPhone = allowPhone ? p.phone : gm.phone;
        final keepExistingGmProvince = _shouldPreserveGenealogyProvince(
          gmProvince: gm.province,
          prevProvince: personsBefore[id]?.province,
          nextProvince: p.province,
        );
        final nextProvince = keepExistingGmProvince ? gm.province : p.province;
        if (gm.name != nextName ||
            gm.gender != nextGender ||
            gm.phone != nextPhone ||
            gm.province != nextProvince ||
            gm.birthDate != p.birthDate ||
            gm.birthYear != p.birthYear) {
          _suppressGenealogyListener = true;
          genealogy.updateMember(gm.copyWith(
            name: nextName,
            gender: nextGender,
            phone: nextPhone,
            province: nextProvince,
            birthDate: p.birthDate,
            clearBirthDate: p.birthDate == null,
            birthYear: p.birthYear,
            clearBirthYear: p.birthDate == null && p.birthYear == null,
          ));
          _suppressGenealogyListener = false;
        }
      }
    }
  }

  /// Chuỗi JSON của từng liều/việc/sự kiện/giấy tờ Két, chỉ cho các khoá có
  /// trong [keys]. Khoá: 'd:<alarmId>', 't:<id>', 'e:<id>', 'v:<id>'.
  Map<String, String> _alarmSnapshot(Iterable<String> keys) {
    final k = keys.toSet();
    return {
      if (k.contains('medicineDoses'))
        for (final d in _medicineDoses)
          'd:${d.alarmId}': jsonEncode(d.toJson()),
      if (k.contains('tasks'))
        for (final t in _tasks) 't:${t.id}': jsonEncode(t.toJson()),
      if (k.contains('customEvents'))
        for (final e in _customEvents) 'e:${e.id}': jsonEncode(e.toJson()),
      if (k.contains('vaultDocs'))
        for (final v in _vaultDocs) 'v:${v.id}': jsonEncode(v.toJson()),
    };
  }

  /// So với [before]: mục mất thì huỷ nhắc; mục mới hoặc đổi thì đặt lại.
  /// Lỗi của bộ nhắc bị bỏ qua.
  void _reconcileAlarms(Map<String, String> before, Iterable<String> keys) {
    if (isExploreMode) return;
    final after = _alarmSnapshot(keys);
    void swallow(Future<void> f) => unawaited(f.catchError((Object _) {}));
    for (final key in before.keys) {
      if (after.containsKey(key)) continue;
      final id = key.substring(2);
      if (key[0] == 'v') {
        swallow(_cancelVaultDocReminders(id));
        continue;
      }
      final alarmId = switch (key[0]) {
        'd' => int.tryParse(id),
        't' => _taskAlarmId(id),
        _ => _eventAlarmId(id),
      };
      if (alarmId != null) swallow(alarmService.cancelReminder(alarmId));
    }
    for (final entry in after.entries) {
      if (before[entry.key] == entry.value) continue;
      final id = entry.key.substring(2);
      try {
        switch (entry.key[0]) {
          case 'd':
            for (final d in _medicineDoses.reversed) {
              if ('${d.alarmId}' == id) {
                swallow(_rescheduleDose(d));
                break;
              }
            }
          case 't':
            for (final t in _tasks.reversed) {
              if (t.id == id) {
                unawaited(_scheduleTaskReminder(t));
                break;
              }
            }
          case 'v':
            for (final v in _vaultDocs.reversed) {
              if (v.id == id) {
                unawaited(_scheduleVaultDocReminders(v));
                break;
              }
            }
          default:
            for (final e in _customEvents.reversed) {
              if (e.id == id) {
                unawaited(_scheduleEventReminder(e));
                break;
              }
            }
        }
      } catch (_) {}
    }
  }

  // ==================== NHÀ & HỌ TRÊN SERVER ====================

  /// Đã vào một nhà trên server (CloudFamilyService).
  bool get isCloudBound => _authAccount.cloudFamilyId != null;
  String? get cloudFamilyId => _authAccount.cloudFamilyId;

  /// Đã vào một họ trên server (CloudClanService).
  bool get isClanCloudBound =>
      _authAccount.cloudClanId != null && _authAccount.cloudClanId!.isNotEmpty;
  String? get cloudClanId => _authAccount.cloudClanId;

  /// Đã gắn với ít nhất một không gian trên server (nhà hoặc họ).
  bool get isAnyCloudBound => isCloudBound || isClanCloudBound;

  /// Nguồn chuẩn duy nhất cho mã người của chủ tài khoản trên máy.
  String get myPersonId {
    final cloud = _authAccount.cloudPersonId;
    if (cloud != null && cloud.isNotEmpty) return cloud;
    final claimed = _authAccount.claimedPersonId;
    if (claimed != null && claimed.isNotEmpty) return claimed;
    if (_userProfile.linkedGenealogyMemberId.isNotEmpty) {
      return _userProfile.linkedGenealogyMemberId;
    }
    final fmSelfPid = _spaceSettings[AppSpace.family]
        ?.members
        .where((m) => m.id == 'fm_self')
        .firstOrNull
        ?.personId;
    if (fmSelfPid != null && fmSelfPid.isNotEmpty) return fmSelfPid;
    if (!isCloudBound &&
        isClanCloudBound &&
        (_authAccount.cloudClanPersonId?.isNotEmpty ?? false)) {
      return _authAccount.cloudClanPersonId!;
    }
    return '';
  }

  /// Mã người của chủ tài khoản trong Dòng họ.
  String get myClanPersonId {
    if (isClanCloudBound &&
        (_authAccount.cloudClanPersonId?.isNotEmpty ?? false)) {
      return _authAccount.cloudClanPersonId!;
    }
    if (_userProfile.linkedGenealogyMemberId.isNotEmpty) {
      return _userProfile.linkedGenealogyMemberId;
    }
    return myPersonId;
  }

  /// Gắn máy với tài khoản trên server: từ giờ người dùng máy là [personId]
  /// và không đổi "Ai đang dùng máy" được nữa. Chỉ lưu trên máy.
  void bindCloudIdentity({
    required String uid,
    required String personId,
    required SpaceAccessLevel level,
    required String familyId,
    String? cloudLevel,
    String? memberName,
  }) {
    _authAccount = _authAccount.copyWith(
      cloudUid: uid,
      cloudPersonId: personId,
      cloudFamilyId: familyId,
      cloudLevel: cloudLevel ?? cloudLevelOf(level),
      claimedPersonId: personId,
    );
    final trimmedMemberName = memberName?.trim() ?? '';
    final nextProfileName =
        _userProfile.fullName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    _userProfile = _userProfile.copyWith(
      linkedGenealogyMemberId: personId,
      fullName: nextProfileName,
    );
    final fam = _spaceSettings[AppSpace.family];
    if (fam != null &&
        fam.members.any((m) => m.id == 'fm_self' && m.personId != personId)) {
      _spaceSettings[AppSpace.family] = fam.copyWith(
        members: [
          for (final m in fam.members)
            m.id == 'fm_self' ? m.copyWith(personId: personId) : m,
        ],
      );
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (inst.type == AppSpace.family &&
          inst.settings.members
              .any((m) => m.id == 'fm_self' && m.personId != personId)) {
        _spaceInstances[i] = inst.copyWith(
          settings: inst.settings.copyWith(
            members: [
              for (final m in inst.settings.members)
                m.id == 'fm_self' ? m.copyWith(personId: personId) : m,
            ],
          ),
        );
      }
    }
    if (genealogy.findMember(personId) != null) {
      _suppressGenealogyListener = true;
      genealogy.setEgoMember(personId);
      _suppressGenealogyListener = false;
    }
    final seedName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : trimmedMemberName;
    if (personId.isNotEmpty &&
        !_persons.containsKey(personId) &&
        seedName.isNotEmpty) {
      _persons[personId] = PersonRecord(
        id: personId,
        fullName: seedName,
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: int.tryParse(_userProfile.birthDate.split('/').last),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _actingMemberId = null;
    _changedWithoutSync();
  }

  /// Gắn máy với tài khoản cấp `senior` từ mã mời trên server: đặt đúng
  /// `cloudLevel = 'senior'`, bật Chế độ Người cao tuổi và hoàn tất màn chào
  /// không tạo sổ mẫu/ngầm. Không phát [localChanges].
  void enterSeniorFromCloudInvite({
    required String uid,
    required String personId,
    required String familyId,
    String? memberName,
  }) {
    bindCloudIdentity(
      uid: uid,
      personId: personId,
      level: accessLevelOfCloud('senior'),
      familyId: familyId,
      cloudLevel: 'senior',
      memberName: memberName,
    );
    _authAccount = _authAccount.copyWith(
      provider: AuthProviderType.seniorQr,
      isVerified: true,
      onboardingCompleted: true,
      isExploreMode: false,
      lastLoginAtIso: hubNow().toIso8601String(),
    );
    _isSeniorMode = true;
    _appSettings = _appSettings.copyWith(launchInSeniorMode: true);
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _changedWithoutSync();
  }

  /// Gắn máy với Dòng họ trên server (cô lập hoàn toàn với thông tin nhà).
  void bindCloudClan({
    required String uid,
    required String clanId,
    String? personId,
    required SpaceAccessLevel level,
    List<String> duties = const [],
    String branchKey = '',
    String? memberName,
  }) {
    final trimmedPid =
        (personId != null && personId.isNotEmpty) ? personId : null;
    final trimmedMemberName = memberName?.trim() ?? '';
    final nextAuthDisplay =
        _authAccount.displayName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    _authAccount = _authAccount.copyWith(
      cloudUid: uid,
      cloudClanId: clanId,
      cloudClanPersonId: trimmedPid,
      cloudClanLevel: cloudClanLevelOf(level),
      cloudClanDuties: List<String>.unmodifiable(duties),
      cloudClanBranchKey: branchKey,
      displayName: nextAuthDisplay,
    );
    final nextProfileName =
        _userProfile.fullName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    final nextLinkedId =
        _userProfile.linkedGenealogyMemberId.isEmpty && trimmedPid != null
            ? trimmedPid
            : null;
    if (nextProfileName != null || nextLinkedId != null) {
      _userProfile = _userProfile.copyWith(
        fullName: nextProfileName,
        linkedGenealogyMemberId: nextLinkedId,
      );
    }
    _clanEnabled = true;
    if (spacesOfType(AppSpace.clan).isEmpty) {
      final clanInstanceId =
          _activeSpaceInstanceIds[AppSpace.clan] ?? 'clan_default';
      _activeSpaceInstanceIds[AppSpace.clan] = clanInstanceId;
      _spaceInstances.add(SpaceInstance(
        id: clanInstanceId,
        type: AppSpace.clan,
        settings: _spaceSettings[AppSpace.clan]!,
      ));
    }
    final clanPid = myClanPersonId;
    if (clanPid.isNotEmpty &&
        genealogy.egoMemberId.isEmpty &&
        genealogy.findMember(clanPid) != null) {
      _suppressGenealogyListener = true;
      try {
        genealogy.setEgoMember(clanPid);
      } finally {
        _suppressGenealogyListener = false;
      }
    }
    final seedName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : trimmedMemberName;
    if (clanPid.isNotEmpty &&
        !_persons.containsKey(clanPid) &&
        seedName.isNotEmpty) {
      _persons[clanPid] = PersonRecord(
        id: clanPid,
        fullName: seedName,
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: int.tryParse(_userProfile.birthDate.split('/').last),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _actingMemberId = null;
    _changedWithoutSync();
  }

  /// Đặt "Tôi trên cây gia phả" sang [myClanPersonId] khi cây họ vừa tải mà
  /// chưa có egoMemberId, không phát [localChanges].
  void ensureClanEgoIfEmpty() {
    final clanPid = myClanPersonId;
    if (!isClanCloudBound ||
        genealogy.egoMemberId.isNotEmpty ||
        clanPid.isEmpty ||
        genealogy.findMember(clanPid) == null) {
      return;
    }
    _suppressGenealogyListener = true;
    try {
      genealogy.setEgoMember(clanPid);
    } finally {
      _suppressGenealogyListener = false;
    }
    _changedWithoutSync();
  }

  /// Gỡ nút đại diện rỗng do máy tự tạo lúc lập sổ khi vừa ghép vào đúng
  /// người có sẵn trên cây gia phả của họ trên server. Không phát [localChanges].
  void removeLocalSoloGenealogyMember(String personId) {
    final m = genealogy.findMember(personId);
    if (m == null) return;
    if (m.parentId != null ||
        m.motherId != null ||
        m.spouseId != null ||
        m.childrenIds.isNotEmpty) {
      return;
    }
    if (genealogy.edges.any((e) => e.from == personId || e.to == personId)) {
      return;
    }
    if (genealogy.members.any((o) =>
        o.id != personId &&
        (o.parentId == personId ||
            o.motherId == personId ||
            o.spouseId == personId ||
            o.childrenIds.contains(personId)))) {
      return;
    }
    final gJson = genealogy.toJson();
    final members = (gJson['members'] as List<dynamic>?)
            ?.where((x) => x is Map && x['id']?.toString() != personId)
            .toList() ??
        const [];
    final history = (gJson['history'] as List<dynamic>?)
            ?.where((h) => h is Map && h['personId']?.toString() != personId)
            .toList() ??
        const [];
    _suppressGenealogyListener = true;
    try {
      genealogy.loadFromJson({
        ...gJson,
        'egoMemberId':
            genealogy.egoMemberId == personId ? '' : genealogy.egoMemberId,
        'members': members,
        'history': history,
      });
    } finally {
      _suppressGenealogyListener = false;
    }
    _changedWithoutSync();
  }

  /// Gửi yêu cầu nhận hồ sơ trên cây gia phả của họ để quản trị duyệt.
  ProfileClaimRequest submitClanClaimRequest({
    required String targetPersonId,
    required String targetPersonName,
    required String requesterAccountId,
    required String requesterName,
    String requesterPhone = '',
    String matchReason = '',
  }) {
    final existing = _claimRequests.where((c) =>
        c.spaceType == AppSpace.clan &&
        c.status == ClaimRequestStatus.pending &&
        c.targetPersonId == targetPersonId &&
        c.requesterAccountId == requesterAccountId);
    if (existing.isNotEmpty) return existing.first;
    final req = ProfileClaimRequest(
      id: _newUniqueId('claim', _claimRequests.map((c) => c.id)),
      spaceInstanceId: activeSpaceInstanceId(AppSpace.clan),
      spaceType: AppSpace.clan,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      requesterName: requesterName.trim(),
      requesterPhone: requesterPhone.trim(),
      requesterAccountId: requesterAccountId,
      matchReason: matchReason.isNotEmpty
          ? matchReason
          : appL10n.claimMatchInTree(targetPersonName),
      status: ClaimRequestStatus.pending,
      createdAtIso: hubNow().toIso8601String(),
    );
    _claimRequests.insert(0, req);
    _commit();
    return req;
  }

  bool _cloudSessionExpired = false;
  bool get cloudSessionExpired => _cloudSessionExpired;

  void setCloudSessionExpired(bool value) {
    if (_cloudSessionExpired == value) return;
    _cloudSessionExpired = value;
    notifyListeners();
  }

  String? _accountPhotoUrl;

  /// Ảnh của tài khoản Google đang đăng nhập (không lưu xuống máy).
  String? get accountPhotoUrl => _accountPhotoUrl;
  bool get canUseAccountPhoto =>
      canEditMyAvatar && (_accountPhotoUrl?.isNotEmpty ?? false);
  Future<void>? _accountPhotoImport;

  /// Tăng mỗi khi dọn sạch tài khoản trên máy (đăng xuất); việc tải ảnh
  /// đang dở của tài khoản trước sẽ bị bỏ.
  int _accountEpoch = 0;

  /// Tải ảnh tài khoản Google về làm ảnh đại diện (nén, lưu như ảnh tự chọn).
  /// [onlyIfEmpty]: chỉ đặt khi người dùng chưa có ảnh, để không bao giờ ghi
  /// đè ảnh người dùng tự đặt.
  Future<String?> importAccountPhoto({
    bool onlyIfEmpty = false,
    CloudMediaService? media,
  }) async {
    final url = _accountPhotoUrl;
    if (url == null || url.isEmpty || !canEditMyAvatar) return null;
    final epoch = _accountEpoch;
    bool hasOwnPhoto() => _userProfile.avatarPath?.isNotEmpty ?? false;
    bool stillValid() =>
        epoch == _accountEpoch &&
        _accountPhotoUrl == url &&
        (!onlyIfEmpty || (!hasOwnPhoto() && !isAnyCloudBound));
    if (!stillValid()) return null;
    final bytes = await RemoteImageFetcher.fetch(url);
    if (bytes == null || bytes.isEmpty || !stillValid()) return null;
    return updateMyAvatarFromBytes(bytes,
        media: media, shouldCommit: stillValid);
  }

  /// Lần đầu đăng nhập Google mà chưa có ảnh: lấy ảnh Google về, một lần.
  /// Chỉ chạy khi máy chưa gắn nhà/họ trên máy chủ: khi đã gắn, ảnh trên
  /// máy chủ (có thể người dùng tự đặt ở máy khác) là ảnh thật, không đè.
  void _maybeImportAccountPhotoOnce() {
    if (_accountPhotoImport != null ||
        isExploreMode ||
        isAnyCloudBound ||
        _authAccount.googlePhotoImported ||
        _authAccount.provider != AuthProviderType.google ||
        !canUseAccountPhoto) {
      return;
    }
    if (_userProfile.avatarPath?.isNotEmpty ?? false) {
      // Đã có ảnh tự đặt: coi như đã quyết, không bao giờ tự lấy nữa.
      _markAccountPhotoDecided();
      return;
    }
    final epoch = _accountEpoch;
    _accountPhotoImport = () async {
      try {
        final ref = await importAccountPhoto(onlyIfEmpty: true);
        if (ref != null && epoch == _accountEpoch) {
          _markAccountPhotoDecided();
        }
      } catch (_) {
      } finally {
        _accountPhotoImport = null;
      }
    }();
  }

  void _markAccountPhotoDecided() {
    if (_authAccount.googlePhotoImported) return;
    _authAccount = _authAccount.copyWith(googlePhotoImported: true);
    _changedWithoutSync();
  }

  /// Chờ lần tự lấy ảnh Google đang chạy (dùng trong test).
  @visibleForTesting
  Future<void> waitAccountPhotoImport() async => _accountPhotoImport;

  void syncFromFirebaseUser(AuthUser? user) {
    if (user == null) return;
    if (isAnyCloudBound &&
        _authAccount.cloudUid != null &&
        _authAccount.cloudUid!.isNotEmpty &&
        _authAccount.cloudUid != user.uid) {
      return;
    }
    _accountPhotoUrl = user.photoUrl;
    final provider = user.providers.contains('google.com')
        ? AuthProviderType.google
        : ((_authAccount.cloudLevel == 'senior' ||
                _authAccount.provider == AuthProviderType.seniorQr)
            ? AuthProviderType.seniorQr
            : AuthProviderType.email);
    final email = user.email?.trim() ?? '';
    final fbName = user.displayName?.trim() ?? '';
    final profileName = _userProfile.fullName.trim();
    final nextDisplayName = profileName.isNotEmpty ? profileName : fbName;
    final verified = user.emailVerified ||
        provider == AuthProviderType.google ||
        provider == AuthProviderType.seniorQr;

    final authChanged = _authAccount.id != user.uid ||
        _authAccount.cloudUid != user.uid ||
        _authAccount.provider != provider ||
        _authAccount.email != email ||
        _authAccount.displayName != nextDisplayName ||
        _authAccount.isVerified != verified;
    final profileChanged = _userProfile.email != email;

    if (!authChanged && !profileChanged) {
      _maybeImportAccountPhotoOnce();
      return;
    }

    if (authChanged) {
      _authAccount = _authAccount.copyWith(
        id: user.uid,
        cloudUid: user.uid,
        provider: provider,
        email: email,
        displayName: nextDisplayName,
        isVerified: verified,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
    }
    if (profileChanged) {
      _userProfile = _userProfile.copyWith(email: email);
    }
    if (!_authAccount.onboardingCompleted && !isAnyCloudBound) {
      _syncActiveSpaceInstance();
      _invalidateComputedCaches();
      notifyListeners();
    } else {
      _changedWithoutSync();
    }
    _maybeImportAccountPhotoOnce();
  }

  void unbindCloudIdentity() {
    _authAccount = _authAccount.copyWith(clearFamilyCloud: true);
    if (!isAnyCloudBound) _cloudSessionExpired = false;
    _changedWithoutSync();
  }

  void unbindCloudClanIdentity() {
    _authAccount = _authAccount.copyWith(clearClanCloud: true);
    if (!isAnyCloudBound) _cloudSessionExpired = false;
    _changedWithoutSync();
  }

  /// Quyền trong app đổi sang quyền lưu trên server.
  static String cloudLevelOf(SpaceAccessLevel level) =>
      level == SpaceAccessLevel.admin ? 'admin' : 'member';

  /// Quyền lưu trên server đổi sang quyền trong app. App chưa có mức riêng
  /// cho 'senior' nên coi như thành viên.
  static SpaceAccessLevel accessLevelOfCloud(String? level) =>
      level == 'admin' ? SpaceAccessLevel.admin : SpaceAccessLevel.member;

  /// Quyền của Dòng họ đổi sang chuỗi lưu trên server.
  static String cloudClanLevelOf(SpaceAccessLevel level) => switch (level) {
        SpaceAccessLevel.admin => 'admin',
        SpaceAccessLevel.manager => 'manager',
        SpaceAccessLevel.viewer => 'viewer',
        SpaceAccessLevel.member => 'member',
      };

  /// Quyền Dòng họ trên server đổi sang quyền trong app.
  static SpaceAccessLevel clanAccessLevelOfCloud(String? level) =>
      switch (level) {
        'admin' => SpaceAccessLevel.admin,
        'manager' => SpaceAccessLevel.manager,
        'viewer' => SpaceAccessLevel.viewer,
        _ => SpaceAccessLevel.member,
      };

  /// Quyền trong Gia đình khi đã gắn tài khoản trên server.
  SpaceAccessLevel get cloudAccessLevel =>
      accessLevelOfCloud(_authAccount.cloudLevel);

  /// Vai trò dòng họ hiện tại (đọc từ tài khoản server khi đã gắn họ).
  ClanRole get clanRole {
    if (isClanCloudBound) {
      return ClanRole(
        uid: _authAccount.cloudUid ?? '',
        level: cloudClanLevelOf(
          clanAccessLevelOfCloud(_authAccount.cloudClanLevel),
        ),
        duties: _authAccount.cloudClanDuties.toSet(),
        branchKey: _authAccount.cloudClanBranchKey,
        personId: myClanPersonId,
      );
    }
    return ClanRole(
      uid: _authAccount.cloudUid ?? '',
      level: currentAccessLevel(AppSpace.clan).name,
      duties: {
        for (final d in ClanDuty.values)
          if (hasClanDuty(d)) d.name,
      },
      branchKey: branchKeyOf(myClanBranch),
      personId: myClanPersonId,
    );
  }

  /// Mức hiển thị trong danh sách thành viên của một mức trên server.
  /// 'senior' (người cần chăm sóc) hiện như "Chỉ xem".
  static SpaceAccessLevel displayLevelOfCloud(String level) => switch (level) {
        'admin' => SpaceAccessLevel.admin,
        'senior' => SpaceAccessLevel.viewer,
        _ => SpaceAccessLevel.member,
      };

  /// Cập nhật tên của chính chủ tài khoản từ `members/{uid}.name` trên
  /// server (hoặc tên đã sửa trên máy không ghi trực tiếp được lúc mất mạng)
  /// vào hồ sơ, tài khoản, PersonRecord, danh sách thành viên và cây gia phả
  /// mà không phát [localChanges].
  void applyRemoteMemberSelfName(
    String name, {
    AppSpace space = AppSpace.family,
  }) {
    final n = name.trim();
    if (n.isEmpty) return;
    final famPid = myPersonId;
    final clanPid = myClanPersonId;
    final pids = <String>{
      if (famPid.isNotEmpty) famPid,
      if (space == AppSpace.clan && clanPid.isNotEmpty) clanPid,
      if (space == AppSpace.family && isClanCloudBound && clanPid.isNotEmpty)
        clanPid,
    };
    var hasMismatch = _userProfile.fullName.trim() != n ||
        _authAccount.displayName.trim() != n;
    if (!hasMismatch) {
      for (final pid in pids) {
        final personBefore = _persons[pid];
        if (personBefore == null || personBefore.fullName.trim() != n) {
          hasMismatch = true;
          break;
        }
        final hasSpaceMismatch = _spaceInstances.any((inst) =>
                inst.settings.members.any(
                    (m) => m.effectivePersonId == pid && m.name.trim() != n)) ||
            _spaceSettings.values.any((s) => s.members
                .any((m) => m.effectivePersonId == pid && m.name.trim() != n));
        if (hasSpaceMismatch) {
          hasMismatch = true;
          break;
        }
        final treeMember = genealogy.findMember(pid);
        if (treeMember != null && treeMember.name.trim() != n) {
          hasMismatch = true;
          break;
        }
      }
    }
    if (!hasMismatch) return;
    if (_userProfile.fullName.trim() != n) {
      _userProfile = _userProfile.copyWith(fullName: n);
    }
    if (_authAccount.displayName.trim() != n) {
      _authAccount = _authAccount.copyWith(displayName: n);
    }
    for (final pid in pids) {
      syncPersonFields(personId: pid, fullName: n);
    }
    _changedWithoutSync();
  }

  static bool _isFamilyStorageRef(String? ref) =>
      isStorageRef(ref) && extractStoragePath(ref!).startsWith('families/');

  static bool _isClanStorageRef(String? ref) =>
      isStorageRef(ref) && extractStoragePath(ref!).startsWith('clans/');

  /// Cập nhật `avatarPath` cho chính chủ tài khoản từ `members/{uid}.avatarPath`
  /// trên server mà không phát [localChanges].
  void applyRemoteMemberSelfAvatar(
    String? avatarPath, {
    AppSpace space = AppSpace.family,
  }) {
    final normalized = avatarPath != null && avatarPath.trim().isNotEmpty
        ? avatarPath.trim()
        : null;
    if (space == AppSpace.family) {
      if (_isClanStorageRef(normalized)) return;
      final famPid = myPersonId;
      var changed = _userProfile.avatarPath != normalized;
      if (changed) {
        _userProfile = _userProfile.copyWith(
          avatarPath: normalized,
          clearAvatar: normalized == null,
        );
      }
      if (famPid.isNotEmpty) {
        final curPerson = _persons[famPid];
        final curFamMember = spaceSettings(AppSpace.family)
            .members
            .where((m) => m.effectivePersonId == famPid)
            .firstOrNull;
        if (curPerson?.avatarPath != normalized ||
            (curFamMember != null && curFamMember.avatarPath != normalized)) {
          syncPersonFields(
            personId: famPid,
            avatarPath: normalized,
            clearAvatar: normalized == null,
            syncGenealogy: !isClanCloudBound,
          );
          changed = true;
        }
      }
      if (changed) _changedWithoutSync();
      return;
    }

    // AppSpace.clan
    if (_isFamilyStorageRef(normalized)) return;
    final clanPid = myClanPersonId;
    var changed = false;
    if (!isCloudBound && _userProfile.avatarPath != normalized) {
      _userProfile = _userProfile.copyWith(
        avatarPath: normalized,
        clearAvatar: normalized == null,
      );
      changed = true;
    }
    if (clanPid.isNotEmpty) {
      if (_setClanAvatarLocal(clanPid, normalized,
          updatePersonIfNoFamily: !isCloudBound)) {
        changed = true;
      }
    }
    if (changed) _changedWithoutSync();
  }

  bool _setClanAvatarLocal(
    String clanPersonId,
    String? clanAvatarRef, {
    bool updatePersonIfNoFamily = false,
  }) {
    if (_isFamilyStorageRef(clanAvatarRef)) return false;
    var changed = false;
    if (updatePersonIfNoFamily) {
      final p = _persons[clanPersonId];
      if (p != null && p.avatarPath != clanAvatarRef) {
        _persons[clanPersonId] = p.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
        changed = true;
      }
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (inst.type != AppSpace.clan) continue;
      var instChanged = false;
      final updatedMembers = inst.settings.members.map((m) {
        if (m.effectivePersonId != clanPersonId ||
            m.avatarPath == clanAvatarRef) {
          return m;
        }
        instChanged = true;
        return m.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
      }).toList();
      if (instChanged) {
        final nextSettings = inst.settings.copyWith(members: updatedMembers);
        _spaceInstances[i] = inst.copyWith(settings: nextSettings);
        if (_activeSpaceInstanceIds[AppSpace.clan] == inst.id) {
          _spaceSettings[AppSpace.clan] = nextSettings;
        }
        changed = true;
      }
    }
    final clanCfg = _spaceSettings[AppSpace.clan];
    if (clanCfg != null) {
      var cfgChanged = false;
      final updatedMembers = clanCfg.members.map((m) {
        if (m.effectivePersonId != clanPersonId ||
            m.avatarPath == clanAvatarRef) {
          return m;
        }
        cfgChanged = true;
        return m.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
      }).toList();
      if (cfgChanged) {
        _spaceSettings[AppSpace.clan] =
            clanCfg.copyWith(members: updatedMembers);
        changed = true;
      }
    }
    final gm = genealogy.findMember(clanPersonId);
    if (gm != null && gm.portraitPath != clanAvatarRef) {
      _suppressGenealogyListener = true;
      try {
        genealogy.updateMember(gm.copyWith(
          portraitPath: clanAvatarRef,
          clearPortrait: clanAvatarRef == null,
        ));
      } finally {
        _suppressGenealogyListener = false;
      }
      changed = true;
    }
    return changed;
  }

  /// Đưa người trong nhà trên server (`families/{fid}/members`) vào danh
  /// sách thành viên Gia đình. Người chưa có (so theo người) được thêm với
  /// mã `cm_<uid>`; mức của phần tử `cm_*` theo server; phần tử `cm_*` không
  /// còn trên server bị bỏ. Thành viên người dùng tự thêm giữ nguyên.
  ///
  /// Máy quản trị lưu và gửi lên; máy khác chỉ hiện trên máy.
  void applyCloudMembers(List<CloudMemberInfo> members) {
    final current = spaceSettings(AppSpace.family);
    final onServer = {for (final m in members) 'cm_${m.uid}'};
    var changed = false;
    final next = <SpaceMember>[];
    for (final m in current.members) {
      if (m.id.startsWith('cm_') && !onServer.contains(m.id)) {
        changed = true;
        continue;
      }
      next.add(m);
    }
    final seniorPersonRenames = <({String personId, String name})>[];
    final avatarUpdates = <({String personId, String? avatarPath})>[];
    for (final cm in members) {
      if (cm.personId.isEmpty) continue;
      final level = displayLevelOfCloud(cm.level);
      final role = level.shortLabelFor(AppSpace.family);
      final safeAvatar =
          _isClanStorageRef(cm.avatarPath) ? null : cm.avatarPath;
      final i = next.indexWhere((m) => m.effectivePersonId == cm.personId);
      if (i == -1) {
        next.add(SpaceMember(
          id: 'cm_${cm.uid}',
          personId: cm.personId,
          name: cm.name,
          relation: '',
          role: role,
          accessLevel: level,
          avatarPath: cm.hasAvatarPath ? safeAvatar : null,
        ));
        changed = true;
      } else {
        var m = next[i];
        var itemChanged = false;
        if (m.id.startsWith('cm_') && m.accessLevel != level) {
          m = m.copyWith(accessLevel: level, role: role);
          itemChanged = true;
        }
        if (cm.name.isNotEmpty && m.name != cm.name) {
          m = m.copyWith(name: cm.name);
          itemChanged = true;
        }
        if (cm.hasAvatarPath && m.avatarPath != safeAvatar) {
          m = m.copyWith(
              avatarPath: safeAvatar, clearAvatar: safeAvatar == null);
          itemChanged = true;
        }
        if (itemChanged) {
          next[i] = m;
          changed = true;
        }
      }
      if (_authAccount.cloudLevel == 'admin' &&
          cm.level == 'senior' &&
          cm.name.isNotEmpty &&
          _persons[cm.personId]?.fullName != cm.name) {
        seniorPersonRenames.add((personId: cm.personId, name: cm.name));
      }
      if (cm.hasAvatarPath &&
          !_isClanStorageRef(cm.avatarPath) &&
          _persons[cm.personId]?.avatarPath != safeAvatar) {
        avatarUpdates.add((personId: cm.personId, avatarPath: safeAvatar));
      }
    }
    if (!changed && seniorPersonRenames.isEmpty && avatarUpdates.isEmpty)
      return;
    if (changed) {
      _spaceSettings[AppSpace.family] = current.copyWith(members: next);
    }
    for (final r in seniorPersonRenames) {
      syncPersonFields(personId: r.personId, fullName: r.name);
    }
    for (final a in avatarUpdates) {
      syncPersonFields(
        personId: a.personId,
        avatarPath: a.avatarPath,
        clearAvatar: a.avatarPath == null,
        syncGenealogy: false,
      );
    }
    if (_authAccount.cloudLevel == 'admin') {
      _commit();
    } else {
      _changedWithoutSync();
    }
  }

  static bool _sameStringList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _canCloudMemberDirectWriteTreeName(
    CloudMemberInfo cm,
    String personBranchKey,
  ) {
    if (cm.level == 'admin') return true;
    if (cm.level == 'viewer' || cm.level == 'senior') return false;
    if (cm.duties.contains(ClanDuty.secretary.name)) return true;
    if (cm.level == 'manager') {
      final memberBranch = branchKeyOf(cm.branchKey);
      return memberBranch.isNotEmpty &&
          personBranchKey.isNotEmpty &&
          memberBranch == personBranchKey;
    }
    return false;
  }

  /// Đưa người trong họ trên server (`clans/{cid}/members`) vào danh sách
  /// thành viên Dòng họ (`cm_<uid>`), đồng bộ cấp, nhiệm vụ, chi, mã người
  /// (`personId`) và tên thành viên không tự sửa trực tiếp lên cây được.
  void applyCloudClanMembers(List<CloudMemberInfo> members) {
    if (!isClanCloudBound && members.isEmpty) return;

    var authChanged = false;
    String? oldClanPid;
    String? newClanPid;
    final myUid = _authAccount.cloudUid;
    if (isClanCloudBound && myUid != null && myUid.isNotEmpty) {
      final selfCm = members.where((m) => m.uid == myUid).firstOrNull;
      if (selfCm != null) {
        final nextLevel =
            cloudClanLevelOf(clanAccessLevelOfCloud(selfCm.level));
        final nextDuties = List<String>.unmodifiable(selfCm.duties);
        final nextBranchKey = branchKeyOf(selfCm.branchKey);
        final nextPid = selfCm.personId.isNotEmpty ? selfCm.personId : null;
        final pidChanged = nextPid != null &&
            nextPid != (_authAccount.cloudClanPersonId ?? '');
        if (_authAccount.cloudClanLevel != nextLevel ||
            !_sameStringList(_authAccount.cloudClanDuties, nextDuties) ||
            _authAccount.cloudClanBranchKey != nextBranchKey ||
            pidChanged) {
          oldClanPid = _authAccount.cloudClanPersonId;
          newClanPid = nextPid;
          _authAccount = _authAccount.copyWith(
            cloudClanLevel: nextLevel,
            cloudClanDuties: nextDuties,
            cloudClanBranchKey: nextBranchKey,
            cloudClanPersonId: nextPid,
          );
          authChanged = true;
        }
      }
    }
    if (newClanPid != null &&
        newClanPid.isNotEmpty &&
        genealogy.findMember(newClanPid) != null &&
        (genealogy.egoMemberId.isEmpty ||
            genealogy.egoMemberId == oldClanPid)) {
      _suppressGenealogyListener = true;
      try {
        genealogy.setEgoMember(newClanPid);
      } finally {
        _suppressGenealogyListener = false;
      }
      if (_userProfile.linkedGenealogyMemberId.isEmpty ||
          _userProfile.linkedGenealogyMemberId == oldClanPid) {
        _userProfile =
            _userProfile.copyWith(linkedGenealogyMemberId: newClanPid);
      }
      // Quản trị gắn mình sang người thật trên cây: hồ sơ tự tạo lúc vào họ
      // (đứng lẻ) không còn dùng, bỏ khỏi cây trên máy.
      if (oldClanPid != null &&
          oldClanPid.isNotEmpty &&
          oldClanPid != newClanPid) {
        removeLocalSoloGenealogyMember(oldClanPid);
      }
    }

    final current = spaceSettings(AppSpace.clan);
    final onServer = {for (final m in members) 'cm_${m.uid}'};
    var changed = false;
    final next = <SpaceMember>[];
    for (final m in current.members) {
      if (m.id.startsWith('cm_') && !onServer.contains(m.id)) {
        changed = true;
        continue;
      }
      next.add(m);
    }

    final treeRenames = <({String personId, String name})>[];
    for (final cm in members) {
      if (cm.personId.isEmpty) continue;
      final level = clanAccessLevelOfCloud(cm.level);
      final role = level.labelFor(AppSpace.clan);
      final duties = List<String>.unmodifiable(cm.duties);
      final cmId = 'cm_${cm.uid}';
      var idx = next.indexWhere((m) => m.id == cmId);
      if (idx == -1) {
        idx = next.indexWhere(
          (m) => !m.id.startsWith('cm_') && m.effectivePersonId == cm.personId,
        );
      }
      final safeAvatar =
          _isFamilyStorageRef(cm.avatarPath) ? null : cm.avatarPath;
      if (idx == -1) {
        next.add(SpaceMember(
          id: cmId,
          personId: cm.personId,
          name: cm.name,
          relation: '',
          role: role,
          accessLevel: level,
          duties: duties,
          branchKey: cm.branchKey,
          avatarPath: cm.hasAvatarPath ? safeAvatar : null,
        ));
        changed = true;
      } else {
        var m = next[idx];
        var itemChanged = false;
        if (m.id.startsWith('cm_')) {
          if (m.personId != cm.personId) {
            m = m.copyWith(personId: cm.personId);
            itemChanged = true;
          }
          if (m.accessLevel != level || m.role != role) {
            m = m.copyWith(accessLevel: level, role: role);
            itemChanged = true;
          }
          if (!_sameStringList(m.duties, duties)) {
            m = m.copyWith(duties: duties);
            itemChanged = true;
          }
          if (m.branchKey != cm.branchKey) {
            m = m.copyWith(branchKey: cm.branchKey);
            itemChanged = true;
          }
        }
        if (cm.name.isNotEmpty && m.name != cm.name) {
          m = m.copyWith(name: cm.name);
          itemChanged = true;
        }
        if (cm.hasAvatarPath && m.avatarPath != safeAvatar) {
          m = m.copyWith(
              avatarPath: safeAvatar, clearAvatar: safeAvatar == null);
          itemChanged = true;
        }
        if (itemChanged) {
          next[idx] = m;
          changed = true;
        }
      }

      if (isClanCloudBound &&
          cm.name.isNotEmpty &&
          canEditTreePerson(cm.personId)) {
        final personBranch = branchKeyOf(clanBranchOf(cm.personId));
        if (!_canCloudMemberDirectWriteTreeName(cm, personBranch)) {
          final gm = genealogy.findMember(cm.personId);
          final curPersonName = _persons[cm.personId]?.fullName;
          if (curPersonName != cm.name || (gm != null && gm.name != cm.name)) {
            treeRenames.add((personId: cm.personId, name: cm.name));
          }
        }
      }
      if (isClanCloudBound && cm.hasAvatarPath && cm.level != 'viewer') {
        final gm = genealogy.findMember(cm.personId);
        if (gm != null && gm.portraitPath != safeAvatar) {
          _setClanAvatarLocal(
            cm.personId,
            safeAvatar,
            updatePersonIfNoFamily: !isCloudBound,
          );
          changed = true;
        }
      }
    }

    if (!authChanged && !changed && treeRenames.isEmpty) return;
    if (changed) {
      _spaceSettings[AppSpace.clan] = current.copyWith(members: next);
    }
    for (final r in treeRenames) {
      syncPersonFields(personId: r.personId, fullName: r.name);
    }
    if (isClanCloudBound && (_isClanAdmin || treeRenames.isNotEmpty)) {
      _commit();
    } else {
      _changedWithoutSync();
    }
  }

  /// Máy có ít nhất một bản ghi thuộc Gia đình (danh sách hoặc bảng theo
  /// mã), tức là có thứ sẽ mất khi [clearFamilyData]. Cài đặt Gia đình và
  /// bữa ăn (luôn có) không tính; ngân sách theo mục của Gia đình có
  /// thì tính. Hồ sơ người (`persons`) là sổ
  /// người chung của mọi không gian, không tính và không bị xoá.
  bool get hasFamilyRecords {
    final json = toJson();
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue;
      final v = json[r.jsonKey];
      if (r.spaceSubKey && r.jsonKey == 'categoryBudgets') {
        // Ngân sách theo mục của Gia đình cũng mất khi dọn.
        final fam = v is Map ? v[AppSpace.family.name] : null;
        if (fam is Map && fam.isNotEmpty) return true;
        continue;
      }
      final Iterable<Object?> items = switch (r.shape) {
        RouteShape.list => v is List ? v : const [],
        RouteShape.mapOfDocs => v is Map ? v.values : const [],
        RouteShape.singleDoc => const [],
      };
      for (final item in items) {
        if (item is! Map) {
          if (r.shape == RouteShape.mapOfDocs) return true;
          continue;
        }
        if (scopeOfItem(r, Map<String, dynamic>.from(item)) ==
            SyncScope.family) {
          return true;
        }
      }
    }
    return false;
  }

  /// Xoá mọi bản ghi thuộc Gia đình trên máy (Cá nhân, Dòng họ, Két và dữ
  /// liệu chỉ ở máy giữ nguyên). Cài đặt Gia đình về mặc định của một nhà
  /// trống. Không phát [localChanges], nên bộ đồng bộ không gửi lệnh xoá.
  void clearFamilyData({bool clearMediaCache = true}) {
    final prevFamilyId = _authAccount.cloudFamilyId;
    final json = toJson();
    final partial = <String, dynamic>{};
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue; // sổ người chung, giữ nguyên
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          partial[r.jsonKey] = [
            for (final item in v)
              if (item is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                      SyncScope.family)
                item,
          ];
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          partial[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) !=
                      SyncScope.family)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          break; // làm riêng bên dưới
      }
    }
    // Giá trị của một nhà mới trống (như completeOnboardingCreateNew).
    partial['mealSlots'] = ['toi'];
    final me = myPersonId;
    final family = SpaceSettings.createDefaults()[AppSpace.family]!.copyWith(
      name: appL10n.commonFamily,
      members: [
        for (final m in spaceSettings(AppSpace.family).members)
          if (m.effectivePersonId == me)
            (_isFamilyStorageRef(m.avatarPath)
                ? m.copyWith(clearAvatar: true)
                : m),
      ],
    );
    partial['spaceSettings'] = {
      ...json['spaceSettings'] as Map<String, dynamic>,
      AppSpace.family.name: family.toJson(),
    };
    // Ngân sách theo mục của Gia đình về trống; của Cá nhân giữ nguyên.
    partial['categoryBudgets'] = {
      for (final e in (json['categoryBudgets'] as Map).entries)
        if (e.key != AppSpace.family.name) e.key: e.value,
    };
    partial['directMessages'] = const <dynamic>[];
    final dosesBefore = [for (final d in _medicineDoses) d.alarmId];
    final tasksBefore = [for (final t in _tasks) t.id];
    final eventsBefore = [for (final e in _customEvents) e.id];
    _applyJson(partial, partial: true);
    if (_isFamilyStorageRef(_userProfile.avatarPath)) {
      _userProfile = _userProfile.copyWith(clearAvatar: true);
    }
    for (final entry in _persons.entries.toList()) {
      if (_isFamilyStorageRef(entry.value.avatarPath)) {
        _persons[entry.key] = entry.value.copyWith(clearAvatar: true);
      }
    }
    // Tắt nhắc giờ của các bản ghi vừa xoá.
    final dosesLeft = {for (final d in _medicineDoses) d.alarmId};
    final tasksLeft = {for (final t in _tasks) t.id};
    final eventsLeft = {for (final e in _customEvents) e.id};
    final alarms = [
      for (final id in dosesBefore)
        if (!dosesLeft.contains(id)) id,
      for (final id in tasksBefore)
        if (!tasksLeft.contains(id)) _taskAlarmId(id),
      for (final id in eventsBefore)
        if (!eventsLeft.contains(id)) _eventAlarmId(id),
    ];
    for (final id in alarms) {
      unawaited(alarmService.cancelReminder(id).catchError((Object _) {}));
    }
    if (clearMediaCache && prevFamilyId != null && prevFamilyId.isNotEmpty) {
      final clearCb = onClearSpaceMediaCache;
      if (clearCb != null) {
        clearCb('family', prevFamilyId);
      } else {
        final m = mediaService;
        if (m != null) {
          unawaited(m.clearLocalCacheForSpace('family', prevFamilyId));
        }
      }
    }
    _changedWithoutSync();
  }

  /// Xoá mọi bản ghi thuộc Dòng họ trên máy (Gia đình, Cá nhân, Két và dữ
  /// liệu không thuộc phía họ giữ nguyên). Đặt lại Dòng họ về trạng thái chưa
  /// bật (`hasClan == false`). Không phát [localChanges].
  void clearClanData({bool clearMediaCache = true}) {
    final prevClanId = _authAccount.cloudClanId;
    final json = toJson();
    final clanSide = spaceSettings(AppSpace.clan).clanSide;
    final partial = <String, dynamic>{};
    for (final r in SyncRoutes.forScope(SyncScope.clan)) {
      if (r.spaceSubKey) continue;
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          if (r.defaultScope == SyncScope.clan) {
            partial[r.jsonKey] = const <dynamic>[];
          } else {
            partial[r.jsonKey] = [
              for (final item in v)
                if (item is Map &&
                    scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                        SyncScope.clan)
                  item,
            ];
          }
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          partial[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) !=
                      SyncScope.clan)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          if (r.jsonKey == 'fundAccount') {
            partial['fundAccount'] = const FundAccount().toJson();
          }
      }
    }
    final clanDefaults =
        SpaceSettings.createDefaults()[AppSpace.clan]!.copyWith(
      name: '',
      clanHeadName: '',
      clanBranch: '',
      members: const [],
    );
    partial['spaceSettings'] = {
      ...json['spaceSettings'] as Map<String, dynamic>,
      AppSpace.clan.name: clanDefaults.toJson(),
    };
    partial['categoryBudgets'] = {
      for (final e in (json['categoryBudgets'] as Map).entries)
        if (e.key != AppSpace.clan.name) e.key: e.value,
    };

    final familyKeepIds = <String>{
      if (myPersonId.isNotEmpty) myPersonId,
      for (final m in spaceSettings(AppSpace.family).members)
        m.effectivePersonId,
      for (final inst in _spaceInstances)
        if (inst.type == AppSpace.family)
          for (final m in inst.settings.members) m.effectivePersonId,
    };
    final toRemoveFromTree = <String>{
      for (final m in genealogy.members)
        if (isClanSide(m.side, clanSide) && !familyKeepIds.contains(m.id)) m.id,
    };

    final tasksBefore = [for (final t in _tasks) t.id];
    final eventsBefore = [for (final e in _customEvents) e.id];
    _applyJson(partial, partial: true);

    if (toRemoveFromTree.isNotEmpty) {
      _suppressGenealogyListener = true;
      try {
        genealogy.mergeRemote(
          removedPersons: toRemoveFromTree,
          clanSide: clanSide,
        );
        final curEgo = genealogy.egoMemberId;
        final fallbackEgo =
            (myPersonId.isNotEmpty && genealogy.findMember(myPersonId) != null)
                ? myPersonId
                : '';
        if (curEgo.isNotEmpty && genealogy.findMember(curEgo) == null) {
          final gJson = genealogy.toJson();
          final history = (gJson['history'] as List<dynamic>?)
                  ?.where((h) =>
                      h is Map &&
                      !toRemoveFromTree.contains(h['personId']?.toString()))
                  .toList() ??
              const [];
          genealogy.loadFromJson({
            ...gJson,
            'egoMemberId': fallbackEgo,
            'history': history,
          });
        } else {
          final gJson = genealogy.toJson();
          final rawHistory = gJson['history'] as List<dynamic>?;
          if (rawHistory != null &&
              rawHistory.any((h) =>
                  h is Map &&
                  toRemoveFromTree.contains(h['personId']?.toString()))) {
            genealogy.loadFromJson({
              ...gJson,
              'history': rawHistory
                  .where((h) =>
                      h is Map &&
                      !toRemoveFromTree.contains(h['personId']?.toString()))
                  .toList(),
            });
          }
        }
        if (_userProfile.linkedGenealogyMemberId.isNotEmpty &&
            toRemoveFromTree.contains(_userProfile.linkedGenealogyMemberId)) {
          _userProfile = _userProfile.copyWith(
            linkedGenealogyMemberId: fallbackEgo,
          );
        }
      } finally {
        _suppressGenealogyListener = false;
      }
    }

    _spaceInstances.removeWhere((s) => s.type == AppSpace.clan);
    _activeSpaceInstanceIds[AppSpace.clan] = 'clan_default';
    _spaceSettings[AppSpace.clan] = clanDefaults;
    _clanEnabled = false;
    if (_activeSpace == AppSpace.clan) {
      _activeSpace = AppSpace.family;
    }

    final tasksLeft = {for (final t in _tasks) t.id};
    final eventsLeft = {for (final e in _customEvents) e.id};
    final alarms = [
      for (final id in tasksBefore)
        if (!tasksLeft.contains(id)) _taskAlarmId(id),
      for (final id in eventsBefore)
        if (!eventsLeft.contains(id)) _eventAlarmId(id),
    ];
    for (final id in alarms) {
      unawaited(alarmService.cancelReminder(id).catchError((Object _) {}));
    }
    if (_isClanStorageRef(_userProfile.avatarPath)) {
      _userProfile = _userProfile.copyWith(clearAvatar: true);
    }
    for (final entry in _persons.entries.toList()) {
      if (_isClanStorageRef(entry.value.avatarPath)) {
        _persons[entry.key] = entry.value.copyWith(clearAvatar: true);
      }
    }
    final remainingClanRefs = genealogy.members
        .where((m) =>
            _isClanStorageRef(m.portraitPath) ||
            _isClanStorageRef(m.burialPhotoPath))
        .toList();
    if (remainingClanRefs.isNotEmpty) {
      _suppressGenealogyListener = true;
      try {
        for (final m in remainingClanRefs) {
          genealogy.updateMember(m.copyWith(
            clearPortrait: _isClanStorageRef(m.portraitPath),
            clearBurialPhoto: _isClanStorageRef(m.burialPhotoPath),
          ));
        }
      } finally {
        _suppressGenealogyListener = false;
      }
    }
    if (clearMediaCache && prevClanId != null && prevClanId.isNotEmpty) {
      final clearCb = onClearSpaceMediaCache;
      if (clearCb != null) {
        clearCb('clan', prevClanId);
      } else {
        final m = mediaService;
        if (m != null) {
          unawaited(m.clearLocalCacheForSpace('clan', prevClanId));
        }
      }
    }
    _changedWithoutSync();
  }

  /// Như [_commit] nhưng không phát [localChanges].
  void _changedWithoutSync() {
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
  }

  /// Thông báo cập nhật giao diện & lưu máy sau khi di trú âm thầm (không phát [localChanges]).
  void notifyAfterSilentMigration() => _changedWithoutSync();

  /// Chuyển đổi tên tỉnh/thành cũ (trước 7/2025) sang danh mục 34 tỉnh mới
  /// cho dữ liệu cá nhân, thành viên không gian và cache thời tiết;
  /// tuyệt đối không đụng vào gia phả (`genealogy.members`) hay `clanHometown`.
  bool migrateLegacyProvinces({bool notify = false}) {
    var changed = false;

    if (_userProfile.province.isNotEmpty) {
      final next = VietnamLocationCatalog.migrateProvinceName(
        _userProfile.province,
      );
      if (next != _userProfile.province) {
        _userProfile = _userProfile.copyWith(province: next);
        changed = true;
      }
    }

    for (final id in _persons.keys.toList()) {
      final p = _persons[id]!;
      if (p.province.isEmpty) continue;
      final next = VietnamLocationCatalog.migrateProvinceName(p.province);
      if (next != p.province) {
        _persons[id] = p.copyWith(province: next);
        changed = true;
      }
    }

    var spaceChanged = false;
    for (final sp in AppSpace.values) {
      final cur = _spaceSettings[sp];
      if (cur == null) continue;
      var membersChanged = false;
      final nextMembers = cur.members.map((m) {
        if (m.province.isEmpty) return m;
        final next = VietnamLocationCatalog.migrateProvinceName(m.province);
        if (next != m.province) {
          membersChanged = true;
          return m.copyWith(province: next);
        }
        return m;
      }).toList();
      if (membersChanged) {
        _spaceSettings[sp] = cur.copyWith(members: nextMembers);
        spaceChanged = true;
        changed = true;
      }
    }

    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      var membersChanged = false;
      final nextMembers = inst.settings.members.map((m) {
        if (m.province.isEmpty) return m;
        final next = VietnamLocationCatalog.migrateProvinceName(m.province);
        if (next != m.province) {
          membersChanged = true;
          return m.copyWith(province: next);
        }
        return m;
      }).toList();
      if (membersChanged) {
        _spaceInstances[i] = inst.copyWith(
          settings: inst.settings.copyWith(members: nextMembers),
        );
        spaceChanged = true;
        changed = true;
      }
    }
    if (spaceChanged) {
      _syncActiveSpaceInstance();
    }

    if (_hereProvince != null && _hereProvince!.isNotEmpty) {
      final nextHere =
          VietnamLocationCatalog.migrateProvinceName(_hereProvince!);
      if (nextHere != _hereProvince) {
        _hereProvince = nextHere;
        changed = true;
      }
    }

    if (_provinceWeather.isNotEmpty) {
      for (final entry in _provinceWeather.entries.toList()) {
        final nextKey = VietnamLocationCatalog.migrateProvinceName(entry.key);
        if (nextKey != entry.key) {
          _provinceWeather.remove(entry.key);
          if (nextKey.isNotEmpty && !_provinceWeather.containsKey(nextKey)) {
            _provinceWeather[nextKey] = entry.value;
          }
          changed = true;
        }
      }
    }

    if (notify && changed) {
      _commit();
    }
    return changed;
  }

  // ==================== CROSS-TAB DEEP-LINK INTENTS ====================
  CalendarNavIntent? _pendingCalendarIntent;
  int _navIntentNonce = 0;

  CalendarNavIntent? get pendingCalendarIntent => _pendingCalendarIntent;

  void openCalendarWithIntent({
    DateTime? focusDate,
    bool scrollToWeekSummary = false,
    AppSpace? spaceFilter,
  }) {
    _pendingCalendarIntent = CalendarNavIntent(
      focusDate: focusDate,
      scrollToWeekSummary: scrollToWeekSummary,
      spaceFilter: spaceFilter,
      nonce: ++_navIntentNonce,
    );
    _currentTabIndex = 1;
    notifyListeners();
  }

  CalendarNavIntent? consumeCalendarNavIntent() {
    final intent = _pendingCalendarIntent;
    _pendingCalendarIntent = null;
    return intent;
  }

  String? _pendingNotebookModule;

  /// Module id ('health', 'finance', 'tasks'…) the Sổ tay tab should open.
  String? get pendingNotebookModule => _pendingNotebookModule;

  /// Switches to the Sổ tay tab and asks it to open [moduleId] (e.g. from a
  /// notification). [space] switches the active space first so the module
  /// shows the item the notification is about.
  void openNotebookModule(String moduleId, {AppSpace? space}) {
    if (space != null && space != _activeSpace) setSpace(space);
    _pendingNotebookModule = moduleId;
    _currentTabIndex = 2;
    notifyListeners();
  }

  String? consumeNotebookModule() {
    final id = _pendingNotebookModule;
    _pendingNotebookModule = null;
    return id;
  }

  // ==================== UNIFIED IDENTITY, PERSON REGISTRY & MULTI-SPACE (1-N) ====================
  AuthAccount _authAccount = const AuthAccount();
  final Map<String, PersonRecord> _persons = {};
  final List<SpaceInstance> _spaceInstances = [];
  final Map<AppSpace, String> _activeSpaceInstanceIds = {
    AppSpace.personal: 'personal_default',
    AppSpace.family: 'family_default',
    AppSpace.clan: 'clan_default',
  };
  final List<SpaceInvite> _spaceInvites = [];
  final List<ProfileClaimRequest> _claimRequests = [];

  AuthAccount get authAccount => _authAccount;
  bool get needsOnboarding => !_authAccount.onboardingCompleted;
  bool get isExploreMode => _authAccount.isExploreMode;
  List<PersonRecord> get allPersons => List.unmodifiable(_persons.values);
  List<SpaceInvite> get spaceInvites => List.unmodifiable(_spaceInvites);
  List<ProfileClaimRequest> get claimRequests =>
      List.unmodifiable(_claimRequests);
  List<ProfileClaimRequest> get pendingClaimRequests => _claimRequests
      .where((c) => c.status == ClaimRequestStatus.pending)
      .toList();

  PersonRecord? personForId(String? id) =>
      (id == null || id.isEmpty) ? null : _persons[id];

  void _initDefaultSpaceInstances() {
    if (_spaceInstances.isNotEmpty) return;
    _spaceInstances.addAll([
      SpaceInstance(
        id: 'personal_default',
        type: AppSpace.personal,
        settings: _spaceSettings[AppSpace.personal]!,
      ),
      SpaceInstance(
        id: 'family_default',
        type: AppSpace.family,
        settings: _spaceSettings[AppSpace.family]!,
      ),
      // A clan is opt-in (DEC-001): only when the user joined or made one.
      if (_clanEnabled)
        SpaceInstance(
          id: 'clan_default',
          type: AppSpace.clan,
          settings: _spaceSettings[AppSpace.clan]!,
        ),
    ]);
  }

  /// Traditional clan title of a person ('Trưởng họ'…) or '' (DEC-002).
  String traditionalTitleOf(String personId) =>
      genealogy.findMember(personId)?.traditionalTitle ?? '';

  void setTraditionalTitle(String personId, String title) {
    if (!canAssignRoles(AppSpace.clan)) return;
    final m = genealogy.findMember(personId);
    if (m == null) return;
    // Only one Trưởng họ at a time.
    if (title == 'Trưởng họ') {
      for (final other in genealogy.members) {
        if (other.id != personId && other.traditionalTitle == 'Trưởng họ') {
          genealogy.updateMember(other.copyWith(traditionalTitle: ''));
        }
      }
    }
    genealogy.updateMember(m.copyWith(traditionalTitle: title));
  }

  /// The clan head by title; falls back to the name typed in clan settings.
  String get clanHeadDisplayName {
    for (final m in genealogy.members) {
      if (m.traditionalTitle == 'Trưởng họ') return m.name;
    }
    return spaceSettings(AppSpace.clan).clanHeadName;
  }

  /// False until the user joins or starts a clan (true in `.sample()`).
  bool _clanEnabled = false;

  /// Whether the user belongs to at least one clan (DEC-001).
  bool get hasClan => spacesOfType(AppSpace.clan).isNotEmpty;

  /// Starts a new clan; the creator is its digital admin, never
  /// automatically "Trưởng họ" (DEC-002).
  SpaceInstance createClan({
    required String name,
    String templePlace = '',
    String side = '',
  }) {
    _clanEnabled = true;
    final inst = createAdditionalSpace(
      type: AppSpace.clan,
      name: name,
      subtitle: templePlace,
    );
    if (side.isNotEmpty) {
      updateSpaceSettings(
          spaceSettings(AppSpace.clan).copyWith(clanSide: side));
    }
    return inst;
  }

  void _syncActiveSpaceInstance() {
    _initDefaultSpaceInstances();
    for (final sp in AppSpace.values) {
      final activeId = _activeSpaceInstanceIds[sp];
      final idx = _spaceInstances.indexWhere((s) => s.id == activeId);
      if (idx != -1) {
        _spaceInstances[idx] =
            _spaceInstances[idx].copyWith(settings: _spaceSettings[sp]!);
      }
    }
  }

  List<SpaceInstance> spacesOfType(AppSpace type) {
    _initDefaultSpaceInstances();
    return _spaceInstances.where((s) => s.type == type).toList();
  }

  String activeSpaceInstanceId([AppSpace? space]) =>
      _activeSpaceInstanceIds[space ?? _activeSpace] ??
      '${(space ?? _activeSpace).name}_default';

  SpaceInstance createAdditionalSpace({
    required AppSpace type,
    required String name,
    String subtitle = '',
    int? accentColorValue,
    String clanBranch = '',
  }) {
    _initDefaultSpaceInstances();
    if (type == AppSpace.clan) _clanEnabled = true;
    final defaults = SpaceSettings.createDefaults()[type]!;
    final selfPersonId = myPersonId;
    final selfMember = SpaceMember(
      id: _newUniqueId('mem_self', defaults.members.map((m) => m.id)),
      personId: selfPersonId,
      name: _userProfile.fullName,
      relation: 'Bản thân',
      note: type == AppSpace.clan ? clanBranch : 'Quản trị',
      role: type == AppSpace.clan ? 'Người khởi tạo' : 'Quản trị',
      accessLevel: SpaceAccessLevel.admin,
      phone: _userProfile.phone,
      birthDate: _userProfile.birthDate,
    );
    final newSettings = defaults.copyWith(
      name: name.trim(),
      subtitle:
          subtitle.trim().isNotEmpty ? subtitle.trim() : defaults.subtitle,
      accentColorValue: accentColorValue ?? type.defaultColor.toARGB32(),
      clanBranch: clanBranch.trim(),
      // The clan head is a traditional title, set later by the clan.
      clanHeadName: type == AppSpace.clan ? '' : defaults.clanHeadName,
      members: type == AppSpace.personal ? const [] : [selfMember],
    );
    final instance = SpaceInstance(
      id: '${type.name}_${hubNow().millisecondsSinceEpoch}',
      type: type,
      settings: newSettings,
    );
    _spaceInstances.add(instance);
    _activeSpaceInstanceIds[type] = instance.id;
    _spaceSettings[type] = instance.settings;
    _activeSpace = type;
    _rebuildPersonRegistry(preserveExisting: true);
    _commit();
    return instance;
  }

  void selectSpaceInstance(String instanceId) {
    _initDefaultSpaceInstances();
    final found = _spaceInstances.where((s) => s.id == instanceId).toList();
    if (found.isEmpty) return;
    final target = found.first;
    _syncActiveSpaceInstance();
    _activeSpaceInstanceIds[target.type] = target.id;
    _spaceSettings[target.type] = target.settings;
    _activeSpace = target.type;
    _commit();
  }

  /// Đồng bộ danh sách các nhà trên máy chủ (`familyIds`) vào bộ chọn Không gian.
  void syncCloudFamilyInstances(
    List<({String familyId, String familyName})> families, {
    required String activeFamilyId,
  }) {
    _initDefaultSpaceInstances();
    if (families.isEmpty) return;
    final activeSettings = _spaceSettings[AppSpace.family] ??
        SpaceSettings.createDefaults()[AppSpace.family]!;
    final defaults = SpaceSettings.createDefaults()[AppSpace.family]!;
    _spaceInstances.removeWhere((s) => s.type == AppSpace.family);
    for (final f in families) {
      final isActive = f.familyId == activeFamilyId;
      final settings = isActive
          ? (activeSettings.name.trim().isEmpty
              ? activeSettings.copyWith(name: f.familyName)
              : activeSettings)
          : defaults.copyWith(
              name: f.familyName.trim().isNotEmpty
                  ? f.familyName.trim()
                  : appL10n.commonFamily,
              members: const [],
            );
      _spaceInstances.add(SpaceInstance(
        id: f.familyId,
        type: AppSpace.family,
        settings: settings,
      ));
    }
    _activeSpaceInstanceIds[AppSpace.family] = activeFamilyId;
    _commit();
  }

  /// Khởi tạo cài đặt sạch cho một nhà mới tạo trên máy chủ (sau `clearFamilyData`).
  void prepareFreshFamilySpace({
    required String name,
    String subtitle = '',
    int? accentColorValue,
  }) {
    _initDefaultSpaceInstances();
    final defaults = SpaceSettings.createDefaults()[AppSpace.family]!;
    final selfMember = SpaceMember(
      id: _newUniqueId('mem_self', defaults.members.map((m) => m.id)),
      personId: myPersonId,
      name: _userProfile.fullName,
      relation: 'Bản thân',
      note: 'Quản trị',
      role: 'Quản trị',
      accessLevel: SpaceAccessLevel.admin,
      phone: _userProfile.phone,
      birthDate: _userProfile.birthDate,
    );
    _spaceSettings[AppSpace.family] = defaults.copyWith(
      name: name.trim(),
      subtitle:
          subtitle.trim().isNotEmpty ? subtitle.trim() : defaults.subtitle,
      accentColorValue:
          accentColorValue ?? AppSpace.family.defaultColor.toARGB32(),
      members: [selfMember],
    );
    _activeSpace = AppSpace.family;
    _rebuildPersonRegistry(preserveExisting: true);
    _commit();
  }

  PersonGender _inferGender(String name, String relation) {
    final text = '$name $relation'.toLowerCase();
    if (text.contains('thị ') ||
        text.contains('bà ') ||
        text.contains('vợ') ||
        text.contains('mẹ') ||
        text.contains('con gái') ||
        text.contains('chị') ||
        text.contains('cô ') ||
        text.contains('dì')) {
      return PersonGender.female;
    }
    if (text.contains('ông ') ||
        text.contains('chồng') ||
        text.contains('bố') ||
        text.contains('con trai') ||
        text.contains('chủ hộ') ||
        text.contains('trưởng họ') ||
        text.contains('bác cả') ||
        text.contains('chú') ||
        text.contains('văn ') ||
        text.contains('khắc ') ||
        text.contains('bá ') ||
        text.contains('hùng') ||
        text.contains('tuấn') ||
        text.contains('cường') ||
        text.contains('tùng')) {
      return PersonGender.male;
    }
    return PersonGender.other;
  }

  void _rebuildPersonRegistry({bool preserveExisting = false}) {
    final selfId = myPersonId;

    // 1. Seed from Genealogy members
    for (final gm in genealogy.members) {
      final existing = _persons[gm.id];
      if (preserveExisting && existing != null) continue;
      final isSelf = selfId.isNotEmpty && gm.id == selfId;
      final status = !gm.isAlive
          ? PersonLifecycleStatus.deceased
          : (isSelf
              ? PersonLifecycleStatus.claimed
              : (existing?.lifecycleStatus ?? PersonLifecycleStatus.managed));
      _persons[gm.id] = PersonRecord(
        id: gm.id,
        fullName: gm.name,
        nickname: existing != null
            ? existing.nickname
            : (isSelf ? _userProfile.nickname : ''),
        gender: gm.gender == 'male'
            ? PersonGender.male
            : (gm.gender == 'female'
                ? PersonGender.female
                : (existing?.gender ?? _inferGender(gm.name, gm.relation))),
        birthDate: gm.birthDate ?? existing?.birthDate,
        birthYear: gm.birthYear ?? existing?.birthYear,
        phone: gm.phone.isNotEmpty ? gm.phone : (existing?.phone ?? ''),
        province: (existing != null && existing.province.isNotEmpty)
            ? existing.province
            : (VietnamLocationCatalog.resolveCurrentProvinceName(gm.province) ??
                ''),
        bloodType: existing != null
            ? existing.bloodType
            : (isSelf ? _userProfile.bloodType : ''),
        isAlive: gm.isAlive,
        lifecycleStatus: status,
        claimedByAccountId: isSelf
            ? _authAccount.id
            : (gm.isAlive ? existing?.claimedByAccountId : null),
      );
    }

    // 2. Seed / merge from all SpaceInstance members
    _initDefaultSpaceInstances();
    for (final inst in _spaceInstances) {
      for (final m in inst.settings.members) {
        final pid = m.effectivePersonId;
        final existing = _persons[pid];
        if (preserveExisting && existing != null) continue;
        final isSelf = selfId.isNotEmpty && pid == selfId;
        _persons[pid] = PersonRecord(
          id: pid,
          fullName: existing?.fullName.isNotEmpty == true
              ? existing!.fullName
              : m.name,
          nickname: existing != null
              ? existing.nickname
              : (isSelf ? _userProfile.nickname : ''),
          gender: existing?.gender ?? _inferGender(m.name, m.relation),
          birthDate: existing?.birthDate ?? m.birthDate,
          birthYear: existing?.birthYear,
          phone: existing?.phone.isNotEmpty == true ? existing!.phone : m.phone,
          province: existing?.province.isNotEmpty == true
              ? existing!.province
              : m.province,
          bloodType: existing != null
              ? existing.bloodType
              : (isSelf ? _userProfile.bloodType : ''),
          isAlive: existing?.isAlive ?? true,
          lifecycleStatus: isSelf
              ? PersonLifecycleStatus.claimed
              : (existing?.lifecycleStatus ?? PersonLifecycleStatus.managed),
          claimedByAccountId:
              isSelf ? _authAccount.id : existing?.claimedByAccountId,
        );
      }
    }

    // 3. Seed self profile only if missing and name is filled (never overwrite existing)
    if (selfId.isNotEmpty &&
        !_persons.containsKey(selfId) &&
        _userProfile.fullName.trim().isNotEmpty) {
      _persons[selfId] = PersonRecord(
        id: selfId,
        fullName: _userProfile.fullName.trim(),
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: int.tryParse(_userProfile.birthDate.split('/').last),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
  }

  /// Synchronizes core identity fields of a Person across ALL spaces and Genealogy.
  void syncPersonFields({
    required String personId,
    String? fullName,
    String? nickname,
    String? phone,
    String? province,
    String? birthDate,
    bool clearBirthDate = false,
    bool allowEmptyProvince = false,
    PersonGender? gender,
    PersonLifecycleStatus? lifecycleStatus,
    String? claimedByAccountId,
    bool clearClaimedAccount = false,
    String? avatarPath,
    bool clearAvatar = false,
    bool syncGenealogy = true,
  }) {
    _syncActiveSpaceInstance();
    final prev = _persons[personId];
    int? parsedBirthYear;
    if (!clearBirthDate && birthDate != null && birthDate.trim().isNotEmpty) {
      final lastPart = birthDate.trim().split('/').last.trim();
      if (RegExp(r'^\d{4}$').hasMatch(lastPart)) {
        parsedBirthYear = int.tryParse(lastPart);
      }
    }
    final next =
        (prev ?? PersonRecord(id: personId, fullName: fullName ?? '')).copyWith(
      fullName: fullName,
      nickname: nickname,
      phone: phone,
      province: province,
      birthDate: birthDate,
      clearBirthDate: clearBirthDate,
      birthYear: parsedBirthYear,
      clearBirthYear: clearBirthDate,
      gender: gender,
      lifecycleStatus: lifecycleStatus,
      claimedByAccountId: claimedByAccountId,
      clearClaimedAccount: clearClaimedAccount,
      avatarPath: avatarPath,
      clearAvatar: clearAvatar,
    );
    _persons[personId] = next;

    // Reflect across all SpaceInstances
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      var changed = false;
      final updatedMembers = inst.settings.members.map((m) {
        if (m.effectivePersonId != personId) return m;
        changed = true;
        final allowPhone = inst.type != AppSpace.clan ||
            personId != myPersonId ||
            _userProfile.sharePhoneWithClan;
        final bool allowAvatarInSpace;
        if (clearAvatar) {
          if (inst.type == AppSpace.clan) {
            allowAvatarInSpace =
                syncGenealogy && !_isClanStorageRef(m.avatarPath);
          } else {
            allowAvatarInSpace = true;
          }
        } else {
          allowAvatarInSpace = avatarPath != null &&
              (inst.type == AppSpace.family
                  ? (!_isClanStorageRef(avatarPath) || !isCloudBound)
                  : (syncGenealogy &&
                      (!_isFamilyStorageRef(avatarPath) || !isClanCloudBound)));
        }
        return m.copyWith(
          personId: personId,
          name: next.fullName,
          phone: allowPhone ? next.phone : m.phone,
          province: allowEmptyProvince
              ? next.province
              : (next.province.isNotEmpty ? next.province : m.province),
          birthDate: clearBirthDate ? null : (next.birthDate ?? m.birthDate),
          clearBirthDate: clearBirthDate,
          avatarPath: allowAvatarInSpace ? avatarPath : null,
          clearAvatar: allowAvatarInSpace && clearAvatar,
        );
      }).toList();
      if (changed) {
        final nextSettings = inst.settings.copyWith(members: updatedMembers);
        _spaceInstances[i] = inst.copyWith(settings: nextSettings);
        if (_activeSpaceInstanceIds[inst.type] == inst.id) {
          _spaceSettings[inst.type] = nextSettings;
        }
      }
    }

    // Reflect into Genealogy node if present
    final gm = genealogy.findMember(personId);
    if (gm != null) {
      final allowPhone =
          personId != myPersonId || _userProfile.sharePhoneWithClan;
      final nextGender = next.gender == PersonGender.male
          ? 'male'
          : (next.gender == PersonGender.female ? 'female' : gm.gender);
      final allowPortrait = syncGenealogy &&
          (clearAvatar ||
              (avatarPath != null &&
                  (!_isFamilyStorageRef(avatarPath) || !isClanCloudBound)));
      final keepExistingGmProvince = _shouldPreserveGenealogyProvince(
        gmProvince: gm.province,
        prevProvince: prev?.province,
        nextProvince: next.province,
      );
      final nextGmProvince = keepExistingGmProvince
          ? gm.province
          : (allowEmptyProvince
              ? next.province
              : (next.province.isNotEmpty ? next.province : gm.province));
      _suppressGenealogyListener = true;
      genealogy.updateMember(gm.copyWith(
        name: next.fullName,
        gender: nextGender,
        phone: allowPhone ? next.phone : gm.phone,
        province: nextGmProvince,
        birthDate: clearBirthDate ? null : (next.birthDate ?? gm.birthDate),
        clearBirthDate: clearBirthDate,
        birthYear: clearBirthDate
            ? null
            : (parsedBirthYear ?? next.birthYear ?? gm.birthYear),
        clearBirthYear: clearBirthDate,
        portraitPath: allowPortrait ? avatarPath : null,
        clearPortrait: allowPortrait && clearAvatar,
      ));
      _suppressGenealogyListener = false;
    }
  }

  /// Finds potential duplicate PersonRecords by normalized phone OR accent-insensitive name + birthYear.
  List<PersonRecord> findPotentialDuplicatePersons({
    required String name,
    String phone = '',
    int? birthYear,
    String? excludePersonId,
  }) {
    final normPhone = normalizePhoneNumber(phone);
    final normName = normalizeVietnamese(name);
    if (normPhone.isEmpty && normName.isEmpty) return const [];
    return _persons.values.where((p) {
      if (excludePersonId != null && p.id == excludePersonId) return false;
      if (normPhone.isNotEmpty &&
          p.normalizedPhone.isNotEmpty &&
          normPhone == p.normalizedPhone) {
        return true;
      }
      if (normName.isEmpty) return false;
      final sameName = normalizeVietnamese(p.fullName) == normName;
      if (!sameName) return false;
      return birthYear == null ||
          p.birthYear == null ||
          p.birthYear == birthYear;
    }).toList();
  }

  /// Computes relative Vietnamese kinship from current user/acting member to [targetPersonId].
  String relativeRelationFor(
    String? targetPersonId, {
    String fallback = 'Thành viên',
  }) {
    final actingMem = actingMemberForSpace();
    final egoId = actingMem?.effectivePersonId ?? myPersonId;
    return RelativeKinshipResolver.resolve(
      egoId: egoId,
      targetId: targetPersonId,
      members: genealogy.members,
      edges: genealogy.edges,
      persons: _persons,
      fallbackRelation: fallback,
    );
  }

  // ==================== ONBOARDING & PROGRESSIVE AUTH ====================
  /// Xoá sạch toàn bộ dữ liệu tài khoản trên máy (nhà, hồ sơ, cây gia phả,
  /// Cá nhân, Dòng họ, Két kèm tệp mã hoá, PIN két, nhắc giờ và hai khoá lưu trữ)
  /// để đưa về màn chào trống hoàn toàn. Không ghi lại [storageKey] và không
  /// phát [localChanges].
  Future<void> clearAllAccountData() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    for (final d in List<VaultDocument>.from(_vaultDocs)) {
      await _cancelVaultDocReminders(d.id);
      try {
        await cryptoService.deleteStoredFile(d.encryptedFilePath);
      } catch (_) {}
      for (final pth in d.pagePaths) {
        try {
          await cryptoService.deleteStoredFile(pth);
        } catch (_) {}
      }
    }
    try {
      await cryptoService.clearAllVaultKeyAndFiles();
    } catch (_) {}
    _securityUnlockedUntil = null;
    await alarmService.cancelAll().catchError((Object _) {});
    final clearAllCb = onClearAllMediaCache;
    if (clearAllCb != null) {
      await clearAllCb().catchError((Object _) {});
    } else {
      final m = mediaService;
      if (m != null) {
        await m.clearAll().catchError((Object _) {});
      }
    }
    final fb = _fallbackMediaService;
    if (fb != null && !identical(fb, mediaService)) {
      await fb.clearAll().catchError((Object _) {});
    }
    final devicePrefs = devicePrefsJson();
    _clearToEmptyState();
    applyDevicePrefsJson(devicePrefs);
    await storage.deleteKey(storageKey).catchError((Object _) {});
    await storage.deleteKey(demoStorageKey).catchError((Object _) {});
    await storage
        .writeJson(devicePrefsKey, devicePrefs)
        .catchError((Object _) {});
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Phần cài đặt thuộc về máy chứ không thuộc tài khoản.
  Map<String, dynamic> devicePrefsJson() => {
        'themePreference': _appSettings.themePreference.name,
        'textScale': _appSettings.textScale,
        'autoSeasonalTheme': _appSettings.autoSeasonalTheme,
        'seasonalThemeOverride': _appSettings.seasonalThemeOverride,
        'locationConsent': _appSettings.locationConsent,
        'permissionPrimerSeen': _appSettings.permissionPrimerSeen,
      };

  void applyDevicePrefsJson(Map<String, dynamic> json) {
    final theme = AppThemePreference.values
        .where((e) => e.name == json['themePreference'])
        .firstOrNull;
    final consent = json['locationConsent'];
    _appSettings = _appSettings.copyWith(
      themePreference: theme ?? _appSettings.themePreference,
      textScale:
          (json['textScale'] as num?)?.toDouble() ?? _appSettings.textScale,
      autoSeasonalTheme:
          json['autoSeasonalTheme'] as bool? ?? _appSettings.autoSeasonalTheme,
      seasonalThemeOverride: json['seasonalThemeOverride'] as String? ??
          _appSettings.seasonalThemeOverride,
      locationConsent:
          consent is String && const {'ask', 'on', 'off'}.contains(consent)
              ? consent
              : _appSettings.locationConsent,
      permissionPrimerSeen: json['permissionPrimerSeen'] == true ||
          _appSettings.permissionPrimerSeen,
    );
  }

  /// Xong màn chào nhờ vào (lại) một nhà trên server: dữ liệu Gia đình đã
  /// nhận từ server, chỉ cần đóng màn chào.
  void completeOnboardingCloud() {
    _authAccount = _authAccount.copyWith(
      onboardingCompleted: true,
      isExploreMode: false,
    );
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _changedWithoutSync();
  }

  /// Vào chế độ "Dùng thử" tách riêng trong [demoStorageKey], không chạm
  /// [storageKey], không đặt nhắc giờ và không phát [localChanges].
  Future<void> enterExploreMode({bool? withDemoExtras}) async {
    if (isAnyCloudBound) {
      throw StateError(appL10n.settingsSignOutBeforeSample);
    }
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    if (!isExploreMode && _authAccount.onboardingCompleted) {
      await storage.writeJson(storageKey, toJson());
    }
    final sample = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
      withDemoExtras: withDemoExtras,
      isExploreMode: true,
    );
    final sampleJson = sample.toJson();
    sample.dispose();
    _clearToEmptyState();
    _applyJson(sampleJson);
    _authAccount = _authAccount.copyWith(
      isExploreMode: true,
      onboardingCompleted: true,
    );
    await storage.writeJson(demoStorageKey, toJson());
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Thoát chế độ "Dùng thử": xoá [demoStorageKey], nạp lại sổ thật từ
  /// [storageKey] nếu có (kèm đặt lại nhắc thật), hoặc về trạng thái trống.
  Future<void> exitExploreMode() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    await storage.deleteKey(demoStorageKey);
    final realSaved = await storage.readJson(storageKey);
    _clearToEmptyState();
    if (realSaved != null) {
      _applyJson(realSaved);
      _authAccount = _authAccount.copyWith(isExploreMode: false);
      _rebuildPersonRegistry(preserveExisting: true);
      if (_authAccount.onboardingCompleted) {
        await _rescheduleAllRealAlarms();
      }
    } else {
      _authAccount = const AuthAccount(
        onboardingCompleted: false,
        isExploreMode: false,
      );
    }
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Creates a clean, real-user Family Hub workspace with zero sample data.
  void completeOnboardingCreateNew({
    required String fullName,
    String nickname = '',
    PersonGender? gender,
    String birthDate = '',
    String phone = '',
    String province = '',
    required String familyName,
    String clanName = '',
    List<({String name, String relation, PersonGender gender, String phone})>
        quickRelatives = const [],
    bool finishOnboarding = true,
  }) {
    final cleanName = fullName.trim();
    final cleanNick = nickname.trim().isNotEmpty
        ? nickname.trim()
        : cleanName.split(' ').last;
    final cleanFam = familyName.trim().isNotEmpty
        ? familyName.trim()
        : appL10n.spaceDefaultFamilyName(cleanNick);
    final selfPersonId = _newUniqueId('p_self', _persons.keys);
    final parsedBirthYear = int.tryParse(birthDate.split('/').last);

    if (_medicineDoses.isNotEmpty ||
        _tasks.isNotEmpty ||
        _customEvents.isNotEmpty ||
        _vaultDocs.isNotEmpty) {
      unawaited(alarmService.cancelAll().catchError((Object _) {}));
    }

    // Clear all sample domain records so real user starts clean
    _careLastContactedIso.clear();
    _careSnoozedUntilIso.clear();
    _careMutedPersonIds.clear();
    _loveMessages.clear();
    _medicineDoses.clear();
    _shoppingList.clear();
    _expenses.clear();
    _recurringBills.clear();
    _loans.clear();
    _vaultDocs.clear();
    _vaultAuditLogs
      ..clear()
      ..add(VaultAuditEntry(
        timestamp: appL10n.sosIncomingJustNow,
        action: appL10n.auditFamilyCreated,
      ));
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: '',
      grantedToRelation: '',
      active: false,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    _vaccines.clear();
    _vehicles.clear();
    _sharedNotes.clear();
    _examSchedules.clear();
    _scholarshipAwards.clear();
    _seniorContacts.clear();
    _sosLog.clear();
    _customEvents.clear();
    _tasks.clear();
    _plans.clear();
    _spaceInvites.clear();
    _claimRequests.clear();
    _savedNotifications.clear();
    _readNotificationIds.clear();
    _archivedNotificationIds.clear();
    _snoozedNotificationUntilIso.clear();
    _familyMessages.clear();
    _eventRsvps.clear();
    _invitations.clear();
    _actingMemberId = null;
    _isSeniorMode = false;
    _menu.clear();
    // Everything added after the first release starts empty too.
    _dishes.clear();
    _mealSlots
      ..clear()
      ..add('toi');
    _heritageArticles.clear();
    _medicalVisits.clear();
    _medicineStocks.clear();
    _medTakes.clear();
    _vitals.clear();
    _dietTags.clear();
    _classSchedules.clear();
    _studentProfiles.clear();
    _termResults.clear();
    _schoolFees.clear();
    _maintenanceLogs.clear();
    _appliances.clear();
    _applianceRepairs.clear();
    _scholarshipSubmissions.clear();
    _scholarshipRounds.clear();
    _fundCampaigns.clear();
    _fundEntries.clear();
    _fundAccount = const FundAccount();
    _categoryBudgets.clear();
    _mergeSnapshots.clear();
    _treeChanges.clear();
    _loveMessages.clear();
    _splits.clear();
    _wheelOptions.clear();

    // Create fresh Person + Genealogy + SpaceMembers
    _persons.clear();
    final familyMembers = <SpaceMember>[
      SpaceMember(
        id: 'fm_self',
        personId: selfPersonId,
        name: cleanName,
        relation: 'Bản thân',
        note: 'Chủ hộ',
        role: 'Quản trị',
        accessLevel: SpaceAccessLevel.admin,
        phone: phone.trim(),
        province: province.trim(),
        birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
      ),
    ];
    final genMembers = <ClanMember>[
      ClanMember(
        id: selfPersonId,
        name: cleanName,
        relation: 'Tôi (Chủ hộ)',
        branch: 'Chi chính',
        generation: 2,
        birthYear: parsedBirthYear,
        birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
        isAlive: true,
        phone: phone.trim(),
        province: province.trim(),
        side: 'SELF',
        gender: gender == PersonGender.male
            ? 'male'
            : (gender == PersonGender.female ? 'female' : ''),
      ),
    ];
    final genEdges = <RelationEdge>[];
    final selfChildren = <String>[];
    String? selfSpouseId;
    String? selfParentId;

    var seq = 1;
    for (final rel in quickRelatives) {
      if (rel.name.trim().isEmpty) continue;
      final pid = _newUniqueId('p_rel', _persons.keys);
      seq++;
      final relLower = rel.relation.toLowerCase();
      final isSpouse = relLower.contains('vợ') || relLower.contains('chồng');
      final isParent = relLower == 'bố' || relLower == 'mẹ';
      final isChild = relLower.contains('con');

      familyMembers.add(SpaceMember(
        id: 'fm_$seq',
        personId: pid,
        name: rel.name.trim(),
        relation: rel.relation,
        role:
            isSpouse ? 'Quản trị' : (isParent ? 'Cần chăm sóc' : 'Thành viên'),
        accessLevel: isSpouse
            ? SpaceAccessLevel.admin
            : (isParent ? SpaceAccessLevel.viewer : SpaceAccessLevel.member),
        phone: rel.phone.trim(),
        province: province.trim(),
      ));

      if (isSpouse) {
        selfSpouseId = pid;
        genEdges.add(RelationEdge(from: selfPersonId, to: pid, type: 'SPOUSE'));
      } else if (isParent) {
        selfParentId ??= pid;
        genEdges.add(
            RelationEdge(from: pid, to: selfPersonId, type: 'PARENT_CHILD'));
      } else if (isChild) {
        selfChildren.add(pid);
        genEdges.add(
            RelationEdge(from: selfPersonId, to: pid, type: 'PARENT_CHILD'));
      }

      genMembers.add(ClanMember(
        id: pid,
        name: rel.name.trim(),
        relation: rel.relation,
        branch: isSpouse ? 'Bên Ngoại' : 'Chi chính',
        generation: isParent ? 1 : (isChild ? 3 : 2),
        isAlive: true,
        phone: rel.phone.trim(),
        province: province.trim(),
        parentId: isChild ? selfPersonId : null,
        spouseId: isSpouse ? selfPersonId : null,
        side: isSpouse ? 'SPOUSE' : 'PATERNAL',
        childrenIds: isParent ? [selfPersonId] : const [],
      ));

      _persons[pid] = PersonRecord(
        id: pid,
        fullName: rel.name.trim(),
        gender: rel.gender,
        phone: rel.phone.trim(),
        province: province.trim(),
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.managed,
      );
    }

    genMembers[0] = genMembers[0].copyWith(
      parentId: selfParentId,
      spouseId: selfSpouseId,
      childrenIds: selfChildren,
    );

    _suppressGenealogyListener = true;
    genealogy.loadFromJson({
      'egoMemberId': selfPersonId,
      'members': genMembers.map((e) => e.toJson()).toList(),
      'edges': genEdges.map((e) => e.toJson()).toList(),
      'history': const [],
    });
    _suppressGenealogyListener = false;

    _userProfile = blankProfile.copyWith(
      fullName: cleanName,
      nickname: cleanNick,
      gender: gender,
      clearGender: gender == null,
      phone: phone.trim(),
      birthDate: birthDate.trim(),
      province: province.trim(),
      linkedGenealogyMemberId: selfPersonId,
      emergencyContactName: quickRelatives.isNotEmpty
          ? '${quickRelatives.first.name} (${quickRelatives.first.relation})'
          : '',
      emergencyContactPhone:
          quickRelatives.isNotEmpty ? quickRelatives.first.phone : '',
    );

    _authAccount = _authAccount.copyWith(
      displayName: cleanName,
      phone: phone.trim(),
      email: _authAccount.email == 'hung.nguyen@familyhub.vn'
          ? ''
          : _authAccount.email,
      claimedPersonId: selfPersonId,
      // Luồng bắt đầu mới còn bước Mời và xin quyền sau khi tạo sổ (L-006):
      // khi đó màn chào tự đóng bằng [completeOnboardingCloud].
      onboardingCompleted: finishOnboarding || _authAccount.onboardingCompleted,
      isExploreMode: false,
      lastLoginAtIso: hubNow().toIso8601String(),
    );

    if (_appSettings.vaultPin == '1234') {
      _appSettings = _appSettings.copyWith(
        vaultPin: '',
        vaultPinInitialized: false,
      );
    }

    final defaults = SpaceSettings.createDefaults();
    final personalSettings = defaults[AppSpace.personal]!;
    final familySettings = defaults[AppSpace.family]!.copyWith(
      name: cleanFam,
      members: familyMembers,
    );
    // No clan at onboarding (DEC-001); joining or starting one is opt-in.
    final clanSettings = defaults[AppSpace.clan]!.copyWith(
      name: '',
      clanHeadName: '',
      clanBranch: '',
      members: const [],
    );
    _clanEnabled = false;

    _spaceSettings[AppSpace.personal] = personalSettings;
    _spaceSettings[AppSpace.family] = familySettings;
    _spaceSettings[AppSpace.clan] = clanSettings;
    _spaceInstances
      ..clear()
      ..addAll([
        SpaceInstance(
            id: 'personal_default',
            type: AppSpace.personal,
            settings: personalSettings),
        SpaceInstance(
            id: 'family_default',
            type: AppSpace.family,
            settings: familySettings),
      ]);
    _activeSpaceInstanceIds[AppSpace.personal] = 'personal_default';
    _activeSpaceInstanceIds[AppSpace.family] = 'family_default';
    _activeSpaceInstanceIds[AppSpace.clan] = 'clan_default';
    _activeSpace = AppSpace.family;

    _persons[selfPersonId] = PersonRecord(
      id: selfPersonId,
      fullName: cleanName,
      nickname: cleanNick,
      gender: gender ?? PersonGender.other,
      birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
      birthYear: parsedBirthYear,
      phone: phone.trim(),
      province: province.trim(),
      isAlive: true,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: _authAccount.id,
    );

    _rebuildPersonRegistry(preserveExisting: true);
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _commit();
  }

  // ==================== INVITES, SENIOR QR PAIRING, CLAIM & MERGE ====================
  String _generateInviteCode(String prefix) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final used = {for (final i in _spaceInvites) i.code};
    while (true) {
      final buf = StringBuffer('$prefix-');
      for (var i = 0; i < 4; i++) {
        buf.write(chars[_fundIdRandom.nextInt(chars.length)]);
      }
      final code = buf.toString();
      if (!used.contains(code)) return code;
    }
  }

  SpaceInvite createSpaceInvite({
    required AppSpace space,
    String? targetPersonId,
    String? targetPersonName,
    SpaceAccessLevel presetAccessLevel = SpaceAccessLevel.member,
    bool isSeniorPairing = false,
    int validDays = 7,
    int? maxUses,
  }) {
    final now = hubNow();
    final prefix =
        isSeniorPairing ? 'SR' : (space == AppSpace.clan ? 'CL' : 'FH');
    final code = _generateInviteCode(prefix);
    final invite = SpaceInvite(
      id: _newUniqueId('inv', _spaceInvites.map((i) => i.id)),
      spaceInstanceId: activeSpaceInstanceId(space),
      spaceType: space,
      spaceName: spaceTitleFor(space),
      code: code,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      presetAccessLevel:
          isSeniorPairing ? SpaceAccessLevel.viewer : presetAccessLevel,
      isSeniorPairing: isSeniorPairing,
      createdByName: actingDisplayName,
      createdAtIso: now.toIso8601String(),
      expiresAtIso: (isSeniorPairing
              ? now.add(const Duration(minutes: 30))
              : now.add(Duration(days: validDays)))
          .toIso8601String(),
      maxUses: maxUses ?? (targetPersonId != null || isSeniorPairing ? 1 : 25),
    );
    _spaceInvites.insert(0, invite);

    if (targetPersonId != null && targetPersonId.isNotEmpty) {
      final p = _persons[targetPersonId];
      if (p != null && p.lifecycleStatus == PersonLifecycleStatus.managed) {
        _persons[targetPersonId] =
            p.copyWith(lifecycleStatus: PersonLifecycleStatus.invited);
      }
    }
    _commit();
    return invite;
  }

  void revokeSpaceInvite(String inviteId) {
    final idx = _spaceInvites.indexWhere((i) => i.id == inviteId);
    if (idx == -1) return;
    _spaceInvites[idx] = _spaceInvites[idx].copyWith(revoked: true);
    _commit();
  }

  SpaceInvite? findInviteByCode(String rawCode) {
    final normalized = rawCode.trim().toUpperCase().replaceAll(' ', '');
    if (normalized.isEmpty) return null;
    for (final inv in _spaceInvites) {
      if (inv.code.toUpperCase() == normalized) return inv;
    }
    return null;
  }

  /// Someone who has not set up the app yet (first run or "xem thử").
  bool get isNewUser =>
      !_authAccount.onboardingCompleted || _authAccount.isExploreMode;

  /// A profile with nothing filled in: a new user must not inherit the
  /// sample person's email, blood type, contacts or address.
  static const UserProfileSettings blankProfile = UserProfileSettings(
    fullName: '',
    nickname: '',
    phone: '',
    email: '',
    birthDate: '',
    bloodType: '',
    medicalNotes: '',
    linkedGenealogyMemberId: '',
    emergencyContactName: '',
    emergencyContactPhone: '',
    breakGlassDelegateName: '',
  );

  InviteRedemptionResult redeemInviteCode({
    required String code,
    required String requesterName,
    String requesterPhone = '',
    bool requesterPhoneVerified = false,
    String? selectedTargetPersonId,
  }) {
    final newUser = isNewUser;
    final baseProfile = newUser ? blankProfile : _userProfile;
    final invite = findInviteByCode(code);
    if (invite == null) {
      return InviteRedemptionResult(
        success: false,
        message: appL10n.inviteRedeemNotFound,
      );
    }
    if (!invite.isValidAt(hubNow())) {
      return InviteRedemptionResult(
        success: false,
        message: appL10n.inviteRedeemExpired,
      );
    }

    final idx = _spaceInvites.indexWhere((i) => i.id == invite.id);
    void consumeInvite() {
      // Joining a clan by code is how a clan becomes visible (DEC-001/003).
      if (invite.spaceType == AppSpace.clan) _clanEnabled = true;
      if (idx != -1) {
        _spaceInvites[idx] =
            _spaceInvites[idx].copyWith(usedCount: invite.usedCount + 1);
      }
    }

    // 1. Senior Companion QR Pairing (passwordless elderly setup!)
    if (invite.isSeniorPairing) {
      final pid = invite.targetPersonId;
      if (pid == null || !_persons.containsKey(pid)) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemSeniorNoProfile,
        );
      }
      final target = _persons[pid]!;
      consumeInvite();
      _authAccount = AuthAccount(
        id: 'acc_senior_$pid',
        provider: AuthProviderType.seniorQr,
        phone: target.phone,
        displayName: target.fullName,
        isVerified: true,
        claimedPersonId: pid,
        onboardingCompleted: true,
        isExploreMode: false,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
      _userProfile = baseProfile.copyWith(
        fullName: target.fullName,
        nickname:
            target.nickname.isNotEmpty ? target.nickname : target.fullName,
        phone: target.phone,
        linkedGenealogyMemberId: pid,
      );
      syncPersonFields(
        personId: pid,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
      _isSeniorMode = true;
      _appSettings = _appSettings.copyWith(launchInSeniorMode: true);
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      _commit();
      return InviteRedemptionResult(
        success: true,
        enteredSeniorMode: true,
        linkedPersonId: pid,
        message:
            appL10n.inviteRedeemSeniorPaired(target.fullName),
      );
    }

    // 2. Direct 1-1 Invite bound to a specific PersonRecord
    if (invite.isDirectInvite) {
      final pid = invite.targetPersonId!;
      final target = _persons[pid];
      if (target == null || !target.isAlive) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemTargetMissing,
        );
      }
      consumeInvite();
      _authAccount = _authAccount.copyWith(
        displayName: target.fullName,
        phone: requesterPhone.trim().isNotEmpty
            ? requesterPhone.trim()
            : target.phone,
        claimedPersonId: pid,
        onboardingCompleted: true,
        isExploreMode: false,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
      _userProfile = baseProfile.copyWith(
        fullName: target.fullName,
        phone: requesterPhone.trim().isNotEmpty
            ? requesterPhone.trim()
            : target.phone,
        linkedGenealogyMemberId: pid,
      );
      if (genealogy.findMember(pid) != null) {
        _suppressGenealogyListener = true;
        genealogy.setEgoMember(pid);
        _suppressGenealogyListener = false;
      }
      syncPersonFields(
        personId: pid,
        phone: requesterPhone.trim().isNotEmpty ? requesterPhone.trim() : null,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      selectSpaceInstance(invite.spaceInstanceId);
      return InviteRedemptionResult(
        success: true,
        linkedPersonId: pid,
        message:
            appL10n.inviteRedeemLinked(target.fullName, invite.spaceName),
      );
    }

    // 3. Group Invite: auto-match by verified phone first
    final normPhone = normalizePhoneNumber(requesterPhone);
    if (requesterPhoneVerified && normPhone.isNotEmpty) {
      final phoneMatch = _persons.values.where((p) =>
          p.isAlive &&
          p.lifecycleStatus != PersonLifecycleStatus.claimed &&
          p.normalizedPhone == normPhone);
      if (phoneMatch.isNotEmpty) {
        final target = phoneMatch.first;
        consumeInvite();
        _authAccount = _authAccount.copyWith(
          displayName: target.fullName,
          phone: requesterPhone.trim(),
          isVerified: true,
          claimedPersonId: target.id,
          onboardingCompleted: true,
          isExploreMode: false,
        );
        _userProfile = baseProfile.copyWith(
          fullName: target.fullName,
          phone: requesterPhone.trim(),
          linkedGenealogyMemberId: target.id,
        );
        syncPersonFields(
          personId: target.id,
          lifecycleStatus: PersonLifecycleStatus.claimed,
          claimedByAccountId: _authAccount.id,
        );
        unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
        selectSpaceInstance(invite.spaceInstanceId);
        return InviteRedemptionResult(
          success: true,
          linkedPersonId: target.id,
          message:
              appL10n.inviteRedeemPhoneMatched(target.fullName),
        );
      }
    }

    // 4. Group Invite: name/selected shadow profile -> requires Admin / Clan Head approval
    PersonRecord? shadowCandidate;
    if (selectedTargetPersonId != null && selectedTargetPersonId.isNotEmpty) {
      final picked = _persons[selectedTargetPersonId];
      if (picked != null &&
          picked.isAlive &&
          picked.lifecycleStatus != PersonLifecycleStatus.claimed) {
        shadowCandidate = picked;
      }
    } else {
      final dups = findPotentialDuplicatePersons(
        name: requesterName,
        phone: requesterPhone,
      ).where((p) =>
          p.isAlive && p.lifecycleStatus != PersonLifecycleStatus.claimed);
      if (dups.isNotEmpty) shadowCandidate = dups.first;
    }

    if (shadowCandidate != null) {
      consumeInvite();
      final req = ProfileClaimRequest(
        id: _newUniqueId('claim', _claimRequests.map((c) => c.id)),
        spaceInstanceId: invite.spaceInstanceId,
        spaceType: invite.spaceType,
        targetPersonId: shadowCandidate.id,
        targetPersonName: shadowCandidate.fullName,
        requesterName: requesterName.trim(),
        requesterPhone: requesterPhone.trim(),
        requesterAccountId: _authAccount.id,
        matchReason:
            appL10n.claimMatchInSpace(
                shadowCandidate.fullName, invite.spaceName),
        status: ClaimRequestStatus.pending,
        createdAtIso: hubNow().toIso8601String(),
      );
      _claimRequests.insert(0, req);
      _authAccount = _authAccount.copyWith(
        onboardingCompleted: true,
        isExploreMode: false,
      );
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      _commit();
      return InviteRedemptionResult(
        success: true,
        pendingApproval: true,
        linkedPersonId: shadowCandidate.id,
        claimRequestId: req.id,
        message:
            appL10n.inviteRedeemClaimSent(shadowCandidate.fullName),
      );
    }

    // 5. No shadow match. If I already have my own profile (my own family),
    // keep it and link that same person into the new space (DEC-003).
    consumeInvite();
    final mine = myPersonId;
    if (mine.isNotEmpty && _persons.containsKey(mine)) {
      _authAccount = _authAccount.copyWith(
        onboardingCompleted: true,
        isExploreMode: false,
      );
      final me = _persons[mine]!;
      final already = spaceSettings(invite.spaceType)
          .members
          .any((m) => m.effectivePersonId == mine);
      if (!already) {
        addSpaceMember(
          invite.spaceType,
          SpaceMember(
            id: _newUniqueId(
              'mem_join',
              spaceSettings(invite.spaceType).members.map((m) => m.id),
            ),
            personId: mine,
            name: me.fullName,
            relation: 'Thành viên',
            role: invite.presetAccessLevel.shortLabelFor(invite.spaceType),
            accessLevel: invite.presetAccessLevel,
            phone: me.phone,
          ),
        );
      }
      unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
      selectSpaceInstance(invite.spaceInstanceId);
      return InviteRedemptionResult(
        success: true,
        linkedPersonId: mine,
        message: appL10n.inviteRedeemJoinedOwn(invite.spaceName),
      );
    }
    final newPid = _newUniqueId('p_join', _persons.keys);
    final cleanName = requesterName.trim().isNotEmpty
        ? requesterName.trim()
        : _userProfile.fullName;
    _persons[newPid] = PersonRecord(
      id: newPid,
      fullName: cleanName,
      phone: requesterPhone.trim(),
      isAlive: true,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: _authAccount.id,
    );
    addSpaceMember(
      invite.spaceType,
      SpaceMember(
        id: _newUniqueId(
          'mem_join',
          spaceSettings(invite.spaceType).members.map((m) => m.id),
        ),
        personId: newPid,
        name: cleanName,
        relation: 'Thành viên',
        role: invite.presetAccessLevel.shortLabelFor(invite.spaceType),
        accessLevel: invite.presetAccessLevel,
        phone: requesterPhone.trim(),
      ),
    );
    _authAccount = _authAccount.copyWith(
      displayName: cleanName,
      phone: requesterPhone.trim(),
      claimedPersonId: newPid,
      onboardingCompleted: true,
      isExploreMode: false,
    );
    unawaited(storage.deleteKey(demoStorageKey).catchError((Object _) {}));
    _commit();
    return InviteRedemptionResult(
      success: true,
      linkedPersonId: newPid,
      message: appL10n.inviteRedeemJoinedNew(invite.spaceName, cleanName),
    );
  }

  void approveClaimRequest(String requestId) {
    final idx = _claimRequests.indexWhere((c) => c.id == requestId);
    if (idx == -1) return;
    final req = _claimRequests[idx];
    if (!canReviewClaim(req)) return;
    _claimRequests[idx] = req.copyWith(status: ClaimRequestStatus.approved);
    syncPersonFields(
      personId: req.targetPersonId,
      phone: req.requesterPhone.isNotEmpty ? req.requesterPhone : null,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: req.requesterAccountId,
    );
    logVaultAudit(
      appL10n.auditClaimApproved(req.targetPersonName, req.requesterName),
    );
    _commit();
  }

  void rejectClaimRequest(String requestId) {
    final idx = _claimRequests.indexWhere((c) => c.id == requestId);
    if (idx == -1) return;
    if (!canReviewClaim(_claimRequests[idx])) return;
    _claimRequests[idx] =
        _claimRequests[idx].copyWith(status: ClaimRequestStatus.rejected);
    _commit();
  }

  /// Merges [duplicatePersonId] into [primaryPersonId], preserving graph edges,
  /// richer contact/biographical info, and task/member references with zero data loss.
  bool mergeDuplicatePersons({
    required String primaryPersonId,
    required String duplicatePersonId,
  }) {
    if (primaryPersonId == duplicatePersonId) return false;
    final primary = _persons[primaryPersonId];
    final dup = _persons[duplicatePersonId];
    if (primary == null || dup == null) return false;

    final merged = primary.copyWith(
      phone: primary.phone.isNotEmpty ? primary.phone : dup.phone,
      province: primary.province.isNotEmpty ? primary.province : dup.province,
      birthDate: primary.birthDate ?? dup.birthDate,
      birthYear: primary.birthYear ?? dup.birthYear,
      gender:
          primary.gender != PersonGender.other ? primary.gender : dup.gender,
      lifecycleStatus:
          primary.lifecycleStatus == PersonLifecycleStatus.claimed ||
                  dup.lifecycleStatus == PersonLifecycleStatus.claimed
              ? PersonLifecycleStatus.claimed
              : primary.lifecycleStatus,
      claimedByAccountId: primary.claimedByAccountId ?? dup.claimedByAccountId,
    );
    _persons[primaryPersonId] = merged;
    _persons.remove(duplicatePersonId);

    // 1. Rewrite SpaceMember personIds & deduplicate within each SpaceInstance
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      final seenPids = <String>{};
      final nextMembers = <SpaceMember>[];
      for (final m in inst.settings.members) {
        final mappedPid = m.effectivePersonId == duplicatePersonId
            ? primaryPersonId
            : m.effectivePersonId;
        if (!seenPids.add(mappedPid)) continue;
        nextMembers.add(mappedPid == primaryPersonId
            ? m.copyWith(
                personId: primaryPersonId,
                name: merged.fullName,
                phone: merged.phone,
                province: merged.province,
              )
            : m);
      }
      final nextSettings = inst.settings.copyWith(members: nextMembers);
      _spaceInstances[i] = inst.copyWith(settings: nextSettings);
      if (_activeSpaceInstanceIds[inst.type] == inst.id) {
        _spaceSettings[inst.type] = nextSettings;
      }
    }

    // 2. Rewrite Genealogy nodes & edges cleanly without self-loops
    final gmPrimary = genealogy.findMember(primaryPersonId);
    final gmDup = genealogy.findMember(duplicatePersonId);
    if (gmPrimary != null && gmDup != null) {
      final combinedChildren = <String>{
        ...gmPrimary.childrenIds,
        ...gmDup.childrenIds,
      }
        ..remove(primaryPersonId)
        ..remove(duplicatePersonId);
      final rewrittenMembers =
          genealogy.members.where((m) => m.id != duplicatePersonId).map((m) {
        if (m.id == primaryPersonId) {
          return m.copyWith(
            phone: m.phone.isNotEmpty ? m.phone : gmDup.phone,
            province: m.province.isNotEmpty ? m.province : gmDup.province,
            biography: m.biography.isNotEmpty ? m.biography : gmDup.biography,
            burialPlace:
                m.burialPlace.isNotEmpty ? m.burialPlace : gmDup.burialPlace,
            parentId: m.parentId ??
                (gmDup.parentId == primaryPersonId ? null : gmDup.parentId),
            spouseId: m.spouseId ??
                (gmDup.spouseId == primaryPersonId ? null : gmDup.spouseId),
            childrenIds: combinedChildren.toList(),
          );
        }
        return m.copyWith(
          parentId:
              m.parentId == duplicatePersonId ? primaryPersonId : m.parentId,
          spouseId:
              m.spouseId == duplicatePersonId ? primaryPersonId : m.spouseId,
          childrenIds: m.childrenIds
              .map((c) => c == duplicatePersonId ? primaryPersonId : c)
              .toSet()
              .toList(),
        );
      }).toList();

      final seenEdgeKeys = <String>{};
      final rewrittenEdges = <RelationEdge>[];
      for (final e in genealogy.edges) {
        final from = e.from == duplicatePersonId ? primaryPersonId : e.from;
        final to = e.to == duplicatePersonId ? primaryPersonId : e.to;
        if (from == to) continue;
        final key = '$from|$to|${e.type}';
        if (seenEdgeKeys.add(key)) {
          rewrittenEdges.add(RelationEdge(from: from, to: to, type: e.type));
        }
      }
      _suppressGenealogyListener = true;
      genealogy.loadFromJson({
        'egoMemberId': genealogy.egoMemberId == duplicatePersonId
            ? primaryPersonId
            : genealogy.egoMemberId,
        'members': rewrittenMembers.map((e) => e.toJson()).toList(),
        'edges': rewrittenEdges.map((e) => e.toJson()).toList(),
      });
      _suppressGenealogyListener = false;
    }

    if (_userProfile.linkedGenealogyMemberId == duplicatePersonId) {
      _userProfile =
          _userProfile.copyWith(linkedGenealogyMemberId: primaryPersonId);
    }
    if (_authAccount.claimedPersonId == duplicatePersonId) {
      _authAccount = _authAccount.copyWith(claimedPersonId: primaryPersonId);
    }

    logVaultAudit(
      appL10n.auditProfilesMerged(
          dup.fullName, duplicatePersonId, merged.fullName, primaryPersonId),
    );
    _commit();
    return true;
  }

  /// Safe 2-step Admin / Clan Head transfer guaranteeing at least 1 admin remains.
  bool transferSpaceAdmin({
    required AppSpace space,
    required String fromMemberId,
    required String toMemberId,
  }) {
    if (fromMemberId == toMemberId) return false;
    final current = spaceSettings(space);
    final hasTo = current.members.any((m) => m.id == toMemberId);
    final hasFrom = current.members.any((m) => m.id == fromMemberId);
    if (!hasTo || !hasFrom) return false;

    String? newHeadName;
    final nextMembers = current.members.map((m) {
      if (m.id == toMemberId) {
        newHeadName = m.name;
        return m.copyWith(
          accessLevel: SpaceAccessLevel.admin,
          role: space == AppSpace.clan ? 'Quản trị' : 'Quản trị',
        );
      }
      if (m.id == fromMemberId) {
        return m.copyWith(
          accessLevel: space == AppSpace.clan
              ? SpaceAccessLevel.manager
              : SpaceAccessLevel.member,
          role: space == AppSpace.clan ? 'Ban quản trị' : 'Thành viên',
        );
      }
      return m;
    }).toList();

    _spaceSettings[space] = current.copyWith(
      members: nextMembers,
      clanHeadName: space == AppSpace.clan && newHeadName != null
          ? newHeadName
          : current.clanHeadName,
    );
    _syncActiveSpaceInstance();
    logVaultAudit(
      appL10n.auditAdminTransferred(newHeadName ?? toMemberId),
    );
    _commit();
    return true;
  }

  // ==================== 3-TIER SETTINGS ====================
  AppSettings _appSettings = const AppSettings();
  UserProfileSettings _userProfile = const UserProfileSettings();
  final Map<AppSpace, SpaceSettings> _spaceSettings =
      SpaceSettings.createDefaults();

  AppSettings get appSettings => _appSettings;
  UserProfileSettings get userProfile => _userProfile;

  /// Active subtle seasonal theme resolved offline via Lunar/Solar calendar
  /// (or manual preview override from App Settings).
  HubSeasonalTheme get activeSeasonalTheme => SeasonalThemeResolver.resolve(
        date: hubNow(),
        userBirthDate: _userProfile.birthDate,
        autoEnabled: _appSettings.autoSeasonalTheme,
        overrideKey: _appSettings.seasonalThemeOverride,
      );

  SpaceSettings spaceSettings([AppSpace? space]) =>
      _spaceSettings[space ?? _activeSpace]!;

  void updateAppSettings(AppSettings updated) {
    final prevBillsAndVehicles = _appSettings.notifyBillsAndVehicles;
    _appSettings = updated;
    if (updated.launchInSeniorMode && !_isSeniorMode) {
      _isSeniorMode = true;
    }
    if (!isExploreMode &&
        prevBillsAndVehicles != updated.notifyBillsAndVehicles) {
      for (final doc in List<VaultDocument>.from(_vaultDocs)) {
        if (updated.notifyBillsAndVehicles) {
          unawaited(_scheduleVaultDocReminders(doc));
        } else {
          unawaited(_cancelVaultDocReminders(doc.id));
        }
      }
    }
    _commit();
    onAppSettingsChanged?.call();
  }

  void updateUserProfile(UserProfileSettings updated) {
    final pid = myPersonId;
    final prevAvatar = _userProfile.avatarPath;
    final prevProfileProvince = _userProfile.province;
    final effectiveUpdated = !canEditMyAvatar
        ? updated.copyWith(
            avatarPath: prevAvatar,
            clearAvatar: prevAvatar == null,
          )
        : updated;
    final nextAvatar = effectiveUpdated.avatarPath;
    final avatarChanged = nextAvatar != prevAvatar;
    _userProfile = effectiveUpdated;
    if (avatarChanged && !_authAccount.googlePhotoImported) {
      // Người dùng đã tự chọn hoặc xoá ảnh: không tự lấy ảnh Google nữa.
      _authAccount = _authAccount.copyWith(googlePhotoImported: true);
    }
    if (effectiveUpdated.linkedGenealogyMemberId.isNotEmpty &&
        genealogy.members
            .any((m) => m.id == effectiveUpdated.linkedGenealogyMemberId)) {
      _suppressGenealogyListener = true;
      genealogy.setEgoMember(effectiveUpdated.linkedGenealogyMemberId);
      _suppressGenealogyListener = false;
    }
    _authAccount = _authAccount.copyWith(
      displayName: effectiveUpdated.fullName,
      phone: effectiveUpdated.phone,
      email: effectiveUpdated.email,
    );
    if (pid.isNotEmpty) {
      syncPersonFields(
        personId: pid,
        fullName: effectiveUpdated.fullName,
        nickname: effectiveUpdated.nickname,
        gender: effectiveUpdated.gender ??
            _persons[pid]?.gender ??
            PersonGender.other,
        phone: effectiveUpdated.phone,
        province: effectiveUpdated.province,
        birthDate: effectiveUpdated.birthDate.isEmpty
            ? null
            : effectiveUpdated.birthDate,
        clearBirthDate: effectiveUpdated.birthDate.isEmpty,
        allowEmptyProvince: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
        avatarPath: avatarChanged ? nextAvatar : null,
        clearAvatar: avatarChanged && nextAvatar == null,
        syncGenealogy: !isClanCloudBound,
      );
    }
    final clanPid = myClanPersonId;
    if (isClanCloudBound &&
        clanPid.isNotEmpty &&
        clanPid != pid &&
        clanPid != effectiveUpdated.linkedGenealogyMemberId) {
      syncPersonFields(personId: clanPid, fullName: effectiveUpdated.fullName);
    }
    if (effectiveUpdated.linkedGenealogyMemberId.isNotEmpty &&
        effectiveUpdated.linkedGenealogyMemberId != pid) {
      final linkedGm =
          genealogy.findMember(effectiveUpdated.linkedGenealogyMemberId);
      if (linkedGm != null) {
        final clearBday = effectiveUpdated.birthDate.isEmpty;
        int? parsedYear;
        if (!clearBday) {
          final lastPart =
              effectiveUpdated.birthDate.trim().split('/').last.trim();
          if (RegExp(r'^\d{4}$').hasMatch(lastPart)) {
            parsedYear = int.tryParse(lastPart);
          }
        }
        final nextGender = effectiveUpdated.gender == PersonGender.male
            ? 'male'
            : (effectiveUpdated.gender == PersonGender.female
                ? 'female'
                : linkedGm.gender);
        final allowLocalPortrait = avatarChanged &&
            !isClanCloudBound &&
            (nextAvatar == null || !_isFamilyStorageRef(nextAvatar));
        final keepExistingLinkedProvince = isClanCloudBound ||
            _shouldPreserveGenealogyProvince(
              gmProvince: linkedGm.province,
              prevProvince: prevProfileProvince,
              nextProvince: effectiveUpdated.province,
            );
        final nextLinkedProvince = keepExistingLinkedProvince
            ? linkedGm.province
            : effectiveUpdated.province;
        _suppressGenealogyListener = true;
        genealogy.updateMember(linkedGm.copyWith(
          name: effectiveUpdated.fullName,
          gender: nextGender,
          phone: effectiveUpdated.sharePhoneWithClan
              ? effectiveUpdated.phone
              : linkedGm.phone,
          province: nextLinkedProvince,
          birthDate: clearBday ? null : effectiveUpdated.birthDate,
          clearBirthDate: clearBday,
          birthYear: clearBday ? null : (parsedYear ?? linkedGm.birthYear),
          clearBirthYear: clearBday,
          portraitPath: allowLocalPortrait ? nextAvatar : null,
          clearPortrait: allowLocalPortrait && nextAvatar == null,
        ));
        _suppressGenealogyListener = false;
      }
    }
    // Lựa chọn A: Khi đổi ảnh đại diện lúc đang gắn Dòng họ, đồng bộ bản
    // riêng sang clans/{cid}/media/genealogy/{myClanPersonId}/... để người họ
    // khác nhà vẫn đọc được portraitPath.
    if (avatarChanged &&
        isClanCloudBound &&
        clanPid.isNotEmpty &&
        !clanRole.isViewer) {
      if (nextAvatar == null) {
        _setClanAvatarLocal(clanPid, null,
            updatePersonIfNoFamily: !isCloudBound);
      } else if (_isClanStorageRef(nextAvatar)) {
        _setClanAvatarLocal(
          clanPid,
          nextAvatar,
          updatePersonIfNoFamily: !isCloudBound,
        );
      } else {
        final cid = cloudClanId;
        final media = mediaService;
        if (cid != null && cid.isNotEmpty && media != null) {
          unawaited(_copyProfileAvatarToClan(
            sourceRef: nextAvatar,
            clanId: cid,
            clanPersonId: clanPid,
            media: media,
          ));
        }
      }
    }
    _commit();
  }

  Future<void> _copyProfileAvatarToClan({
    required String sourceRef,
    required String clanId,
    required String clanPersonId,
    required CloudMediaService media,
  }) async {
    try {
      final clanRef = await media.copyOrReuploadRef(
        sourceRef,
        targetSpaceScope: 'clan',
        targetSpaceId: clanId,
        targetCategory: 'genealogy',
        targetRecordId: clanPersonId,
        fieldName: 'portraitPath',
        isExploreMode: isExploreMode,
      );
      if (!isClanCloudBound ||
          cloudClanId != clanId ||
          myClanPersonId != clanPersonId ||
          _userProfile.avatarPath != sourceRef) {
        return;
      }
      if (_isFamilyStorageRef(clanRef)) return;
      if (_setClanAvatarLocal(
        clanPersonId,
        clanRef,
        updatePersonIfNoFamily: !isCloudBound,
      )) {
        _commit();
      }
    } catch (_) {}
  }

  Future<String?> updateMyAvatarFromBytes(
    List<int> rawBytes, {
    CloudMediaService? media,
    bool Function()? shouldCommit,
  }) async {
    if (!canEditMyAvatar) return null;
    final bytes =
        rawBytes is Uint8List ? rawBytes : Uint8List.fromList(rawBytes);
    if (bytes.isEmpty) return null;
    final resolved = media ?? ensureMediaService();
    mediaService ??= resolved;
    final String ref;
    if (isCloudBound && cloudFamilyId != null && cloudFamilyId!.isNotEmpty) {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'family',
        spaceId: cloudFamilyId,
        category: 'avatars',
        recordId: myPersonId.isNotEmpty ? myPersonId : 'self',
        fieldName: 'avatarPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    } else if (isClanCloudBound &&
        cloudClanId != null &&
        cloudClanId!.isNotEmpty &&
        myClanPersonId.isNotEmpty) {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'clan',
        spaceId: cloudClanId,
        category: 'genealogy',
        recordId: myClanPersonId,
        fieldName: 'portraitPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    } else {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'family',
        spaceId: null,
        category: 'avatars',
        recordId: myPersonId.isNotEmpty ? myPersonId : 'self',
        fieldName: 'avatarPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    }
    if (shouldCommit != null && !shouldCommit()) return null;
    updateUserProfile(_userProfile.copyWith(avatarPath: ref));
    return ref;
  }

  void clearMyAvatar() {
    if (!canEditMyAvatar) return;
    updateUserProfile(_userProfile.copyWith(clearAvatar: true));
  }

  /// Chỉ nối tài khoản với một thành viên trên cây gia phả (không chép tên,
  /// SĐT, ngày sinh hay tỉnh của hồ sơ sang người đó).
  void linkMyGenealogyMember(String targetMemberId) {
    if (targetMemberId.isEmpty ||
        genealogy.findMember(targetMemberId) == null) {
      return;
    }
    final oldIds = <String>{
      _userProfile.linkedGenealogyMemberId,
      if (!isAnyCloudBound && _authAccount.claimedPersonId != null)
        _authAccount.claimedPersonId!,
    };
    final primaryCloudId = myPersonId;
    for (final oldId in oldIds) {
      if (oldId.isEmpty || oldId == targetMemberId) continue;
      if (isAnyCloudBound && oldId == primaryCloudId) continue;
      final prev = _persons[oldId];
      if (prev != null &&
          prev.lifecycleStatus == PersonLifecycleStatus.claimed) {
        _persons[oldId] = prev.copyWith(
          lifecycleStatus: prev.isAlive
              ? PersonLifecycleStatus.managed
              : PersonLifecycleStatus.deceased,
          clearClaimedAccount: true,
        );
      }
    }
    _userProfile =
        _userProfile.copyWith(linkedGenealogyMemberId: targetMemberId);
    if (!isAnyCloudBound) {
      _authAccount = _authAccount.copyWith(claimedPersonId: targetMemberId);
    }
    _suppressGenealogyListener = true;
    genealogy.setEgoMember(targetMemberId);
    _suppressGenealogyListener = false;
    final target = _persons[targetMemberId];
    if (target != null) {
      _persons[targetMemberId] = target.copyWith(
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _commit();
  }

  void updateSpaceSettings(SpaceSettings updated) {
    _spaceSettings[updated.space] = updated;
    _syncActiveSpaceInstance();
    _commit();
  }

  void addSpaceMember(AppSpace space, SpaceMember member) {
    final pid = member.effectivePersonId;
    final linkedMember =
        member.personId == null ? member.copyWith(personId: pid) : member;
    final current = spaceSettings(space);
    final next = List<SpaceMember>.from(current.members)..add(linkedMember);
    _spaceSettings[space] = current.copyWith(members: next);
    _syncActiveSpaceInstance();
    if (!_persons.containsKey(pid)) {
      _persons[pid] = PersonRecord(
        id: pid,
        fullName: linkedMember.name,
        gender: _inferGender(linkedMember.name, linkedMember.relation),
        birthDate: linkedMember.birthDate,
        phone: linkedMember.phone,
        province: linkedMember.province,
        avatarPath: linkedMember.avatarPath,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.managed,
      );
    }
    _commit();
  }

  bool _hasAnotherAdmin(AppSpace space, String memberId) {
    final members = spaceSettings(space).members;
    final target = members.where((m) => m.id == memberId).toList();
    if (target.isEmpty) return true;
    if (target.first.accessLevel != SpaceAccessLevel.admin) return true;
    final adminCount =
        members.where((m) => m.accessLevel == SpaceAccessLevel.admin).length;
    return adminCount > 1;
  }

  /// Ensures at least 1 admin always remains in Family / Clan space, and
  /// hides manual deletion for cloud-synced members (`cm_*`).
  bool canRemoveSpaceMember(AppSpace space, String memberId) {
    if (memberId.startsWith('cm_')) return false;
    return _hasAnotherAdmin(space, memberId);
  }

  bool canChangeMemberAccessLevel(
    AppSpace space,
    String memberId,
    SpaceAccessLevel nextLevel,
  ) {
    if (nextLevel == SpaceAccessLevel.admin) return true;
    return _hasAnotherAdmin(space, memberId);
  }

  bool updateSpaceMember(AppSpace space, SpaceMember updated) {
    if (!canChangeMemberAccessLevel(space, updated.id, updated.accessLevel)) {
      return false;
    }
    final before = spaceSettings(space)
        .members
        .where((m) => m.id == updated.id)
        .firstOrNull;
    final rolesChanged = before != null &&
        (before.accessLevel != updated.accessLevel ||
            before.duties
                .toSet()
                .difference(updated.duties.toSet())
                .isNotEmpty ||
            updated.duties
                .toSet()
                .difference(before.duties.toSet())
                .isNotEmpty);
    if (rolesChanged && !canAssignRoles(space)) return false;
    if (space == AppSpace.clan &&
        isClanCloudBound &&
        updated.id.startsWith('cm_') &&
        (rolesChanged ||
            (before != null && before.personId != updated.personId))) {
      return false;
    }
    final avatarChanged =
        before != null && before.avatarPath != updated.avatarPath;
    if (avatarChanged &&
        isSeniorAccount &&
        updated.effectivePersonId == myPersonId) {
      return false;
    }
    final current = spaceSettings(space);
    final next =
        current.members.map((m) => m.id == updated.id ? updated : m).toList();
    _spaceSettings[space] = current.copyWith(members: next);
    if (space == AppSpace.clan) {
      syncPersonFields(
        personId: updated.effectivePersonId,
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate,
        clearBirthDate: updated.birthDate == null,
        allowEmptyProvince: true,
        syncGenealogy: false,
      );
      if (avatarChanged) {
        _setClanAvatarLocal(
          updated.effectivePersonId,
          updated.avatarPath,
          updatePersonIfNoFamily: !isCloudBound,
        );
      }
    } else {
      syncPersonFields(
        personId: updated.effectivePersonId,
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate,
        clearBirthDate: updated.birthDate == null,
        allowEmptyProvince: true,
        avatarPath: avatarChanged ? updated.avatarPath : null,
        clearAvatar: avatarChanged && updated.avatarPath == null,
        syncGenealogy: !isClanCloudBound,
      );
    }
    final targetPid = updated.effectivePersonId;
    if (targetPid == myPersonId ||
        (isClanCloudBound && targetPid == myClanPersonId)) {
      final updateProfileAvatar =
          avatarChanged && (space == AppSpace.family || !isCloudBound);
      _userProfile = _userProfile.copyWith(
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate ?? '',
        avatarPath: updateProfileAvatar ? updated.avatarPath : null,
        clearAvatar: updateProfileAvatar && updated.avatarPath == null,
      );
      _authAccount = _authAccount.copyWith(
        displayName: updated.name,
        phone: updated.phone,
      );
      if (targetPid == myClanPersonId &&
          myPersonId.isNotEmpty &&
          myPersonId != targetPid) {
        syncPersonFields(personId: myPersonId, fullName: updated.name);
      }
      if (updateProfileAvatar &&
          isClanCloudBound &&
          myClanPersonId.isNotEmpty &&
          !clanRole.isViewer) {
        if (updated.avatarPath == null) {
          _setClanAvatarLocal(
            myClanPersonId,
            null,
            updatePersonIfNoFamily: !isCloudBound,
          );
        } else if (!_isClanStorageRef(updated.avatarPath)) {
          final cid = cloudClanId;
          final media = mediaService;
          if (cid != null && cid.isNotEmpty && media != null) {
            unawaited(_copyProfileAvatarToClan(
              sourceRef: updated.avatarPath!,
              clanId: cid,
              clanPersonId: myClanPersonId,
              media: media,
            ));
          }
        }
      }
    }
    _commit();
    return true;
  }

  bool removeSpaceMember(AppSpace space, String memberId) {
    if (!canRemoveSpaceMember(space, memberId)) return false;
    final current = spaceSettings(space);
    final next = current.members.where((m) => m.id != memberId).toList();
    _spaceSettings[space] = current.copyWith(members: next);
    _syncActiveSpaceInstance();
    if (_actingMemberId == memberId) _actingMemberId = null;
    _commit();
    return true;
  }

  // ==================== GOVERNANCE, ROLES & MEMBER RESOLUTION ====================
  String? _actingMemberId; // null = chính chủ tài khoản (mặc định Quản trị)

  String? get actingMemberId => _actingMemberId;

  void setActingMember(String? memberId) {
    // Đã gắn tài khoản trên server: người dùng máy là chủ tài khoản.
    if (isAnyCloudBound) return;
    _actingMemberId = memberId;
    _commit();
  }

  SpaceMember? _findSpaceMemberById(String id) {
    for (final space in AppSpace.values) {
      for (final m in spaceSettings(space).members) {
        if (m.id == id) return m;
      }
    }
    return null;
  }

  SpaceMember? actingMemberForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.personal) return null;
    final members = spaceSettings(target).members;
    if (target == AppSpace.family && isCloudBound) {
      // Gắn tài khoản trên server: chính là người của tài khoản đó.
      final me = myPersonId;
      for (final m in members) {
        if (m.effectivePersonId == me) return m;
      }
      return null;
    }
    if (target == AppSpace.clan && isClanCloudBound) {
      final uid = _authAccount.cloudUid;
      final cmId = (uid != null && uid.isNotEmpty) ? 'cm_$uid' : null;
      final me = myClanPersonId;
      for (final m in members) {
        if (cmId != null && m.id == cmId) return m;
      }
      for (final m in members) {
        if (me.isNotEmpty && m.effectivePersonId == me) return m;
      }
      return null;
    }
    if (_actingMemberId != null) {
      for (final m in members) {
        if (m.id == _actingMemberId) return m;
      }
      final other = _findSpaceMemberById(_actingMemberId!);
      if (other != null) {
        for (final m in members) {
          if (m.name.toLowerCase() == other.name.toLowerCase()) return m;
        }
        return SpaceMember(
          id: other.id,
          name: other.name,
          relation: other.relation,
          role: other.role,
          accessLevel: other.accessLevel,
          phone: other.phone,
        );
      }
    }
    for (final m in members) {
      if (m.name.toLowerCase() == _userProfile.fullName.toLowerCase()) {
        return m;
      }
    }
    if (_actingMemberId == null) {
      for (final m in members) {
        if (m.accessLevel == SpaceAccessLevel.admin) return m;
      }
    }
    return null;
  }

  /// Name for the greeting: whoever is using the phone now ("Ai đang
  /// dùng máy"), as they are called at home ("Bà Hoa", "Hùng").
  String get greetingName {
    if (_actingMemberId == null) return _userProfile.nickname;
    final parts = actingDisplayName.trim().split(RegExp(r'\s+'));
    if (parts.length <= 1) return actingDisplayName;
    const titles = {
      'ông',
      'bà',
      'bố',
      'mẹ',
      'bé',
      'cô',
      'chú',
      'bác',
      'anh',
      'chị',
      'em',
      'cụ',
      'dì',
      'cậu',
      'thím',
      'mợ'
    };
    return titles.contains(parts.first.toLowerCase())
        ? '${parts.first} ${parts.last}'
        : parts.last;
  }

  String get actingDisplayName {
    if (_actingMemberId == null) return _userProfile.fullName;
    final found = _findSpaceMemberById(_actingMemberId!);
    return found?.name ?? _userProfile.fullName;
  }

  bool get isPreviewingOtherMember => _actingMemberId != null;

  SpaceAccessLevel currentAccessLevel([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.personal) return SpaceAccessLevel.admin;
    if (target == AppSpace.family && isCloudBound) return cloudAccessLevel;
    if (target == AppSpace.clan && isClanCloudBound) {
      return clanAccessLevelOfCloud(_authAccount.cloudClanLevel);
    }
    final member = actingMemberForSpace(target);
    if (member != null) return member.accessLevel;
    return _actingMemberId == null
        ? SpaceAccessLevel.admin
        : SpaceAccessLevel.viewer;
  }

  bool canManageSpace([AppSpace? space]) =>
      currentAccessLevel(space) == SpaceAccessLevel.admin;

  /// Only admins change access levels and hand out duties.
  bool canAssignRoles([AppSpace? space]) =>
      currentAccessLevel(space) == SpaceAccessLevel.admin;

  bool get _isClanAdmin =>
      currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.admin;

  /// The clan duty is the acting person's (admins hold every duty).
  bool hasClanDuty(ClanDuty d) {
    if (_isClanAdmin) return true;
    if (isClanCloudBound) {
      if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
        return false;
      }
      return _authAccount.cloudClanDuties.contains(d.name);
    }
    return actingMemberForSpace(AppSpace.clan)?.hasDuty(d) ?? false;
  }

  /// Clan members holding a duty (admins excluded: they hold all anyway).
  List<SpaceMember> clanDutyHolders(ClanDuty d) =>
      spaceSettings(AppSpace.clan).members.where((m) => m.hasDuty(d)).toList();

  /// Give or take a clan duty (admins only).
  bool setClanDuty(String memberId, ClanDuty d, bool on) {
    if (!canAssignRoles(AppSpace.clan)) return false;
    final m = spaceSettings(AppSpace.clan)
        .members
        .where((x) => x.id == memberId)
        .firstOrNull;
    if (m == null || m.hasDuty(d) == on) return false;
    final next = [...m.duties.where((x) => x != d.name), if (on) d.name];
    return updateSpaceMember(AppSpace.clan, m.copyWith(duties: next));
  }

  /// Branch of a person: from the family tree, else the member note
  /// ("Chi 2").
  String clanBranchOf(String personId) {
    final b = genealogy.findMember(personId)?.branch.trim() ?? '';
    if (b.isNotEmpty) return b;
    for (final m in spaceSettings(AppSpace.clan).members) {
      if (m.effectivePersonId == personId || m.id == personId) {
        final n = RegExp(r'Chi\s*\d+', caseSensitive: false).firstMatch(m.note);
        if (n != null) return n.group(0)!;
      }
    }
    return '';
  }

  /// Branch the acting person edits as a branch editor.
  String get myClanBranch {
    if (isClanCloudBound) return _authAccount.cloudClanBranchKey;
    final m = actingMemberForSpace(AppSpace.clan);
    if (m == null) return '';
    return clanBranchOf(m.effectivePersonId);
  }

  /// "Chi 2 (Thứ)" and "Chi 2" are the same branch.
  static String _normBranch(String b) => branchKeyOf(b);

  /// Admins and the genealogy secretary edit anyone; a branch editor only
  /// people of their own branch.
  bool canEditTreePerson(String personId) {
    if (hasClanDuty(ClanDuty.secretary)) return true;
    if (currentAccessLevel(AppSpace.clan) != SpaceAccessLevel.manager)
      return false;
    final mine = myClanBranch;
    final theirs = clanBranchOf(personId);
    return mine.isNotEmpty &&
        theirs.isNotEmpty &&
        _normBranch(mine) == _normBranch(theirs);
  }

  bool canReviewTreeChange(TreeChangeRequest r) =>
      canEditTreePerson(r.personId);

  /// Claims of a family profile go to the family admins; clan ones to
  /// whoever edits that person's branch.
  bool canReviewClaim(ProfileClaimRequest r) => r.spaceType == AppSpace.clan
      ? canEditTreePerson(r.targetPersonId)
      : canManageMembers(r.spaceType);

  bool canManageMembers([AppSpace? space]) {
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canEditFinance([AppSpace? space]) {
    if ((space ?? _activeSpace) == AppSpace.clan)
      return hasClanDuty(ClanDuty.treasurer);
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canManageVaultBreakGlass([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target != AppSpace.family) return false;
    if (isPreviewingOtherMember) return false;
    final lvl = currentAccessLevel(AppSpace.family);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  static String _normalizeDelegateName(String raw) {
    final stripped = raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '');
    return stripped.trim().toLowerCase();
  }

  bool _isValidEmergencyGrantForActor([DateTime? now]) {
    final at = now ?? hubNow();
    if (!_emergencyGrant.isValidAt(at)) return false;
    final granted = _normalizeDelegateName(_emergencyGrant.grantedToName);
    if (granted.isEmpty) return false;
    final actor = _normalizeDelegateName(actingDisplayName);
    return actor.isNotEmpty && actor == granted;
  }

  bool canAccessSharedVault([AppSpace? space]) {
    final target = space ?? _activeSpace;
    if (target == AppSpace.personal) return true;
    final lvl = currentAccessLevel(target);
    if (lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager) {
      return true;
    }
    return target == AppSpace.family && _isValidEmergencyGrantForActor();
  }

  /// Shows the tree editing tools at all: admins, the secretary and
  /// branch editors (who are then limited by [canEditTreePerson]).
  bool get canEditGenealogy {
    final lvl = currentAccessLevel(AppSpace.clan);
    return lvl == SpaceAccessLevel.admin ||
        lvl == SpaceAccessLevel.manager ||
        hasClanDuty(ClanDuty.secretary);
  }

  /// Whole-tree tools (merge, print book): admins and the secretary.
  bool get canEditWholeTree => hasClanDuty(ClanDuty.secretary);

  /// A claimed member edits their own photo, phone and story, and those of
  /// their young children, without an admin (DEC-006).
  bool canSelfEditTreePerson(String personId) {
    if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return false;
    }
    final me = actorPersonIdFor(AppSpace.clan);
    if (me.isEmpty) return false;
    if (personId == me) return true;
    final m = genealogy.findMember(personId);
    if (m == null || m.parentId != me) return false;
    final year = m.birthYear;
    return year == null || hubNow().year - year < 16;
  }

  // ---- Branch merge (DEC-004) ----
  /// Tree snapshots taken before each merge, kept 30 days for "Hoàn tác".
  final List<Map<String, dynamic>> _mergeSnapshots = [];

  List<({String id, DateTime at, String summary})> get recentMerges {
    _pruneMergeSnapshots();
    return [
      for (final m in _mergeSnapshots)
        (
          id: m['id'] as String,
          at: DateTime.parse(m['atIso'] as String),
          summary: m['summary'] as String,
        ),
    ];
  }

  void _pruneMergeSnapshots([DateTime? now]) {
    final cutoff = (now ?? hubNow()).subtract(const Duration(days: 30));
    _mergeSnapshots.removeWhere(
        (m) => DateTime.parse(m['atIso'] as String).isBefore(cutoff));
  }

  /// Grafts the branch; null while a conflict is unanswered. The sender
  /// becomes a branch editor of the clan when they are in the branch.
  String? applyBranchMerge(MergePlan plan, Map<String, bool> sameAsMatch) {
    final before = genealogy.toJson();
    _suppressGenealogyListener = true;
    final mapped = applyMerge(plan, genealogy, sameAsMatch);
    _suppressGenealogyListener = false;
    if (mapped == null) return null;
    final added = mapped.values.where((v) => v.startsWith('mg_')).length;
    final merged = mapped.length - added;
    final summary = appL10n.branchMergeSummary(
        plan.package.clanName.isEmpty
            ? plan.package.senderName
            : plan.package.clanName,
        added,
        merged);
    final now = hubNow();
    _mergeSnapshots.insert(0, {
      'id': 'merge_${now.microsecondsSinceEpoch}',
      'atIso': now.toIso8601String(),
      'summary': summary,
      'tree': before,
    });
    _pruneMergeSnapshots(now);
    final senderMine = mapped[plan.package.senderId];
    if (senderMine != null) {
      final clan = spaceSettings(AppSpace.clan);
      final idx =
          clan.members.indexWhere((m) => m.effectivePersonId == senderMine);
      if (idx == -1) {
        addSpaceMember(
          AppSpace.clan,
          SpaceMember(
            id: _newUniqueId(
              'mem_merge',
              clan.members.map((m) => m.id),
            ),
            personId: senderMine,
            name: genealogy.findMember(senderMine)?.name ??
                plan.package.senderName,
            relation: 'Thành viên',
            role: 'Phụ trách chi',
            accessLevel: SpaceAccessLevel.manager,
          ),
        );
      } else if (clan.members[idx].accessLevel == SpaceAccessLevel.member ||
          clan.members[idx].accessLevel == SpaceAccessLevel.viewer) {
        updateSpaceMember(
          AppSpace.clan,
          clan.members[idx].copyWith(accessLevel: SpaceAccessLevel.manager),
        );
      }
    }
    logVaultAudit(summary);
    _commit();
    return summary;
  }

  /// Puts the tree back as it was before merge [id] (later edits are lost).
  bool undoBranchMerge(String id) {
    final idx = _mergeSnapshots.indexWhere((m) => m['id'] == id);
    if (idx == -1) return false;
    final tree = _mergeSnapshots[idx]['tree'] as Map<String, dynamic>;
    _suppressGenealogyListener = true;
    genealogy.loadFromJson(tree);
    _suppressGenealogyListener = false;
    _mergeSnapshots.removeRange(0, idx + 1);
    _commit();
    return true;
  }

  final List<TreeChangeRequest> _treeChanges = [];

  List<TreeChangeRequest> get pendingTreeChanges =>
      _treeChanges.where((r) => r.status == 'pending').toList();

  /// Pending tree changes the acting person may decide.
  List<TreeChangeRequest> get reviewableTreeChanges =>
      pendingTreeChanges.where(canReviewTreeChange).toList();

  /// Pending profile claims the acting person may decide.
  List<ProfileClaimRequest> get reviewableClaimRequests =>
      pendingClaimRequests.where(canReviewClaim).toList();

  /// Structure changes from non-admins wait for approval (DEC-006).
  TreeChangeRequest requestTreeChange({
    required String personId,
    required String kind,
    String note = '',
  }) {
    final now = hubNow();
    final req = TreeChangeRequest(
      id: _newUniqueId('tcr', _treeChanges.map((r) => r.id)),
      personId: personId,
      personName: genealogy.findMember(personId)?.name ?? '',
      requesterId: actorPersonIdFor(AppSpace.clan),
      requesterName: actingDisplayName,
      kind: kind,
      note: note.trim(),
      createdAtIso: now.toIso8601String(),
    );
    _treeChanges.insert(0, req);
    _commit();
    return req;
  }

  /// Approving a removal removes the person; other kinds are marked done
  /// after the admin has edited the tree.
  void resolveTreeChange(String id, {required bool approve}) {
    final idx = _treeChanges.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    final req = _treeChanges[idx];
    if (!canReviewTreeChange(req)) return;
    if (approve && req.kind == 'remove') {
      genealogy.removeMember(req.personId);
    }
    _treeChanges[idx] = req.copyWith(status: approve ? 'approved' : 'rejected');
    _commit();
  }

  bool canEditHeritage([AppSpace? space]) {
    if ((space ?? _activeSpace) == AppSpace.clan)
      return hasClanDuty(ClanDuty.rites);
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canDeleteRecords([AppSpace? space]) {
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  /// Returns structured list of selectable people for the given space (no freehand typing!).
  List<MemberCandidate> memberCandidatesForSpace(
    AppSpace space, {
    bool includeClanRelatives = true,
    bool includeDeceased = false,
  }) {
    final list = <MemberCandidate>[];
    final seenNames = <String>{};

    if (space == AppSpace.personal) {
      list.add(MemberCandidate(
        id: 'self',
        name: _userProfile.fullName,
        relation: 'Bản thân',
        phone: _userProfile.phone,
        groupLabel: appL10n.commonPersonal,
        accessLevel: SpaceAccessLevel.admin,
      ));
      seenNames.add(_userProfile.fullName.toLowerCase());
      if (includeClanRelatives) {
        for (final m in spaceSettings(AppSpace.family).members) {
          if (seenNames.add(m.name.toLowerCase())) {
            list.add(MemberCandidate(
              id: m.id,
              name: m.name,
              relation: m.relationSummary,
              phone: m.phone,
              groupLabel: appL10n.commonFamily,
              accessLevel: m.accessLevel,
            ));
          }
        }
      }
      return list;
    }

    // Group 1: Primary space members
    final group1Label = space == AppSpace.family
        ? appL10n.pickerGroupHousehold
        : appL10n.pickerGroupClanMembers;
    for (final m in spaceSettings(space).members) {
      if (seenNames.add(m.name.toLowerCase())) {
        list.add(MemberCandidate(
          id: m.id,
          name: m.name,
          relation: m.relationSummary,
          phone: m.phone,
          groupLabel: group1Label,
          accessLevel: m.accessLevel,
        ));
      }
    }

    // Group 2: Relatives from Genealogy (living, or including ancestors when writing Nếp Nhà)
    if (includeClanRelatives) {
      final group2Label = space == AppSpace.family
          ? appL10n.pickerGroupFamilyTree
          : appL10n.pickerGroupClanTree;
      for (final gm in genealogy.members) {
        if (!includeDeceased && !gm.isAlive) continue;
        if (seenNames.add(gm.name.toLowerCase())) {
          list.add(MemberCandidate(
            id: 'gen_${gm.id}',
            name: gm.name,
            relation: '${gm.relation} • ${gm.branch}',
            phone: gm.phone,
            groupLabel: gm.isAlive ? group2Label : appL10n.pickerGroupAncestors,
            isDeceased: !gm.isAlive,
          ));
        }
      }
    }

    return list;
  }

  /// Resolves the freshest member display name by ID, falling back to stored text.
  String resolveMemberName(String? id, String fallbackName) {
    if (id == null || id.isEmpty) return fallbackName;
    if (id == 'self') return _userProfile.fullName;
    final spaceMem = _findSpaceMemberById(id);
    if (spaceMem != null) return spaceMem.name;
    if (id.startsWith('gen_')) {
      final gm = genealogy.findMember(id.substring(4));
      if (gm != null) return gm.name;
    }
    return fallbackName;
  }

  String resolveMemberNames(List<String> ids, String fallbackText) {
    if (ids.isEmpty) return fallbackText;
    final resolved = <String>[];
    for (final id in ids) {
      final name = resolveMemberName(id, '');
      if (name.isNotEmpty) resolved.add(name);
    }
    return resolved.isEmpty ? fallbackText : resolved.join(', ');
  }

  bool isTaskAssignedToActingMember(HouseholdTask task) {
    final activeName = actingDisplayName.toLowerCase();
    final currentSpaceMember = actingMemberForSpace(task.spaceOwner);
    if (task.assigneeIds.isNotEmpty) {
      if (_actingMemberId == null && task.assigneeIds.contains('self')) {
        return true;
      }
      if (_actingMemberId != null &&
          task.assigneeIds.contains(_actingMemberId)) {
        return true;
      }
      if (currentSpaceMember != null &&
          task.assigneeIds.contains(currentSpaceMember.id)) {
        return true;
      }
      for (final id in task.assigneeIds) {
        if (resolveMemberName(id, '').toLowerCase() == activeName) return true;
      }
      return false;
    }
    return task.assignee.toLowerCase().contains(activeName);
  }

  // ==================== SPACE & NAVIGATION ====================
  AppSpace _activeSpace = AppSpace.family;
  bool _isSeniorMode = false;
  int _currentTabIndex = 0;
  String _backendUrl = 'http://10.0.2.2:3000';

  AppSpace get activeSpace => _activeSpace == AppSpace.clan && !_clanEnabled
      ? AppSpace.family
      : _activeSpace;
  bool get isSeniorMode => _isSeniorMode;
  int get currentTabIndex => _currentTabIndex;
  String get backendUrl => _backendUrl;

  String spaceTitleFor(AppSpace space) {
    final cfg = spaceSettings(space);
    if (space == AppSpace.personal && cfg.name == 'Sổ Cá Nhân') {
      return appL10n.spacePersonalTitleFor(_userProfile.fullName);
    }
    if (space == AppSpace.clan && cfg.clanBranch.isNotEmpty) {
      return '${cfg.name} (${cfg.clanBranch})';
    }
    return cfg.name;
  }

  String get spaceTitle => spaceTitleFor(_activeSpace);

  String get spaceHubNavLabel {
    switch (_activeSpace) {
      case AppSpace.personal:
        return appL10n.commonPersonal;
      case AppSpace.family:
        return appL10n.commonFamily;
      case AppSpace.clan:
        return appL10n.commonClan;
    }
  }

  void setSpace(AppSpace space) {
    _activeSpace = space;
    _commit();
  }

  void setTabIndex(int index) {
    _currentTabIndex = index;
    notifyListeners();
  }

  void toggleSeniorMode([bool? value]) {
    _isSeniorMode = value ?? !_isSeniorMode;
    _commit();
  }

  // ==================== PRIVACY MODE (HIDE MONEY & PHONE) ====================
  bool get isPrivacyMode => _appSettings.privacyModeEnabled;

  void togglePrivacyMode([bool? value]) {
    final next = value ?? !_appSettings.privacyModeEnabled;
    _appSettings = _appSettings.copyWith(privacyModeEnabled: next);
    _commit();
  }

  String maskMoney(String formatted) => maskMoneyText(formatted, isPrivacyMode);

  String maskPhone(String phone) => maskPhoneText(phone, isPrivacyMode);

  // ==================== METHOD A: APP PIN & AUTO-LOCK SESSION ====================
  DateTime? _securityUnlockedUntil;

  bool get isSecuritySessionUnlocked {
    if (_appSettings.autoLockMinutes <= 0) return false;
    final until = _securityUnlockedUntil;
    if (until == null) return false;
    return hubNow().isBefore(until);
  }

  void markSecurityUnlocked() {
    if (_appSettings.autoLockMinutes > 0) {
      _securityUnlockedUntil =
          hubNow().add(Duration(minutes: _appSettings.autoLockMinutes));
    } else {
      _securityUnlockedUntil = null;
    }
    notifyListeners();
  }

  void lockSecurityNow() {
    _securityUnlockedUntil = null;
    notifyListeners();
  }

  bool get needsInitialPinSetup => !_appSettings.vaultPinInitialized;

  /// Thời gian còn phải chờ trước khi được nhập PIN ứng dụng lại.
  Duration get appPinLockRemaining =>
      PinGuard.remaining(_appSettings.pinLockedUntil, hubNow());

  /// Kiểm tra PIN ứng dụng. Khi đang khoá do nhập sai nhiều lần thì luôn trả
  /// `false` và không tính thêm lần sai. Sai thì tăng bộ đếm (lưu trên máy
  /// này, giữ qua lần mở lại app); đúng thì xoá bộ đếm và băm lại PIN kiểu cũ.
  bool verifyAppPin(String input) {
    if (appPinLockRemaining > Duration.zero) return false;
    final stored = _appSettings.vaultPin;
    if (cryptoService.verifyPin(input, stored)) {
      final rehash = cryptoService.pinNeedsRehash(stored);
      if (rehash ||
          _appSettings.pinFailedCount != 0 ||
          _appSettings.pinLockedUntil.isNotEmpty) {
        _appSettings = _appSettings.copyWith(
          vaultPin: rehash ? cryptoService.hashPin(input) : stored,
          pinFailedCount: 0,
          pinLockedUntil: '',
        );
        _commit();
      }
      return true;
    }
    if (input.trim().isEmpty || stored.isEmpty) return false;
    final failed = _appSettings.pinFailedCount + 1;
    _appSettings = _appSettings.copyWith(
      pinFailedCount: failed,
      pinLockedUntil: PinGuard.lockedUntilAfterFailure(failed, hubNow()),
    );
    _commit();
    return false;
  }

  void updateAppPin(String newRawPin) {
    final hashed = cryptoService.hashPin(newRawPin);
    _appSettings = _appSettings.copyWith(
      vaultPin: hashed,
      vaultPinInitialized: true,
      pinFailedCount: 0,
      pinLockedUntil: '',
    );
    _commit();
  }

  void setBackendUrl(String url) {
    _backendUrl = url.trim();
    _commit();
  }

  // ==================== PER-SPACE MODULES (2-TIER GROUPED) ====================
  static List<ModuleMeta> get optionalModulesMeta => [
    ModuleMeta(
      id: OptionalModule.loans,
      title: appL10n.notebookModuleLoans,
      subtitle: appL10n.moduleSubLoans,
      icon: Icons.credit_card_rounded,
      groupTitle: appL10n.notebookGroupFinance,
    ),
    ModuleMeta(
      id: OptionalModule.tasks,
      title: appL10n.moduleTitleTasks,
      subtitle: appL10n.moduleSubTasks,
      icon: Icons.task_alt_rounded,
      groupTitle: appL10n.notebookGroupWork,
    ),
    ModuleMeta(
      id: OptionalModule.plans,
      title: appL10n.moduleTitlePlans,
      subtitle: appL10n.moduleSubPlans,
      icon: Icons.flag_rounded,
      groupTitle: appL10n.notebookGroupWork,
    ),
    ModuleMeta(
      id: OptionalModule.health,
      title: appL10n.moduleTitleHealth,
      subtitle: appL10n.moduleSubHealth,
      icon: Icons.medical_services_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.mealPlan,
      title: appL10n.kitchenMenu,
      subtitle: appL10n.moduleSubMenu,
      icon: Icons.restaurant_menu_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.education,
      title: appL10n.moduleTitleStudy,
      subtitle: appL10n.moduleSubStudy,
      icon: Icons.school_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.shopping,
      title: appL10n.kitchenShopping,
      subtitle: appL10n.moduleSubShopping,
      icon: Icons.shopping_cart_rounded,
      groupTitle: appL10n.notebookGroupLife,
    ),
    ModuleMeta(
      id: OptionalModule.vehicles,
      title: appL10n.moduleTitleVehicles,
      subtitle: appL10n.moduleSubVehicles,
      icon: Icons.directions_car_rounded,
      groupTitle: appL10n.notebookGroupAssetsDocs,
    ),
    ModuleMeta(
      id: OptionalModule.appliances,
      title: appL10n.moduleTitleAppliances,
      subtitle: appL10n.moduleSubAppliances,
      icon: Icons.kitchen_rounded,
      groupTitle: appL10n.notebookGroupAssetsDocs,
    ),
    ModuleMeta(
      id: OptionalModule.heritage,
      title: appL10n.notebookModuleHeritage,
      subtitle: appL10n.moduleSubHeritage,
      icon: Icons.auto_stories_rounded,
      groupTitle: appL10n.notebookGroupKnowledge,
    ),
    ModuleMeta(
      id: OptionalModule.notes,
      title: appL10n.notebookModuleQuickNotes,
      subtitle: appL10n.moduleSubQuickNotes,
      icon: Icons.sticky_note_2_rounded,
      groupTitle: appL10n.notebookGroupKnowledge,
    ),
    ModuleMeta(
      id: OptionalModule.scholarship,
      title: appL10n.moduleTitleScholarship,
      subtitle: appL10n.moduleSubScholarship,
      icon: Icons.emoji_events_rounded,
      groupTitle: appL10n.notebookGroupRoots,
    ),
    ModuleMeta(
      id: OptionalModule.genealogyBook,
      title: appL10n.hubExportPdf,
      subtitle: appL10n.moduleSubPdf,
      icon: Icons.menu_book_rounded,
      groupTitle: appL10n.notebookGroupRoots,
    ),
  ];

  bool isModuleEnabled(OptionalModule module, [AppSpace? space]) {
    final target = space ?? _activeSpace;
    return moduleAvailableIn(module, target) &&
        spaceSettings(target).isModuleEnabled(module);
  }

  /// Title and subtitle of a module as worded for [space].
  static ({String title, String subtitle}) moduleWording(
      ModuleMeta m, AppSpace space) {
    if (m.id == OptionalModule.tasks) {
      return switch (space) {
        AppSpace.personal => (
            title: appL10n.notebookModuleTodo,
            subtitle: appL10n.moduleSubTodoPersonal
          ),
        AppSpace.family => (
            title: appL10n.notebookModuleChores,
            subtitle: appL10n.moduleSubChoresFamily
          ),
        AppSpace.clan => (
            title: appL10n.notebookModuleClanTasks,
            subtitle: appL10n.moduleSubClanTasks
          ),
      };
    }
    return (title: m.title, subtitle: m.subtitle);
  }

  /// Modules that can be switched in [space], in settings order.
  static List<ModuleMeta> modulesFor(AppSpace space) => [
        for (final m in optionalModulesMeta)
          if (moduleAvailableIn(m.id, space)) m,
      ];

  void toggleModule(OptionalModule module, bool enabled, [AppSpace? space]) {
    final target = space ?? _activeSpace;
    final current = spaceSettings(target);
    final nextMap = Map<OptionalModule, bool>.from(current.enabledModules)
      ..[module] = enabled;
    _spaceSettings[target] = current.copyWith(enabledModules: nextMap);
    _commit();
  }

  // ==================== VIỆC NHÀ & VIỆC CẦN LÀM ====================
  static String _todayDdMmYyyy() {
    final n = hubNow();
    return '${n.day.toString().padLeft(2, '0')}/${n.month.toString().padLeft(2, '0')}/${n.year}';
  }

  final List<HouseholdTask> _tasks = [];

  static int _taskAlarmId(String taskId) =>
      700000000 + (taskId.hashCode & 0x0FFFFFFF);

  // ==================== KẾ HOẠCH & DỰ ÁN ====================
  final List<FamilyPlan> _plans = [];

  /// Plan from a ready-made checklist (DEC-012). The giỗ checklist ends on
  /// the next giỗ in my scope when there is one.
  /// Due day of step [i]: from the template's "days before" when given,
  /// else spread evenly from start to the day of the event.
  static DateTime _templateStepDue(
      PlanTemplate t, int i, DateTime start, DateTime end) {
    if (t.daysBefore.length == t.steps.length) {
      final d = end.subtract(Duration(days: t.daysBefore[i]));
      return d.isBefore(start) ? start : d;
    }
    final n = t.steps.length;
    if (n <= 1) return end;
    final span = end.difference(start).inDays;
    return start.add(Duration(days: (span * i / (n - 1)).round()));
  }

  // ==================== NẾP NHÀ (BÀI VIẾT VĂN CÚNG, GIA PHONG, KINH NGHIỆM) ====================
  final List<HeritageArticle> _heritageArticles = [];

  /// The specific occasion key of a calendar item, if it is one event.
  static String? specificOccasionKey(UnifiedCalendarItem item) {
    if (item.id.startsWith('u_anniv_')) return 'anniv:${item.sourceId}';
    if (item.id.startsWith('u_ev_')) return 'event:${item.sourceId}';
    return null;
  }

  /// Whether a văn khấn fits the item: giỗ, the lunar/holiday markers
  /// that carry one, and own events with a rite in their name. A meal or a
  /// trip is not one.
  static bool isRitualCalendarItem(UnifiedCalendarItem item) {
    if (item.sourceType == CalendarSourceType.anniversary) return true;
    if (item.heritageKeyword != null) return true;
    if (item.id.startsWith('u_ev_')) return isRitualTitle(item.title);
    return false;
  }

  // ==================== NHỊP CẦU YÊU THƯƠNG (TỰ ĐỘNG TÍNH TOÁN - CARE ENGINE) ====================
  final Map<String, String> _careLastContactedIso = {};
  final Map<String, String> _careSnoozedUntilIso = {};
  final Set<String> _careMutedPersonIds = {};
  final Map<String, WeatherSnapshot> _provinceWeather = {};
  double? _lastUserLat;
  double? _lastUserLng;

  // Where the user is right now (GPS, when allowed) — separate from the
  // profile province (home), which the family relies on and is never
  // overwritten by travel.
  WeatherSnapshot? _hereWeather;
  String? _hereProvince;
  DateTime? _lastLocationRefresh;

  /// Nearest province centre to a GPS point (for the place name).
  static VietnamProvince nearestProvince(double lat, double lng) {
    VietnamProvince best = VietnamLocationCatalog.provinces.first;
    var bestD = double.infinity;
    for (final p in VietnamLocationCatalog.provinces) {
      final d = (p.lat - lat) * (p.lat - lat) + (p.lng - lng) * (p.lng - lng);
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  final List<LoveMessage> _loveMessages = [];

  /// Refreshes device GPS & Open-Meteo real weather for member provinces in the background.
  Future<void> refreshLocationAndWeather({
    bool requestPermissionIfNeeded = false,
  }) async {
    _lastLocationRefresh = hubNow();
    // Location is only read once the user said yes (DEC-028); the OS prompt
    // is shown only from the one-time sheet or the Settings switch.
    final loc = locationEnabled
        ? await LocationWeatherService.getCurrentPositionSafe(
            requestPermissionIfNeeded: requestPermissionIfNeeded,
          )
        : null;
    if (loc != null) {
      _lastUserLat = loc.lat;
      _lastUserLng = loc.lng;
      // Weather for where the phone actually is; follows the user when they
      // travel to another province.
      _hereProvince = nearestProvince(loc.lat, loc.lng).name;
      final here =
          await LocationWeatherService.fetchWeatherForCoords(loc.lat, loc.lng);
      if (here != null) _hereWeather = here;
    }

    final targetProvinces = <String>{};
    for (final sp in [AppSpace.family, AppSpace.clan]) {
      for (final m in spaceSettings(sp).members) {
        if (m.province.trim().isNotEmpty)
          targetProvinces.add(m.province.trim());
      }
    }
    for (final gm in genealogy.members) {
      if (gm.isAlive && gm.province.trim().isNotEmpty) {
        targetProvinces.add(gm.province.trim());
      }
    }

    var changed = loc != null;
    for (final provName in targetProvinces) {
      final prov = VietnamLocationCatalog.findByText(provName);
      if (prov == null) continue;
      final snap = await LocationWeatherService.fetchWeatherForCoords(
          prov.lat, prov.lng);
      if (snap != null) {
        _provinceWeather[prov.name] = snap;
        changed = true;
      }
    }
    if (changed) {
      _invalidateComputedCaches();
      notifyListeners();
    }
  }

  /// Injects a deterministic weather snapshot for a province (used in tests).
  void setProvinceWeatherForTest(String provinceName, WeatherSnapshot snap) {
    final prov = VietnamLocationCatalog.findByText(provinceName);
    _provinceWeather[prov?.name ?? provinceName] = snap;
    _invalidateComputedCaches();
    notifyListeners();
  }

  void setUserLocationForTest(double lat, double lng) {
    _lastUserLat = lat;
    _lastUserLng = lng;
    _invalidateComputedCaches();
    notifyListeners();
  }

  /// Từ đầu của quan hệ, viết thường, giữ dấu: "Bà nội" -> "bà",
  /// "Con gái" -> "con". So nguyên từ, không dùng contains (trước đây
  /// "con gái" bị nhận nhầm là "cô", "chồng" thành "ông").
  static String _relHead(String relation) {
    final t = normalizeVietnameseNfc(relation).toLowerCase().trim();
    if (t.isEmpty) return '';
    return t.split(RegExp(r'\s+')).first;
  }

  static const _elderHeads = {
    'bố', 'cha', 'ba', 'mẹ', 'má', 'ông', 'bà', 'bác', 'chú', 'cô', 'dì',
    'cậu', 'mợ', 'thím', 'dượng', 'trưởng',
  };

  static bool _isElderOrExtendedRelation(String relation) =>
      _elderHeads.contains(_relHead(relation));

  static bool _isFemaleRelation(String relation) {
    final head = _relHead(relation);
    if (const {'vợ', 'mẹ', 'má', 'bà', 'chị', 'cô', 'dì', 'mợ', 'thím'}
        .contains(head)) {
      return true;
    }
    final r = normalizeVietnamese(relation);
    return r.contains('con gai') ||
        r.contains('em gai') ||
        r.contains('chau gai') ||
        r.contains('con dau');
  }

  static bool _isChildRelation(String relation) {
    final head = _relHead(relation);
    return head == 'con' || head == 'cháu';
  }

  @visibleForTesting
  static ({String selfPronoun, String targetCall, String you, String a})
      kinshipPronounsForTest(String relation, String name,
              {PersonGender? selfGender}) =>
          _kinshipPronouns(relation, name, selfGender: selfGender);

  @visibleForTesting
  static bool isElderRelationForTest(String relation) =>
      _isElderOrExtendedRelation(relation);

  /// Cách xưng hô khi nhắn cho một người thân.
  /// [targetCall]: lời gọi đầu câu ("Mẹ Lan", "Vy"); [you]: ngôi thứ hai
  /// trong câu ("mẹ", "con"); [a]: " ạ" khi nhắn người lớn hơn mình.
  static ({String selfPronoun, String targetCall, String you, String a})
      _kinshipPronouns(
    String relation,
    String name, {
    PersonGender? selfGender,
  }) {
    final head = _relHead(relation);
    final parts = name.trim().split(RegExp(r'\s+'));
    final shortName = parts.isEmpty ? name : parts.last;
    String cap(String w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1);
    ({String selfPronoun, String targetCall, String you, String a}) elder(
            String self, String kin) =>
        (selfPronoun: self, targetCall: '${cap(kin)} $shortName', you: kin, a: ' ạ');
    switch (head) {
      case 'mẹ':
      case 'má':
      case 'bố':
      case 'cha':
      case 'ba':
        return elder('con', head);
      case 'ông':
      case 'bà':
      case 'bác':
      case 'chú':
      case 'cô':
      case 'dì':
      case 'cậu':
      case 'mợ':
      case 'thím':
      case 'dượng':
        return elder('cháu', head);
      case 'trưởng':
        return elder('cháu', 'bác');
      case 'anh':
      case 'chị':
        return elder('em', head);
      case 'vợ':
        return (selfPronoun: 'anh', targetCall: shortName, you: 'em', a: '');
      case 'chồng':
        return (selfPronoun: 'em', targetCall: shortName, you: 'anh', a: '');
      case 'em':
        return (
          selfPronoun: selfGender == PersonGender.female ? 'chị' : 'anh',
          targetCall: shortName,
          you: 'em',
          a: '',
        );
      case 'con':
        return (
          selfPronoun: switch (selfGender) {
            PersonGender.male => 'bố',
            PersonGender.female => 'mẹ',
            _ => 'bố mẹ',
          },
          targetCall: shortName,
          you: 'con',
          a: '',
        );
      case 'cháu':
        return (selfPronoun: 'mình', targetCall: shortName, you: 'cháu', a: '');
    }
    return (selfPronoun: 'mình', targetCall: name, you: shortName, a: '');
  }

  // ==================== v12 NOTIFICATIONS, INBOX, MESSAGING & RSVP ====================
  final List<HubNotification> _savedNotifications = [];
  final Set<String> _readNotificationIds = {};
  final Set<String> _archivedNotificationIds = {};
  final Map<String, String> _snoozedNotificationUntilIso = {};

  final List<FamilyMessage> _familyMessages = [];

  final List<EventInvitation> _invitations = [];

  final List<EventRsvp> _eventRsvps = [];

  int _inboxCacheRevision = -1;
  bool? _inboxCacheCanAccessVault;
  String? _inboxCacheTimeKey;
  List<HubNotification>? _cachedInboxNotifications;

  static const Duration notificationRetention = Duration(days: 30);
  static const int maxSavedNotifications = 100;
  static const int maxNotificationStateIds = 300;

  /// "Hôm nay, 09:15", "Hôm qua, 20:30", "03/12, 08:00", "03/12/2025":
  /// worked out from when it was sent, so yesterday's message does not
  /// still say "Hôm nay".
  static String messageTimeLabel(FamilyMessage m, {DateTime? now}) {
    final at = DateTime.tryParse(m.createdAtIso);
    if (at == null) return m.timeLabel;
    final t = now ?? hubNow();
    final days = DateTime(t.year, t.month, t.day)
        .difference(DateTime(at.year, at.month, at.day))
        .inDays;
    String two(int x) => x.toString().padLeft(2, '0');
    final hm = '${two(at.hour)}:${two(at.minute)}';
    if (days == 0) return appL10n.notifTimeToday(hm);
    if (days == 1) return appL10n.notifTimeYesterday(hm);
    if (at.year == t.year) return '${two(at.day)}/${two(at.month)}, $hm';
    return '${two(at.day)}/${two(at.month)}/${at.year}';
  }

  /// "Thứ Năm 03/12/2026 · 25/10 âm"
  static String invitationDateLabel(DateTime d) {
    final lunar =
        VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(d));
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return appL10n.invitationDateFull(
        weekdayName(d.weekday), '$dd/$mm/${d.year}', lunar.shortLabel);
  }

  // ==================== MEDICINE & LOCAL ALARMS ====================
  final List<MedicineDose> _medicineDoses = [];

  /// Minutes after the dose time before it counts as forgotten.
  static const medMissedAfterMinutes = 60;

  final List<MedTake> _medTakes = [];

  // ==================== BẾP NHÀ: MENU, DISHES, SHOPPING ====================
  /// Dishes the family cooks, each with its ingredients.
  final List<KitchenDish> _dishes = [];

  /// Menu by day ('yyyy-mm-dd') then meal ('sang' | 'trua' | 'toi').
  final Map<String, Map<String, List<String>>> _menu = {};

  /// Meals shown in the menu; dinner by default.
  final List<String> _mealSlots = ['toi'];

  final List<ShoppingItem> _shoppingList = [];

  // ==================== FINANCES & RECURRING BILLS ====================
  final List<ExpenseRecord> _expenses = [];

  final List<RecurringBill> _recurringBills = [];

  /// Date stored on new records: dd/mm/yyyy.
  static String expenseDateStamp([DateTime? at]) {
    final d = at ?? hubNow();
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  /// Reads the loose dates on records: 'Hôm nay', 'Hôm qua', 'dd/mm' or
  /// 'dd/mm/yyyy'. A 'dd/mm' later than next month is taken as last year.
  static DateTime parseExpenseDate(String raw, [DateTime? now]) {
    final today = now ?? hubNow();
    final base = DateTime(today.year, today.month, today.day);
    final t = raw.trim().toLowerCase();
    if (t.isEmpty || t == 'hôm nay') return base;
    if (t == 'hôm qua') return base.subtract(const Duration(days: 1));
    final m = RegExp(r'(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?').firstMatch(t);
    if (m == null) return base;
    final day = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    if (m.group(3) != null) {
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      return DateTime(y, month, day);
    }
    final guess = DateTime(today.year, month, day);
    return guess.isAfter(base.add(const Duration(days: 31)))
        ? DateTime(today.year - 1, month, day)
        : guess;
  }

  /// Per-category monthly budgets, by space (DEC-011).
  final Map<String, Map<String, int>> _categoryBudgets = {};

  static ParsedQuickExpense? parseQuickExpense(String messageText) {
    final trimmed = messageText.trim();
    if (trimmed.isEmpty) return null;

    final amountRegex = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(k|nghìn|nghin|tr|triệu|trieu|đ|d|vnd)?\b',
      caseSensitive: false,
    );
    final match = amountRegex.firstMatch(trimmed);
    if (match == null) return null;

    final rawNum = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (rawNum == null || rawNum <= 0) return null;

    final unit = (match.group(2) ?? '').toLowerCase();
    int amount;
    if (unit == 'k' || unit == 'nghìn' || unit == 'nghin') {
      amount = (rawNum * 1000).round();
    } else if (unit == 'tr' || unit == 'triệu' || unit == 'trieu') {
      amount = (rawNum * 1000000).round();
    } else {
      amount = rawNum.round();
    }

    final familyRegex = RegExp(
      r'\b(quy chung|quỹ chung|gia dinh|gia đình|chung)\b',
      caseSensitive: false,
    );
    final isFamily = familyRegex.hasMatch(trimmed);
    // "hôm qua" / "hôm kia" date the spending back.
    final low = trimmed.toLowerCase();
    final daysAgo =
        low.contains('hôm kia') ? 2 : (low.contains('hôm qua') ? 1 : 0);

    var description = trimmed
        .replaceFirst(match.group(0)!, '')
        .replaceAll(familyRegex, '')
        .replaceAll(RegExp(r'hôm (qua|kia)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (description.isEmpty) {
      description = appL10n.financeQuickExpenseDefault;
    }

    return ParsedQuickExpense(
      amount: amount,
      description: description,
      isFamily: isFamily,
      daysAgo: daysAgo,
    );
  }

  // ==================== LOANS ====================
  final List<LoanRecord> _loans = [];

  // ==================== CARE, ASSETS, GOLDEN BOARD (Đợt 2 nấc 2c) ====================
  final List<MedicalVisit> _medicalVisits = [];
  final List<MedicineStock> _medicineStocks = [];
  final List<VitalReading> _vitals = [];
  final Map<String, List<String>> _dietTags = {};
  final List<ClassSchedule> _classSchedules = [];
  final List<MaintenanceLog> _maintenanceLogs = [];
  final List<HomeAppliance> _appliances = [];
  final List<ScholarshipSubmission> _scholarshipSubmissions = [];

  /// "Còn 300 km" / "Còn 5 ngày" / "Đã quá mốc…", whichever is closer.
  static String serviceDueText(MaintenanceLog log, int kmLeft, int? daysLeft) {
    final byKm = log.nextKm > 0;
    if ((byKm && kmLeft <= 0) || (daysLeft != null && daysLeft < 0)) {
      return byKm && kmLeft <= 0
          ? appL10n.serviceOverKm(formatKm(log.nextKm))
          : appL10n.serviceOverDate(log.nextDate);
    }
    if (byKm && daysLeft != null) {
      return appL10n.serviceDueKmOrDate(formatKm(kmLeft), log.nextDate);
    }
    if (byKm) return appL10n.vehicleKmLeft(formatKm(kmLeft));
    if (daysLeft != null) return appL10n.serviceDueDate(log.nextDate);
    return '';
  }

  static String deadlineText(AssetDeadline d) {
    final date = formatDdMmYyyy(d.date);
    if (d.daysLeft < 0) return appL10n.deadlineOverdue(-d.daysLeft, date);
    if (d.daysLeft == 0) return appL10n.deadlineToday(date);
    return appL10n.deadlineInDays(d.daysLeft, date);
  }

  static String formatKm(int km) {
    final d = km.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) b.write('.');
      b.write(d[i]);
    }
    return '${km < 0 ? '-' : ''}$b';
  }

  // --- Học tập (Gia đình)
  final List<StudentProfile> _studentProfiles = [];
  final List<TermResult> _termResults = [];
  final List<SchoolFee> _schoolFees = [];

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _calendarDayDiff(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays;

  static DateTime addMonths(DateTime d, int months) {
    final y = d.year + (d.month - 1 + months) ~/ 12;
    final m = (d.month - 1 + months) % 12 + 1;
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d.day > last ? last : d.day);
  }

  final List<ApplianceRepair> _applianceRepairs = [];

  // --- Sổ Vàng Khuyến Học
  final List<ScholarshipRound> _scholarshipRounds = [];

  Future<void>? _promotingLocalMedia;
  bool _promoteLocalMediaAgain = false;
  CloudMediaService? _pendingPromoteMedia;

  // ==================== TIỆN ÍCH (Today mini apps) ====================
  final List<SplitRecord> _splits = [];
  final List<String> _wheelOptions = [];

  // ==================== CLAN FUND BY CAMPAIGN (DEC-008) ====================
  final List<FundCampaign> _fundCampaigns = [];
  final List<FundEntry> _fundEntries = [];
  FundAccount _fundAccount = const FundAccount();

  static final math.Random _fundIdRandom = math.Random.secure();
  static const _fundIdChars = '0123456789abcdefghijklmnopqrstuvwxyz';

  String _newUniqueId(
    String prefix, [
    Iterable<String> existingIds = const [],
  ]) {
    final existing =
        existingIds is Set<String> ? existingIds : existingIds.toSet();
    while (true) {
      final us = hubNow().microsecondsSinceEpoch;
      final suffix = String.fromCharCodes([
        for (var i = 0; i < 6; i++)
          _fundIdChars.codeUnitAt(_fundIdRandom.nextInt(_fundIdChars.length)),
      ]);
      final id = '${prefix}_${us}_$suffix';
      if (!existing.contains(id)) return id;
    }
  }

  String newUniqueId(
    String prefix, [
    Iterable<String> existingIds = const [],
  ]) =>
      _newUniqueId(prefix, existingIds);

  /// Marks money carried from another campaign (not a person).
  static const fundCarryId = 'carry';

  // ==================== VAULT & EMERGENCY ACCESS ====================
  final List<VaultDocument> _vaultDocs = [];

  final List<VaultAuditEntry> _vaultAuditLogs = [];

  EmergencyBreakGlassGrant _emergencyGrant = EmergencyBreakGlassGrant(
    grantedToName: '',
    grantedToRelation: '',
    active: false,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
  );

  static const List<int> _vaultRemindDays = [...docExpiryRemindDays, 0];

  static int _vaultAlarmId(String docId, int daysBefore) =>
      1200000000 + ((docId.hashCode ^ daysBefore) & 0x0FFFFFFF);

  static String _vaultReminderPayload(String docId) => jsonEncode({
        'type': 'vault',
        'space': 'personal',
        'targetId': docId,
        'familyId': '',
        'clanId': '',
        'alertId': '',
      });

  bool configureEmergencyBreakGlass({
    required String grantedToName,
    required String grantedToRelation,
    required bool active,
    required Duration duration,
  }) {
    if (!canManageVaultBreakGlass(AppSpace.family)) return false;
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: grantedToName,
      grantedToRelation: grantedToRelation,
      active: active,
      expiresAt: hubNow().add(duration),
    );
    logVaultAudit(active
        ? appL10n.vaultAuditBreakGlassOn(grantedToName, duration.inHours)
        : appL10n.vaultAuditBreakGlassOff);
    return true;
  }

  /// Nâng cấp an toàn toàn bộ tệp giấy tờ Két từ v1 lên v2 (AES-256-GCM):
  /// ghi tệp v2 tách biệt -> đọc lại xác minh -> lưu bền vững state & DEK -> chỉ sau đó mới xoá v1.
  Future<VaultMigrationReport> migrateVaultV1ToV2({
    required Uint8List dek,
    bool persistDekToKeyStorage = true,
  }) async {
    final docsToMigrate = <VaultMigratableDocument>[
      for (final doc in _vaultDocs)
        VaultMigratableDocument(
          docId: doc.id,
          mainAttachment: doc.hasEncryptedAttachment
              ? VaultFileRefPair(
                  fileRef: doc.encryptedFilePath!,
                  ivBase64: doc.ivBase64!,
                )
              : null,
          pageAttachments: [
            for (var i = 0;
                i < doc.pagePaths.length && i < doc.pageIvs.length;
                i++)
              VaultFileRefPair(
                fileRef: doc.pagePaths[i],
                ivBase64: doc.pageIvs[i],
              ),
          ],
        ),
    ];

    var dekPersisted = false;
    final report = await cryptoService.migrateV1DocumentsToV2(
      documents: docsToMigrate,
      dek: dek,
      onDocumentUpdated: (migrated) async {
        final idx = _vaultDocs.indexWhere((d) => d.id == migrated.docId);
        if (idx == -1) return;
        final previous = _vaultDocs[idx];
        final updated = previous.copyWith(
          encryptedFilePath: migrated.mainAttachment?.fileRef,
          ivBase64: migrated.mainAttachment?.ivBase64,
          pagePaths: [
            for (final p in migrated.pageAttachments) p.fileRef,
          ],
          pageIvs: [
            for (final p in migrated.pageAttachments) p.ivBase64,
          ],
        );
        _vaultDocs[idx] = updated;
        var wroteStorage = false;
        try {
          await storage.writeJson(_activeStorageKey, toJson());
          wroteStorage = true;
          if (!dekPersisted) {
            await cryptoService.setActiveDek(
              dek,
              persist: persistDekToKeyStorage,
            );
            dekPersisted = true;
          }
        } catch (_) {
          _vaultDocs[idx] = previous;
          if (wroteStorage) {
            try {
              await storage.writeJson(_activeStorageKey, toJson());
            } catch (_) {}
          }
          rethrow;
        }
        _invalidateComputedCaches();
        notifyListeners();
      },
    );

    if (!dekPersisted) {
      await cryptoService.setActiveDek(dek, persist: persistDekToKeyStorage);
    }
    return report;
  }

  // ==================== HEALTH / VACCINATION ====================
  final List<VaccineShot> _vaccines = [];

  // ==================== VEHICLES ====================
  final List<VehicleRecord> _vehicles = [];

  // ==================== SHARED NOTES ====================
  final List<SharedNote> _sharedNotes = [];

  // ==================== EDUCATION & SCHOLARSHIP FUND ====================
  final List<ExamSchedule> _examSchedules = [];

  final List<ScholarshipAward> _scholarshipAwards = [];

  // ==================== SENIOR SPEED-DIAL CONTACTS ====================
  final List<SeniorContact> _seniorContacts = [];

  // ==================== SOS (DEC-029) ====================
  final List<SosLogEntry> _sosLog = [];

  /// People SOS calls (in order) and texts: the configured list, else the
  /// emergency contact, else the first quick-call contact. Max 3.
  /// "0912 345.678" -> "0912345678"; a leading + is kept. What the phone
  /// dials and what SOS compares.
  static String sosDialable(String phone) {
    final t = phone.trim();
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
    return t.startsWith('+') ? '+$digits' : digits;
  }

  /// Why an SOS number would not work, or null. 115/113/114 are fine.
  static String? sosPhoneProblem(String phone) {
    final d = sosDialable(phone).replaceFirst('+', '');
    if (d.isEmpty) return null;
    if (const {'112', '113', '114', '115'}.contains(d)) return null;
    if (d.length < 9 || d.length > 13)
      return appL10n.sosPhoneTooShort(phone.trim());
    return null;
  }

  /// Age in full years on [now]: exact when the day and month are known
  /// ("dd/mm/yyyy"), else from the year alone. Null when unknown or the
  /// date is in the future.
  static int? ageOn(String? birthDate, int? birthYear, DateTime now) {
    final parts = (birthDate ?? '').split('/');
    final d = parts.length == 3 ? int.tryParse(parts[0]) : null;
    final m = parts.length == 3 ? int.tryParse(parts[1]) : null;
    final y = parts.length == 3 ? int.tryParse(parts[2]) : birthYear;
    final year = y ?? birthYear;
    if (year == null) return null;
    var age = now.year - year;
    if (d != null &&
        m != null &&
        (now.month < m || (now.month == m && now.day < d))) age--;
    return age < 0 ? null : age;
  }

  /// Days until the next birthday from "dd/mm" or "dd/mm/yyyy"; 29/02 is
  /// kept on 28/02 in other years. Null when the date is not valid.
  static int? daysToBirthday(String? date, DateTime now) {
    final parts = (date ?? '').split('/');
    if (parts.length < 2) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (d == null || m == null || m < 1 || m > 12 || d < 1 || d > 31)
      return null;
    final today = DateTime(now.year, now.month, now.day);
    DateTime on(int y) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, d > last ? last : d);
    }

    var next = on(now.year);
    if (next.isBefore(today)) next = on(now.year + 1);
    return _calendarDayDiff(today, next);
  }

  // ==================== UNIFIED CALENDAR AGGREGATOR ====================
  // Only true standalone events are stored here; module deadlines (Vaccines,
  // Vehicles, Exams, Bills, Loans, Genealogy Anniversaries) aggregate live.
  final List<CustomCalendarEvent> _customEvents = [];

  /// Lunar day/month of a death anniversary, with the leap mark when needed.
  static String _lunarDayMonth(ClanMember m) {
    final dm = '${m.deathLunarDay}/${m.deathLunarMonth}';
    return m.deathLunarLeap ? appL10n.lunarShortLeap(dm) : dm;
  }

  static int _eventAlarmId(String id) => 800000000 + (id.hashCode & 0x0FFFFFFF);

  static String formatDdMmYyyy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static DateTime? parseDdMmYyyy(String raw) {
    final match = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(raw);
    if (match == null) return null;
    final d = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    final y = int.tryParse(match.group(3)!);
    if (d == null || m == null || y == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// My direct line: ancestors, their brothers and sisters (cô dì chú bác),
  /// plus the clan founder (Giỗ Tổ).
  Set<String>? _directLineCache;
  int _directLineRev = -1;

  // ==================== BACKUP, RESTORE & RESET ====================
  /// Snapshot of all data, taken just before a delete so the "Hoàn tác"
  /// SnackBar can put everything back exactly as it was.
  String takeUndoSnapshot() => jsonEncode(toJson());

  /// Restores a snapshot from [takeUndoSnapshot].
  ///
  /// [after]: a second snapshot taken right after the action. When the
  /// phone is bound to a family on the server, other phones may have changed
  /// data since the action: then only records that still look exactly as the
  /// action left them go back (see [mergeUndo]); everything else stays.
  /// Without [after], or when not bound, the whole snapshot comes back.
  void restoreUndoSnapshot(String snapshot, {String? after}) {
    if (after == null || !isAnyCloudBound) {
      importBackupJson(snapshot);
      return;
    }
    final Map<String, dynamic> before;
    final Map<String, dynamic> done;
    try {
      before = jsonDecode(snapshot) as Map<String, dynamic>;
      done = jsonDecode(after) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final merged = mergeUndo(
      before: before,
      after: done,
      current: jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>,
    );
    importBackupJson(jsonEncode(merged));
  }

  String exportBackupJson() =>
      const JsonEncoder.withIndent('  ').convert(toJson());

  /// Replaces the data with a backup. A file that is not a Family Hub
  /// backup is refused; one that breaks halfway leaves the data as it was.
  bool importBackupJson(String rawJson) {
    Map<String, dynamic> decoded;
    try {
      final d = jsonDecode(rawJson.trim());
      if (d is! Map<String, dynamic>) return false;
      decoded = d;
    } catch (_) {
      return false;
    }
    if (!decoded.containsKey('spaceSettings') &&
        !decoded.containsKey('authAccount')) {
      return false;
    }
    final before = toJson();
    // Gắn với nhà trên server là việc của máy, không theo bản sao lưu:
    // khôi phục hay hoàn tác không bao giờ gắn hay bỏ gắn tài khoản.
    final cloud = _authAccount;
    try {
      _applyJson(decoded);
      _authAccount = _authAccount.copyWith(clearCloud: true).copyWith(
            cloudUid: cloud.cloudUid,
            cloudFamilyId: cloud.cloudFamilyId,
            cloudPersonId: cloud.cloudPersonId,
            cloudLevel: cloud.cloudLevel,
            cloudClanId: cloud.cloudClanId,
            cloudClanPersonId: cloud.cloudClanPersonId,
            cloudClanLevel: cloud.cloudClanLevel,
            cloudClanDuties: cloud.cloudClanDuties,
            cloudClanBranchKey: cloud.cloudClanBranchKey,
          );
      _commit();
      return true;
    } catch (_) {
      try {
        _applyJson(jsonDecode(jsonEncode(before)) as Map<String, dynamic>);
      } catch (_) {}
      _invalidateComputedCaches();
      notifyListeners();
      return false;
    }
  }

  // ==================== FULL JSON SERIALIZATION ====================
  Map<String, dynamic> toJson() {
    _syncActiveSpaceInstance();
    return {
      'activeSpace': _activeSpace.name,
      'isSeniorMode': _isSeniorMode,
      'backendUrl': _backendUrl,
      'authAccount': _authAccount.toJson(),
      'persons': _persons.values.map((e) => e.toJson()).toList(),
      'spaceInstances': _spaceInstances.map((e) => e.toJson()).toList(),
      'clanEnabled': _clanEnabled,
      'activeSpaceInstanceIds': {
        for (final entry in _activeSpaceInstanceIds.entries)
          entry.key.name: entry.value,
      },
      'spaceInvites': _spaceInvites.map((e) => e.toJson()).toList(),
      'claimRequests': _claimRequests.map((e) => e.toJson()).toList(),
      'savedNotifications': _savedNotifications.map((e) => e.toJson()).toList(),
      'readNotificationIds': _readNotificationIds.toList(),
      'archivedNotificationIds': _archivedNotificationIds.toList(),
      'snoozedNotificationUntilIso': _snoozedNotificationUntilIso,
      'familyMessages': _familyMessages.map((e) => e.toJson()).toList(),
      'eventRsvps': _eventRsvps.map((e) => e.toJson()).toList(),
      'eventInvitations': _invitations.map((e) => e.toJson()).toList(),
      'treeChanges': _treeChanges.map((e) => e.toJson()).toList(),
      'mergeSnapshots': _mergeSnapshots,
      'appSettings': _appSettings.toJson(),
      'userProfile': _userProfile.toJson(),
      'spaceSettings': {
        for (final entry in _spaceSettings.entries)
          entry.key.name: entry.value.toJson(),
      },
      'careLastContactedIso': _careLastContactedIso,
      'careSnoozedUntilIso': _careSnoozedUntilIso,
      'careMutedPersonIds': _careMutedPersonIds.toList(),
      'loveMessages': _loveMessages.map((e) => e.toJson()).toList(),
      'medicineDoses': _medicineDoses.map((e) => e.toJson()).toList(),
      'menu': _menu,
      'mealSlots': _mealSlots,
      'dishes': _dishes.map((e) => e.toJson()).toList(),
      'shoppingList': _shoppingList.map((e) => e.toJson()).toList(),
      'expenses': _expenses.map((e) => e.toJson()).toList(),
      'recurringBills': _recurringBills.map((e) => e.toJson()).toList(),
      'loans': _loans.map((e) => e.toJson()).toList(),
      'categoryBudgets': _categoryBudgets,
      'fundCampaigns': _fundCampaigns.map((e) => e.toJson()).toList(),
      'fundEntries': _fundEntries.map((e) => e.toJson()).toList(),
      'fundAccount': _fundAccount.toJson(),
      'splits': _splits.map((e) => e.toJson()).toList(),
      'wheelOptions': _wheelOptions,
      'medicalVisits': _medicalVisits.map((e) => e.toJson()).toList(),
      'medicineStocks': _medicineStocks.map((e) => e.toJson()).toList(),
      'medTakes': _medTakes.map((e) => e.toJson()).toList(),
      'vitals': _vitals.map((e) => e.toJson()).toList(),
      'dietTags': _dietTags,
      'classSchedules': _classSchedules.map((e) => e.toJson()).toList(),
      'studentProfiles': _studentProfiles.map((e) => e.toJson()).toList(),
      'termResults': _termResults.map((e) => e.toJson()).toList(),
      'schoolFees': _schoolFees.map((e) => e.toJson()).toList(),
      'maintenanceLogs': _maintenanceLogs.map((e) => e.toJson()).toList(),
      'appliances': _appliances.map((e) => e.toJson()).toList(),
      'applianceRepairs': _applianceRepairs.map((e) => e.toJson()).toList(),
      'scholarshipSubmissions':
          _scholarshipSubmissions.map((e) => e.toJson()).toList(),
      'scholarshipRounds': _scholarshipRounds.map((e) => e.toJson()).toList(),
      'vaultDocs': _vaultDocs.map((e) => e.toJson()).toList(),
      'vaultAuditLogs': _vaultAuditLogs.map((e) => e.toJson()).toList(),
      'emergencyGrant': _emergencyGrant.toJson(),
      'vaccines': _vaccines.map((e) => e.toJson()).toList(),
      'vehicles': _vehicles.map((e) => e.toJson()).toList(),
      'sharedNotes': _sharedNotes.map((e) => e.toJson()).toList(),
      'examSchedules': _examSchedules.map((e) => e.toJson()).toList(),
      'scholarshipAwards': _scholarshipAwards.map((e) => e.toJson()).toList(),
      'seniorContacts': _seniorContacts.map((e) => e.toJson()).toList(),
      'sosLog': _sosLog.map((e) => e.toJson()).toList(),
      'customEvents': _customEvents.map((e) => e.toJson()).toList(),
      'tasks': _tasks.map((e) => e.toJson()).toList(),
      'plans': _plans.map((e) => e.toJson()).toList(),
      'heritageArticles': _heritageArticles.map((e) => e.toJson()).toList(),
      'actingMemberId': _actingMemberId,
      'genealogy': genealogy.toJson(),
    };
  }

  /// [partial]: chỉ chạm vào các khoá có trong [j] (dùng cho đồng bộ).
  /// [protectFundEntries]: khi nhận từ xa, sổ quỹ chỉ thêm, không xoá và chỉ
  /// nhận chuyển trạng thái xác nhận `false -> true`.
  void _applyJson(
    Map<String, dynamic> j, {
    bool partial = false,
    bool rebuildPersons = true,
    bool protectFundEntries = false,
    SyncScope? remoteScope,
  }) {
    if (j['activeSpace'] is String) {
      _activeSpace = AppSpace.values.firstWhere(
        (s) => s.name == j['activeSpace'],
        orElse: () => AppSpace.family,
      );
    }
    if (j['isSeniorMode'] is bool) _isSeniorMode = j['isSeniorMode'] as bool;
    if (j['backendUrl'] is String) _backendUrl = j['backendUrl'] as String;
    if (j.containsKey('actingMemberId')) {
      _actingMemberId = j['actingMemberId'] as String?;
    }
    if (j['authAccount'] is Map<String, dynamic>) {
      _authAccount =
          AuthAccount.fromJson(j['authAccount'] as Map<String, dynamic>);
    }

    if (j['appSettings'] is Map<String, dynamic>) {
      _appSettings =
          AppSettings.fromJson(j['appSettings'] as Map<String, dynamic>);
    }
    if (j['userProfile'] is Map<String, dynamic>) {
      final incoming = UserProfileSettings.fromJson(
          j['userProfile'] as Map<String, dynamic>);
      _userProfile = (remoteScope == SyncScope.personal &&
              incoming.email.trim().isEmpty &&
              _userProfile.email.trim().isNotEmpty)
          ? incoming.copyWith(email: _userProfile.email)
          : incoming;
    }

    final defaults = SpaceSettings.createDefaults();
    if (j['spaceSettings'] is Map<String, dynamic>) {
      final rawSpaces = j['spaceSettings'] as Map<String, dynamic>;
      for (final space in AppSpace.values) {
        final rawSpace = rawSpaces[space.name];
        if (rawSpace is Map<String, dynamic>) {
          _spaceSettings[space] =
              SpaceSettings.fromJson(rawSpace, defaults[space]!);
        }
      }
    } else if (j['enabledModules'] is Map<String, dynamic>) {
      // Legacy fallback migration from v1-v4 single enabledModules map
      final mods = j['enabledModules'] as Map<String, dynamic>;
      final currentFam = _spaceSettings[AppSpace.family]!;
      final nextMap = Map<OptionalModule, bool>.from(currentFam.enabledModules);
      for (final m in OptionalModule.values) {
        if (mods[m.name] is bool) nextMap[m] = mods[m.name] as bool;
      }
      _spaceSettings[AppSpace.family] =
          currentFam.copyWith(enabledModules: nextMap);
    }

    if (!partial || j.containsKey('clanEnabled')) {
      _clanEnabled = j['clanEnabled'] as bool? ?? true;
    }
    if (j['spaceInstances'] is List<dynamic>) {
      final rawInstances = j['spaceInstances'] as List<dynamic>;
      if (rawInstances.isNotEmpty) {
        _spaceInstances
          ..clear()
          ..addAll(rawInstances.map((e) {
            final map = e as Map<String, dynamic>;
            return SpaceInstance.fromJson(map, defaults);
          }));
      }
    } else if (!partial) {
      _spaceInstances.clear();
      _initDefaultSpaceInstances();
    }

    if (j['activeSpaceInstanceIds'] is Map<String, dynamic>) {
      final rawActive = j['activeSpaceInstanceIds'] as Map<String, dynamic>;
      for (final sp in AppSpace.values) {
        final id = rawActive[sp.name] as String?;
        if (id != null && id.isNotEmpty) {
          _activeSpaceInstanceIds[sp] = id;
          final found = _spaceInstances.where((s) => s.id == id).toList();
          if (found.isNotEmpty) {
            _spaceSettings[sp] = found.first.settings;
          }
        }
      }
    }

    void loadList<T>(
      String key,
      List<T> target,
      T Function(Map<String, dynamic>) parser,
    ) {
      final raw = j[key] as List<dynamic>?;
      if (raw != null) {
        if (partial) {
          // Đọc hết trước; một bản ghi hỏng thì danh sách cũ còn nguyên.
          final parsed = [
            for (final e in raw) parser(e as Map<String, dynamic>),
          ];
          target
            ..clear()
            ..addAll(parsed);
          return;
        }
        target
          ..clear()
          ..addAll(raw.map((e) => parser(e as Map<String, dynamic>)));
      }
    }

    if (j['persons'] is List<dynamic>) {
      _persons.clear();
      for (final item in j['persons'] as List<dynamic>) {
        final p = PersonRecord.fromJson(item as Map<String, dynamic>);
        _persons[p.id] = p;
      }
    }
    loadList('spaceInvites', _spaceInvites, SpaceInvite.fromJson);
    loadList('claimRequests', _claimRequests, ProfileClaimRequest.fromJson);
    loadList(
        'savedNotifications', _savedNotifications, HubNotification.fromJson);
    if (j['readNotificationIds'] is List<dynamic>) {
      _readNotificationIds
        ..clear()
        ..addAll((j['readNotificationIds'] as List<dynamic>)
            .map((e) => e.toString()));
    }
    if (j['archivedNotificationIds'] is List<dynamic>) {
      _archivedNotificationIds
        ..clear()
        ..addAll((j['archivedNotificationIds'] as List<dynamic>)
            .map((e) => e.toString()));
    }
    if (j['snoozedNotificationUntilIso'] is Map<String, dynamic>) {
      _snoozedNotificationUntilIso
        ..clear()
        ..addAll((j['snoozedNotificationUntilIso'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    if (!partial) {
      pruneNotifications(commit: false);
      loadList('familyMessages', _familyMessages, FamilyMessage.fromJson);
    } else {
      List<FamilyMessage>? nextFamilyMessages;
      if (j.containsKey('familyMessages') && j['familyMessages'] != null) {
        final raw = j['familyMessages'] as List<dynamic>;
        final incoming = [
          for (final e in raw)
            FamilyMessage.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : Map<String, dynamic>.from(e as Map),
            ),
        ];
        final hasDirectInIncoming = !j.containsKey('directMessages') &&
            remoteScope == null &&
            incoming.any((m) => m.channel == MessageChannelType.direct);
        if (hasDirectInIncoming) {
          nextFamilyMessages = incoming;
        } else if (remoteScope == SyncScope.family) {
          nextFamilyMessages = [
            for (final m in incoming)
              if (m.channel != MessageChannelType.direct &&
                  m.channel != MessageChannelType.clanBroadcast)
                m,
            for (final m in _familyMessages)
              if (m.channel == MessageChannelType.direct ||
                  m.channel == MessageChannelType.clanBroadcast)
                m,
          ];
        } else if (remoteScope == SyncScope.clan) {
          nextFamilyMessages = [
            for (final m in incoming)
              if (m.channel == MessageChannelType.clanBroadcast) m,
            for (final m in _familyMessages)
              if (m.channel != MessageChannelType.clanBroadcast) m,
          ];
        } else {
          nextFamilyMessages = [
            for (final m in incoming)
              if (m.channel != MessageChannelType.direct) m,
            for (final m in _familyMessages)
              if (m.channel == MessageChannelType.direct) m,
          ];
        }
      }
      if (j.containsKey('directMessages') && j['directMessages'] != null) {
        final rawDm = j['directMessages'] as List<dynamic>;
        final incomingDm = [
          for (final e in rawDm)
            FamilyMessage.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : Map<String, dynamic>.from(e as Map),
            ),
        ];
        final base = nextFamilyMessages ?? _familyMessages;
        nextFamilyMessages = [
          for (final m in incomingDm)
            if (m.channel == MessageChannelType.direct) m,
          for (final m in base)
            if (m.channel != MessageChannelType.direct) m,
        ];
      }
      if (nextFamilyMessages != null) {
        _familyMessages
          ..clear()
          ..addAll(nextFamilyMessages);
      }
    }
    loadList('eventRsvps', _eventRsvps, EventRsvp.fromJson);
    loadList('eventInvitations', _invitations, EventInvitation.fromJson);
    loadList('treeChanges', _treeChanges, TreeChangeRequest.fromJson);
    if (j['mergeSnapshots'] is List<dynamic>) {
      _mergeSnapshots
        ..clear()
        ..addAll((j['mergeSnapshots'] as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map)));
    }

    if (j['careLastContactedIso'] is Map<String, dynamic>) {
      _careLastContactedIso
        ..clear()
        ..addAll((j['careLastContactedIso'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    if (j['careSnoozedUntilIso'] is Map<String, dynamic>) {
      _careSnoozedUntilIso
        ..clear()
        ..addAll((j['careSnoozedUntilIso'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v.toString())));
    }
    if (j['careMutedPersonIds'] is List<dynamic>) {
      _careMutedPersonIds
        ..clear()
        ..addAll((j['careMutedPersonIds'] as List<dynamic>)
            .map((e) => e.toString()));
    }
    loadList('loveMessages', _loveMessages, LoveMessage.fromJson);
    loadList('medicineDoses', _medicineDoses, MedicineDose.fromJson);
    loadList('dishes', _dishes, KitchenDish.fromJson);
    if (j['mealSlots'] is List && (j['mealSlots'] as List).isNotEmpty) {
      _mealSlots
        ..clear()
        ..addAll([for (final x in j['mealSlots'] as List) x.toString()]);
    }
    if (j['menu'] is Map) {
      _menu
        ..clear()
        ..addAll((j['menu'] as Map).map((day, meals) => MapEntry(
            day.toString(),
            (meals as Map).map((slot, list) => MapEntry(slot.toString(),
                [for (final n in list as List) n.toString()])))));
    } else if (j['weeklyMeals'] is Map) {
      // Older saves: 7 lines "Thứ 2…Chủ Nhật" become this week's dinners.
      final monday = weekStartOf(hubNow());
      const order = [
        'Thứ 2',
        'Thứ 3',
        'Thứ 4',
        'Thứ 5',
        'Thứ 6',
        'Thứ 7',
        'Chủ Nhật'
      ];
      final old = j['weeklyMeals'] as Map;
      _menu.clear();
      for (var i = 0; i < 7; i++) {
        final line = old[order[i]]?.toString() ?? '';
        final names = [
          for (final p in line.split(RegExp(r'\s*(?:\+|,|;)\s*')))
            if (p.trim().isNotEmpty) p.trim()
        ];
        if (names.isNotEmpty) {
          _menu[menuDayKey(monday.add(Duration(days: i)))] = {'toi': names};
        }
      }
    }
    loadList('shoppingList', _shoppingList, ShoppingItem.fromJson);
    loadList('expenses', _expenses, ExpenseRecord.fromJson);
    loadList('recurringBills', _recurringBills, RecurringBill.fromJson);
    loadList('loans', _loans, LoanRecord.fromJson);
    loadList('fundCampaigns', _fundCampaigns, FundCampaign.fromJson);
    loadList('splits', _splits, SplitRecord.fromJson);
    if (j['wheelOptions'] is List) {
      _wheelOptions
        ..clear()
        ..addAll([for (final o in j['wheelOptions'] as List) o.toString()]);
    }
    loadList('medicalVisits', _medicalVisits, MedicalVisit.fromJson);
    loadList('medicineStocks', _medicineStocks, MedicineStock.fromJson);
    loadList('medTakes', _medTakes, MedTake.fromJson);
    loadList('vitals', _vitals, VitalReading.fromJson);
    loadList('classSchedules', _classSchedules, ClassSchedule.fromJson);
    loadList('studentProfiles', _studentProfiles, StudentProfile.fromJson);
    loadList('termResults', _termResults, TermResult.fromJson);
    loadList('schoolFees', _schoolFees, SchoolFee.fromJson);
    loadList('maintenanceLogs', _maintenanceLogs, MaintenanceLog.fromJson);
    loadList('appliances', _appliances, HomeAppliance.fromJson);
    loadList('applianceRepairs', _applianceRepairs, ApplianceRepair.fromJson);
    loadList('scholarshipSubmissions', _scholarshipSubmissions,
        ScholarshipSubmission.fromJson);
    loadList(
        'scholarshipRounds', _scholarshipRounds, ScholarshipRound.fromJson);
    if (j['dietTags'] is Map) {
      _dietTags
        ..clear()
        ..addAll((j['dietTags'] as Map).map((k, v) =>
            MapEntry(k.toString(), [for (final t in v as List) t.toString()])));
    }
    if (protectFundEntries) {
      if (j.containsKey('fundEntries') && j['fundEntries'] != null) {
        final raw = j['fundEntries'] as List<dynamic>;
        final incoming = [
          for (final e in raw)
            FundEntry.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : Map<String, dynamic>.from(e as Map),
            ),
        ];
        _mergeRemoteFundEntries(incoming);
      }
    } else {
      loadList('fundEntries', _fundEntries, FundEntry.fromJson);
    }
    if (j['fundAccount'] is Map) {
      _fundAccount = FundAccount.fromJson(
          Map<String, dynamic>.from(j['fundAccount'] as Map));
    }
    if (j['categoryBudgets'] is Map) {
      _categoryBudgets
        ..clear()
        ..addAll((j['categoryBudgets'] as Map).map((k, v) => MapEntry(
            k.toString(),
            (v as Map)
                .map((c, a) => MapEntry(c.toString(), (a as num).toInt())))));
    }
    loadList('vaultDocs', _vaultDocs, VaultDocument.fromJson);
    loadList('vaultAuditLogs', _vaultAuditLogs, VaultAuditEntry.fromJson);
    if (j['emergencyGrant'] is Map<String, dynamic>) {
      _emergencyGrant = EmergencyBreakGlassGrant.fromJson(
          j['emergencyGrant'] as Map<String, dynamic>);
    }
    loadList('vaccines', _vaccines, VaccineShot.fromJson);
    loadList('vehicles', _vehicles, VehicleRecord.fromJson);
    loadList('sharedNotes', _sharedNotes, SharedNote.fromJson);
    loadList('examSchedules', _examSchedules, ExamSchedule.fromJson);
    loadList(
        'scholarshipAwards', _scholarshipAwards, ScholarshipAward.fromJson);
    loadList('seniorContacts', _seniorContacts, SeniorContact.fromJson);
    loadList('sosLog', _sosLog, SosLogEntry.fromJson);
    loadList('customEvents', _customEvents, CustomCalendarEvent.fromJson);
    loadList('tasks', _tasks, HouseholdTask.fromJson);
    loadList('plans', _plans, FamilyPlan.fromJson);
    loadList('heritageArticles', _heritageArticles, HeritageArticle.fromJson);
    if (j['genealogy'] is Map<String, dynamic>) {
      _suppressGenealogyListener = true;
      genealogy.loadFromJson(j['genealogy'] as Map<String, dynamic>);
      _suppressGenealogyListener = false;
    }
    if (rebuildPersons) {
      _rebuildPersonRegistry(
        preserveExisting: partial || j.containsKey('persons'),
      );
    }
  }

  void _mergeRemoteFundEntries(List<FundEntry> incoming) {
    final existingById = {for (final e in _fundEntries) e.id: e};
    final seen = <String>{};
    final merged = <FundEntry>[];
    for (final inc in incoming) {
      if (!seen.add(inc.id)) continue;
      final old = existingById[inc.id];
      if (old == null) {
        merged.add(inc);
      } else if (!old.confirmed && inc.confirmed) {
        merged.add(old.confirm(inc.confirmedBy));
      } else {
        merged.add(old);
      }
    }
    for (final old in _fundEntries) {
      if (!seen.contains(old.id)) {
        merged.add(old);
      }
    }
    _fundEntries
      ..clear()
      ..addAll(merged);
  }
}

class FamilyHubScope extends InheritedNotifier<FamilyHubState> {
  const FamilyHubScope({
    super.key,
    required FamilyHubState state,
    required super.child,
  }) : super(notifier: state);

  static FamilyHubState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<FamilyHubScope>();
    assert(scope != null, 'No FamilyHubScope found in context');
    return scope!.notifier!;
  }

  static FamilyHubState? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<FamilyHubScope>()
        ?.notifier;
  }
}

String _capitalizeFirst(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
