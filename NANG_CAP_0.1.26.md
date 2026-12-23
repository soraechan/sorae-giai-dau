# SORAE TRỰC TIẾP 0.1.26 Beta

## Phạm vi
Nền: **0.1.25.1 Hotfix**; gói patch so với **0.1.25**, gồm cả hotfix bộ chọn ngày giờ. Không thay thế bằng mã nguồn phiên bản cũ. Không thay đổi quyền chủ hồ / đồng điều hành, các thuật toán xét giải, hệ thống rung/quà, bộ soạn nội dung Discourse, đồng hồ đếm ngược, chu kỳ đồng bộ hoặc giao diện TV.

1. Tạo / chỉnh sửa giải: hiển thị đầy đủ biểu mẫu một trang, gồm chế độ tổ chức, loại chương trình, thông tin chung, thời gian và giá ca, chế độ ghi nhận, tiêu chí, cảnh báo ca, giải thưởng, điều lệ và thông tin giải thưởng khác. Thêm nút chọn nhanh giờ sau khi chọn ngày, thời lượng, nút Lưu & cập nhật ở cuối trang chỉnh sửa. Chế độ tổ chức và loại chương trình đã khóa được hiển thị thay vì biến mất; không đổi cấu trúc giải đã có dữ liệu. Chủ hồ và đồng điều hành vẫn sửa thông tin và thể thức khi đang chạy hoặc tổng kết như 0.1.25.
2. Bổ sung ô khi chờ công bố/hết giờ: tên và thời điểm nhận ô thực tế tùy chọn. Nhà hồ xác nhận đã tham gia đúng giờ. Có hai nút: xác nhận bổ sung ô hoặc xác nhận & báo cá ngay. Không tự tạo một ca đang câu hoặc giả định giờ nhận ô. Lưu lịch sử người thao tác, không đếm lặp khi gửi lại. Ô bổ sung hiển thị màu xanh dương, không làm mất thông tin đặt trước hoặc nhật ký cũ.
3. Báo cá bổ sung: tên riêng cho cửa sổ, chọn ô, số cá, trọng lượng tùy chế độ, loại cá, giờ tùy chọn, ảnh, ghi chú. Tích xác nhận đúng thời gian trước nút gửi cố định. Có thể bổ sung ô cùng báo cá; các dữ liệu được lưu chung trong giao dịch. Khi không có giờ lên cá chính xác, lưu khung giờ xác nhận, không tự coi giờ cân là giờ lên cá. Quà tiếp tục xét theo khung giờ hợp lệ và quy tắc cũ.

## Cài đặt
- Sao lưu cơ sở dữ liệu, thư mục plugin và mã nguồn đang chạy trước khi cài. Thử trên Discourse thử nghiệm trước.
- Gói full là toàn bộ thư mục `sorae-giai-dau`. Gói patch chỉ gồm các tệp mới/thay đổi so với 0.1.25, có thể chép đè vào 0.1.25 hoặc 0.1.25.1; không xóa thư mục plugin khi dùng patch. Nếu triển khai từ GitHub, cập nhật repository mà cấu hình Discourse đang trỏ tới rồi rebuild.
- Có migration mới 20261223000018: mở rộng loại sự kiện nhận ô và thêm unique index riêng cho bổ sung ô. 17 migration cũ nguyên vẹn. Không xóa bảng hoặc dữ liệu. Không rollback migration sau khi đã tạo bản ghi bổ sung; khi cần rollback cả DB, dùng bản sao lưu phù hợp.
- Lệnh rebuild thông thường (với cài đặt Docker Discourse chuẩn): `cd /var/discourse && ./launcher rebuild app`.

## Kiểm tra trước khi cập nhật hệ thống chính
- Mở tạo mới và chỉnh sửa bằng desktop, iPhone/Android. Kiểm tra hiển thị hết các phần bên dưới giờ bắt đầu, giờ kết thúc; chọn giờ 00:00, 06:15, 18:30, 23:59; thử cả 3 loại chương trình.
- Lưu thay đổi khi đang chạy bằng chủ hồ và người đồng điều hành; thành viên thường chỉ xem. Đồng điều hành không có quyền xóa giải.
- Nhận ô đang chạy như cũ; thử hết giờ, bổ sung chỉ tên hoặc bỏ trống cả tên/giờ; thử xác nhận & báo cá ngay, đúng ô; gửi lại không tăng hai lần; không phát sinh ca mới.
- Báo 2 cá chưa cân; cân một cá; báo cáo sau deadline (không ghi giờ thật thì xác nhận đúng giờ); thử ảnh, sửa giờ, ghi chú, khung giờ quà và quyền xem công khai.
- Kiểm tra giải thưởng, bảng xếp hạng, điều lệ Markdown có xuống dòng, ca đã nhận, Rung & quà, dữ liệu đã công bố, TV và chế độ xem cần thủ.

## Kiểm tra mã nguồn
`node script/check_hotfix_025_1.cjs`, `node script/check_release_026.cjs`, `node script/check_release_025.cjs` và `python script/check_static.py` kiểm tra logic view-model/kết cấu mã offline. Request spec mới: `spec/requests/sorae_release_026_spec.rb`. Cần chạy trong môi trường Discourse/Ruby/PostgreSQL; chưa xác nhận bằng runtime Discourse thực. Script 0.1.23 có assertion lịch sử yêu cầu quyền owner-only của most_criteria, đã không còn đúng từ 0.1.25 (đồng điều hành được sửa), không thay đổi quyền để làm assertion cũ chạy qua.

Kết quả đối chiếu: các script offline 0.1.16, 0.1.13, 0.1.17, 0.1.18, 0.1.19, 0.1.20, 0.1.22, 0.1.24, 0.1.25, 0.1.25.1 và 0.1.26, kiểm tra TV, tải ảnh và quyền riêng tư đều đạt. Hai assertion lịch sử của 0.1.18.1 và 0.1.23 không đạt giống hệt bản nền 0.1.25.1; kiểm tra giao diện qua Playwright 0.1.12 không chạy được vì chưa có trình duyệt Playwright. Không sửa các kiểm tra cũ nhằm che lỗi. Cần chạy spec và kiểm tra giao diện trên máy chủ thử nghiệm.
