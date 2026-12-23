# SORAE TRỰC TIẾP v0.1.24 Beta — 23/12/2026

Nâng cấp trực tiếp từ v0.1.23, không thay đổi nhóm tài khoản hoặc cơ chế phân quyền của bản trước.

## Các thay đổi

1. Hạng mục mới Nhiều cá nhất mặc định mọi loại cá (kể cả chưa ghi loại), ngưỡng riêng 0 kg. Hạng mục cũ giữ nguyên cấu hình; người điều hành có thể chủ động sửa.
2. Điều chỉnh tiêu chí đầu cá: mở biểu mẫu riêng với state và nháp; ngừng áp dụng phản hồi đồng bộ cả khi yêu cầu đã gửi trước khi mở. Khi lưu lỗi, giữ biểu mẫu và dữ liệu. Đóng hoặc lưu xong mới đồng bộ.
3. Nút Tạm dừng/Tiếp tục tặng quà. Mỗi khoảng dừng lưu riêng, không kéo dài hạn chương trình; báo cá vẫn hoạt động, không phát sinh quà cho cá lên trong khoảng dừng. Quà đã trao không bị thu hồi. Chương trình dừng từ phiên bản trước có thể tiếp tục khi chưa hết giờ, khoảng dừng được lưu lại. Nếu chỉ xác nhận một khoảng giờ rộng giao với thời gian tạm dừng thì không suy đoán đủ điều kiện quà; nhập giờ lên cá chính xác để xét. Bản sao không mang theo lịch sử dừng.
4. Chủ hồ/admin có thể thêm, sửa, đổi thứ tự tự động hoặc xóa hạng mục khi giải mở, đang thi đấu hoặc chờ tổng kết. Xác nhận và nhập lý do nếu thay đổi tiêu chí sau khi khóa; nhật ký ghi nhận. Giữ tối thiểu 1 và tối đa 20 hạng mục. Giải đã công bố vẫn khóa tiêu chí (mở lại nếu cần); chỉ cho sửa phần thưởng theo quy tắc cũ. Ảnh của hạng mục bỏ trong khi đang thi đấu vẫn giữ trong dữ liệu.
5. Bảo toàn Markdown gốc của điều lệ và thông tin thưởng; không gửi lại hai trường khi chỉnh sửa phần khác. Không chấp nhận callback bị mất xuống dòng tương đương nội dung. Giữ trình soạn Discourse, tải ảnh, thêm nút Markdown gốc để chỉnh trực tiếp khi cần. Nội dung đã bị mất xuống dòng trong dữ liệu cũ không thể phục hồi tự động.
6. Tất cả điều khiển ngày giờ của plugin dùng ngày + chọn giờ 00–23, phút 00–59; lưu giờ Việt Nam như trước.
7. Khi cân muộn, tích xác nhận cá lên đúng thời gian là đủ để ghi nhận (không ép nhập giờ chính xác vì có hạng mục cá lên đầu/cuối). Nếu có khung quà tạm dừng thì áp dụng quy tắc ở mục 3.
8. Tổng trọng lượng lớn nhất, Cá lên đầu tiên, Cá lên cuối cùng chuyển sang chủ hồ xác nhận/công bố. Chọn ô; nhập tổng kg cho giải tổng cân; giờ lên cá tùy chọn cho cá đầu/cuối; xác nhận để hiển thị. Không tạo thêm lượt cân hoặc cộng lại tổng kg. Cá to/nhỏ, nhiều cá và gần mục tiêu vẫn tự động. Giải đã công bố theo thuật toán cũ giữ chế độ cũ; giải đang chạy chuyển sang thủ công. Khi mỗi ô chỉ nhận một giải, hệ thống không cho xác nhận ô đã có giải khác; các ô đã công bố thủ công thuộc ba hạng mục này được giữ không bị bảng tự động giành lại. Có thể gỡ kết quả khi cần.

## Nâng cấp

- Sao lưu DB + uploads và mã nguồn v0.1.23 trước khi nâng cấp. Nên chạy trên diễn đàn thử nghiệm cùng phiên bản Discourse trước.
- Giải nén full ZIP, đưa nội dung trong thư mục sorae-giai-dau lên gốc repo. Nếu đang đúng v0.1.23, dùng patch-only để ghi đè các đường dẫn tương ứng, không xóa tệp khác.
- Commit/push repo cấu hình trong Discourse. VPS Docker chuẩn: `cd /var/discourse && ./launcher rebuild app`.
- Migration 20261223000016 bổ sung hai cột lịch sử dừng quà, backfill chế độ công bố của ba giải. Không xóa dữ liệu cân, ô, quà, ảnh hoặc cấu hình phân quyền.
- Không chạy rollback migration trên DB thật nếu chưa sao lưu lịch sử mới.

## Kiểm tra

- Node: script/check_release_024.cjs, check_release_023.cjs, check_release_022.cjs, check_release_019.cjs, check_release_018.cjs.
- Python: script/check_static.py.
- Request specs bổ sung tại spec/requests/sorae_release_024_spec.rb và các spec lịch sử được chỉnh theo thay đổi chủ ý.
- Môi trường đóng gói không có Ruby, Rails, PostgreSQL, Discourse/Glimmer thực tế. Chưa chạy request specs, build hoặc thao tác trên Sorae.vn. Cần kiểm tra thực tế sau build, nhất là soạn thảo rich text, iPhone, đồng bộ từ nhiều máy và migration.
