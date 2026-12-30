# SORAE TRỰC TIẾP 0.1.34 Beta
Nền cập nhật: 0.1.33. Phối hợp SORAE MANAGER 0.4.17.

- Form Báo cá / cân cá theo bố cục gọn của Manager: ghi chú thu gọn, chọn loại cá (danh mục hồ + tiêu chí giải/quà, loại khác hoặc chưa ghi loại), số cá, khối lượng và đơn vị kg/g, giờ thực tế và sửa giờ, ảnh tùy chọn nếu giải không bắt buộc, nút Xác nhận lưu.
- Giữ điều kiện tính giải, cân mỗi con, cá không cân, xử lý lên cá cuối giờ, bổ sung lượt, xác nhận, nháp, tải ảnh và chống gửi trùng. Không đổi thuật toán tính giải.
- Giải liên kết hồ dùng form thêm dịch vụ và các nghiệp vụ hóa đơn chung của Manager 0.4.17. Danh mục cá hồ chỉ thêm vào response điều hành của giải, không công khai dữ liệu nội bộ.
- Không có migration mới. Bản vá chỉ ghi đè file thay đổi.

Kiểm thử: check_release_034.cjs và kiểm thử hồi quy Node/Python; 5 bài kiểm thử cũ không đạt cả trên bản nền. Chưa chạy Discourse/Ruby/PostgreSQL và chưa kiểm tra trên điện thoại thực tế.
