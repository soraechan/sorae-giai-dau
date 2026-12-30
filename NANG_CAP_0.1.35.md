# SORAE TRỰC TIẾP v0.1.35 Beta

Bản vá từ v0.1.34. Manager vẫn v0.4.17; không thay đổi nghiệp vụ nhận ô, nối ca, dịch vụ, hóa đơn, thanh toán, lịch sử hoặc dữ liệu liên kết Manager.

- Bỏ lọc/tìm số ô khỏi sơ đồ giải; vẫn giữ toàn bộ vị trí ô, trạng thái và thao tác.
- Tab Cá lớn nhất/Cá nhỏ nhất: xếp hạng riêng theo điều kiện hạng mục, kể cả hạng sau top 3; tab Nhiều cá nhất dùng số đủ điều kiện, tab Đầu cá dùng số cá thực tế. Huy chương khác với cúp của ô giữ giải. Danh sách dưới sơ đồ xếp theo tab.
- Thẻ giải thưởng tối đa ba cột, hai cột trên vùng trung bình/hẹp, một cột trên điện thoại rất hẹp; giữ đơn vị kg cạnh số cân, nhãn không ép nhỏ, tiền thưởng nguyên số định dạng VND. TV giữ bố cục cũ.
- Xếp hạng: huy chương 1–3; nhật ký cá dùng ảnh có sẵn hoặc biểu tượng cá. Đính chính hỗ trợ chụp/chọn ảnh, xem trước; bỏ ảnh mới để giữ ảnh cũ, không tạo thêm lượt cá. Server dùng trình tải ảnh hiện có.
- Nhật ký thao tác giải: diễn giải tiếng Việt, so sánh trước/sau, giờ Việt Nam, lý do/actor; phân tách thay đổi hạng mục theo khóa, không hiển thị JSON/request key. Nhật ký trước đây chỉ hiển thị được chi tiết đã lưu. Dữ liệu gốc giữ nguyên.
- Không thêm migration, không sửa migration cũ, không đổi protocol Manager, không xóa file cũ.

## Kiểm tra
- check_release_035.cjs: logic xếp hạng/hiển thị, quyền riêng tư, định dạng thưởng và gửi ảnh đính chính (mock).
- check_ui_035.cjs --measure-only: đo chữ với 8 kích thước 320, 360, 375, 390, 430, 768, 1024, 1366 px; có fixture Playwright để chạy thêm khi có Chromium.
- check_static.py: 47 JS, 22 template, 19 migration không đổi.
- Bộ kiểm tra cũ: còn 5 kiểm tra đã không pass ở v0.1.34 (directory_013, hotfix_018_1, release_023, tv_015, ui_012). Các assertions cũ về bộ lọc đã bỏ và xếp hạng được điều chỉnh đúng với yêu cầu.
- Chưa chạy được Playwright render thật/RSpec do môi trường không có Chromium và Ruby/Discourse. Cần xác nhận iPhone Safari, tablet, PC, giao diện sáng/tối và chụp/tải ảnh thực tế trước khi triển khai chính thức.

## Cài đặt
Giải nén patch vào thư mục plugin sorae-giai-dau đang ở v0.1.34 (ghi đè file cùng tên). Hoặc dùng full nếu muốn trọn mã nguồn. Sao lưu, triển khai GitHub như thông thường rồi rebuild Discourse. Không cần nâng cấp Manager riêng.
