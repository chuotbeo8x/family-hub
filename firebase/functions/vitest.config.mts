import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['tests/**/*.test.ts'],
    environment: 'node',
    // Các file test dùng chung một emulator và xoá dữ liệu của nhau: chạy lần lượt.
    fileParallelism: false,
    // Ghi dạng mọi truy vấn src/ chạy, để bước test:indexes so với tệp chỉ mục.
    setupFiles: ['tests/support/record_queries.setup.ts'],
    globalSetup: ['tests/support/reset_query_shapes.global.ts'],
  },
});
