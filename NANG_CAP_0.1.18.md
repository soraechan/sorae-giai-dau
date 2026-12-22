# SORAE TRỰC TIẾP v0.1.18 Beta
Nâng từ **v0.1.17 Beta**. Đây là bản thử nghiệm, không tự triển khai lên sorae.vn.

## Chín hạng mục
1. **Nhận/đổi/trả ô, ca câu:** bấm trực tiếp ô để mở bảng hành động gọn, 2 cột nút; trên điện thoại mở dưới màn hình. Nhận ô nhập tên tùy chọn, thời gian Việt Nam tự điền, sửa được ngày/giờ bắt đầu và kết thúc. Các mốc 5/6/10/12 giờ hoặc tùy chỉnh. Nối ca tính từ giờ hết ca cũ và không đổi ô; ca mới thực hiện theo quyền/lệ cũ. Đặt trước/nhận ô, sửa giờ, trả ô, lịch sử, ảnh và báo cá vẫn có.
2. **Báo cá/Cân cá:** rút gọn giao diện, hỗ trợ đếm con, cân từng con (kg/g) hoặc linh hoạt theo chế độ chương trình. Nút số lượng nhanh 1/2/3/5, tối đa 50 mỗi lượt nếu không ghi cân. Thời điểm hiện tại mặc định, có thể nhập giờ lên cá và giờ cân khác nhau; cân muộn yêu cầu giờ lên cá và xác nhận. Nén ảnh, giữ tiến trình %/KB/tốc độ/thời gian ước tính và xác nhận lưu; thử lại dùng cùng mã chống trùng. Sau lưu hiện ô/thành tích; thông báo dẫn đầu/quà khi dữ liệu cập nhật xác nhận thay đổi ở chính ô.
3. **Danh sách:** 2 cột desktop, 1 cột mobile, tối đa 20 chương trình mỗi trang; thẻ gọn với logo, tình trạng, tên, hồ, Username, lịch và số liệu được phép công khai. Menu thao tác có Điều hành, chia sẻ, sao chép, xóa theo quyền cũ.
4. **Đồng bộ:** tải JSON khoảng 60 giây ở trang theo dõi/điều hành/danh sách, 20 giây TV; đồng hồ tiếp tục chạy từng giây. Không reload trang định kỳ. Tạm ngừng polling quản lý khi mở bảng ô/biểu mẫu hoặc đang nhập/saving; force refresh sau thao tác thành công nếu không có bản nháp khác đang nhập. Nếu chuyển chế độ lúc đang lưu, dữ liệu quản lý có thể đồng bộ ở chu kỳ sau khi quay lại. Khôi phục bản nháp chữ theo cơ chế 24 giờ có sẵn; ảnh chỉ giữ trong bộ nhớ khi chuyển chế độ trong cùng phiên, không giữ sau tải lại trình duyệt.
5. **Tách theo dõi và điều hành:** chủ hồ có quyền và quản trị viên được cấp quyền mới thấy hai nút. Mặc định mở góc nhìn cần thủ, từ mục Điều hành vào trực tiếp chế độ quản lý. Bảng quản lý vẫn được mount nhưng ẩn khi xem như cần thủ, không yêu cầu lưu hay đóng biểu mẫu. Góc nhìn công khai tải JSON riêng qua bộ lọc quyền riêng tư server, không chỉ ẩn các nút. Chương trình riêng tư vẫn không truy cập được đối với khách; chủ hồ có thể xem trước nội dung đã lọc. Bảng điều hành ưu tiên sơ đồ và cảnh báo, trang theo dõi ưu tiên giải/quà, sơ đồ (nếu công khai), xếp hạng, nhật ký và điều lệ. Giải lớn/nhỏ đồng thời có bảng xếp hạng riêng theo tiêu chí, độc lập với quy tắc mỗi ô một giải. Nhật ký công khai hiển thị 5 gần nhất và mở rộng (theo giới hạn API 50 lượt).
6. **Rung đột xuất:** bốn lựa chọn nhanh chưa xác định, tiền mặt dạng mô tả, hiện vật, ca câu/dịch vụ. Tiền mặt có nút gợi ý; không thêm sổ quỹ/kế toán. Dịch vụ lưu dưới loại gift cũ để tương thích; quà bí mật cũ vẫn cập nhật được. Bỏ trường tài trợ/ghi chú khỏi form gọn nhưng giữ giá trị cũ khi sửa. Nhãn công khai giá trị và xác nhận đã trao vẫn có; Rung chưa xác định không được xác nhận đã trao. Quà tặng có thể cập nhật ở mục Rung & quà.
7. **Đặt trước:** nhập tên và ghi chú riêng, ngày hôm nay/ngày mai hoặc tùy chọn, giờ đến dự kiến. Khi nhận khách, tên đặt được gợi ý cho trường tên công khai (có thể sửa/xóa trước khi xác nhận). Không trả dữ liệu riêng cho người xem.
8. **Sơ đồ:** giữ nguyên vị trí các ô khi lọc, làm mờ ô không khớp; số ô và chỉ số ngắn. Màu xám/ vàng/ xanh/ đỏ tương ứng trống/đặt/đang câu/quá giờ. Chế độ hiển thị theo chỗ ngồi, đầu cá, trọng lượng lớn/nhỏ, quà đã trao, hết ca theo quyền. Số cột tự theo chiều rộng (khoảng 8 ô trên màn hình điện thoại rộng; không ép số cột trên màn hẹp).
9. **TV:** không chuyển trang luân phiên và không có sơ đồ ô. Màu xanh navy, vàng, tím, xanh lá; cảnh báo đồng hồ cam trong 10 phút cuối, đỏ trong phút cuối. Nhấn mạnh lượt cá mới, cập nhật giải/quà; hiển thị ngắn gọn tối đa 4 hạng mục, 4 lượt cá gần nhất, 2 chương trình quà và xếp hạng rút gọn. Landscape hướng tới một khung; với nội dung nhiều hạng mục/tên dài, vùng kết quả có thể cuộn để tránh mất dữ liệu. Portrait bố cục dọc, có thể cuộn. Sáng/tối trang thường theo Discourse, TV giữ chọn nền như cũ.

