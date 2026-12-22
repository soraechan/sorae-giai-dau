# SORAE TRỰC TIẾP v0.1.15 Beta – giao diện TV
Nâng từ 0.1.14 Beta. Chỉ sửa giao diện trình chiếu TV.
- Title, đồng hồ, 4 chỉ số chính lớn hơn. Bỏ số chưa đặt trên TV (trang thường giữ nguyên).
- Hạng mục: số ô và trọng lượng/số cá tách dòng, làm nổi bật giải lớn/nhỏ bằng viền/nền màu, hiển thị giờ cân nếu có và được phép. Tối đa 4 hạng mục như trước; tên và phần thưởng quá dài được rút gọn trên TV.
- Bảng xếp hạng và cá vừa lên song song. Thay cỡ chữ theo số dòng và số hạng mục; nếu có 1 dòng thì lớn nhất, nhiều dòng thì giảm để vừa khung. Tối đa 5 hạng cân (hoặc 3 cân + 3 số cá) và 4 lượt cân gần nhất như 0.1.14. Có ảnh nếu API công khai ảnh, ảnh lớn hơn khi ít lượt.
- Lượt mới nhất có hiệu ứng màu trong 6 giây khi dòng được dựng hoặc cập nhật trạng thái latest; tôn trọng prefers-reduced-motion. Không tự ẩn điều khiển (để dễ thoát/toàn màn hình/chọn nền/chuông/QR), chỉ thu nhỏ. Không thay đổi thời gian đồng bộ.
- TV 16:9, không cuộn, không luân phiên, không sơ đồ ô. Rung vẫn ở dưới khi có dữ liệu công khai. Giữ màu theo Sorae/sáng/tối. Chữ có thể bị rút gọn khi nội dung quá dài; chưa xác nhận tất cả màn hình thực tế.
- Không sửa logic tính giải, dữ liệu, API, quyền, upload, trang danh sách, giao diện web/điện thoại thường, migration.
## Kiểm thử
check_tv_015.cjs kiểm tra getter hiển thị, cỡ chữ theo mật độ, thời điểm cân, giới hạn dữ liệu, đồng hồ nhiều ngày, marker lượt mới, điều kiện hiển thị. check_directory_013.cjs và check_upload_011.mjs cho hồi quy JS. check_static.py kiểm tra 40 JS (bỏ decorator/template), 17 template cân bằng block, 11 migration cũ. Chưa dựng Ember/Discourse hoặc đo layout bằng Chromium/TV thật do không có browser binary và môi trường build thực. Cần xem thử 720p/1080p/4K, 1/2/4 hạng mục, có/không Rung, nhiều lượt cân, giờ dài và sáng/tối.
## Cài
Sao lưu repo và dữ liệu, xác nhận đang dùng 0.1.14. Giải nén patch-only, chép đúng các file trong sorae-giai-dau vào repo plugin, commit/push đúng nhánh Git trong app.yml. SSH:
```bash
cd /var/discourse
./launcher rebuild app
```
Tải lại TV. Nếu lỗi, khôi phục commit 0.1.14, rebuild; không xóa dữ liệu/migration.
