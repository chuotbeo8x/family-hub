import { ensureDefaultApp } from './firebase_app';
import { getFirestore, Timestamp, type Firestore } from 'firebase-admin/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';

/**
 * Sổ xoá `{families|clans}/{id}/syncDeletes`: app ghi một dòng mỗi lần xoá
 * bản ghi đồng bộ, để máy khác (chỉ tải phần đã đổi) biết bản ghi đã mất.
 * App tải hết lại khi lâu hơn 30 ngày chưa tải, nên dòng cũ hơn 60 ngày
 * không ai cần nữa: dọn đi cho sổ khỏi phình.
 */
export const SYNC_DELETES_KEEP_MS = 60 * 24 * 60 * 60 * 1000;

const REGION = 'asia-southeast1';
const PAGE = 400;

/** Xoá các dòng sổ xoá cũ hơn [keepMs]. Trả số dòng đã xoá. */
export async function pruneSyncDeletes(
  db: Firestore,
  now: Date,
  keepMs = SYNC_DELETES_KEEP_MS,
): Promise<number> {
  const cutoff = Timestamp.fromMillis(now.getTime() - keepMs);
  let removed = 0;
  // Giới hạn số vòng để một lần chạy không kéo quá lâu; tuần sau dọn tiếp.
  for (let round = 0; round < 50; round++) {
    const snap = await db
      .collectionGroup('syncDeletes')
      .where('_at', '<', cutoff)
      .limit(PAGE)
      .get();
    if (snap.empty) break;
    const batch = db.batch();
    for (const d of snap.docs) batch.delete(d.ref);
    await batch.commit();
    removed += snap.size;
    if (snap.size < PAGE) break;
  }
  return removed;
}

export const pruneSyncDeletesWeekly = onSchedule(
  {
    schedule: '0 3 * * 1',
    timeZone: 'Asia/Ho_Chi_Minh',
    region: REGION,
  },
  async () => {
    ensureDefaultApp();
    await pruneSyncDeletes(getFirestore(), new Date());
  },
);
