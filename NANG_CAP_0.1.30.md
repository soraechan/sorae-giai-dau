# SORAE TRỰC TIẾP 0.1.30 Beta
- Giao diện giải đấu và TV gọn hơn, màu sắc/icon, giữ thứ tự hạng mục đã sắp xếp. TV hiện toàn bộ giải, thu gọn bảng phụ; Xem đủ để mở rộng. Mục tiêu vừa một màn hình với số hạng mục thông thường, nhiều hạng mục/tên dài có thể cần cuộn.
- Chủ hồ mở trang ở chế độ xem như cần thủ; chọn Điều hành chủ hồ để thấy công cụ sửa, thông tin & thiết lập, đồng điều hành, sao chép/xóa, tài chính. Không đổi kiểm tra quyền trên máy chủ.
- Dùng component điều hành ô chung của Manager qua đăng ký Symbol, có dự phòng đăng ký Ember cũ; dữ liệu lượt câu vẫn dùng chung. Các thao tác thưởng riêng của Manager bị giới hạn với lượt đã liên kết giải theo quy tắc hiện có; dùng luồng thưởng giải đấu tương ứng.
- Giữ tên công khai của cần thủ khi đã có; không đưa SĐT lên giao diện công khai.
- Không thêm migration. Yêu cầu Manager 0.4.12 để nhận các tối ưu đồng bộ.
- Bản patch chỉ áp dụng trên 0.1.29. Kiểm tra tĩnh và mô phỏng JS đã chạy; chưa kiểm thử server Discourse, iPhone/TV thực tế.
