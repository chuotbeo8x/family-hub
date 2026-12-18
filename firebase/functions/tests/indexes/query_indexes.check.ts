/**
 * Bước kiểm sau khi chạy hết test Cloud Functions (npm run test:only):
 * mọi truy vấn mà code src/ đã chạy trong lượt test phải có chỉ mục trong
 * firestore.indexes.json. Máy giả lập không đòi chỉ mục, nên không có bước
 * này thì thiếu chỉ mục chỉ lộ ra khi đã deploy.
 */
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, test } from 'vitest';
import {
  missingIndexes,
  shapeKey,
  type IndexConfig,
  type QueryShape,
} from '../support/index_rules';
import { QUERY_SHAPES_FILE } from '../support/query_recorder';

const config = JSON.parse(
  readFileSync(join(__dirname, '..', '..', '..', 'firestore.indexes.json'), 'utf8'),
) as IndexConfig;

function recordedShapes(): QueryShape[] {
  if (!existsSync(QUERY_SHAPES_FILE)) return [];
  const byKey = new Map<string, QueryShape>();
  for (const line of readFileSync(QUERY_SHAPES_FILE, 'utf8').split('\n')) {
    if (!line.trim()) continue;
    const shape = JSON.parse(line) as QueryShape;
    if (!byKey.has(shapeKey(shape))) byKey.set(shapeKey(shape), shape);
  }
  return [...byKey.values()];
}

describe('Truy vấn của Cloud Functions ↔ firestore.indexes.json', () => {
  const shapes = recordedShapes();

  test('lượt test vừa chạy đã ghi được truy vấn', () => {
    // Ít hơn mức này nghĩa là bộ ghi hỏng (thư viện đổi) chứ không phải hết truy vấn.
    expect(shapes.length).toBeGreaterThanOrEqual(15);
  });

  test('mọi truy vấn đều có chỉ mục', () => {
    const problems = shapes.flatMap((s) =>
      missingIndexes(s, config).map((m) => `${m} (gọi từ ${s.source})`),
    );
    expect(problems).toEqual([]);
  });
});