**Kèm sửa quyền riêng tư**: lưới checkbox/nhãn ngang, co về một cột trên mobile, tránh đè CSS input toàn chiều rộng. Giữ nguyên trình soạn điều lệ, cơ chế lưu ảnh Discourse/R2, route, xác thực, phân quyền ghi, luồng tổng kết, trao giải, ghi nhận cân muộn, dữ liệu cũ và cơ chế sao chép, thùng rác. Không thêm chức năng tài chính, bảng hoặc migration mới.

## File thay đổi
- plugin.rb (0.1.18)
- app/controllers/sorae_tournaments/tournaments_controller.rb (phân trang, góc nhìn công khai, bổ sung số liệu)
- app/models/sorae_tournaments/visibility.rb (lọc thông tin mới)
- assets/javascripts/discourse/components/sorae-giai-dau-board.gjs
- assets/javascripts/discourse/components/sorae-live-board.gjs
- assets/javascripts/discourse/components/sorae-gifts.gjs
- assets/javascripts/discourse/components/sorae-spontaneous-gifts.gjs
- assets/javascripts/discourse/components/sorae-privacy.gjs
- assets/javascripts/discourse/lib/sorae-section-nav.js
- assets/stylesheets/sorae-giai-dau.scss
- script/check_count_016.cjs (cập nhật assert cách hiển thị số cá mới)

File mới: NANG_CAP_0.1.18.md, script/check_privacy_018.py, script/check_release_018.cjs. Các file khác nguyên byte. Tất cả 12 migration cũ được giữ nguyên.

