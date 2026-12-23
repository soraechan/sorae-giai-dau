# SORAE TRỰC TIẾP v0.1.25 Beta

- Chủ hồ và đồng điều hành có thể sửa thông tin, thời gian, tổng số ô, cách báo cá, tiêu chí, ngưỡng cân, quy tắc mỗi ô một giải, yêu cầu ảnh và thêm/sửa/xóa hạng mục trước khi công bố. Giữ nguyên quyền xóa giải và cấp quyền.
- Có thể sửa thể thức trong lúc chạy qua API /info; không chuyển chế độ tổ chức/loại chương trình sau khi đã bắt đầu để tránh mất dữ liệu. Không giảm số ô dưới ô đã có dữ liệu.
- Các hạng mục tự động vẫn tính dẫn đầu tạm thời; có nút xác nhận theo bảng xếp hạng hoặc sửa kết quả (lý do bắt buộc). Kết quả sửa không cộng thêm cá, cân hoặc quà. Nếu kết quả/tiêu chí thay đổi sau xác nhận, cần xác nhận lại trước khi công bố. Nút trao giải chung xác nhận các kết quả tự động chưa xác nhận; sau công bố chỉ thay đổi kết quả bằng thao tác xác nhận/sửa rõ ràng (hoặc mở lại tổng kết).
- Hạng mục thủ công đều có nút xác nhận/sửa/gỡ từ khi bắt đầu. Cá đầu/cuối chọn ô, ngày giờ 24h tùy chọn, nút Lưu & công bố.
- Báo cá bổ sung khi tổng kết: xác nhận cá lên đúng giờ; phần nội dung cuộn, nút gửi luôn ở dưới cửa sổ.
- Migration mới thêm JSONB confirmed_auto_awards; không sửa migration cũ. Giải đã công bố trước khi nâng cấp chưa có snapshot mới vẫn đọc kết quả theo cơ chế cũ cho đến khi chủ hồ xác nhận.
- Kiểm tra tĩnh JS/template và bài kiểm tra logic JS cục bộ; RSpec được bổ sung nhưng chưa chạy trên Discourse/Rails thật.
