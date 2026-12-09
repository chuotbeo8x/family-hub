// DEC-012: ready-made Vietnamese checklists that become a plan in one tap.

import 'settings_models.dart';

class PlanTemplate {
  final String id;
  final String title;
  final int days;
  final List<String> steps;

  /// Spaces the template is offered in.
  final Set<AppSpace> spaces;

  /// Per step: days before the event (end date). Empty: spread evenly.
  final List<int> daysBefore;
  const PlanTemplate(this.id, this.title, this.days, this.steps,
      {this.spaces = const {AppSpace.family}, this.daysBefore = const []});
}

/// Templates offered in [space].
List<PlanTemplate> planTemplatesFor(AppSpace space) =>
    [for (final t in planTemplates) if (t.spaces.contains(space)) t];

const planTemplates = <PlanTemplate>[
  PlanTemplate('gio', 'Chuẩn bị cỗ giỗ', 7, [
    'Báo họ hàng, gửi lời mời',
    'Lên thực đơn mâm cỗ',
    'Đi chợ đồ khô trước 2 ngày',
    'Dọn bàn thờ, lau bát hương',
    'Chuẩn bị hương, hoa, vàng mã',
    'Xem lại bài văn khấn',
    'Đi chợ đồ tươi sáng hôm giỗ',
    'Nấu cỗ',
    'Cúng và mời khách',
    'Dọn dẹp, chia lộc',
  ], daysBefore: [7, 5, 2, 2, 1, 1, 0, 0, 0, 0]),
  PlanTemplate('tet', 'Sắm Tết', 21, [
    'Dọn dẹp, sửa sang nhà cửa',
    'Cúng ông Công ông Táo (23 tháng Chạp)',
    'Lau dọn bàn thờ',
    'Mua quần áo mới',
    'Mua bánh chưng, giò, mứt',
    'Mua hoa, cây cảnh',
    'Chuẩn bị tiền lì xì',
    'Bày mâm ngũ quả',
    'Cúng tất niên',
    'Cúng giao thừa',
  ]),
  PlanTemplate('dulich', 'Du lịch có trẻ nhỏ', 10, spaces: {AppSpace.family}, [
    'Đặt phòng, vé',
    'Giấy tờ: căn cước, giấy khai sinh của bé',
    'Thuốc hạ sốt, men tiêu hoá, băng dán',
    'Quần áo, đồ bơi, áo khoác mỏng',
    'Bỉm, sữa, bình sữa, khăn ướt',
    'Đồ chơi, sách cho bé đi đường',
    'Sạc dự phòng',
    'Nhờ người trông nhà, tưới cây',
  ]),
  PlanTemplate('khambenh', 'Đưa người thân đi khám bệnh', 3, [
    'Đặt lịch khám',
    'Mang căn cước, thẻ bảo hiểm y tế',
    'Mang sổ khám và đơn thuốc cũ',
    'Ghi sẵn triệu chứng, điều cần hỏi bác sĩ',
    'Nhịn ăn nếu phải xét nghiệm máu',
    'Nhờ người đưa đón',
    'Mua thuốc theo đơn',
    'Hẹn lịch tái khám',
  ]),
  PlanTemplate('dulich1', 'Chuyến đi', 7, spaces: {AppSpace.personal}, [
    'Đặt vé, phòng',
    'Căn cước, giấy tờ cần mang',
    'Thuốc thường dùng',
    'Quần áo theo thời tiết',
    'Sạc, tai nghe, sạc dự phòng',
    'Báo người thân lịch trình',
  ]),
  PlanTemplate('kham1', 'Đi khám sức khoẻ', 3, spaces: {AppSpace.personal}, [
    'Đặt lịch khám',
    'Mang căn cước, thẻ bảo hiểm y tế',
    'Ghi sẵn triệu chứng, điều cần hỏi',
    'Nhịn ăn nếu phải xét nghiệm máu',
    'Mua thuốc theo đơn',
    'Hẹn lịch tái khám',
  ]),
  PlanTemplate('gioto', 'Lo Giỗ Tổ & họp họ', 30, spaces: {AppSpace.clan}, [
    'Họp ban trị sự, chốt ngày và chương trình',
    'Mở đợt quỹ Giỗ Tổ, báo các chi',
    'Gửi lời mời các chi, xác nhận số người',
    'Phân công bếp, đặt mâm cỗ',
    'Dọn dẹp nhà thờ tổ, bàn thờ',
    'Sắm lễ: hương, hoa, vàng mã, mâm ngũ quả',
    'Chuẩn bị văn tế, người đọc',
    'Bố trí chỗ ngồi theo chi, theo đời',
    'Tế lễ và họp họ',
    'Báo cáo thu chi sau Giỗ Tổ',
  ]),
  PlanTemplate('tamo', 'Tảo mộ Thanh minh', 14, spaces: {AppSpace.clan}, [
    'Rà danh sách mộ phần cần thăm',
    'Phân công các chi theo khu nghĩa trang',
    'Chuẩn bị dụng cụ: cuốc, chổi, sơn',
    'Sắm lễ: hương, hoa, vàng mã',
    'Sửa sang mộ hư hỏng, ghi lại tình trạng',
    'Báo lại ảnh mộ sau khi tảo',
  ]),
  PlanTemplate('tusua', 'Tu sửa từ đường', 60, spaces: {AppSpace.clan}, [
    'Khảo sát hiện trạng, chụp ảnh',
    'Họp họ, thống nhất hạng mục',
    'Xin báo giá ít nhất 2 nơi',
    'Mở đợt quỹ tu sửa',
    'Xem ngày khởi công',
    'Làm lễ động thổ / xin phép tổ tiên',
    'Theo dõi thi công, nghiệm thu',
    'Lễ khánh thành, báo cáo chi phí',
  ]),
  PlanTemplate('khuyenhoc', 'Trao khuyến học', 30, spaces: {AppSpace.clan}, [
    'Thông báo các chi gửi giấy khen',
    'Ban khuyến học duyệt hồ sơ',
    'Chốt danh sách và mức thưởng',
    'Chuẩn bị phong bì, giấy khen của họ',
    'Lên Bảng vàng',
    'Trao thưởng trong buổi họp họ',
  ]),
];
