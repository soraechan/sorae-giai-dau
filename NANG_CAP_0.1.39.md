# SORAE TRỰC TIẾP v0.1.39 Beta
Ngày 30/12/2026. Bản vá trên nền v0.1.38, dùng cùng SORAE MANAGER v0.4.20 Beta.

- Tách album giải đấu và ảnh từng hạng mục trao giải; hiển thị logo hồ/giải, ảnh thực đã tải lên, xem ảnh lớn và chuyển ảnh, chỉnh chú thích album. Quản lý ảnh giải thưởng giữ chức năng cũ, bổ sung chụp ảnh.
- Album co giãn theo chiều rộng, hỗ trợ sáng/tối. Giữ nguyên giao diện TV và logic xếp hạng, rung/quà, nhật ký, xác nhận giải của v0.1.38.
- Không có migration mới, không thay đổi quy tắc tính giải hoặc xóa dữ liệu.
- Bản patch-only chỉ chứa tệp mới/thay đổi; chép nội dung thư mục sorae-giai-dau vào đúng repo. Bản full là toàn bộ mã nguồn. Sao lưu, kiểm thử trên môi trường thử nghiệm rồi mới rebuild Discourse.
- Kiểm tra offline: check_static.py, check_templates_038.py, check_release_039.cjs, check_release_038.cjs, check_release_035.cjs. Có thêm kiểm thử API đính chính chú thích; chưa chạy được RSpec/Ember hay trình duyệt thật trong môi trường hiện tại. Sau rebuild cần kiểm tra album, quyền chỉnh sửa, chụp ảnh trên iPhone, mỗi tab xếp hạng và tạo rung/quà trên giải thử; kiểm tra giao diện sáng/tối.
