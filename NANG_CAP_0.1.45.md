# 0.1.45 Beta — ứng viên kiểm thử giải 2027

- Ô loại khỏi giải, nhập đăng ký theo từng suất, kiểm phiếu, nhập số ô đã bốc thủ công; không bốc thăm điện tử.
- Hạng mục nhiều cá có điểm theo loài, ngưỡng cân bao gồm/lớn hơn và tối đa, phân định đồng hạng theo giờ lên cá. Giữ tiêu chí cũ mặc định; cá không hợp lệ và chờ xét vẫn lưu lịch sử.
- Kết quả chính thức và ghi nhận trao giải tách biệt, có lịch sử chỉnh sửa. Không có ví ca câu, quy đổi thưởng thành tiền hoặc chức năng đặt cược.
- Bản này yêu cầu chạy migration và kiểm thử Rails/Discourse cùng Manager 0.4.25 trên bản sao dữ liệu trước khi triển khai. Không chạy rebuild production từ nhánh beta chưa được duyệt; sao lưu DB và uploads trước khi nâng cấp.
- Cọc trên danh sách kiểm phiếu chỉ ghi chú, không tự tạo giao dịch tài chính.
- Kiểm thử thực tế cần bao gồm nhận/trả/nối ca, các ca cùng ô, đính chính cá, giải mới và cũ, giới hạn số ô, quyền riêng tư, quà, trao giải, cỡ màn hình iPhone. Không tuyên bố đã kiểm thử runtime khi chưa có Discourse/PostgreSQL.
