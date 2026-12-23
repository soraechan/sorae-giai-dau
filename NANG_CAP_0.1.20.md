# SORAE TRỰC TIẾP v0.1.20 Beta — 23/12/2026

## Nền bản cập nhật
Nâng từ đúng gói v0.1.19 Beta. Chép đè patch vào chính mã nguồn plugin đang chạy trên GitHub (hoặc nguồn persistent đã cấu hình). Nếu đã sửa tay hoặc đang ở bản khác, đối chiếu trước khi chép. Gói full dùng để cài mới hoặc so sánh mã nguồn.

## Bảy hạng mục
1. Báo cá: bỏ các nút nhanh 1, 2, 3, 5 con; giữ +/- và nhập số trực tiếp, mặc định 1 con.
2. Sửa lỗi đối chiếu tên loại cá: bản cũ so nguyên chuỗi danh sách với tên một con cá. Bản này tách nhiều loại bằng dấu phẩy, chấm phẩy, xuống dòng, / hoặc |; chuẩn hóa Unicode NFC, chữ hoa thường và khoảng trắng; không tự đoán tên đồng nghĩa, bỏ dấu hay so khớp một phần. Loại cá ghi nhận phải là một loại, không tự điền cả danh sách. Ô trống bộ lọc = mọi loại. Áp dụng điều kiện chung, từng hạng mục và từng chương trình quà; quà xét độc lập với giải. Hạng mục có ngưỡng cân riêng vẫn theo cấu hình riêng. Cá chưa cân có ngưỡng cân chung hiển thị chờ cân, thiếu tên cá hiển thị chờ xác định; không dùng màu đỏ cho trường hợp loại khỏi điều kiện thông thường. Khi đính chính hoặc bổ sung cân, xét lại điều kiện lượt đó và phân bổ quà. Gợi ý tên cá bằng danh sách nhập.
3. Tạo giải một trang, hiển thị trực tiếp ba chế độ ghi nhận; mặc định kết hợp chỉ cho chương trình mới. Điều kiện loại cá, ngưỡng cân, cảnh báo hết ca 10/15/30/60 phút hoặc tự nhập, yêu cầu ảnh hiển thị trực tiếp (thể thức khóa giữ nguyên quyền hiện hữu).
4. Khu công bố: bỏ giải thích dài, trả lại nút Quay lại trước nút công bố màu xanh chữ trắng; trạng thái bản nháp ở trên nút, giữ chức năng lưu và khôi phục.
5. Quản lý giải thưởng: radio quy tắc nhận giải; đánh số riêng, nút lên/xuống/sửa/xóa, thêm giải ở cuối, hiển thị hướng dẫn ưu tiên chỉ khi một ô chỉ nhận một giải. Giữ tiêu chí, loại cá, ngưỡng cân, đồng hạng, hình ảnh và nghiệp vụ xác nhận giải thủ công.
6. Thông tin chung: 3 loại chương trình dạng thẻ (3 cột máy tính, 1 cột di động), tự thay đổi tiêu đề, đồng bộ ô nhập, đánh dấu trường bắt buộc. Giữ hai chế độ tổ chức vì bản nền thực sự hỗ trợ cả chế độ đăng ký tài khoản/bốc thăm lẫn trực tiếp.
7. Điều hành quà chủ hồ: ảnh nhỏ, tên, thời gian, trạng thái, còn khả dụng, tổng số, chờ duyệt, chờ trao, đã trao. Nút bổ sung số lượng (cộng thêm dưới khóa và mã yêu cầu chống cộng lại), chỉnh tổng, ảnh, chỉnh sửa chương trình, dừng tặng quà, danh sách chờ duyệt/trao. Hiển thị 3 nhật ký mới nhất, xem tất cả tùy chọn. Quà không giới hạn vẫn hỗ trợ. Tổng giới hạn không được thấp hơn toàn bộ quà đã ghi nhận (cả đang chờ); giữ quà đã trao. Quà đã ghi nhận khóa sửa điều kiện và mô tả như nghiệp vụ cũ, nhưng vẫn sửa tổng/ảnh/dừng được. Chưa thêm tiếp tục sau khi dừng, vì cần quy định riêng cách xét cá lên trong thời gian tạm dừng. Rung đột xuất và quyền riêng tư giao diện cần thủ giữ nguyên. Không có nghiệp vụ thanh toán/sổ sách.

