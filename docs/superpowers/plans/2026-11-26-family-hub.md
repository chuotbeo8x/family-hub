# Family Hub & Clan Operating System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Xây dựng hệ thống Sổ tay Gia đình & Phả hệ Dòng họ Phân tán (Family Hub & Clan OS) đa tầng: Sổ cá nhân riêng tư, Sổ gia đình dùng chung và Cây phả hệ dòng họ đồ họa với hệ thống Push Notification native mạnh mẽ.

**Architecture:** Kiến trúc Client-Server module hóa cao: Backend TypeScript/Node.js với PostgreSQL quản lý dữ liệu đồ thị và Row-Level Security; Client Flutter đa nền tảng (iOS & Android) với SQLite cache cục bộ và Local Notifications; Notification Engine tách rời hỗ trợ FCM và Webhook cho Zalo/Telegram.

**Tech Stack:** TypeScript, Node.js, Jest, PostgreSQL, Supabase/pg, Flutter (Dart), Firebase Cloud Messaging (FCM), flutter_local_notifications.

**Spec:** `docs/superpowers/specs/2026-11-26-family-hub-design.md`

## Global Constraints

- Backend runtime: Node.js 20+ LTS, TypeScript 5+, Jest for TDD.
- Mobile runtime: Flutter 3.22+, Dart 3.4+.
- Database: PostgreSQL 15+ với PostGIS/Recursive CTE cho truy vấn phả hệ.
- Thuật toán Âm lịch: Chuẩn thuật toán Hồ Ngọc Đức cho múi giờ GMT+7 (Việt Nam).
- Nguyên tắc bảo mật: Mọi dữ liệu tài chính, bệnh án của Hộ gia đình (`family_id`) không được truy vấn hoặc rò rỉ ra cấp Dòng họ (`clan_id`).

## Review Focus

1. **Phát hiện chu trình quan hệ (Relationship Cycle):** Người dùng vô tình hoặc cố ý thiết lập vòng lặp (A là cha B, B là cha C, C là cha A). Hệ thống phải từ chối ngay lập tức với lỗi `CYCLIC_RELATIONSHIP_ERROR`.
2. **Xử lý năm nhuận Âm lịch (Leap Month Handling):** Ngày giỗ vào tháng nhuận (ví dụ ngày 15 tháng 4 nhuận) phải có quy tắc quy đổi chuẩn xác sang ngày Dương lịch hàng năm mà không bị lệch 1 tháng hoặc văng lỗi runtime.
3. **Chống rò rỉ dữ liệu khi chia sẻ (Permission Isolation):** Khi người dùng kích hoạt `promoteToFamily` cho một khoản chi cá nhân, chỉ bản sao/liên kết khoản chi đó được đưa vào gia đình; các ghi chú cá nhân khác không bị phơi bày.
4. **Hồ sơ bóng trùng lặp (Duplicate Shadow Profile Detection):** Khi hai nhánh họ cùng tạo hồ sơ cho một cụ tổ, hệ thống phải phát hiện khả năng trùng lặp dựa trên họ tên, năm sinh, chi họ và đề xuất gộp (merge) cho Ban trị sự.
5. **Đồng bộ chuông báo ngoại tuyến (Offline Alarm Out-of-sync):** Khi người dùng đổi giờ uống thuốc hoặc hoàn thành liều trên máy, local notification đã đăng ký trong hệ điều hành phải được hủy/cập nhật lại ngay lập tức.

---

### Task 1: Thuật Toán Chuyển Đổi Âm - Dương Lịch & Tính Ngày Giỗ (Lunar Calendar Engine)

**Files:**
- Create: `backend/src/utils/lunar-calendar.ts`
- Test: `backend/tests/unit/lunar-calendar.test.ts`

**Interfaces:**
- Consumes: None (Pure astronomical mathematical logic).
- Produces:
  ```typescript
  export interface LunarDate { day: number; month: number; year: number; leap: boolean; }
  export interface SolarDate { day: number; month: number; year: number; }
  export function solarToLunar(solar: SolarDate): LunarDate;
  export function lunarToSolar(lunar: LunarDate): SolarDate;
  export function getNextDeathAnniversarySolar(lunarDay: number, lunarMonth: number, isLeap: boolean, fromYear: number): SolarDate;
  ```

