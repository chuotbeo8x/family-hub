import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['tests/**/*.test.ts'],
    environment: 'node',
    // Các file test dùng chung một emulator và xoá dữ liệu của nhau: chạy lần lượt.
    fileParallelism: false,
  },
});
