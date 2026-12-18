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
import '../services/platform_file_share.dart';
import '../storage/local_database.dart';
import '../l10n/app_locale.dart';
import '../sync/clan_permissions.dart';
import '../sync/cloud_member_info.dart';
import '../sync/genealogy_projection.dart';
import '../sync/sync_diff.dart' show mergeUndo;
import '../sync/sync_routes.dart';
import '../theme/seasonal_theme.dart';
import '../utils/date_format.dart';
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
part 'app_state/modules.dart';
part 'app_state/app_lock.dart';
part 'app_state/privacy.dart';
part 'app_state/space_nav.dart';
part 'app_state/governance.dart';
part 'app_state/settings.dart';
part 'app_state/invites.dart';
part 'app_state/onboarding.dart';
part 'app_state/identity.dart';
part 'app_state/deep_links.dart';
part 'app_state/cloud_spaces.dart';
part 'app_state/sync.dart';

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
  bool? _lastNotifPermissionGranted;
  String? _lastAlarmRefreshDayKey;
  Future<void> _alarmRescheduleChain = Future<void>.value();

  static int taskAlarmId(String taskId) =>
      700000000 + (stableAlarmHash(taskId) % 100000000);
  static int eventAlarmId(String id) =>
      800000000 + (stableAlarmHash(id) % 100000000);
  static int instantNotificationId(String id) =>
      900000000 + (stableAlarmHash(id) % 100000000);
  static int foregroundPushNotificationId(String seed) =>
      1000000000 + (stableAlarmHash(seed) % 100000000);
  static int vaultAlarmId(String docId, int daysBefore) =>
      1200000000 + (stableAlarmHash('$docId|$daysBefore') % 200000000);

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

  // Kinship graph, rebuilt only when the tree changes (see kinshipGraph).
  KinshipGraph? _kinshipGraph;
  int _kinshipGraphRevision = -1;

  void _invalidateComputedCaches() {
    _stateRevision++;
    _careCache = null;
    _careCacheRevision = -1;
    _calendarCache.clear();
    _calendarCacheRevision = -1;
  }

  void invalidateLanguageCaches() {
    _invalidateComputedCaches();
    _inboxCacheRevision = -1;
    _inboxCacheTimeKey = null;
    _cachedInboxNotifications = null;
    notifyListeners();
  }

  /// Cập nhật giao diện phụ thuộc đồng hồ (việc quá hạn, lịch hôm nay,
  /// hộp thư nhắc) mà không ghi ổ đĩa hay đẩy đồng bộ.
  void refreshClockDependentViews() {
    _invalidateComputedCaches();
    _inboxCacheRevision = -1;
    _inboxCacheTimeKey = null;
    _cachedInboxNotifications = null;
    notifyListeners();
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
          dueDate: formatDdMmYyyy(hubNow()),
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
          dueDate: formatDdMmYyyy(hubNow()),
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
          dueDate: formatDdMmYyyy(hubNow()),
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
          dueDate: formatDdMmYyyy(hubNow()),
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
            menuDayKey(DateTime(monday.year, monday.month, monday.day + i)): {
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
        await _rescheduleAllRealAlarms();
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

  static const String _alarmTimeZoneKey = 'alarm_time_zone';
  static String _dayKeyOf(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// Đặt lại mọi nhắc trên máy, ví dụ sau khi đổi ngôn ngữ (chữ nhắc đổi
  /// theo) hoặc múi giờ (DEC-041).
  Future<void> refreshDeviceAlarms() async {
    if (!_hydrated || isExploreMode || needsOnboarding) return;
    await _rescheduleAllRealAlarms();
  }

  /// Kiểm tra khi quay lại app: nếu người dùng vừa bật quyền thông báo trong
  /// Cài đặt hệ thống hoặc đã sang ngày mới thì đặt lại các nhắc trên máy.
  Future<void> refreshDeviceAlarmsOnResume({
    bool forceDayRefresh = false,
  }) async {
    if (!_hydrated || isExploreMode || needsOnboarding) return;
    var hasPerm = false;
    try {
      hasPerm = await alarmService.hasNotificationPermission();
    } catch (_) {
      hasPerm = false;
    }
    final prevPerm = _lastNotifPermissionGranted;
    _lastNotifPermissionGranted = hasPerm;
    final todayKey = _dayKeyOf(hubNow());
    final permissionNewlyGranted = prevPerm == false && hasPerm;
    final dayChanged =
        _lastAlarmRefreshDayKey != null && _lastAlarmRefreshDayKey != todayKey;
    if (permissionNewlyGranted || dayChanged || forceDayRefresh) {
      await refreshDeviceAlarms();
    } else {
      _lastAlarmRefreshDayKey ??= todayKey;
    }
  }

  /// Máy đổi múi giờ từ lần đặt nhắc trước (ví dụ bay ra nước ngoài): đặt lại
  /// các nhắc để kêu theo giờ nơi đang ở. Gọi khi mở app và khi quay lại app.
  Future<void> syncAlarmTimeZone() async {
    if (!_hydrated || isExploreMode) return;
    if (_lastNotifPermissionGranted == null) {
      try {
        _lastNotifPermissionGranted =
            await alarmService.hasNotificationPermission();
      } catch (_) {}
    }
    final name = await alarmService.refreshTimeZone();
    if (name == null) return;
    Map<String, dynamic>? saved;
    try {
      saved = await storage.readJson(_alarmTimeZoneKey);
    } catch (_) {}
    if (saved?['name'] == name) return;
    try {
      await storage.writeJson(_alarmTimeZoneKey, {'name': name});
    } catch (_) {}
    await refreshDeviceAlarms();
  }

  Future<void> _rescheduleAllRealAlarms() {
    if (isExploreMode) return Future<void>.value();
    final next = _alarmRescheduleChain.then((_) => _runRescheduleAllRealAlarms());
    _alarmRescheduleChain = next.catchError((Object _) {});
    return next;
  }

  Future<void> _runRescheduleAllRealAlarms() async {
    if (isExploreMode) return;
    _lastAlarmRefreshDayKey = _dayKeyOf(hubNow());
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
        final newlyGranted = _lastNotifPermissionGranted == false;
        _notificationPermissionRequested = true;
        _lastNotifPermissionGranted = true;
        if (newlyGranted) {
          unawaited(refreshDeviceAlarms());
          onNotificationPermissionGranted?.call();
        }
        return true;
      }
      if (!force && _notificationPermissionRequested) return false;
      _notificationPermissionRequested = true;
      final granted = await alarmService.requestNotificationPermission();
      _lastNotifPermissionGranted = granted;
      if (granted) {
        unawaited(refreshDeviceAlarms());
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
    _lastNotifPermissionGranted = null;
    _lastAlarmRefreshDayKey = null;
    _securityUnlockedUntil = null;
    _securityLockEpoch++;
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
    if (partial.containsKey('medTakes') ||
        partial.containsKey('medicineDoses')) {
      _reconcileMedicineDosesWithTakes();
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

  bool _cloudSessionExpired = false;

  void setCloudSessionExpired(bool value) {
    if (_cloudSessionExpired == value) return;
    _cloudSessionExpired = value;
    notifyListeners();
  }

  String? _accountPhotoUrl;
  Future<void>? _accountPhotoImport;

  /// Tăng mỗi khi dọn sạch tài khoản trên máy (đăng xuất); việc tải ảnh
  /// đang dở của tài khoản trước sẽ bị bỏ.
  int _accountEpoch = 0;

  void syncFromFirebaseUser(AuthUser? user) {
    if (user == null || isExploreMode) return;
    if ((isAnyCloudBound || !needsOnboarding) &&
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

  /// Mức hiển thị trong danh sách thành viên của một mức trên server.
  /// 'senior' (người cần chăm sóc) hiện như "Chỉ xem".
  static SpaceAccessLevel displayLevelOfCloud(String level) => switch (level) {
        'admin' => SpaceAccessLevel.admin,
        'senior' => SpaceAccessLevel.viewer,
        _ => SpaceAccessLevel.member,
      };

  static bool _isFamilyStorageRef(String? ref) =>
      isStorageRef(ref) && extractStoragePath(ref!).startsWith('families/');

  static bool _isClanStorageRef(String? ref) =>
      isStorageRef(ref) && extractStoragePath(ref!).startsWith('clans/');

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

  /// Như [_commit] nhưng không phát [localChanges].
  void _changedWithoutSync() {
    _syncActiveSpaceInstance();
    _invalidateComputedCaches();
    _schedulePersist();
    notifyListeners();
  }

  // ==================== CROSS-TAB DEEP-LINK INTENTS ====================
  CalendarNavIntent? _pendingCalendarIntent;
  int _navIntentNonce = 0;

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

  String? _pendingNotebookModule;

  /// Switches to the Sổ tay tab and asks it to open [moduleId] (e.g. from a
  /// notification). [space] switches the active space first so the module
  /// shows the item the notification is about.
  void openNotebookModule(String moduleId, {AppSpace? space}) {
    if (space != null && space != _activeSpace) setSpace(space);
    _pendingNotebookModule = moduleId;
    _currentTabIndex = 2;
    notifyListeners();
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

  /// False until the user joins or starts a clan (true in `.sample()`).
  bool _clanEnabled = false;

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
    unawaited(PlatformFileShare.cleanupStaleTempFiles());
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

  // ==================== 3-TIER SETTINGS ====================
  AppSettings _appSettings = const AppSettings();
  UserProfileSettings _userProfile = const UserProfileSettings();
  final Map<AppSpace, SpaceSettings> _spaceSettings =
      SpaceSettings.createDefaults();

  // ==================== GOVERNANCE, ROLES & MEMBER RESOLUTION ====================
  String? _actingMemberId; // null = chính chủ tài khoản (mặc định Quản trị)

  /// "Chi 2 (Thứ)" and "Chi 2" are the same branch.
  static String _normBranch(String b) => branchKeyOf(b);

  static String _normalizeDelegateName(String raw) {
    final stripped = raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '');
    return stripped.trim().toLowerCase();
  }

  // ---- Branch merge (DEC-004) ----
  /// Tree snapshots taken before each merge, kept 30 days for "Hoàn tác".
  final List<Map<String, dynamic>> _mergeSnapshots = [];

  final List<TreeChangeRequest> _treeChanges = [];

  // ==================== SPACE & NAVIGATION ====================
  AppSpace _activeSpace = AppSpace.family;
  bool _isSeniorMode = false;
  int _currentTabIndex = 0;
  String _backendUrl = 'http://10.0.2.2:3000';

  void setTabIndex(int index) {
    _currentTabIndex = index;
    notifyListeners();
  }

  // ==================== METHOD A: APP PIN & AUTO-LOCK SESSION ====================
  DateTime? _securityUnlockedUntil;
  int _securityLockEpoch = 0;

  int get securityLockEpoch => _securityLockEpoch;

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
    _securityLockEpoch++;
    _securityUnlockedUntil = null;
    cryptoService.clearActiveDekFromMemory();
    notifyListeners();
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

  // ==================== VIỆC NHÀ & VIỆC CẦN LÀM ====================
  final List<HouseholdTask> _tasks = [];

  static int _taskAlarmId(String taskId) => taskAlarmId(taskId);

  // ==================== KẾ HOẠCH & DỰ ÁN ====================
  final List<FamilyPlan> _plans = [];

  /// Plan from a ready-made checklist (DEC-012). The giỗ checklist ends on
  /// the next giỗ in my scope when there is one.
  /// Due day of step [i]: from the template's "days before" when given,
  /// else spread evenly from start to the day of the event.
  static DateTime _templateStepDue(
      PlanTemplate t, int i, DateTime start, DateTime end) {
    if (t.daysBefore.length == t.steps.length) {
      final d = DateTime(end.year, end.month, end.day - t.daysBefore[i]);
      return d.isBefore(start) ? start : d;
    }
    final n = t.steps.length;
    if (n <= 1) return end;
    final span = daysBetween(start, end);
    return DateTime(
        start.year, start.month, start.day + (span * i / (n - 1)).round());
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
    final days = daysBetween(at, t);
    final hm = formatHhMm(at.hour, at.minute);
    if (days == 0) return appL10n.notifTimeToday(hm);
    if (days == 1) return appL10n.notifTimeYesterday(hm);
    if (at.year == t.year) return '${formatDdMm(at)}, $hm';
    return formatDdMmYyyy(at);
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
    return formatDdMmYyyy(at ?? hubNow());
  }

  /// Reads the loose dates on records: 'Hôm nay', 'Hôm qua', 'dd/mm' or
  /// 'dd/mm/yyyy'. A 'dd/mm' later than next month is taken as last year.
  static DateTime parseExpenseDate(String raw, [DateTime? now]) {
    final today = now ?? hubNow();
    final base = dateOnly(today);
    final t = raw.trim().toLowerCase();
    if (t.isEmpty || t == 'hôm nay') return base;
    if (t == 'hôm qua') return DateTime(base.year, base.month, base.day - 1); // l10n-ignore: saved value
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
    return guess.isAfter(DateTime(base.year, base.month, base.day + 31))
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
      vaultAlarmId(docId, daysBefore);

  static String _vaultReminderPayload(String docId) => jsonEncode({
        'type': 'vault',
        'space': 'personal',
        'targetId': docId,
        'familyId': '',
        'clanId': '',
        'alertId': '',
      });

  bool configureEmergencyBreakGlass({
    String grantedToPersonId = '',
    required String grantedToName,
    required String grantedToRelation,
    required bool active,
    required Duration duration,
  }) {
    if (!canManageVaultBreakGlass(AppSpace.family)) return false;
    var resolvedPersonId = grantedToPersonId.trim();
    if (resolvedPersonId.isEmpty && grantedToName.trim().isNotEmpty) {
      final targetNorm = FamilyHubState._normalizeDelegateName(grantedToName);
      final matches = spaceSettings(AppSpace.family)
          .members
          .where((m) =>
              FamilyHubState._normalizeDelegateName(m.name) == targetNorm)
          .toList();
      if (matches.length == 1 && matches.first.effectivePersonId.isNotEmpty) {
        resolvedPersonId = matches.first.effectivePersonId;
      }
    }
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToPersonId: resolvedPersonId,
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
    String? onlyDocId,
    bool continueOnMissingFile = false,
  }) async {
    final docsToMigrate = <VaultMigratableDocument>[
      for (final doc in _vaultDocs)
        if (onlyDocId == null || doc.id == onlyDocId)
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
      continueOnMissingFile: continueOnMissingFile,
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
    final trimmed = (birthDate ?? '').trim();
    int? d;
    int? m;
    int? y;
    final slashMatch =
        RegExp(r'^(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})$').firstMatch(trimmed);
    final isoMatch =
        RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (slashMatch != null) {
      d = int.tryParse(slashMatch.group(1)!);
      m = int.tryParse(slashMatch.group(2)!);
      y = int.tryParse(slashMatch.group(3)!);
    } else if (isoMatch != null) {
      y = int.tryParse(isoMatch.group(1)!);
      m = int.tryParse(isoMatch.group(2)!);
      d = int.tryParse(isoMatch.group(3)!);
    } else {
      y = birthYearOf(trimmed);
    }
    final validDm =
        d != null && m != null && d >= 1 && d <= 31 && m >= 1 && m <= 12;
    if (!validDm) {
      d = null;
      m = null;
    }
    final validBirthYear =
        birthYear != null && birthYear > 0 ? birthYear : null;
    final year = y ?? validBirthYear;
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
    final parts = (date ?? '').trim().split('/');
    if (parts.length < 2) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (d == null || m == null || m < 1 || m > 12 || d < 1 || d > 31)
      return null;
    final today = dateOnly(now);
    DateTime on(int y) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, d > last ? last : d);
    }

    var next = on(now.year);
    if (next.isBefore(today)) next = on(now.year + 1);
    return daysBetween(today, next);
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

  static int _eventAlarmId(String id) => eventAlarmId(id);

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
  static const int _maxBackupJsonChars = 20 * 1024 * 1024;

  static bool _isValidBackupVaultPath(String path) {
    if (path.isEmpty || path.contains('\x00') || path.contains('..')) {
      return false;
    }
    return path.toLowerCase().endsWith('.enc');
  }

  static Map<String, dynamic> _sanitizeBackupPayload(
    Map<String, dynamic> raw,
  ) {
    if (!PlatformCapabilities.canAccessVault) {
      raw.remove('vaultDocs');
      return raw;
    }
    final docs = raw['vaultDocs'];
    if (docs is List) {
      raw['vaultDocs'] = [
        for (final entry in docs)
          if (entry is Map) _sanitizeVaultDocJson(Map<String, dynamic>.from(entry)),
      ];
    }
    return raw;
  }

  static Map<String, dynamic> _sanitizeVaultDocJson(Map<String, dynamic> doc) {
    final mainPath = doc['encryptedFilePath'];
    if (mainPath is String && !_isValidBackupVaultPath(mainPath)) {
      doc.remove('encryptedFilePath');
      doc.remove('ivBase64');
    }
    final pagePaths = doc['pagePaths'];
    final pageIvs = doc['pageIvs'];
    if (pagePaths is List) {
      final ivList = pageIvs is List ? pageIvs : const <dynamic>[];
      final cleanPaths = <String>[];
      final cleanIvs = <String>[];
      for (var i = 0; i < pagePaths.length; i++) {
        final p = pagePaths[i];
        if (p is String && _isValidBackupVaultPath(p)) {
          cleanPaths.add(p);
          cleanIvs.add(i < ivList.length ? ivList[i].toString() : '');
        }
      }
      doc['pagePaths'] = cleanPaths;
      if (pageIvs is List) {
        doc['pageIvs'] = cleanIvs;
      }
    }
    return doc;
  }

  void _clearDomainCollectionsForImport({
    required bool hasGenealogy,
    required bool hasSpaceInstances,
  }) {
    _activeSpace = AppSpace.family;
    _isSeniorMode = false;
    _actingMemberId = null;
    _persons.clear();
    if (!hasSpaceInstances) {
      _spaceInstances.clear();
    }
    _spaceInvites.clear();
    _claimRequests.clear();
    _savedNotifications.clear();
    _readNotificationIds.clear();
    _archivedNotificationIds.clear();
    _snoozedNotificationUntilIso.clear();
    _familyMessages.clear();
    _eventRsvps.clear();
    _invitations.clear();
    _treeChanges.clear();
    _mergeSnapshots.clear();
    _careLastContactedIso.clear();
    _careSnoozedUntilIso.clear();
    _careMutedPersonIds.clear();
    _loveMessages.clear();
    _medicineDoses.clear();
    _dishes.clear();
    _menu.clear();
    _mealSlots
      ..clear()
      ..add('toi');
    _shoppingList.clear();
    _expenses.clear();
    _recurringBills.clear();
    _loans.clear();
    _fundCampaigns.clear();
    _fundEntries.clear();
    _fundAccount = const FundAccount();
    _categoryBudgets.clear();
    _splits.clear();
    _wheelOptions.clear();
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
    _scholarshipAwards.clear();
    _vaultDocs.clear();
    _vaultAuditLogs.clear();
    _vaccines.clear();
    _vehicles.clear();
    _sharedNotes.clear();
    _examSchedules.clear();
    _seniorContacts.clear();
    _sosLog.clear();
    _customEvents.clear();
    _tasks.clear();
    _plans.clear();
    _heritageArticles.clear();
    if (!hasGenealogy) {
      _suppressGenealogyListener = true;
      try {
        genealogy.loadFromJson({
          'egoMemberId': '',
          'members': const <Map<String, dynamic>>[],
          'edges': const <Map<String, dynamic>>[],
          'history': const <Map<String, dynamic>>[],
        });
      } finally {
        _suppressGenealogyListener = false;
      }
    }
  }

  void restoreUndoSnapshot(String snapshot, {String? after}) {
    final canSmartMerge = after != null &&
        (isAnyCloudBound || (_authAccount.cloudUid?.isNotEmpty ?? false));
    if (!canSmartMerge) {
      _importRawJson(snapshot, isUndo: true);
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
    _importSnapshotMap(merged, isUndo: true);
  }

  String exportBackupJson({bool includeSensitive = false}) {
    final raw = jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>;
    final appCfg = raw['appSettings'];
    if (appCfg is Map<String, dynamic>) {
      appCfg.remove('vaultPin');
      appCfg.remove('vaultPinInitialized');
      appCfg.remove('pinFailedCount');
      appCfg.remove('pinLockedUntil');
    }
    final auth = raw['authAccount'];
    if (auth is Map<String, dynamic>) {
      for (final k in const [
        'cloudUid',
        'cloudFamilyId',
        'cloudPersonId',
        'cloudLevel',
        'cloudClanId',
        'cloudClanPersonId',
        'cloudClanLevel',
        'cloudClanDuties',
        'cloudClanBranchKey',
      ]) {
        auth.remove(k);
      }
    }
    raw.remove('emergencyGrant');
    raw.remove('vaultAuditLogs');
    if (!PlatformCapabilities.canAccessVault) {
      raw.remove('vaultDocs');
    } else if (!includeSensitive &&
        !needsInitialPinSetup &&
        !isSecuritySessionUnlocked) {
      raw.remove('vaultDocs');
      final notes = raw['sharedNotes'];
      if (notes is List) {
        raw['sharedNotes'] = [
          for (final n in notes)
            if (n is! Map || n['isSensitive'] != true) n,
        ];
      }
    }
    return const JsonEncoder.withIndent('  ').convert(raw);
  }

  /// Replaces the data with a backup. A file that is not a Family Hub
  /// backup is refused; one that breaks halfway leaves the data as it was.
  bool importBackupJson(String rawJson) => _importRawJson(rawJson, isUndo: false);

  bool _importRawJson(String rawJson, {required bool isUndo}) {
    if (!isUndo && rawJson.length > _maxBackupJsonChars) return false;
    final Map<String, dynamic> decoded;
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
    return _importSnapshotMap(decoded, isUndo: isUndo);
  }

  bool _importSnapshotMap(
    Map<String, dynamic> decoded, {
    required bool isUndo,
  }) {
    final beforeJson = jsonEncode(toJson());
    final beforeGenealogy = genealogy.takeSnapshot();
    const alarmKeys = {'medicineDoses', 'tasks', 'customEvents', 'vaultDocs'};
    final alarmsBefore = _alarmSnapshot(alarmKeys);
    // Gắn với nhà trên server là việc của máy, không theo bản sao lưu:
    // khôi phục hay hoàn tác không bao giờ gắn hay bỏ gắn tài khoản.
    final cloud = _authAccount;
    final prevAppSettings = _appSettings;
    final prevEmergencyGrant = _emergencyGrant;
    final prevExplore = _authAccount.isExploreMode;
    final prevOnboarded = _authAccount.onboardingCompleted;
    try {
      final payload = isUndo
          ? decoded
          : _sanitizeBackupPayload(
              jsonDecode(jsonEncode(decoded)) as Map<String, dynamic>,
            );
      if (!isUndo) {
        final rawInst = payload['spaceInstances'];
        final hasSpaceInstances = rawInst is List && rawInst.isNotEmpty;
        _clearDomainCollectionsForImport(
          hasGenealogy: payload.containsKey('genealogy'),
          hasSpaceInstances: hasSpaceInstances,
        );
      }
      _applyJson(payload);
      if (!isUndo && !payload.containsKey('spaceInstances')) {
        // Giữ nhất quán opt-in dòng họ nếu spaceInstances được khởi tạo mặc định.
      } else if (!isUndo &&
          _spaceInstances.where((s) => s.type == AppSpace.clan).isEmpty) {
        _clanEnabled = false;
      }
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
            isExploreMode: isUndo ? _authAccount.isExploreMode : prevExplore,
            onboardingCompleted: isUndo
                ? _authAccount.onboardingCompleted
                : (prevOnboarded || _authAccount.onboardingCompleted),
          );
      _appSettings = _appSettings.copyWith(
        vaultPin: prevAppSettings.vaultPin,
        vaultPinInitialized: prevAppSettings.vaultPinInitialized,
        pinFailedCount: prevAppSettings.pinFailedCount,
        pinLockedUntil: prevAppSettings.pinLockedUntil,
        biometricVaultEnabled: prevAppSettings.biometricVaultEnabled,
      );
      if (!isUndo) {
        _emergencyGrant = EmergencyBreakGlassGrant(
          grantedToName: '',
          grantedToRelation: '',
          active: false,
          expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
        );
        _securityLockEpoch++;
        _securityUnlockedUntil = null;
        cryptoService.clearActiveDekFromMemory();
      } else {
        _emergencyGrant = prevEmergencyGrant;
      }
      if (!_clanEnabled && _activeSpace == AppSpace.clan) {
        _activeSpace = AppSpace.family;
      }
      _commit();
      if (!isExploreMode) {
        if (isUndo) {
          _reconcileAlarms(alarmsBefore, alarmKeys);
        } else {
          final next = _alarmRescheduleChain.then((_) async {
            try {
              await alarmService.cancelAll();
            } catch (_) {}
            await _runRescheduleAllRealAlarms();
          });
          _alarmRescheduleChain = next.catchError((Object _) {});
        }
      }
      return true;
    } catch (_) {
      try {
        final rollback = jsonDecode(beforeJson) as Map<String, dynamic>;
        rollback.remove('genealogy');
        _applyJson(rollback);
        _suppressGenealogyListener = true;
        try {
          genealogy.restoreSnapshot(beforeGenealogy);
        } finally {
          _suppressGenealogyListener = false;
        }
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
      } else if (!partial) {
        _spaceInstances.clear();
        _initDefaultSpaceInstances();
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
          _menu[menuDayKey(DateTime(monday.year, monday.month, monday.day + i))] = {'toi': names};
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
    if (!partial) {
      if (!j.containsKey('medTakes')) {
        _backfillMedTakesFromLegacyDoses();
      }
      _reconcileMedicineDosesWithTakes();
    }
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
      try {
        genealogy.loadFromJson(j['genealogy'] as Map<String, dynamic>);
      } finally {
        _suppressGenealogyListener = false;
      }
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
