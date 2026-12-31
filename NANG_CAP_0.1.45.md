# 0.1.45 Beta — ứng viên kiểm thử giải 2027

- Ô loại khỏi giải, nhập đăng ký theo từng suất, kiểm phiếu, nhập số ô đã bốc thủ công; không bốc thăm điện tử.
- Hạng mục nhiều cá có điểm theo loài, ngưỡng cân bao gồm/lớn hơn và tối đa, phân định đồng hạng theo giờ lên cá. Giữ tiêu chí cũ mặc định; cá không hợp lệ và chờ xét vẫn lưu lịch sử.
- Kết quả chính thức và ghi nhận trao giải tách biệt, có lịch sử chỉnh sửa. Không có ví ca câu, quy đổi thưởng thành tiền hoặc chức năng đặt cược.
- Bản này yêu cầu chạy migration và kiểm thử Rails/Discourse cùng Manager 0.4.25 trên bản sao dữ liệu trước khi triển khai. Không chạy rebuild production từ nhánh beta chưa được duyệt; sao lưu DB và uploads trước khi nâng cấp.
- Cọc trên danh sách kiểm phiếu chỉ ghi chú, không tự tạo giao dịch tài chính.
- Kiểm thử thực tế cần bao gồm nhận/trả/nối ca, các ca cùng ô, đính chính cá, giải mới và cũ, giới hạn số ô, quyền riêng tư, quà, trao giải, cỡ màn hình iPhone. Không tuyên bố đã kiểm thử runtime khi chưa có Discourse/PostgreSQL.

## Rà soát tiếp ngày 31/12/2026
- Nhận suất đã bốc có tên dài: kiểm tra đúng tên đầy đủ như đăng ký, chỉ rút gọn nhãn hiển thị ô/lịch sử theo giới hạn 50 ký tự cũ; không cắt tên trong danh sách.
- Truyền danh sách ô khóa vào thông tin dự phòng khi nhúng Manager.
- `node script/check_release_045.cjs`: đạt mô phỏng 130 ô, khóa 19 ô, 111 suất; phân trang, tìm suất trùng tên, kiểm phiếu, liên kết điều hành. `check_release_026.cjs`: đạt kiểm tra hợp đồng quyền riêng tư sau cập nhật trường ô khóa.
- Bổ sung request spec `spec/requests/sorae_release_045_spec.rb` cho giới hạn suất, bốc ô thủ công, tên dài, điểm theo loài, ngưỡng cân nghiêm ngặt, đồng điểm, xét cá và trao giải. **Chưa chạy request spec** vì thiếu Ruby/Rails/PostgreSQL.
- Chưa kiểm thử trình duyệt thực tế; các script cũ không đạt còn lại cũng không đạt trên main. Cần kiểm thử trên bản sao Discourse trước khi merge.
