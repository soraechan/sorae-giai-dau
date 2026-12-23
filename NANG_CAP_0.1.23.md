# SORAE TRỰC TIẾP v0.1.23 Beta — Ghi nhận cá và cân cuối ca

Nền: v0.1.22 Beta. Chỉ cập nhật nghiệp vụ mới, không áp dụng thay đổi phân quyền đã đề xuất trước đó. Giữ nguyên quyền chủ hồ, người đồng điều hành, quản trị và người xem. Các API mới dùng các kiểm tra quyền hiện có; chỉ chủ hồ/admin sửa tiêu chí đầu cá; đồng điều hành có thể ghi nhận, cân và hủy cân tổng theo quyền điều hành hiện có. Không thêm bình luận/thông báo.

## Cách dùng
- Khi tạo hạng mục Nhiều cá nhất, mặc định **mọi loại cá, không yêu cầu trọng lượng**. Có thể chọn theo loại cá chung hoặc một nhóm loại cá riêng, đặt ngưỡng cân riêng nếu cần. Trước đây đã có tiêu chí nào thì giữ nguyên, không tự sửa kết quả cũ.
- Với giải đang nhận ô/diễn ra/tổng kết, chủ hồ có thể mở Giải thưởng → Điều chỉnh tiêu chí đầu cá, xác nhận và nhập lý do. Dữ liệu cá, quà tặng không bị thay đổi; xếp hạng tự động sẽ được tính lại. Quy tắc một ô một giải và ưu tiên hạng mục không đổi.
- Báo cá chưa cân để tính đầu cá. Khi cần cân cuối ca: chọn ô → Cân cuối ca / cân riêng. Tích đúng các lượt cá thuộc giỏ cần cân (đặc biệt khi ô có nhiều ca). Chọn "Chọn cá chưa cân" nếu cân phần còn lại, hoặc "Chọn cả giỏ" nếu cân chung cả những cá đã cân riêng. Kiểm tra lại các dòng và giờ lên cá trước khi lưu. Mỗi lần cân tối đa 1.000 kg.
- Ví dụ 8 cá, 2 con đã cân tổng cộng 6 kg. Nếu cân cả 8 được 26,5 kg, chọn cả 8, nhập 26,5 kg: phần cộng thêm là 20,5 kg. Nếu chỉ cân 6 con còn lại được 20,5 kg, chỉ chọn 6 và nhập 20,5 kg. Không báo lại 8 con. Nếu chưa từng báo cá, báo đúng số cá trước, khi hết giờ dùng giờ lên cá thực tế hoặc xác nhận đúng giờ theo chức năng sẵn có, rồi cân tổng.
- Cân riêng cá to/cá nhỏ: chọn "Cân riêng" trong cửa sổ cuối ca, hoặc "Bổ sung cân" trong Nhật ký cá. Giữ giờ lên cá thực tế hoặc xác nhận khung giờ đã lưu, chọn giờ cân thực tế, nhập trọng lượng/lý do. Cân riêng bổ sung cho cá thuộc nhóm sẽ trừ vào phần cân chung chưa phân bổ; không tăng số cá và tổng kg không đổi. Nếu tổng và cân riêng không khớp, hủy cân tổng rồi cân lại đúng dữ liệu.
- Chỉ cá có trọng lượng riêng được xét cá to/nhỏ/gần mục tiêu. Cân chung không chia trung bình để giả lập cân từng con. Tổng trọng lượng thống kê = cân từng con + phần cân chung chưa phân bổ. Hạng mục Tổng trọng lượng lớn nhất chỉ xét phần cân chung chưa phân bổ khi ngưỡng tối thiểu theo từng con bằng 0 và toàn bộ các cá chưa phân bổ trong nhóm đạt bộ lọc loại cá/thời gian. Không thể chứng minh từng con đạt ngưỡng dương bằng cân chung. Các hạng mục xét giờ lên cá chính xác vẫn theo quy tắc cũ.
- Quà/Rung vẫn theo lượt cá và điều kiện đã thiết lập. Cân tổng không tạo lượt cá hoặc phát quà mới, không sửa số quà tồn. Bổ sung cân riêng vẫn dùng nghiệp vụ đính chính cũ để xét lại điều kiện.
- Giải đang tổng kết vẫn cho phép cân; đã công bố thì muốn thêm/hủy cân tổng cần mở lại giải bằng chức năng sẵn có. Hủy nhóm cân tổng không hủy cá/cân riêng; muốn hủy cá thuộc nhóm phải hủy nhóm trước. Có nhật ký thao tác và CSV riêng Cân tổng.
- Khi đang mở cửa sổ ô câu, đồng bộ tự động vẫn tạm dừng như v0.1.22. Lựa chọn cân tổng chưa lưu giữ trong cửa sổ, không bảo đảm khôi phục khi đóng hoặc tải lại thủ công.

