/**
 * Luật "truy vấn này có chỉ mục chưa" của Firestore, viết lại gọn để kiểm
 * trong test (máy giả lập không đòi chỉ mục, nên thiếu chỉ mục chỉ lộ ra
 * khi đã deploy).
 *
 * Mô hình (chặt hơn Firestore thật một chút, để không bỏ sót):
 * - Chỉ lọc bằng (==, in, array-contains…) và không sắp: ghép các chỉ mục
 *   một trường (mỗi trường cần chỉ mục một trường), hoặc dùng một chỉ mục
 *   ghép có đúng các trường đó.
 * - Tổng cộng chỉ một trường: cần chỉ mục một trường của trường đó.
 * - Còn lại cần chỉ mục ghép: các trường lọc bằng đứng trước (thứ tự nào
 *   cũng được), rồi đúng các trường sắp với đúng chiều.
 * - Chỉ mục một trường phạm vi "collection" có sẵn, trừ khi fieldOverrides
 *   khai báo lại trường đó; phạm vi "collection group" phải khai báo.
 */

export type Scope = 'COLLECTION' | 'COLLECTION_GROUP';
export type Dir = 'ASCENDING' | 'DESCENDING';

export interface QueryShape {
  collection: string;
  scope: Scope;
  /** op theo tên của Firestore: EQUAL, IN, ARRAY_CONTAINS, LESS_THAN… */
  filters: { field: string; op: string }[];
  orders: { field: string; dir: Dir }[];
  /** Dòng code gọi truy vấn, để báo lỗi dễ tìm. */
  source?: string;
}

interface IndexField {
  fieldPath: string;
  order?: Dir;
  arrayConfig?: 'CONTAINS';
}

export interface IndexConfig {
  indexes: { collectionGroup: string; queryScope: Scope; fields: IndexField[] }[];
  fieldOverrides?: {
    collectionGroup: string;
    fieldPath: string;
    ttl?: boolean;
    indexes: { queryScope: Scope; order?: Dir; arrayConfig?: 'CONTAINS' }[];
  }[];
}

type Mode = Dir | 'CONTAINS';

const DOC_ID = '__name__';
const EQUALITY_OPS = new Set([
  'EQUAL',
  'IN',
  'ARRAY_CONTAINS',
  'ARRAY_CONTAINS_ANY',
  'IS_NULL',
  'IS_NAN',
]);
const ARRAY_OPS = new Set(['ARRAY_CONTAINS', 'ARRAY_CONTAINS_ANY']);

/** Chỉ mục mà truy vấn cần, theo mô hình ở đầu tệp. */
export type Need =
  | { kind: 'none' }
  | { kind: 'single'; fields: { field: string; mode: Mode }[] }
  | {
      kind: 'composite';
      equal: { field: string; contains: boolean }[];
      order: { field: string; dir: Dir }[];
    };

export function requiredIndex(shape: QueryShape): Need {
  const filters = shape.filters.filter((f) => f.field !== DOC_ID);
  const equal = new Map<string, boolean>();
  const ranges: string[] = [];
  for (const f of filters) {
    if (EQUALITY_OPS.has(f.op)) {
      equal.set(f.field, (equal.get(f.field) ?? false) || ARRAY_OPS.has(f.op));
    } else if (!ranges.includes(f.field)) {
      ranges.push(f.field);
    }
  }
  // Mã tài liệu đứng cuối phép sắp là ngầm định; sắp theo trường đã lọc bằng
  // thì Firestore bỏ qua.
  let order = shape.orders.filter((o) => o.field !== DOC_ID && !equal.has(o.field));
  for (const r of ranges) {
    if (!order.some((o) => o.field === r)) order = [{ field: r, dir: 'ASCENDING' }, ...order];
  }

  const equalList = [...equal].map(([field, contains]) => ({ field, contains }));
  if (equalList.length === 0 && order.length === 0) return { kind: 'none' };
  if (order.length === 0) {
    return {
      kind: 'single',
      fields: equalList.map((e) => ({
        field: e.field,
        mode: e.contains ? 'CONTAINS' : 'ASCENDING',
      })),
    };
  }
  if (equalList.length === 0 && order.length === 1) {
    return { kind: 'single', fields: [{ field: order[0].field, mode: order[0].dir }] };
  }
  return { kind: 'composite', equal: equalList, order };
}

function hasSingle(
  config: IndexConfig,
  collection: string,
  scope: Scope,
  field: string,
  mode: Mode,
): boolean {
  const override = config.fieldOverrides?.find(
    (o) => o.collectionGroup === collection && o.fieldPath === field,
  );
  if (!override) return scope === 'COLLECTION';
  return override.indexes.some(
    (i) =>
      i.queryScope === scope &&
      (mode === 'CONTAINS' ? i.arrayConfig === 'CONTAINS' : i.order === mode),
  );
}

function compositeMatches(
  fields: IndexField[],
  equal: { field: string; contains: boolean }[],
  order: { field: string; dir: Dir }[],
): boolean {
  const own = fields.filter((f) => f.fieldPath !== DOC_ID);
  if (own.length !== equal.length + order.length) return false;
  const head = own.slice(0, equal.length);
  const tail = own.slice(equal.length);
  const headOk = equal.every((e) =>
    head.some(
      (h) =>
        h.fieldPath === e.field &&
        (e.contains ? h.arrayConfig === 'CONTAINS' : h.order !== undefined),
    ),
  );
  const tailOk = order.every(
    (o, i) => tail[i].fieldPath === o.field && tail[i].order === o.dir,
  );
  return headOk && tailOk;
}

/** Các chỉ mục còn thiếu cho truy vấn; rỗng nghĩa là đủ. */
export function missingIndexes(shape: QueryShape, config: IndexConfig): string[] {
  const need = requiredIndex(shape);
  const where = `${shape.collection} (${shape.scope})`;
  switch (need.kind) {
    case 'none':
      return [];
    case 'single': {
      const lacking = need.fields.filter(
        (f) => !hasSingle(config, shape.collection, shape.scope, f.field, f.mode),
      );
      if (lacking.length === 0) return [];
      if (need.fields.length > 1) {
        const equal = need.fields.map((f) => ({
          field: f.field,
          contains: f.mode === 'CONTAINS',
        }));
        const composite = config.indexes.some(
          (ix) =>
            ix.collectionGroup === shape.collection &&
            ix.queryScope === shape.scope &&
            compositeMatches(ix.fields, equal, []),
        );
        if (composite) return [];
      }
      return lacking.map((f) => `${where}: thiếu chỉ mục một trường ${f.field} ${f.mode}`);
    }
    case 'composite': {
      const found = config.indexes.some(
        (ix) =>
          ix.collectionGroup === shape.collection &&
          ix.queryScope === shape.scope &&
          compositeMatches(ix.fields, need.equal, need.order),
      );
      if (found) return [];
      const eq = need.equal.map((e) => `${e.field} ${e.contains ? 'CONTAINS' : '=='}`);
      const ord = need.order.map((o) => `${o.field} ${o.dir}`);
      return [`${where}: thiếu chỉ mục ghép [${[...eq, ...ord].join(', ')}]`];
    }
  }
}

/** Khoá để gộp các truy vấn cùng dạng (bỏ qua giá trị và dòng gọi). */
export function shapeKey(s: QueryShape): string {
  const f = s.filters.map((x) => `${x.field}:${x.op}`).sort();
  const o = s.orders.map((x) => `${x.field}:${x.dir}`);
  return `${s.scope}|${s.collection}|${f.join(',')}|${o.join(',')}`;
}
