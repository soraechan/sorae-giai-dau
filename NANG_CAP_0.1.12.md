# SORAE TRỰC TIẾP v0.1.12 Beta — 22/12/2026

Nền: sorae-giai-dau-v0.1.11-beta.zip. Phiên bản tập trung trải nghiệm vận hành; không thay đổi cơ sở dữ liệu, API, quyền server, tiêu chí tính giải hoặc quy trình Rung. Không thêm kế toán, thu chi, doanh thu.

## Nội dung
- Nút TV, chia sẻ, QR, chuông riêng biệt, luôn thấy; QR mở lớp phủ có nút đóng.
- Tổng quan bốn chỉ số chính cùng hàng trên máy tính, hai cột trên điện thoại; thông tin phụ nhỏ gọn. Nút bắt đầu/dừng giờ/trao giải/mở lại hiện ngay trên đầu trang cho người có quyền. Báo cá hiện khi đang thi đấu hoặc đang tổng kết, không hiện trước khi bắt đầu. Không thay đổi điều kiện công nhận cá.
- Giải thưởng trước sơ đồ ô. Điều hướng bằng biểu tượng và điều hành chủ hồ bên dưới sơ đồ. Nhóm cảnh báo, quản lý ô, quà, ảnh, xuất CSV gọn lại; quyền riêng tư vẫn giữ nguyên.
- Tạm ngưng cập nhật AJAX khi đang nhập thông tin, mở cửa sổ ô/cân hoặc trình quản lý đang hiển thị; chặn kết quả cập nhật đến muộn nếu có bản nháp. Đồng hồ vẫn chạy, người xem khác vẫn đồng bộ độc lập. Sau khi lưu/đóng, cập nhật tiếp theo. Không đồng nghĩa với khóa đồng thời nhiều trọng tài.
- Bản nháp chữ/số cục bộ trong tab của tài khoản và giải tương ứng, tối đa 24 giờ kể từ lần lưu. Nếu bấm F5 hoặc trang bị đóng/mở lại trong cùng phiên tab, mở đúng biểu mẫu, chọn Khôi phục bản nháp. Có thể xóa nháp. Không tự gửi, không lưu tệp ảnh/dữ liệu ảnh vào nháp; hãy kiểm tra nhật ký trước gửi lại và chọn lại ảnh nếu tải trang. Khi đóng tab, trình duyệt xóa sessionStorage hoặc thiết bị khác, không đảm bảo khôi phục. Không dùng máy chung cho dữ liệu riêng tư nếu không kiểm soát được phiên.
- Tiến độ, tốc độ upload, khóa gửi lặp, nén ảnh và R2 qua cơ chế Discourse từ 0.1.11 giữ nguyên. Không thay đổi hóa đơn/giá trị tiền.
- TV: khung cố định tỷ lệ 16:9, không tự đổi trang, không có menu luân phiên; thời gian, các thẻ giải, sơ đồ, hạng đầu, cá gần đây và Rung. Tối đa 4 hạng mục, 150 ô đầu, 5 hạng cân hoặc 3 hạng cân + 3 hạng số cá, 2 lượt cân, 2 chương trình quà và 1 quà phát sinh; phần vượt giới hạn báo trên màn hình nếu có hoặc xem toàn bộ ở trang giải. Với 90 ô, hiển thị tất cả 90. Mục bị ẩn theo quyền riêng tư không được mở lại qua TV. Có tùy chọn nền TV sáng/tối/theo Sorae.

## Nâng cấp
1. Tạo bản sao lưu Discourse (Quản trị > Sao lưu) và tải bản sao về nơi an toàn. Sao lưu repo plugin đang dùng trên máy quản trị và app.yml. Xác nhận bản đang chạy là 0.1.11; nếu đã sửa nội bộ, so sánh các file trước khi chép.
2. Giải nén ZIP patch-only. Bên trong có thư mục sorae-giai-dau; chép **nội dung** vào thư mục gốc repo plugin hiện tại, giữ đúng đường dẫn, không tạo thư mục lồng. Không xóa file cũ. ZIP đầy đủ dành cho bản cài mới hoặc đối chiếu. Không chép file vào container đang chạy vì rebuild sẽ lấy mã từ repo theo app.yml.
3. Kiểm tra thay đổi, commit và push vào đúng repo/nhánh Git đã khai báo ở hooks.after_code trong /var/discourse/containers/app.yml. Không thay URL repo nếu đang hoạt động.
4. SSH vào VPS, chạy:
   ```bash
   cd /var/discourse
   ./launcher rebuild app
   ```
   Chờ hoàn tất. Có thể gián đoạn web. Kiểm tra trang /admin/upgrade và /giai-dau, tải lại trình duyệt.
5. Nếu lỗi compile/plugin: giữ log rebuild và Console, khôi phục commit 0.1.11 của repo rồi rebuild lại. Không xóa dữ liệu hoặc chạy migration down. Phiên bản không có migration mới.

## Kiểm thử
Đã chạy check_static.py: 40 JS (bỏ template/decorator để kiểm cú pháp JS), 17 template (cân bằng khối), 11 migration cũ trùng byte. Không phát hiện bảng/route/totals thanh toán. Đã chạy check_upload_011.mjs: XHR mô phỏng tiến độ, phản hồi server, lỗi mạng, lỗi xác thực, mã gửi tránh trùng.
Có script/check_ui_012.cjs cho kiểm tra CSS fixture Chromium ở 1280x720, 1920x1080, 3840x2160 và 390px, cùng khôi phục nháp. **Chưa chạy thành công** trong môi trường này vì không có binary Chromium hợp lệ. Có thể dùng npm install playwright trong môi trường thử riêng, npx playwright install chromium, rồi NODE_PATH=<đường dẫn node_modules> node script/check_ui_012.cjs. Fixture không phải trình dựng Ember thực.
Chưa chạy Rails/Ember compile, RSpec, rebuild máy chủ Sorae, xác thực R2 thực, Safari iPhone, TV thật. Cần kiểm tra trước khi áp dụng sản xuất: nhập Rung/ô/cân quá 30 giây không đóng cửa sổ; F5 khôi phục chữ; tải ảnh mạng chậm; thử hết giờ rồi cân bổ sung và trao giải; TV ở 90 ô; chủ hồ khác/khách không thấy dữ liệu riêng; sáng tối. Kiểm tra lại link công khai và token riêng tư. Không tuyên bố đã triển khai trên VPS.

## File mới hoặc thay đổi
- `NANG_CAP_0.1.12.md` — mới
- `assets/javascripts/discourse/components/sorae-giai-dau-board.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-giai-dau-form.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-gifts.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-live-board.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-privacy.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-share-tournament.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-spontaneous-gifts.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-tournament-media.gjs` — sửa
- `assets/javascripts/discourse/components/sorae-tournament-qr.gjs` — sửa
- `assets/javascripts/discourse/lib/sorae-drafts.js` — mới
- `assets/javascripts/discourse/lib/sorae-section-nav.js` — mới
- `assets/stylesheets/sorae-giai-dau.scss` — sửa
- `plugin.rb` — sửa
- `script/check_ui_012.cjs` — mới