## Nâng cấp (khuyến nghị staging trước)
1. Xác nhận source hiện hành là v0.1.17. Tạo bản backup database/uploads trong Admin Discourse và lưu commit bản plugin hiện hành.
2. Giải nén `sorae-giai-dau-v0.1.18-patch-only.zip`. Chép đè nội dung thư mục `sorae-giai-dau/` vào **đúng repository plugin đang cài**, không xóa file khác. Full ZIP dành cho cài sạch/đối chiếu, không cài thêm song song.
3. Commit, push đúng nhánh được clone trong `/var/discourse/containers/app.yml`. Nếu dùng source local, cập nhật theo cơ chế mount/cài hiện tại. Rebuild bằng SSH:

   ```bash
   cd /var/discourse
   ./launcher rebuild app
   ```

4. Sau rebuild, mở `https://sorae.vn/giai-dau`; tải mới cache trình duyệt một lần. Chủ hồ mở giải, bấm Điều hành chủ hồ. Kiểm tra DevTools Console không có lỗi Failed to load plugin/Glimmer. Không xóa DB hoặc chạy migration thủ công.
5. Kiểm tra trên giải thử nghiệm, không thử ghi cân hay trao quà vào giải đang chạy thật:
   - Desktop 2 cột, iPhone 1 cột; 45/90 ô, mở ô đầu không cuộn hết lưới, nhập tên, giờ tùy chọn, nối ca đúng ô, đặt/hủy/đổi ô.
   - Nhập form nhận ô, Rung, đặt trước, báo cá (có ảnh) giữ form hơn 70s; chuyển Xem như cần thủ rồi quay lại, form còn nguyên.
   - Báo 5 cá không cân, 1 cá 7.09 kg/7090 g, báo muộn sau giờ với giờ lên cá đúng; thử mất mạng và gửi lại, không trùng.
   - Rung chưa xác định → hiện vật/dịch vụ → xác nhận đã trao; kiểm tra ô và số quà.
   - Dùng tài khoản khác/khách ẩn danh để mở trang và API, test trường dữ liệu bị tắt, link riêng tư, quyền quản trị, quyền xóa và sửa sau kết thúc.
   - TV 1280×720, 1920×1080 và 4K; chế độ dọc mobile; ban ngày/ban đêm, cảnh báo màu, tải dữ liệu sau 20s, không chuyển trang.
   - Kiểm tra điều lệ cũ, ảnh R2, ảnh giải thưởng, nhân bản và khôi phục giải không bị ảnh hưởng.
6. Nếu không đạt, quay về commit plugin v0.1.17, rebuild và kiểm tra lại. Không khôi phục DB nếu không cần (sẽ làm mất ghi nhận phát sinh sau backup). Không có migration mới phải rollback.

## Kiểm thử đã thực hiện trong workspace
- check_static.py: 40 JS (loại decorator/template trước node --check), 17 template block, 12 migration giống từng byte, không thấy route/bảng thu chi.
- check_directory_013.cjs và check_directory_017.cjs: bộ lọc, route, thứ tự, username, lưới.
- check_count_016.cjs: mode đếm/cân/linh hoạt, award editor, guard chống trùng.
- check_tv_015.cjs: view-model mật độ, giới hạn bảng, no seat map, countdown.
- check_upload_011.mjs: XHR giả lập progress, lỗi mạng, phản hồi và khóa request.
- check_privacy_018.py (đối chiếu ZIP cũ): CSS/form quyền riêng tư, logic action component không đổi, db/config không đổi.
- check_release_018.cjs: kiểm thử view-model và source guard ngày giờ Việt Nam, ca, đặt trước, màu/filter ô, kg/g, số lượng, báo muộn, Rung, góc nhìn, polling và privacy.
- Kiểm tra cấu trúc thẻ HTML các template và đối chiếu byte các file.

**Chưa kiểm thử được**: build Ember/Glimmer, Ruby/Rails/PostgreSQL/RSpec live, Sass thật, Chromium thực thi (wrapper chromium có nhưng binary thiếu), Safari/iPhone thật, TV thật, R2/mạng thật, phân quyền HTTP live, hiệu suất nhiều sự kiện đồng thời và thiết bị/máy chủ Sorae.vn thực tế. Các kiểm tra mô phỏng không chứng nhận đã tương thích với mọi môi trường Discourse. Nên cài staging hoặc thử trên một giải riêng trước khi đưa vào vận hành.