- [ ] **Step 1: Write failing unit tests for solar-lunar conversion and anniversary calculation**

```typescript
// backend/tests/unit/lunar-calendar.test.ts
import { solarToLunar, lunarToSolar, getNextDeathAnniversarySolar } from '../../src/utils/lunar-calendar';

describe('Lunar Calendar Engine', () => {
  it('correctly converts Solar Date to Lunar Date for Tet Nguyen Dan 2024 (2024-02-10 -> 2024-01-01)', () => {
    const lunar = solarToLunar({ day: 10, month: 2, year: 2024 });
    expect(lunar).toEqual({ day: 1, month: 1, year: 2024, leap: false });
  });

  it('correctly calculates next solar date for Death Anniversary (15th day of 8th Lunar Month in 2026)', () => {
    const nextSolar = getNextDeathAnniversarySolar(15, 8, false, 2026);
    expect(nextSolar.year).toBe(2026);
    expect(nextSolar.month).toBe(9);
    expect(nextSolar.day).toBe(25);
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `npm test backend/tests/unit/lunar-calendar.test.ts`
Expected: FAIL (Cannot find module `../../src/utils/lunar-calendar`)

- [ ] **Step 3: Implement `solarToLunar`, `lunarToSolar`, `getNextDeathAnniversarySolar` in `backend/src/utils/lunar-calendar.ts`**

Implement Ho Ngoc Duc's astronomical algorithm for timezone GMT+7 with JD (Julian Day Number) and lunar leap month tables.

- [ ] **Step 4: Run test to verify it passes**

Run: `npm test backend/tests/unit/lunar-calendar.test.ts`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/src/utils/lunar-calendar.ts backend/tests/unit/lunar-calendar.test.ts
git commit -m "feat(calendar): implement Vietnamese lunar calendar and death anniversary calculator"
```

---

### Task 2: Động Cơ Đồ Thị Quan Hệ & Phả Hệ (Genealogy Graph Engine)

**Files:**
- Create: `backend/src/services/graph-engine.ts`
- Test: `backend/tests/unit/graph-engine.test.ts`

**Interfaces:**
- Consumes: None.
- Produces:
  ```typescript
  export type RelationType = 'PARENT_CHILD' | 'SPOUSE';
  export interface Edge { from: string; to: string; type: RelationType; }
  export interface GraphValidationResult { valid: boolean; error?: string; }
  export interface EgoNetworkNode { profileId: string; distance: number; relationPath: string[]; }
  
  export function validateNoCycle(existingEdges: Edge[], newEdge: Edge): GraphValidationResult;
  export function buildPatrilinealTree(rootProfileId: string, edges: Edge[]): any;
  export function buildEgoCentricNetwork(userProfileId: string, edges: Edge[], maxDepth: number): EgoNetworkNode[];
  ```

- [ ] **Step 1: Write failing unit tests for cycle detection and ego-network traversal**

