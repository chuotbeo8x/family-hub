// DEC-012: ready-made Vietnamese checklists that become a plan in one tap.

class PlanTemplate {
  final String id;
  final String title;
  final int days;
  final List<String> steps;
  const PlanTemplate(this.id, this.title, this.days, this.steps);
}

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
  ]),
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
  PlanTemplate('dulich', 'Du lịch có trẻ nhỏ', 10, [
    'Đặt phòng, vé',
    'Giấy tờ: căn cước, giấy khai sinh của bé',
    'Thuốc hạ sốt, men tiêu hoá, băng dán',
    'Quần áo, đồ bơi, áo khoác mỏng',
    'Bỉm, sữa, bình sữa, khăn ướt',
    'Đồ chơi, sách cho bé đi đường',
    'Sạc dự phòng',
    'Nhờ người trông nhà, tưới cây',
  ]),
  PlanTemplate('khambenh', 'Đưa người nhà đi khám bệnh', 3, [
    'Đặt lịch khám',
    'Mang căn cước, thẻ bảo hiểm y tế',
    'Mang sổ khám và đơn thuốc cũ',
    'Ghi sẵn triệu chứng, điều cần hỏi bác sĩ',
    'Nhịn ăn nếu phải xét nghiệm máu',
    'Nhờ người đưa đón',
    'Mua thuốc theo đơn',
    'Hẹn lịch tái khám',
  ]),
];
