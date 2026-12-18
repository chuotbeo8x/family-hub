// Chạy trước mỗi tệp test (vitest setupFiles): bật ghi dạng truy vấn.
import { installQueryRecorder } from './query_recorder';

installQueryRecorder();
