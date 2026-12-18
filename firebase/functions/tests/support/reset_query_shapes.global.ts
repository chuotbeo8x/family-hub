// Chạy một lần đầu lượt test (vitest globalSetup): xoá bản ghi của lượt trước.
import { rmSync } from 'node:fs';
import { dirname } from 'node:path';
import { QUERY_SHAPES_FILE } from './query_recorder';

export default function setup(): void {
  rmSync(dirname(QUERY_SHAPES_FILE), { recursive: true, force: true });
}