```typescript
// backend/tests/unit/graph-engine.test.ts
import { validateNoCycle, buildEgoCentricNetwork, Edge } from '../../src/services/graph-engine';

describe('Genealogy Graph Engine', () => {
  it('detects and rejects parent-child cycles (A -> B -> C -> A)', () => {
    const existingEdges: Edge[] = [
      { from: 'A', to: 'B', type: 'PARENT_CHILD' },
      { from: 'B', to: 'C', type: 'PARENT_CHILD' }
    ];
    const invalidEdge: Edge = { from: 'C', to: 'A', type: 'PARENT_CHILD' };
    const result = validateNoCycle(existingEdges, invalidEdge);
    expect(result.valid).toBe(false);
    expect(result.error).toBe('CYCLIC_RELATIONSHIP_ERROR');
  });

  it('traverses ego-centric network up to depth 2 (includes spouse and in-laws)', () => {
    const edges: Edge[] = [
      { from: 'Me', to: 'Spouse', type: 'SPOUSE' },
      { from: 'FatherInLaw', to: 'Spouse', type: 'PARENT_CHILD' }
    ];
    const network = buildEgoCentricNetwork('Me', edges, 2);
    expect(network.map(n => n.profileId)).toContain('FatherInLaw');
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `npm test backend/tests/unit/graph-engine.test.ts`
Expected: FAIL with "function not defined"

- [ ] **Step 3: Implement cycle detection (DFS with visited sets) and BFS ego-network search**

Implement algorithms in `backend/src/services/graph-engine.ts`.

- [ ] **Step 4: Run test to verify it passes**

Run: `npm test backend/tests/unit/graph-engine.test.ts`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/src/services/graph-engine.ts backend/tests/unit/graph-engine.test.ts
git commit -m "feat(graph): implement relationship validation, cycle detection and ego-centric traversal"
```

---

### Task 3: Phân Hệ Chia Sẻ & Cầu Nối Cá Nhân - Gia Đình (Sharing & Privacy Bridge)

**Files:**
- Create: `backend/src/services/sharing-bridge.ts`
- Test: `backend/tests/unit/sharing-bridge.test.ts`

**Interfaces:**
- Consumes: Database Models / Repositories.
- Produces:
  ```typescript
  export interface ExpenseItem { id: string; ownerId: string; amount: number; description: string; familyId?: string; isShared: boolean; }
  export interface EmergencyAccessGrant { profileId: string; grantedToProfileId: string; active: boolean; expiresAt: Date; }
  
  export function promoteExpenseToFamily(expense: ExpenseItem, targetFamilyId: string): ExpenseItem;
  export function checkEmergencyAccess(grant: EmergencyAccessGrant, currentTime: Date): boolean;
  ```

- [ ] **Step 1: Write failing unit test for promote-to-family and emergency access verification**

```typescript
// backend/tests/unit/sharing-bridge.test.ts
import { promoteExpenseToFamily, checkEmergencyAccess } from '../../src/services/sharing-bridge';

describe('Sharing & Privacy Bridge', () => {
  it('promotes a personal expense to a family expense cleanly', () => {
    const personal = { id: 'exp-1', ownerId: 'usr-1', amount: 500000, description: 'Bỉm sữa', isShared: false };
    const shared = promoteExpenseToFamily(personal, 'fam-100');
    expect(shared.familyId).toBe('fam-100');
    expect(shared.isShared).toBe(true);
  });

  it('verifies emergency break-glass access correctly respects expiration', () => {
    const now = new Date('2026-11-26T15:00:00Z');
    const validGrant = { profileId: 'usr-1', grantedToProfileId: 'usr-2', active: true, expiresAt: new Date('2026-11-26T16:00:00Z') };
    const expiredGrant = { profileId: 'usr-1', grantedToProfileId: 'usr-2', active: true, expiresAt: new Date('2026-11-26T14:00:00Z') };
    expect(checkEmergencyAccess(validGrant, now)).toBe(true);
    expect(checkEmergencyAccess(expiredGrant, now)).toBe(false);
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `npm test backend/tests/unit/sharing-bridge.test.ts`
Expected: FAIL

- [ ] **Step 3: Implement `promoteExpenseToFamily` and `checkEmergencyAccess`**

Write implementation in `backend/src/services/sharing-bridge.ts`.

- [ ] **Step 4: Run test to verify it passes**

Run: `npm test backend/tests/unit/sharing-bridge.test.ts`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/src/services/sharing-bridge.ts backend/tests/unit/sharing-bridge.test.ts
git commit -m "feat(bridge): implement personal-family promotion and emergency access protocol"
```

---

### Task 4: Bộ Điều Phối Thông Báo Đa Kênh (Notification Dispatcher & Scheduler)

**Files:**
- Create: `backend/src/services/notification-dispatcher.ts`
- Test: `backend/tests/unit/notification-dispatcher.test.ts`

