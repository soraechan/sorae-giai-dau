# SORAE TRỰC TIẾP v0.1.16 Beta – số lượng cá, Mini Game và tặng quà
Nâng từ **0.1.15 Beta**. Không đổi tên plugin, URL, quyền tạo, gửi ảnh, tài chính hay luồng nhận/nối/trả ô.
## Sử dụng
1. Tạo chương trình trực tiếp; chọn **Cách ghi nhận cá**:
   - Bắt buộc cân từng con (mặc định cho chương trình cũ).
   - Chỉ đếm số lượng: dùng cho sự kiện tặng quà hoặc giải đua số lượng. Nếu là giải, thêm hạng mục Nhiều cá nhất/đầu/cuối/tùy chỉnh và bỏ hạng mục cần cân. Ngưỡng chung = 0.
   - Kết hợp: có thể nhập trọng lượng một con hoặc bỏ trống để báo nhiều con (1–50). Mỗi con có ID riêng, ảnh chung của lần báo nếu có. Trọng lượng chưa cân là NULL, không phải 0. Muốn bổ sung cân: đính chính đúng bản ghi của con cá, ghi lý do; không báo lần nữa. Giữ thời điểm lên cá, nhập giờ cân thực tế. Nếu báo theo lô không phân biệt cá, chủ hồ tự xác định bản ghi cần đính chính.
2. Giải Mini Game: thêm các hạng mục Cá to nhất, Cá nhỏ nhất, Nhiều cá nhất... Cho mỗi hạng mục chọn loại cá, ngưỡng cân riêng, ưu tiên từ 1–20 và cách xử lý bằng thành tích (đạt sớm/muộn). Ngưỡng riêng trống kế thừa ngưỡng chung, 0 cho phép cá chưa cân ở hạng mục không yêu cầu cân. Giải to/nhỏ/tổng cân/gần mốc luôn chỉ tính cá có cân. Giải đầu/cuối xét thời điểm lên cá. Cùng thời điểm dùng ID hoặc số ô để quyết định ổn định. Ưu tiên tự động trước giải thủ công; người nhận theo ô, không phải danh tính cá nhân.
3. Tặng Rung/quà: tên, mô tả/ảnh quà tùy chọn, giới hạn kho, thời gian, số cá đổi quà như bản cũ. Ngưỡng cân 0 cho phép cá chưa cân; ngưỡng dương chỉ tính cá đã cân đạt yêu cầu. Từng cá có ID nên tránh dùng trùng cùng chương trình. Gửi lại cùng mã yêu cầu không tạo thêm cá/quà; lô nhiều cá yêu cầu mã này. Quà đã trao không tự thu hồi khi đính chính/hủy.
4. Sơ đồ mỗi ô: tổng số cá toàn chương trình, trọng lượng nếu có, huy hiệu giải, ảnh và quà đã trao (số quà chỉ chủ hồ thấy, không đếm Rung thủ công). Chọn ô để báo cá hoặc xem số cá ca hiện tại theo khoảng giờ ca; không phải sổ thành tích riêng theo danh tính cần thủ. Trả/nối/đổi ô không chuyển thành tích cũ. Khi sửa giờ ca, số ca hiện tại được tính lại. Bảng xếp hạng theo số cá, TV và danh sách dùng nhãn số cá. Bảng xếp hạng cân tổng quan vẫn theo tiêu chí chung; từng thẻ trao giải dùng tiêu chí riêng. Nếu nhiều hạng mục số lượng, bảng tổng quan dùng hạng mục đầu tiên (giải cũ bắt buộc cân giữ cách tính chung khi không cấu hình ngưỡng riêng).
5. Hết giờ -> tổng kết -> công bố như trước. Chỉnh sửa/hủy trong nhật ký giữ nguyên phân quyền, ghi lý do và tính lại kết quả. Cấu hình thể thức khóa khi đã bắt đầu; chỉ sửa nội dung hiển thị như trước. Không bổ sung quản lý tiền.
## Cài đặt
- Backup Discourse (DB, ảnh nếu lưu nội bộ) và repo plugin; ghi lại commit cũ. Kiểm tra backup khôi phục được.
- Giải nén ZIP patch-only, chép đè các file trong thư mục sorae-giai-dau vào đúng repo hiện đang dùng bản 0.1.15; không thay bằng riêng thư mục patch, không xóa file khác. Commit và push nhánh được khai báo trong containers/app.yml.
- SSH vào Discourse:
```bash
cd /var/discourse
./launcher rebuild app
```
- Migration mới thêm recording_mode mặc định weight và cho phép NULL weight_grams; không đổi 11 migration cũ, không xóa bản ghi. Kiểm tra Up to date / version 0.1.16 rồi tạo chương trình thử riêng.
- **Không rollback mã cũ sau khi đã có cá chưa cân**: mã cũ có thể lỗi với NULL. Nếu phải rollback, dùng bản sao lưu trước nâng cấp sau khi lưu dữ liệu mới; không tự gán 0 hoặc xóa cá. Migration down cố ý không khả nghịch.
## Kiểm thử
Đã chạy check_static.py (40 JS sau bỏ decorator/template, 17 template cân bằng block, 11 migration cũ giống từng byte, không bảng/API tài chính), check_count_016.cjs (mode, null, dữ liệu hạng mục, guard nguồn), check_upload_011.mjs (XHR giả lập), check_directory_013.cjs, check_tv_015.cjs. Chưa chạy RSpec/Rails/migration PostgreSQL thật, Ember build, giao diện iPhone/TV: máy này không có Ruby/Discourse và Chromium headless. check_ui_012.cjs không chạy được vì thiếu binary. Spec request mới được cung cấp để chạy trong Discourse. Đây là Beta chưa cài lên máy chủ.
- Thử giải cũ cân 7,09 kg; tạo giải kết hợp và đếm 3 con không cân + 2 con có cân; kiểm tra cá to/nhỏ không lấy NULL, nhiều cá tính đủ theo điều lệ.
- Thử quà giới hạn 2, ngưỡng 0 và ngưỡng dương, gửi lại khi mạng lỗi, hủy và đính chính cá, ảnh/upload thực tế.
- Thử người ngoài/TV không thấy trường ẩn, chỉnh thời gian ca/nối ca, reload form, màn hình nhỏ và TV 16:9 sáng/tối.

## Danh sách file mới/sửa
- Mới: `NANG_CAP_0.1.16.md`
- Sửa: `app/controllers/sorae_tournaments/tournaments_controller.rb`
- Sửa: `app/models/sorae_tournaments/award_configuration.rb`
- Sửa: `app/models/sorae_tournaments/gift_allocation.rb`
- Sửa: `app/models/sorae_tournaments/recurring_copy.rb`
- Sửa: `app/models/sorae_tournaments/tournament.rb`
- Sửa: `app/models/sorae_tournaments/visibility.rb`
- Sửa: `app/models/sorae_tournaments/weighing.rb`
- Sửa: `assets/javascripts/discourse/components/sorae-award-editor.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-giai-dau-board.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-giai-dau-form.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-gifts.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-live-board.gjs`
- Sửa: `assets/stylesheets/sorae-giai-dau.scss`
- Mới: `db/migrate/20261222000012_add_sorae_recording_mode.rb`
- Sửa: `plugin.rb`
- Mới: `script/check_count_016.cjs`
- Mới: `spec/requests/sorae_count_016_spec.rb`

Tổng 99 file; patch 18 file; 81 giữ nguyên từng byte.
