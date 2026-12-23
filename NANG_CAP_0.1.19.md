# SORAE TRỰC TIẾP v0.1.19 Beta — 23/12/2026

## Nền nâng cấp
Bản sao nguyên vẹn từ sorae-giai-dau-v0.1.18-hotfix1-beta.zip. Bản patch chỉ áp dụng cho đúng nền này; nếu máy chủ dùng biến thể khác, đối chiếu trước khi chép đè.

## Hạng mục
1. Ca câu: còn giờ/quá giờ theo ngày, giờ, phút; tách trạng thái và nhãn màu; giữ cách nhận ô, nối ca và trả ô.
2. Tạo/chỉnh sửa chương trình trên một trang, các nhóm cài đặt rõ ràng; chọn hạng mục thưởng gọn, xếp ưu tiên bằng nút lên/xuống, lựa chọn mỗi ô một hay nhiều giải. Mặc định kết hợp cá đã cân/chưa cân cho chương trình mới; chương trình cũ giữ chế độ hiện có. Không đổi URL. Hai trường điều lệ và thông tin giải thưởng khác dùng DEditor của Discourse, tải ảnh riêng kèm tiến trình, dán/kéo thả ảnh; ảnh chèn cuối nội dung. Nội dung cũ giữ nguyên nếu không sửa; khi chủ động sửa từ trình soạn thảo khối cũ, định dạng màu/căn lề có thể cần chỉnh lại.
3. Báo cá: ô, số cá, kg/g, loại cá, thời gian, ảnh, ghi chú trong một cửa sổ. Cân từng con; cá không cân có thể báo nhiều con. Mặc định thời gian ghi nhận hiện tại, sửa giờ tùy chọn. Khi báo muộn, xác nhận cá lên trong thời gian quy định hoặc nhập giờ chính xác. Cá lên đầu/cuối bắt buộc có giờ lên cá chính xác; nếu xác nhận mà không có giờ chính xác, lưu khoảng thời gian được xác nhận, không suy diễn giờ lên cá. Đối với ca câu, chỉ gắn số cá vào ca khi toàn bộ khoảng xác nhận nằm trong ca đó. Đồng hạng ở các giải khác có thể dùng giờ ghi nhận cho lượt không có giờ lên cá chính xác.
4. Tự phân bổ Rung/quà theo điều kiện chương trình, số lượng còn lại, chính sách duyệt, chống gửi trùng. Khi thời gian quà ngắn hơn giải, phải chọn khung quà hoặc nhập giờ lên cá chính xác để tránh cấp sai. Báo muộn hợp lệ được tính quà, phần quà chờ duyệt/trao được thông báo; thao tác đánh dấu đã trao vẫn ở quản lý quà. Không thêm quản lý tiền, thanh toán hoặc sổ sách.
5. Thêm một migration chứa ba cột và một CHECK constraint. Không xóa dữ liệu, giữ nguyên 12 migration cũ. Các ảnh dùng bộ lưu trữ upload hiện có của Discourse (nếu cấu hình R2 đúng). Quyền ẩn ảnh hạn chế hiển thị ở API/giao diện; không thu hồi URL ảnh công khai đã biết.

## Cài đặt
- Sao lưu database và uploads trên Discourse (bao gồm bộ lưu trữ ngoài nếu dùng R2). Lưu bản mã nguồn Hotfix 1 đang chạy và commit hiện tại.
- Nếu đang dùng đúng 0.1.18 Hotfix 1, giải nén patch rồi chép đè **các file trong thư mục sorae-giai-dau** vào repo plugin hiện tại, đúng đường dẫn tương đối. Không xóa thư mục plugin hay các file còn lại.
- Nếu cài mới, dùng bản ZIP đầy đủ. Nếu nâng cấp từ bản khác hoặc có sửa tay, so sánh mã nguồn trước khi dùng.
- Nếu /var/discourse/containers/app.yml đang clone từ GitHub: commit và push thay đổi lên đúng repo/branch ghi trong app.yml. Rebuild tự lấy mã từ repo cấu hình, không tự đọc ZIP trên máy tính. Nếu cài bằng thư mục persistent khác, cập nhật đúng nguồn cấu hình.
- SSH: `cd /var/discourse && ./launcher rebuild app`. Rebuild sẽ thực hiện migration và build assets theo cấu hình Discourse. Không chạy lệnh xóa dữ liệu.
- Thử trên staging trước; mở /giai-dau, thử các mục bên dưới. Kiểm tra log rebuild, Console và phiên bản plugin. Nếu lỗi, phục hồi mã nguồn và dùng bản sao lưu nếu cần; không tự rollback migration sau khi đã nhập dữ liệu mới.

## Kết quả kiểm tra trong workspace
- PASS: 41 file JS kiểm tra cú pháp sau khi loại bỏ các decorator/template; 18 kiểm tra cân bằng block template (không phải biên dịch Glimmer).
- PASS: 12 migration cũ giữ nguyên byte-for-byte; không tìm thấy bảng/routes/tổng thanh toán.
- PASS: các script count 016, directory 013/017, TV 015, release 018, hotfix 018.1, privacy 018, upload XHR mô phỏng 011 và release 019.
- Thêm request spec Sorae release 019 cho quà, giờ muộn, quyền và nội dung. Chưa chạy RSpec vì không có runtime Ruby/Discourse/DB thực tế trong workspace.
- Chưa kiểm thử rebuild Discourse, giao diện Safari/iPhone thật, quy trình native editor và upload thật vào R2, dữ liệu máy chủ đang chạy hay tích hợp API thực tế. Đây là Beta, không khẳng định tương thích tuyệt đối.
- Kiểm thử sau rebuild: tạo giải mới mặc định kết hợp; sửa giải cũ không đổi chế độ/điều lệ; thêm ảnh cả hai trình soạn; xem nội dung công khai và bật tắt ảnh; thời lượng trên 60 phút; báo 3 cá không cân, cá có cân; kết thúc 21:00, ghi nhận 21:30; quà trong/ngoài khung, hết quà, gửi lại, đính chính, trao; giải cá lên đầu/cuối; nhập tên tiếng Việt trong popup và kiểm tra polling; dùng tài khoản không có quyền mở API quản trị.

## Danh sách file thay đổi
- `app/controllers/sorae_tournaments/tournaments_controller.rb`
- `app/models/sorae_tournaments/gift_allocation.rb`
- `app/models/sorae_tournaments/recurring_copy.rb`
- `app/models/sorae_tournaments/tournament.rb`
- `app/models/sorae_tournaments/visibility.rb`
- `app/models/sorae_tournaments/weighing.rb`
- `assets/javascripts/discourse/components/sorae-award-editor.gjs`
- `assets/javascripts/discourse/components/sorae-giai-dau-board.gjs`
- `assets/javascripts/discourse/components/sorae-giai-dau-form.gjs`
- `assets/javascripts/discourse/components/sorae-live-board.gjs`
- `assets/stylesheets/sorae-giai-dau.scss`
- `config/routes.rb`
- `plugin.rb`
- `script/check_release_018.cjs`

## Danh sách file mới
- `assets/javascripts/discourse/components/sorae-native-editor.gjs`
- `db/migrate/20261223000013_add_sorae_confirmed_catch_windows_and_prizes_markdown.rb`
- `script/check_release_019.cjs`
- `spec/requests/sorae_release_019_spec.rb`
- `NANG_CAP_0.1.19.md`
