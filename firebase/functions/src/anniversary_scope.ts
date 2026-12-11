/**
 * Phạm vi nhắc giỗ của họ (DEC-005), làm y hệt app
 * (`FamilyHubState.isAnniversaryInScope` và `_computeDirectLineIds`):
 * - 1: nhánh trực hệ (tổ tiên trực tiếp, anh chị em của mỗi tổ tiên) và
 *   đời thấp nhất trên cây (Giỗ Tổ).
 * - 2: thêm mọi người cùng chi (`branch`) với mình.
 * - 3: cả dòng họ.
 */

export interface TreePerson {
  id: string;
  parentId: string | null;
  generation: number;
  branch: string;
}

export const DEFAULT_ANNIVERSARY_SCOPE = 1;

/** Đọc phạm vi từ spaceSettings; sai kiểu thì dùng mặc định như app. */
export function parseAnniversaryScope(raw: unknown): number {
  if (typeof raw !== 'number' || !Number.isFinite(raw)) {
    return DEFAULT_ANNIVERSARY_SCOPE;
  }
  const v = Math.trunc(raw);
  return v >= 1 && v <= 3 ? v : DEFAULT_ANNIVERSARY_SCOPE;
}

/** Dựng người trên cây từ bản ghi `clanPersons`; thiếu mã thì bỏ. */
export function treePersonFromDoc(
  id: string,
  data: Record<string, unknown>,
): TreePerson {
  const parent =
    typeof data.parentId === 'string' && data.parentId.trim().length > 0
      ? data.parentId.trim()
      : null;
  const generation =
    typeof data.generation === 'number' && Number.isFinite(data.generation)
      ? Math.trunc(data.generation)
      : Number.MAX_SAFE_INTEGER;
  const branch = typeof data.branch === 'string' ? data.branch : '';
  return { id, parentId: parent, generation, branch };
}

/** Những người thuộc nhánh trực hệ của [egoId] (gồm cả Giỗ Tổ). */
export function directLineIds(
  egoId: string,
  tree: Map<string, TreePerson>,
): Set<string> {
  const ego = tree.get(egoId);
  if (!ego) return new Set();
  const ancestors: string[] = [];
  let cur = ego.parentId;
  while (cur !== null && tree.has(cur) && !ancestors.includes(cur)) {
    ancestors.push(cur);
    cur = tree.get(cur)!.parentId;
  }
  const out = new Set<string>(ancestors);
  for (const a of ancestors) {
    const p = tree.get(a)!.parentId;
    if (p === null) continue;
    for (const m of tree.values()) {
      if (m.parentId === p) out.add(m.id);
    }
  }
  if (tree.size > 0) {
    let minGen = Number.MAX_SAFE_INTEGER;
    for (const m of tree.values()) minGen = Math.min(minGen, m.generation);
    for (const m of tree.values()) {
      if (m.generation === minGen) out.add(m.id);
    }
  }
  return out;
}

/**
 * Giỗ của [personId] có nằm trong phạm vi nhắc của tài khoản gắn với
 * [egoId] không. Tài khoản chưa gắn với người nào trên cây thì không tính
 * được nhánh, nên vẫn được nhắc như trước.
 */
export function isAnniversaryInScopeFor(
  scope: number,
  personId: string,
  egoId: string | null,
  tree: Map<string, TreePerson>,
): boolean {
  if (scope >= 3) return true;
  if (egoId === null || !tree.has(egoId)) return true;
  if (directLineIds(egoId, tree).has(personId)) return true;
  if (scope === 2) {
    const target = tree.get(personId);
    return target !== undefined && target.branch === tree.get(egoId)!.branch;
  }
  return false;
}
