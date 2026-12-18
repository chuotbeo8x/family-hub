/**
 * Ghi lại dạng của mọi truy vấn mà code trong src/ chạy khi test, để bước
 * kiểm sau (tests/indexes/) so với firestore.indexes.json.
 *
 * Gắn vào chỗ thư viện Firestore thật sự chạy truy vấn (get, stream, giao
 * dịch, đếm). Truy vấn do chính tệp test gọi để kiểm kết quả thì bỏ qua.
 */
import { appendFileSync, mkdirSync } from 'node:fs';
import { dirname, join, sep } from 'node:path';
import { Firestore, Query } from 'firebase-admin/firestore';
import type { Dir, QueryShape } from './index_rules';

export const QUERY_SHAPES_FILE = join(__dirname, '..', '.query-shapes', 'shapes.jsonl');

const SRC_DIR = join(__dirname, '..', '..', 'src') + sep;

interface FieldFilterLike {
  field?: { formattedName: string };
  op?: string;
  filters?: FieldFilterLike[];
  operator?: string;
}

interface QueryLike {
  _queryOptions: {
    collectionId: string;
    allDescendants: boolean;
    filters: FieldFilterLike[];
    fieldOrders: { field: { formattedName: string }; direction: Dir }[];
  };
}

function flatten(filters: FieldFilterLike[], out: { field: string; op: string }[]): void {
  for (const f of filters) {
    if (f.filters) {
      // Firestore tách OR thành nhiều truy vấn con; ghi gộp vẫn đủ để kiểm.
      flatten(f.filters, out);
    } else if (f.field && f.op) {
      out.push({ field: f.field.formattedName.replace(/`/g, ''), op: f.op });
    }
  }
}

export function shapeOf(q: QueryLike, source?: string): QueryShape {
  const o = q._queryOptions;
  const filters: { field: string; op: string }[] = [];
  flatten(o.filters, filters);
  return {
    collection: o.collectionId,
    scope: o.allDescendants ? 'COLLECTION_GROUP' : 'COLLECTION',
    filters,
    orders: o.fieldOrders.map((x) => ({
      field: x.field.formattedName.replace(/`/g, ''),
      dir: x.direction,
    })),
    source,
  };
}

/** Dòng đầu tiên trong src/ trên ngăn gọi, hoặc undefined nếu test tự gọi. */
function srcCaller(): string | undefined {
  const limit = Error.stackTraceLimit;
  Error.stackTraceLimit = 60;
  const stack = new Error().stack ?? '';
  Error.stackTraceLimit = limit;
  for (const line of stack.split('\n')) {
    const i = line.indexOf(SRC_DIR);
    if (i >= 0) return line.slice(i + SRC_DIR.length).replace(/\)$/, '').trim();
  }
  return undefined;
}

function record(q: QueryLike): void {
  const source = srcCaller();
  if (!source) return;
  mkdirSync(dirname(QUERY_SHAPES_FILE), { recursive: true });
  appendFileSync(QUERY_SHAPES_FILE, JSON.stringify(shapeOf(q, source)) + '\n');
}

type Patchable = Record<string, unknown> & { __shapeRecorder?: boolean };

function wrap(proto: Patchable, method: string, getQuery: (self: unknown) => QueryLike) {
  const original = proto[method] as (...args: unknown[]) => unknown;
  if (typeof original !== 'function') {
    throw new Error(`Thư viện Firestore đã đổi: không còn ${method}, cần sửa query_recorder.ts`);
  }
  proto[method] = function (this: unknown, ...args: unknown[]) {
    record(getQuery(this));
    return original.apply(this, args);
  };
}

export function installQueryRecorder(): void {
  const queryProto = Query.prototype as unknown as Patchable;
  if (queryProto.__shapeRecorder) return;
  queryProto.__shapeRecorder = true;
  // get() và giao dịch đi qua _get; stream() đi qua _stream.
  wrap(queryProto, '_get', (self) => self as QueryLike);
  wrap(queryProto, '_stream', (self) => self as QueryLike);
  // Phép đếm (count) có lớp riêng, không xuất ra ngoài: lấy nguyên mẫu từ một
  // truy vấn đếm dựng tạm (dựng thôi, không kết nối).
  const aggregateProto = Object.getPrototypeOf(
    new Firestore({ projectId: 'shape-recorder' }).collection('_').count(),
  ) as Patchable;
  wrap(aggregateProto, '_get', (self) => (self as { _query: QueryLike })._query);
}
