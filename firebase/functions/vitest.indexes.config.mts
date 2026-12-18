import { defineConfig } from 'vitest/config';

// Bước kiểm chỉ mục, chạy sau bộ test chính (xem tests/indexes/).
export default defineConfig({
  test: {
    include: ['tests/indexes/**/*.check.ts'],
    environment: 'node',
  },
});
