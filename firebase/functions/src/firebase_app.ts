import { getApps, initializeApp } from 'firebase-admin/app';

/**
 * Khởi tạo app Firebase mặc định nếu chưa có.
 *
 * Không được kiểm `getApps().length === 0`: khi yêu cầu có kèm token,
 * firebase-functions tự tạo một app riêng tên `__FIREBASE_FUNCTIONS_SDK__`
 * để kiểm token. Lúc đó danh sách app không rỗng nhưng app mặc định chưa
 * có, và getFirestore() báo "The default Firebase app does not exist".
 */
export function ensureDefaultApp(): void {
  if (!getApps().some((a) => a.name === '[DEFAULT]')) initializeApp();
}
