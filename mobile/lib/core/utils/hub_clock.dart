/// Cho phép test chụp ảnh hoặc kiểm thử UI cố định đồng hồ theo giờ định sẵn.
DateTime Function()? hubNowOverride;

/// Thời điểm hiện tại của giao diện, ưu tiên [hubNowOverride] khi đang chạy test cố định giờ.
DateTime hubNow() => hubNowOverride?.call() ?? DateTime.now();