## Xử lý lượt cá 6,9 kg đã ghi nhận trước nâng cấp
Không xóa hay ghi đè dữ liệu cũ tự động. Với giải đang thi đấu/tổng kết: chủ hồ mở trang điều hành → Nhật ký cân cá → Xét lại điều kiện → xác nhận. Lệnh xét lại dùng quyền quản lý, khóa chương trình, cập nhật cờ/lý do hợp lệ của các lượt chưa hủy, ghi nhật ký đính chính và xét lại quà chưa trao, không tạo lượt cá mới hay thu hồi quà đã trao. Kết quả tạm thời có thể thay đổi. Nếu đã công bố kết quả, muốn xét lại cần dùng chức năng Mở lại giải hiện có; kiểm tra và công bố lại sau đó. Nếu bản cũ lưu cả chuỗi tên nhiều loại ở một lượt cá, hãy đính chính đúng tên một loại cá trước khi xét.
Đây là sửa lỗi so sánh đã xác định trong mã nguồn, không khẳng định dữ liệu cụ thể ở máy chủ đã được kiểm tra.

## Nâng cấp
- Sao lưu database và uploads/Cloudflare R2; giữ commit cũ. Bản này không thêm migration; toàn bộ 13 migration cũ giữ nguyên.
- Giải nén ZIP patch, chép đè các file trong sorae-giai-dau vào đúng thư mục repo plugin; commit/push đúng branch được app.yml clone. Không xóa các file khác. Với nguồn plugin khác, cập nhật đúng nơi app.yml sử dụng.
- SSH: `cd /var/discourse && ./launcher rebuild app`.
- Sau rebuild, kiểm tra version 0.1.20, console và luồng sử dụng dưới đây. Không chạy lệnh xóa cơ sở dữ liệu hoặc rollback migration cũ.

## Kiểm thử
- PASS script count 016, directory 013/017, hotfix 018.1, release 018/019/020, TV 015, XHR upload 011 và privacy 018.
- PASS kiểm tra cú pháp 41 JS sau khi bỏ decorator/template, cân bằng 18 block template, không có bảng/routes thanh toán, 13 migration cũ giữ nguyên byte-for-byte. Đây không phải biên dịch Glimmer, trình duyệt hoặc kiểm thử server.
- Đã bổ sung request spec 020 cho cá chép 6,9 kg trong danh sách loại cá, chữ hoa/thường/NFC, cá chưa cân, ngưỡng riêng, sửa lượt, xét lại, phân quyền, tính quà độc lập, giữ chỗ và chống cộng trùng. Chưa chạy được request spec vì không có Ruby/Discourse/PostgreSQL thật tại workspace.
- Đã thử chạy script giao diện Playwright cũ nhưng thiếu Chromium headless shell; trình Chromium hệ thống cũng thiếu binary. Chưa kiểm thử thực tế Safari/iPhone, mobile desktop/light dark trong Discourse, build assets, lưu/upload ảnh R2 hay API tích hợp.
- Kiểm thử staging trước production: tạo từng loại chương trình (cả registered), kiểm tra radio và lưu nháp/khôi phục, chỉnh sự kiện cũ, chọn cảnh báo và giải thưởng; báo cá 6,9 kg và cá khác loại; cá chưa cân; sửa cân; xét lại lượt cũ; tạo quà có/không giới hạn, quà chờ duyệt/trao, bổ sung quà và thử gửi lại, từ chối giảm dưới lượng đã cấp, sửa quà trước cấp, dừng; quyền riêng tư và tài khoản không có quyền. Kiểm tra iPhone, sáng/tối, upload ảnh và TV hiện có.

## File thay đổi
- `app/controllers/sorae_tournaments/tournaments_controller.rb`
- `app/models/sorae_tournaments/gift_allocation.rb`
- `app/models/sorae_tournaments/visibility.rb`
- `assets/javascripts/discourse/components/sorae-award-editor.gjs`
- `assets/javascripts/discourse/components/sorae-giai-dau-form.gjs`
- `assets/javascripts/discourse/components/sorae-gifts.gjs`
- `assets/javascripts/discourse/components/sorae-live-board.gjs`
- `assets/javascripts/discourse/lib/sorae-drafts.js`
- `assets/stylesheets/sorae-giai-dau.scss`
- `config/routes.rb`
- `plugin.rb`

## File mới
- `app/models/sorae_tournaments/species_match.rb`
- `script/check_release_020.cjs`
- `spec/requests/sorae_release_020_spec.rb`
- `NANG_CAP_0.1.20.md`
