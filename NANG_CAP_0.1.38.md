# SORAE TRỰC TIẾP v0.1.38 Beta — Hotfix
Ngày 30/12/2026. Dành cho nền v0.1.35 hoặc v0.1.37. Không áp dụng chồng lên v0.1.36 SAFE.

## Nội dung
- Sơ đồ ô: giữ đầy đủ ô vật lý, khôi phục danh sách và huy chương theo từng tab. Cá lớn, cá nhỏ, nhiều cá: Top 5 mặc định, chọn Top 3/5/10 hoặc xem tất cả.
- Xếp hạng: khôi phục bảng HTML gốc từ v0.1.35; hiển thị số hạng, ô, trọng lượng/đầu cá và giờ cân (nếu có). Mỗi nhóm có bộ giới hạn riêng. Dùng các thẻ option tĩnh, loại bỏ tên biến template trùng tên thẻ HTML. Component xếp hạng v0.1.37 được thay bằng bản tương thích an toàn để bản vá không để lại template cũ.
- Rung & quà: khôi phục toàn bộ logic tạo, sửa, lưu bản nháp, submit và gọi API từ v0.1.35. Chỉ nhóm lại các trường theo Chương trình & phần quà, Thời gian, Điều kiện; điều kiện nâng cao dùng details HTML tự nhiên. Số quà để trống = không giới hạn; cân tối thiểu 0 = không yêu cầu cân. Không sử dụng cơ chế checkbox ẩn/hiện hoặc handler toggle mới của v0.1.37.
- Nhật ký cá: giữ lọc theo ô/trạng thái, phân trang 5/10/20 và xem thêm cân tổng; sửa các option bị trùng tên biến. Giữ đủ thao tác, ảnh đính chính và quyền hiện hành.
- Giữ menu ở phía trên, nút thi đấu cạnh TV, logo, thời gian bắt đầu/kết thúc, ảnh giải thưởng, chọn ô xác nhận giải, quyền chỉnh sửa đã công bố, bố cục danh sách quản lý và liên kết Manager. Tối ưu lại chiều rộng biểu mẫu và trường ngày/giờ trên màn hình nhỏ.
- Không thay đổi backend, migration, API nghiệp vụ, điều kiện chấm giải, dữ liệu cá/giải/quà, quyền hay Sorae Manager. Không cần reset dữ liệu.

## Cập nhật
1. Tải bản patch-only, giải nén, chép đè đúng cấu trúc đường dẫn vào **repo sorae-giai-dau** (bên trong thư mục gốc plugin). Không dùng cho repo Manager.
2. Commit lên GitHub; kiểm tra plugin.rb là 0.1.38. Bản full là mã nguồn đầy đủ của plugin.
3. Sao lưu hệ thống theo quy trình quản trị của hồ, sau đó thử trên môi trường kiểm thử, rebuild Discourse và kiểm tra.
4. Sau rebuild, hard refresh (Ctrl+F5 hoặc đóng/mở lại trang trên iPhone).

## Kiểm tra
- check_static.py: cú pháp JS sau khi bỏ template/decorator, cân bằng các block.
- check_templates_038.py: cân bằng thẻ và nhánh template, không có tên biến lặp trùng với thẻ HTML đang sử dụng.
- check_release_035.cjs và check_release_038.cjs: kiểm tra logic xếp hạng thật với 45 ô, tất cả tám tab, Top 3/5/10 độc lập, nhật ký 50 lượt, quyền, ảnh đính chính, tạo/sửa quà với payload mô phỏng.
- check_ui_035.cjs --measure-only: kiểm tra độ rộng số/chữ ở 320–1366 px; không phải test giao diện trình duyệt.
- Mô trường không có Ember/Rails/Chromium thực thi: CHƯA kiểm thử thực tế trên Discourse/iPhone. Cần mở giải có dữ liệu, bấm từng tab; thử tạo một chương trình quà trên giải thử; kiểm tra bảng hạng và nhật ký; thử giao diện sáng/tối và các quyền. Không khẳng định hết lỗi runtime trước bước này.
