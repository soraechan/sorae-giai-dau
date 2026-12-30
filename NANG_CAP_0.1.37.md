# SORAE TRỰC TIẾP v0.1.37 Beta
Nền: v0.1.35 đã khôi phục, không áp dụng SORAE SAFE v0.1.36.
- Thanh tab trên cùng; logo hồ/giải lớn hơn, tên giữa, nút bắt đầu/kết thúc/trao giải/mở lại cùng nhóm TV/chia sẻ/chuông.
- Rung & quà: nhóm quà, thời gian, điều kiện; tùy chọn giới hạn số quà và cân; giữ đủ tiêu chí nâng cao và bản nháp.
- Giải thưởng: ảnh trực tiếp trên thẻ (nếu được phép xem); chọn ô bằng bảng số trong cửa sổ kết quả, giữ sửa/xác nhận/gỡ giải thủ công, cảnh báo kiểm tra đối soát. Kết quả tự động vẫn sửa theo cơ chế xác nhận/điều chỉnh hiện có.
- Top 3/5/10; mặc định Top 5, theo từng nhóm, mở rộng/thu gọn. Sơ đồ vẫn đủ số ô; phần chi tiết 3 tab xếp hạng hiển thị Top 5 mặc định.
- Nhật ký cá: 5/10/20 lượt, lọc ô/trạng thái, phân trang và thu gọn; cùng màu nền nhẹ, dùng ảnh nếu có, giữ đính chính, bổ sung cân, hủy. Phân trang trên 50 lượt gần nhất do API cũ cung cấp; không thay đổi chính sách lưu dữ liệu. Cân tổng có mở rộng riêng.
- Danh sách giải ở ngữ cảnh Manager: một hàng/thẻ, logo, thời gian, tiến độ đặt ô, điều hành trực tiếp.
- Không sửa migration, API ghi nhận/chấm giải, quyền hay dữ liệu tài chính.
- Kiểm tra offline: check_static.py, check_release_035.cjs, check_release_037.cjs, check_ui_035.cjs --measure-only (320–1366px) đạt. Chromium/Ember/Rails runtime không có trong môi trường; cần kiểm tra thật trên bản thử nghiệm trước khi đưa vào sử dụng. check_directory_013.cjs đã lỗi cùng assertion về markup TV trên bản nền v0.1.35.
- Patch chỉ cho nền v0.1.35; chép đúng đường dẫn bên trong thư mục plugin; không áp dụng chồng trên v0.1.36 SAFE.
