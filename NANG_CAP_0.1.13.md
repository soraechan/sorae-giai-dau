# SORAE TRỰC TIẾP v0.1.13 Beta — 22/12/2026

Cơ sở: v0.1.12 Beta. Không có migration, không sửa bảng dữ liệu, không thêm nghiệp vụ tài chính. Không sửa thuật toán giải thưởng, quy trình nhận/trả/nối ca, upload, lưu nháp hay Rung.

## Thay đổi
- Trang chủ /giai-dau: thống kê theo trạng thái (tất cả, đang diễn ra, chờ tổng kết, sắp diễn ra/nhận đặt ô, đã kết thúc, đã hủy), ưu tiên đúng thứ tự; phân nhóm thẻ giải, logo nếu có, người tổ chức, ngày giờ, giá ca, lượt cân và suất đã đặt khi được phép, tối đa ba hạng giải tự động có kết quả, một chương trình quà cùng kho nếu được công khai. Số đếm theo tập đang lọc trước khi chọn trạng thái; tối đa 30 chương trình/trang.
- Tìm theo tên giải/hồ, địa chỉ hoặc Username, lọc ngày, trạng thái, loại chương trình, phân trang giữ bộ lọc. Số thời gian còn lại trên thẻ là ảnh chụp tại lúc truy cập API, không phải đồng hồ giây tự chạy; mở chi tiết để xem trực tiếp.
- Người tổ chức: lấy tài khoản đang tồn tại từ owner_id sẵn có; ảnh đại diện nếu Discourse cung cấp avatar template; click Username tới /giai-dau?owner=<username>, hồ sơ tới /u/<username>. Sau đổi Username, link mới dùng Username hiện tại; link cũ theo tên không đảm bảo chuyển hướng, nhưng quan hệ dữ liệu theo ID không mất.
- Chương trình của tôi: /giai-dau?mine=true cần đăng nhập; chỉ lọc owner_id chính mình. Tạo/chỉnh sửa/copy/xóa vẫn dùng quyền hiện có. Sao chép từ danh sách hoặc chi tiết. Giải riêng tư/chỉ qua liên kết có nhãn cho người quản lý.
- Quyền riêng tư: giữ scope cũ (khách thấy public, chủ được phép tạo thấy thêm của mình, admin thấy toàn bộ). Không tìm theo danh tính, địa chỉ hoặc ngày bị ẩn đối với người không có quyền; chỉ đếm trong scope đã lọc. Metadata người tổ chức bị bỏ nếu identity tắt. Không đưa ghi chú, tên riêng khách, grants hay dữ liệu vận hành riêng vào preview. TV giữ chế độ xem công khai kể cả admin. Không đổi cơ chế token hay quyền nhóm.
- TV trực tiếp: bỏ toàn bộ sơ đồ ô, bảng xếp hạng và cá gần đây song song, Rung bên dưới. Khung 16:9, không xoay trang, màu theo Sorae/sáng/tối, giữ polling và chuông. Giới hạn 4 hạng mục, tối đa 5 hạng cân hoặc 3 cân + 3 số cá, 4 nhật ký gần nhất, 2 chương trình Rung và 1 quà phát sinh. Phần còn lại xem trên trang chi tiết. Sơ đồ ô thường giữ nguyên. 
- Tăng specificity CSS thống kê điện thoại 2 cột và cụm icon. Không thay đổi logic báo cá và tải ảnh.

## Cài đặt
1. Sao lưu Discourse và repo plugin; xác nhận đang dùng 0.1.12 và không có chỉnh sửa khác chưa hợp nhất.
2. ZIP patch-only: giải nén, chép nội dung thư mục sorae-giai-dau vào gốc repo plugin hiện tại giữ đúng thư mục. ZIP đầy đủ dành cho bản cài mới/đối chiếu. Không tạo thư mục lồng. Không chép vào container tạm.
3. Commit và push vào repo/nhánh đã khai báo tại hooks.after_code trong /var/discourse/containers/app.yml. Giữ nguyên URL repo nếu đúng.
4. SSH VPS:
   ```bash
   cd /var/discourse
   ./launcher rebuild app
   ```
5. Mở /giai-dau và /admin/upgrade; kiểm tra version, tải lại trang; thử trình duyệt riêng tư nếu giao diện cũ vẫn hiện. Đừng xóa dữ liệu/migration. Nếu lỗi, lưu log build/Console, khôi phục commit 0.1.12 và rebuild.

## Kiểm thử và giới hạn
- check_static.py: cú pháp JS sau bỏ decorator/template, cân bằng block template, 11 migration cũ trùng byte, không tìm thấy bảng/route thanh toán.
- check_directory_013.cjs: kiểm tra view-model JS thật (không Ember), nhóm và đếm, filter phân trang, định dạng trọng lượng và giờ còn lại, link tác giả, template TV không sơ đồ, trang thường giữ sơ đồ, kiểm tra source guard quyền riêng tư.
- check_upload_011.mjs: XHR giả lập tiến trình, phản hồi, lỗi mạng, request key.
- Thêm spec/requests/sorae_directory_013_spec.rb cho Rails: lọc tác giả/ẩn danh tính/private, count, thứ tự, ngày sai, mine, payload và TV. Chưa chạy do không có Ruby/Rails/Discourse.
- Chưa chạy full Ember compile, browser/iPhone/TV thực, R2 thực, kiểm thử tải lớn PostgreSQL. Preview tính hạng cùng thuật toán đang có cho các giải trang hiện tại; nhiều lịch sử cân có thể cần đo hiệu năng thực tế. Script check_ui_012.cjs là fixture lịch sử 0.1.12, không đại diện TV mới.
- Cần test staging bằng khách, chủ hồ A/B, admin: không lộ giải/tác giả bị ẩn qua filter/count/direct API; đổi username; xem kết quả và quà; copy; giữ nội dung nhập khi polling; TV nhiều hạng và ảnh; mobile 390px; upload ảnh R2; console không có lỗi. Chưa triển khai VPS.

## Danh sách file mới/thay đổi
- `NANG_CAP_0.1.13.md` — mới
- `app/controllers/sorae_tournaments/tournaments_controller.rb` — sửa
- `app/models/sorae_tournaments/visibility.rb` — sửa
- `assets/javascripts/discourse/components/sorae-giai-dau-board.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-live-board.gjs` — sửa
- `assets/javascripts/discourse/controllers/sorae-giai-dau.js` — sửa
- `assets/javascripts/discourse/routes/sorae-giai-dau.js` — sửa
- `assets/stylesheets/sorae-giai-dau.scss` — sửa
- `plugin.rb` — sửa
- `script/check_directory_013.cjs` — mới
- `spec/requests/sorae_directory_013_spec.rb` — mới