## Nâng cấp Discourse
1. Sao lưu database và upload qua Admin → Backups; xác nhận backup thành công. Ghi lại phiên bản plugin hiện tại.
2. Nếu đang chạy đúng v0.1.22, lấy ZIP patch-only, giải nén **đè đúng thư mục sorae-giai-dau**; thư mục gốc trong ZIP là sorae-giai-dau/. Không xóa file khác. Nếu không chắc phiên bản đang chạy, dùng ZIP đầy đủ và đối chiếu các tùy chỉnh riêng trước khi thay thư mục. Nếu dùng GitHub, commit/push file patch vào đúng repo/nhánh được cấu hình trong app.yml trước khi rebuild (rebuild có thể clone lại plugin).
3. Kiểm tra plugin.rb báo version 0.1.23; giữ nguyên cấu hình Site Settings, quyền các nhóm, storage ảnh và các migration trước.
4. Qua SSH:
   ```bash
   cd /var/discourse
   ./launcher rebuild app
   ```
   Discourse chạy migration mới khi rebuild; không chạy lệnh xóa dữ liệu hay reset DB. Nếu có lỗi migration/build, dừng và kiểm tra log trước khi mở lại dịch vụ.
5. Thử trên giải test: báo 8 cá, cân riêng 2, cân tổng, bổ sung cân riêng sau khi hết giờ, hủy nhóm, tra CSV, kiểm tra hạng mục nhiều cá và TV. Thử tài khoản đồng điều hành và khách. Thử màn iPhone, đảm bảo không tràn khung hình. Chỉ đưa vào giải thật sau khi kiểm thử thành công.
6. Nếu cần quay lại, lấy v0.1.22 rồi rebuild. Bản cũ sẽ không hiển thị cân tổng mới; bảng dữ liệu cân tổng còn trong DB. Không drop bảng và không rollback migration chứa dữ liệu thật. Cần sao lưu/cân nhắc đối soát các lượt cân tổng phát sinh trước khi quay lại.

## Kiểm thử
- Đã chạy 11 script Node ngoại tuyến (view-model, mock XHR, kiểm tra mã), check_privacy_018.py, check_static.py: PASS. 43 tệp JS kiểm tra cú pháp sau loại template/decorator, 20 template kiểm tra cân bằng block. 14 migration cũ giống từng byte. 
- Thêm spec/requests/sorae_release_023_spec.rb: kiểm tra chống trùng, số cá và cân tổng, bổ sung cân riêng cuối ca, bảo toàn tiêu chí cũ, quyền API mới, riêng tư. Chưa chạy vì môi trường hiện tại không có Ruby/Rails/Discourse/PostgreSQL.
- Kiểm thử trình duyệt check_ui_012.cjs không chạy được vì thiếu Chromium thực thi. Chưa build Ember/Sass thật, chưa thử mobile/iPhone/TV thực tế, chưa chạy migration trên máy chủ, chưa deploy. Đây vẫn là Beta.

## Danh sách file thay đổi
- Mới: `NANG_CAP_0.1.23.md`
- Sửa: `app/controllers/sorae_tournaments/tournaments_controller.rb`
- Sửa: `app/models/sorae_tournaments/award_configuration.rb`
- Mới: `app/models/sorae_tournaments/bulk_weight.rb`
- Sửa: `app/models/sorae_tournaments/tournament.rb`
- Sửa: `app/models/sorae_tournaments/visibility.rb`
- Sửa: `assets/javascripts/discourse/components/sorae-award-editor.gjs`
- Mới: `assets/javascripts/discourse/components/sorae-bulk-weight.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-live-board.gjs`
- Sửa: `assets/stylesheets/sorae-giai-dau.scss`
- Sửa: `config/routes.rb`
- Mới: `db/migrate/20261223000015_create_sorae_tournament_bulk_weights.rb`
- Sửa: `plugin.rb`
- Sửa: `script/check_release_020.cjs`
- Sửa: `script/check_release_022.cjs`
- Mới: `script/check_release_023.cjs`
- Mới: `spec/requests/sorae_release_023_spec.rb`
