# Sorae Trực Tiếp 0.1.49

- Chủ hồ: tiêu đề/trạng thái/nút bắt đầu hoặc kết thúc phía trên; nhóm chức năng chuyển nội dung thay vì cuộn toàn trang. Mặc định theo trạng thái thực tế (chuẩn bị, điều hành, tổng kết), vẫn truy cập được các chức năng cũ.
- Nhận ô: danh sách thu gọn, tìm STT/tên/ô, lọc trạng thái/gói, sắp xếp, chọn theo bộ lọc, sửa từng suất, áp dụng thiết lập chung riêng cho các suất được chọn; giờ Việt Nam định dạng 24 giờ, tổng giá dự kiến, tiến độ từng nhóm tối đa 25. Không tự thu tiền.
- Thông tin ca đã nhận được lấy từ lượt Manager liên kết nếu có; không suy đoán dữ liệu cũ thiếu liên kết.
- Không migration, không thay đổi Manager, quyền công khai, tính giải hoặc TV. Giá ca/điều lệ công khai giữ nguyên.
- Kiểm tra cục bộ: check_static.py, check_templates_038.py, check_release_048.cjs, check_release_049.cjs, STATIC_ONLY=1 check_layout_0481.cjs. Cần thử trên Discourse thực và điện thoại sau rebuild.
