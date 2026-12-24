# SORAE TRỰC TIẾP 0.1.29 Beta — 24/12/2026

Nền 0.1.28 Beta. Cập nhật cùng Manager 0.4.0 Beta. Đọc hướng dẫn cài đặt và kiểm tra tại NANG_CAP_0.4.0.md trong plugin Manager.

## Thay đổi

- Trang điều hành giải dành cho người có quyền trong Manager có thể mở ngay cửa sổ chi tiết ô dùng chung của Manager: nhận/nối/đổi/trả ô theo quy định giải đang có, sửa tên, gọi dịch vụ, hóa đơn, thanh toán. Không cần đổi sang trang điều hành hồ để thao tác với lượt Manager đã liên kết; giữ các luồng cũ cho giải chưa liên kết. Báo/cân, ảnh, điều kiện giải, rung/quà vẫn dùng bộ xử lý hiện có.
- Trang Trực tiếp công khai chỉ theo dõi. Tên cần thủ đã nhập trong lượt Manager liên kết xuất hiện tại chi tiết ô và kết quả/nhật ký/xếp hạng/quà có liên kết xác định; không gửi SĐT hoặc tài chính. Tên từ Manager được công khai trong các phần mà chủ hồ cho phép hiển thị. Không gán tên người ngồi hiện tại cho cá/giải lịch sử khi không xác định được đúng lượt.
- Hạng mục giải thưởng theo thứ tự tạo, màu phân biệt, 3 cột desktop, 2 cột iPad và điện thoại.
- TV bỏ dòng bốn chỉ số tổng hợp, ưu tiên toàn bộ giải thưởng, hiển thị tên cần thủ ở các kết quả và lịch sử tương ứng. Nếu có quá nhiều giải, cho cuộn dọc thay vì cắt giải hay tự chuyển trang.
- Bỏ giao diện nút xuất CSV giải đấu; không xóa API đã có, không ảnh hưởng xuất dữ liệu thu chi Manager.

## Kiểm tra

Đã chạy kiểm tra ngoại tuyến JS/template và các hợp đồng mã nguồn 0.1.26; 19 migration cũ không thay đổi, không thêm migration cho Trực tiếp. Chưa kiểm thử Rails/Ember/Discourse thật hoặc chạy RSpec. Kiểm tra toàn bộ luồng nhận ô, báo cá, giải thưởng, ảnh, rung/quà, TV, quyền công khai và dữ liệu lịch sử trên máy chủ thử nghiệm trước khi áp dụng thật.
