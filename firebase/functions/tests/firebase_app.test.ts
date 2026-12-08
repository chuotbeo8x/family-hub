import { deleteApp, getApp, getApps, initializeApp } from 'firebase-admin/app';
import { expect, test } from 'vitest';
import { ensureDefaultApp } from '../src/firebase_app';

test('đã có app riêng của firebase-functions vẫn tạo app mặc định', async () => {
  for (const a of getApps()) await deleteApp(a);
  // firebase-functions tạo app này khi kiểm token đăng nhập / App Check.
  initializeApp({ projectId: 'demo-familyhub' }, '__FIREBASE_FUNCTIONS_SDK__');
  expect(() => getApp()).toThrow();

  ensureDefaultApp();
  expect(getApp().name).toBe('[DEFAULT]');

  ensureDefaultApp(); // gọi lại không tạo thêm
  expect(getApps().filter((a) => a.name === '[DEFAULT]')).toHaveLength(1);
});