**Interfaces:**
- Consumes: None (Mocked FCM and Telegram transports).
- Produces:
  ```typescript
  export interface NotificationPayload {
    recipientId: string;
    title: string;
    body: string;
    category: 'HEALTH_MEDICINE' | 'VACCINE' | 'CLAN_DEATH_ANNIVERSARY' | 'BILL_DUE' | 'RELATION_REQUEST';
    dataPayload: Record<string, string>;
  }
  export interface NotificationChannel {
    send(payload: NotificationPayload): Promise<boolean>;
  }
  export class NotificationDispatcher {
    registerChannel(name: string, channel: NotificationChannel): void;
    dispatch(payload: NotificationPayload, preferredChannels: string[]): Promise<{ [channel: string]: boolean }>;
  }
  ```

- [ ] **Step 1: Write failing unit test for notification routing and multi-channel dispatch**

```typescript
// backend/tests/unit/notification-dispatcher.test.ts
import { NotificationDispatcher, NotificationPayload, NotificationChannel } from '../../src/services/notification-dispatcher';

describe('Notification Dispatcher', () => {
  it('dispatches notifications across both FCM and Telegram channels', async () => {
    const dispatcher = new NotificationDispatcher();
    const mockFcm: NotificationChannel = { send: jest.fn().mockResolvedValue(true) };
    const mockTelegram: NotificationChannel = { send: jest.fn().mockResolvedValue(true) };
    
    dispatcher.registerChannel('fcm', mockFcm);
    dispatcher.registerChannel('telegram', mockTelegram);

    const payload: NotificationPayload = {
      recipientId: 'user-1',
      title: 'Nhắc Lịch Giỗ Họ',
      body: 'Ngày mai là ngày giỗ Cụ Tổ Chi 2',
      category: 'CLAN_DEATH_ANNIVERSARY',
      dataPayload: { clanId: 'clan-1' }
    };

    const results = await dispatcher.dispatch(payload, ['fcm', 'telegram']);
    expect(results.fcm).toBe(true);
    expect(results.telegram).toBe(true);
    expect(mockFcm.send).toHaveBeenCalledWith(payload);
    expect(mockTelegram.send).toHaveBeenCalledWith(payload);
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `npm test backend/tests/unit/notification-dispatcher.test.ts`
Expected: FAIL

- [ ] **Step 3: Implement `NotificationDispatcher` in `backend/src/services/notification-dispatcher.ts`**

- [ ] **Step 4: Run test to verify it passes**

Run: `npm test backend/tests/unit/notification-dispatcher.test.ts`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/src/services/notification-dispatcher.ts backend/tests/unit/notification-dispatcher.test.ts
git commit -m "feat(notifications): implement multi-channel notification dispatcher with pluggable channels"
```

---

### Task 5: Cơ Sở Dữ Liệu PostgreSQL & Phân Quyền RLS (PostgreSQL Schema & Security Policies)

**Files:**
- Create: `backend/migrations/001_initial_schema.sql`
- Create: `backend/migrations/002_row_level_security.sql`
- Test: `backend/tests/integration/db-rls.test.ts`

**Interfaces:**
- Consumes: PostgreSQL connection.
- Produces: Complete table structure for `Clans`, `Families`, `FamilyMembers`, `Profiles`, `Relationships`, `Expenses`, `HealthRecords`, `Documents`.

- [ ] **Step 1: Write SQL migrations with Row-Level Security isolating family data from other families and clans**

```sql
-- backend/migrations/002_row_level_security.sql
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
CREATE POLICY family_members_only ON expenses
  FOR ALL
  USING (
    family_id IN (
      SELECT family_id FROM family_members WHERE profile_id = auth.current_profile_id()
    ) OR owner_id = auth.current_profile_id()
  );
```

- [ ] **Step 2: Write failing integration test verifying cross-family isolation**

Test that User A in Family 1 cannot select or insert expenses into Family 2.

- [ ] **Step 3: Run integration test to verify failure**

Run: `npm test backend/tests/integration/db-rls.test.ts`
Expected: FAIL (Policies not applied)

