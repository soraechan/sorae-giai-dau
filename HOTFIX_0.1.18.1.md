# SORAE TRỰC TIẾP — v0.1.18 Hotfix 1 (version 0.1.18.1)
Ngày 22/12/2026. Nâng từ v0.1.18 Beta. Không cập nhật trực tiếp máy chủ.

## Lỗi và phạm vi sửa
Tên cần thủ ở form Nhận ô trước đây lấy từ dữ liệu ô câu được tính lại theo đồng hồ, không lưu riêng thay đổi nhập liệu. Hotfix tách dữ liệu form độc lập khỏi dữ liệu bảng điểm và duy trì giá trị qua các lần cập nhật. Tên gợi ý từ ô đặt trước chỉ lấy khi mở form; nếu chủ hồ chủ động xóa tên thì không điền lại. Tên riêng tư, ghi chú đặt trước, tên chỉnh sửa ca, lựa chọn ô đích, giờ/thời lượng và xác nhận giải, sửa cân, loại cá, số lượng, form Rung/quà, ngày chương trình quà, lịch lặp, tồn quà được rà soát và bảo vệ trong phiên nhập. Không tự ép số lượng rỗng về 0 khi đang gõ. Giữ dữ liệu Rung đang nhập khi đổi loại quà; bảo vệ quá trình gõ IME khỏi refresh.
- Đồng hồ vẫn 1 giây; đồng bộ 60 giây trang thường/20 giây TV, cơ chế tạm dừng đồng bộ khi nhập và khôi phục nháp giữ nguyên.
- Giữ xử lý cân, ảnh, lưu R2, phân quyền, quyền riêng tư, giao diện và mọi dữ liệu. Không thay đổi server controller, mô hình DB, migration, CSS hay trình soạn điều lệ.
- Bản nháp trên thiết bị là cơ chế cũ (tối đa 24 giờ). Không đảm bảo ảnh được giữ sau reload tab. Nhập liệu khi chuyển sang chế độ công khai trong cùng phiên vẫn giữ như v0.1.18.

## Cài đặt
1. Sao lưu source plugin và dữ liệu theo cơ chế Discourse hiện tại. Xác nhận đang cài v0.1.18 Beta.
2. Giải nén bản hotfix patch-only. Chép đè **nội dung** thư mục sorae-giai-dau vào đúng repository plugin đã cài, không tạo bản plugin trùng.
3. Commit/push đúng nhánh được clone bởi /var/discourse/containers/app.yml (hoặc cập nhật source mount nếu dùng source local). Trên máy chủ SSH:
   ```bash
   cd /var/discourse
   ./launcher rebuild app
   ```
4. Tải lại trang bằng Ctrl+F5 một lần; trên điện thoại đóng rồi mở lại tab. Kiểm tra tên plugin và Console sau rebuild.
5. Mở giải thử nghiệm, bấm Điều hành chủ hồ → một ô trống → Nhận ô. Gõ “Nguyễn Văn Đức” từ từ, đợi 10–15 giây rồi 70 giây, sửa/xóa chữ, đổi thời lượng, sửa ngày giờ, chuyển xem như cần thủ và quay lại. Kiểm tra tên không mất trước khi xác nhận. Nếu ô có đặt trước, sửa hoặc xóa tên gợi ý. Thử đặt trước, báo cá (kg/g và số lượng), sửa giờ, Rung đột xuất, tạo quà và xác nhận giải trên dữ liệu thử.
6. Nếu lỗi, quay lại commit v0.1.18 rồi rebuild; không cần rollback migration. Nếu còn lỗi trên thiết bị thực, gửi ảnh/video và Console.

## Các file
Thay đổi 5 file: plugin.rb; assets/javascripts/discourse/components/sorae-live-board.gjs; sorae-spontaneous-gifts.gjs; sorae-gifts.gjs; assets/javascripts/discourse/lib/sorae-drafts.js.
Thêm 2 file: hướng dẫn này và script/check_hotfix_018_1.cjs.
## Kiểm thử
Đạt kiểm thử view-model mô phỏng từng ký tự tên tiếng Việt, 70 nhịp đồng hồ, đổi snapshot, xóa tên, ngày giờ, đặt trước, xác nhận giải, sửa cân, số lượng, đổi loại Rung, ngày quà, lịch lặp, tồn kho; source guard cho IME. Đạt check_release_018, check_count_016, check_tv_015, check_directory_017, check_directory_013, check_upload_011, check_privacy_018, check_static (40 JS kiểm cú pháp sau khi loại template/decorator, 17 template block, 12 migration byte nguyên). Patch và full ZIP được kiểm tra giải nén và byte.
Chưa có Discourse/Ember/Glimmer hoặc Safari/iPhone chạy thật ở workspace; Chromium không có binary thực thi. Kiểm thử mô phỏng không bảo đảm mọi vấn đề trình duyệt thực tế được tái hiện. Chưa rebuild/triển khai trên máy chủ sorae.vn.
