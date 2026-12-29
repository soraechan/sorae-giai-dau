# SORAE TRỰC TIẾP 0.1.31 Beta

Cập nhật cùng SORAE Manager 0.4.13 Beta.
- Giao diện giải thưởng, sơ đồ, xếp hạng, nhật ký và thông tin giải: bố cục thích ứng, icon, màu theo trạng thái, giao diện sáng/tối.
- Sơ đồ hiển thị số liệu cá theo từng loại, số lượng và khối lượng đã cân, danh sách theo chế độ đang chọn, ô đang giữ giải dựa trên kết quả hạng mục thực tế. Giữ thứ tự hạng mục do điều hành thiết lập.
- Điều hành ô liên kết dùng bảng Manager; chế độ cần thủ không có quyền chỉnh sửa hoặc xem dữ liệu riêng tư của chủ hồ.
- Không tự chuyển lượt giải cũ chưa liên kết. Các lượt đó giữ luồng cũ. Không sửa/rút lượt cá đang có thưởng liên kết trước khi xử lý bản ghi thưởng tương ứng.

## Cập nhật
Sao lưu dữ liệu và mã nguồn trước khi cập nhật. Bản patch chỉ dành cho nền 0.1.30; cập nhật cả hai plugin trước khi rebuild Discourse. Không xóa dữ liệu cũ.

## Kiểm tra
Chạy check_static.py, check_release_030.cjs, check_release_031.cjs trong thư mục script. Kiểm tra trên Discourse thử nghiệm: xem như cần thủ, điều hành chủ hồ, chọn ô, báo cá/cân cá, quà và thưởng, thay đổi thứ tự giải, tab sơ đồ, màn hình TV; kiểm tra sáng/tối trên điện thoại, tablet, PC. Kiểm tra kỹ quyền xem và sửa, số tiền và số cá không bị ghi nhận hai lần. Kiểm tra offline không thay thế kiểm thử Rails/Ember trên máy chủ.