- [ ] **Step 4: Execute migrations and verify security policies pass**

Run: `npm test backend/tests/integration/db-rls.test.ts`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/migrations/
git commit -m "feat(db): create database schema and postgresql row-level security policies"
```

---

### Task 6: Flutter Client: Local Alarm Scheduler & Caching (Mobile Notification & Offline State)

**Files:**
- Create: `mobile/lib/core/notifications/local_alarm_service.dart`
- Test: `mobile/test/local_alarm_service_test.dart`

**Interfaces:**
- Consumes: `flutter_local_notifications` plugin.
- Produces:
  ```dart
  abstract class LocalAlarmService {
    Future<void> scheduleMedicineReminder({required int id, required String title, required String body, required DateTime time});
    Future<void> cancelReminder(int id);
  }
  ```

- [ ] **Step 1: Write unit test for reminder scheduling and cancellation logic**

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/local_alarm_service_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement `LocalAlarmService` handling timezone-aware recurrent reminders**

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/local_alarm_service_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add mobile/lib/core/notifications/ mobile/test/
git commit -m "feat(mobile): implement offline-capable local alarm and medicine reminder service"
```

---

### Task 7: Flutter Client: Chế Độ Xem Kép Cây Phả Hệ (Dual-View Genealogy UI)

**Files:**
- Create: `mobile/lib/features/genealogy/presentation/genealogy_dual_view.dart`
- Create: `mobile/lib/features/genealogy/widgets/patrilineal_tree_widget.dart`
- Create: `mobile/lib/features/genealogy/widgets/ego_network_graph_widget.dart`
- Test: `mobile/test/genealogy_view_test.dart`

**Interfaces:**
- Consumes: Graph Models from Task 2.
- Produces: Interactive Widget with zoom/pan and toggle between "Cây Phụ Hệ Dòng Họ" and "Mạng Lưới Họ Hàng 360°".

- [ ] **Step 1: Write widget test verifying mode switching between Patrilineal View and Ego-Centric View**

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/genealogy_view_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement interactive graph rendering with toggle switch and node detail dialogs**

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/genealogy_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add mobile/lib/features/genealogy/ mobile/test/
git commit -m "feat(ui): implement dual-view interactive genealogy viewer with zoom and pan"
```

---

### Task 8: Tích Hợp Cổng Mở: Telegram Bot Quick-Ingestion Webhook (Extensibility Adapter)

**Files:**
- Create: `backend/src/adapters/telegram-bot-adapter.ts`
- Test: `backend/tests/unit/telegram-bot-adapter.test.ts`

**Interfaces:**
- Consumes: Fastify/Express HTTP webhook handler.
- Produces:
  ```typescript
  export interface ParsedQuickExpense { amount: number; description: string; isFamily: boolean; }
  export function parseTelegramQuickLog(messageText: string): ParsedQuickExpense | null;
  ```

- [ ] **Step 1: Write failing unit test for natural language expense parsing from chat**

```typescript
// backend/tests/unit/telegram-bot-adapter.test.ts
import { parseTelegramQuickLog } from '../../src/adapters/telegram-bot-adapter';

describe('Telegram Quick Log Parser', () => {
  it('parses "mua sua cho con 250k quy chung" accurately', () => {
    const result = parseTelegramQuickLog('mua sua cho con 250k quy chung');
    expect(result).toEqual({ amount: 250000, description: 'mua sua cho con', isFamily: true });
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `npm test backend/tests/unit/telegram-bot-adapter.test.ts`
Expected: FAIL

- [ ] **Step 3: Implement regex/NLP pattern matching for Vietnamese shorthand expense logs**

- [ ] **Step 4: Run test to verify it passes**

Run: `npm test backend/tests/unit/telegram-bot-adapter.test.ts`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add backend/src/adapters/telegram-bot-adapter.ts backend/tests/unit/telegram-bot-adapter.test.ts
git commit -m "feat(extensibility): implement telegram quick-log parser for instant family expense recording"
```
