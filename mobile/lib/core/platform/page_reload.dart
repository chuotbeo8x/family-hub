/// Tải lại trang web (bản web lấy bản mới nhất khi tải lại). Ngoài web: không làm gì.
library;

import 'page_reload_io.dart' if (dart.library.js_interop) 'page_reload_web.dart'
    as impl;

void reloadPage() => impl.reloadPageImpl();
