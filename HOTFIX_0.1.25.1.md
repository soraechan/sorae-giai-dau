# Hotfix 0.1.25.1 Beta – Bộ chọn ngày giờ

Ảnh báo lỗi trên Sorae.vn cho thấy cả trang tạo/chỉnh sửa giải và cửa sổ nhận ô ngừng hiển thị ở select giờ. Các chức năng nằm phía sau vẫn có đầy đủ trong mã nguồn 0.1.25. Nghi vấn bộ chọn giờ/phút dùng vòng lặp động trong component chung. Hotfix thay bằng các option HTML cố định, giữ định dạng 24h, giá trị gửi máy chủ và bản nháp. Khi thời gian chưa có dữ liệu, tránh lỗi gọi phương thức trên giá trị không phải chuỗi.

Phạm vi: chỉ component bộ chọn ngày giờ, số phiên bản, ghi chú và kiểm tra. Không sửa biểu mẫu tạo/chỉnh sửa, API, cơ sở dữ liệu, tính giải, phân quyền, sơ đồ ô, quà tặng, trình soạn văn bản, hoặc TV. Mọi file chức năng khác giống bản 0.1.25.

Kiểm tra trên Discourse thử nghiệm:
- Tạo mới: tải trọn trang qua cả hai bộ chọn giờ, giá ca, cách báo cá, thể thức, giải thưởng, điều lệ, nút công bố; chọn từng loại chương trình.
- Chỉnh sửa: giờ đã lưu hiển thị chính xác ở cả đầu và cuối; kiểm tra quyền điều hành trong trạng thái đang chạy/chờ tổng kết.
- Giờ 00:00, 06:15, 18:30, 23:59; ngày giờ tùy chọn có thể để trống; khôi phục bản nháp.
- Cửa sổ nhận ô, báo cá, tặng quà có bộ chọn giờ hoạt động.
- Kiểm tra cả desktop/mobile, xác nhận dữ liệu trên chương trình thử nghiệm.
- Bản này chỉ được kiểm tra offline, chưa chạy trong Discourse thật; nguyên nhân runtime cần được xác nhận qua console trên máy chủ.
