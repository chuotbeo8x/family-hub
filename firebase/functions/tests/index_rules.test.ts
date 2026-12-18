import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, test } from 'vitest';
import {
  missingIndexes,
  requiredIndex,
  type IndexConfig,
  type QueryShape,
} from './support/index_rules';

// Luật kiểm chỉ mục dùng ở bước test:indexes. Mỗi ca dưới đây là một kiểu
// truy vấn thật có trong src/ hoặc một kiểu dễ quên chỉ mục.

const real = JSON.parse(
  readFileSync(join(__dirname, '..', '..', 'firestore.indexes.json'), 'utf8'),
) as IndexConfig;

const q = (s: Partial<QueryShape> & { collection: string }): QueryShape => ({
  scope: 'COLLECTION',
  filters: [],
  orders: [],
  ...s,
});

describe('luật chỉ mục Firestore', () => {
  test('không lọc, không sắp: không cần chỉ mục', () => {
    expect(requiredIndex(q({ collection: 'families' }))).toEqual({ kind: 'none' });
    expect(missingIndexes(q({ collection: 'x', scope: 'COLLECTION_GROUP' }), real)).toEqual([]);
  });

  test('chỉ lọc bằng trên nhiều trường: ghép chỉ mục một trường, phạm vi collection có sẵn', () => {
    const shape = q({
      collection: 'tasks',
      filters: [
        { field: 'done', op: 'EQUAL' },
        { field: 'assigneeIds', op: 'ARRAY_CONTAINS' },
      ],
    });
    expect(requiredIndex(shape).kind).toBe('single');
    expect(missingIndexes(shape, real)).toEqual([]);
  });

  test('collection group một trường: phải khai báo trong fieldOverrides', () => {
    const ok = q({
      collection: 'pendingPushes',
      scope: 'COLLECTION_GROUP',
      filters: [{ field: 'dueAt', op: 'LESS_THAN_OR_EQUAL' }],
    });
    expect(missingIndexes(ok, real)).toEqual([]);
    const missing = q({
      collection: 'pendingPushes',
      scope: 'COLLECTION_GROUP',
      filters: [{ field: 'claimedUntil', op: 'LESS_THAN' }],
    });
    expect(missingIndexes(missing, real)).toHaveLength(1);
  });

  test('fieldOverrides thay cả bộ chỉ mục của trường: thiếu chiều nào là thiếu', () => {
    const config: IndexConfig = {
      indexes: [],
      fieldOverrides: [
        {
          collectionGroup: 'logs',
          fieldPath: 'at',
          indexes: [{ queryScope: 'COLLECTION_GROUP', order: 'ASCENDING' }],
        },
      ],
    };
    const desc = q({ collection: 'logs', orders: [{ field: 'at', dir: 'DESCENDING' }] });
    expect(missingIndexes(desc, config)).toEqual([
      'logs (COLLECTION): thiếu chỉ mục một trường at DESCENDING',
    ]);
  });

  test('lọc bằng + sắp trường khác: cần chỉ mục ghép đúng chiều', () => {
    const shape = q({
      collection: 'adminUsers',
      filters: [{ field: 'keys', op: 'ARRAY_CONTAINS' }],
      orders: [
        { field: 'lastActiveMs', dir: 'DESCENDING' },
        { field: '__name__', dir: 'DESCENDING' },
      ],
    });
    expect(missingIndexes(shape, real)).toEqual([]);
    const wrongDir = { ...shape, orders: [{ field: 'lastActiveMs', dir: 'ASCENDING' as const }] };
    expect(missingIndexes(wrongDir, real)).toHaveLength(1);
  });

  test('lọc bằng + lọc khoảng trường khác: khoảng là phép sắp ngầm', () => {
    const shape = q({
      collection: 'directMessages',
      filters: [
        { field: 'participantIds', op: 'ARRAY_CONTAINS' },
        { field: '_at', op: 'GREATER_THAN' },
      ],
    });
    expect(requiredIndex(shape)).toEqual({
      kind: 'composite',
      equal: [{ field: 'participantIds', contains: true }],
      order: [{ field: '_at', dir: 'ASCENDING' }],
    });
    expect(missingIndexes(shape, real)).toEqual([]);
  });

  test('collection group hai trường bằng: được dùng chỉ mục ghép có đúng hai trường', () => {
    const shape = q({
      collection: 'clanPersons',
      scope: 'COLLECTION_GROUP',
      filters: [
        { field: 'deathLunarMonth', op: 'EQUAL' },
        { field: 'deathLunarDay', op: 'IN' },
      ],
    });
    expect(requiredIndex(shape).kind).toBe('single');
    expect(missingIndexes(shape, real)).toEqual([]);
    // Không có chỉ mục ghép đó thì phải có chỉ mục một trường phạm vi collection group.
    expect(missingIndexes(shape, { indexes: [] })).toHaveLength(2);
  });

  test('sắp theo trường đã lọc bằng thì bỏ qua phép sắp đó', () => {
    const shape = q({
      collection: 'spaces',
      filters: [{ field: 'kind', op: 'EQUAL' }],
      orders: [{ field: 'kind', dir: 'DESCENDING' }],
    });
    expect(requiredIndex(shape)).toEqual({
      kind: 'single',
      fields: [{ field: 'kind', mode: 'ASCENDING' }],
    });
  });

  test('thiếu chỉ mục ghép thì báo rõ trường cần thêm', () => {
    const shape = q({
      collection: 'scholarshipSubmissions',
      filters: [{ field: 'status', op: 'EQUAL' }],
      orders: [{ field: '_at', dir: 'DESCENDING' }],
    });
    expect(missingIndexes(shape, real)).toEqual([
      'scholarshipSubmissions (COLLECTION): thiếu chỉ mục ghép [status ==, _at DESCENDING]',
    ]);
  });
});
