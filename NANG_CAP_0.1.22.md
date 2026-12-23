# SORAE TRỰC TIẾP v0.1.22 Beta
Nền: sorae-giai-dau-v0.1.21-beta.zip.

## Thay đổi
1. Ô trống: hiện Nhận ô / Đang câu; khi đang nhận đặt hoặc thi đấu vẫn có chức năng Đặt trước. Sau hết giờ, chỉ bổ sung nhận ô với giờ thực tế trong thời gian thi đấu. Báo cá từ ô trống vẫn được, hoặc mở Nhận ô nhanh để lưu cả ô và lượt cá cùng giao dịch. Tên và giờ hết ca tùy chọn trong nhận nhanh; có nút thời lượng. Không tự kéo dài thời gian tính giải và không chuyển kết quả cân cũ. Nếu người khác vừa nhận ô hoặc đổi trạng thái đặt trước, máy chủ từ chối thao tác nhận nhanh. Khóa giao dịch theo giải; cùng mã gửi của cùng tài khoản không tạo lại lượt cân.
2. Sơ đồ: Đầu cá hiển thị TOP 3 theo tổng số cá hợp lệ về mặt ghi nhận (không bao gồm cá đã hủy) và tổng số cá từng ô. Khi tổng khác số đủ tiêu chí, hiển thị cả hai; chế độ Nhiều cá nhất hiển thị xếp hạng riêng theo tiêu chí giải. Nếu bằng tổng đầu cá, thứ tự hiển thị sơ đồ chọn số ô tăng dần; giải thực tế theo quy tắc hòa của hạng mục. Máy chủ xét lại điều kiện hạng mục nhiều cá từ lượt cá chưa hủy, thay vì chỉ tin cờ đủ điều kiện chung cũ. Không bỏ qua loại cá, ngưỡng cân, thời gian, hoặc quy tắc mỗi ô một giải. Nếu cần chơi số lượng không cân, chọn ngưỡng riêng 0 cho hạng mục nhiều cá; loại cá đã báo phải khớp danh sách nếu có lọc. Nếu có dữ liệu cũ đã công bố, đối chiếu kết quả vì bảng tính động có thể thay đổi khi cờ điều kiện cũ không đúng; không tự sửa/xóa bản ghi cá.
3. Đồng điều hành: chủ tạo giải có quyền hiện hành hoặc admin thêm/gỡ tối đa 50 username hoạt động/từng chương trình; tìm theo username, avatar, xác nhận trước khi cấp/gỡ. Không cần cấp nhóm chủ hồ cho người được mời, không chuyển quyền sở hữu. Có trong Chương trình của tôi; có thể điều hành ô, cá, quà, thời gian, kết quả, ảnh và nội dung theo trạng thái giải. Chủ/admin giữ riêng quyền cấp/gỡ, quyền riêng tư, xóa/khôi phục, sao chép và lịch tự tạo phiên mới (không cho tạo giải thay chủ ngoài phạm vi đã cấp). Không sao chép danh sách đồng điều hành sang chương trình mới. Tin nhắn riêng Discourse gửi theo cơ chế best-effort: quyền vẫn có hiệu lực nếu gửi thông báo lỗi. Thu hồi kiểm tra ở máy chủ cả sau khi khóa các ghi thao tác; chỉ chủ/admin xem danh sách người được cấp. Nhật ký nhận ô bổ sung username, nhật ký thay đổi ghi người thực hiện. TV và khách xem không nhận cờ quản lý mới. Mỗi tài khoản tự đăng nhập; không chia sẻ mật khẩu.
4. Không bổ sung nghiệp vụ tài chính. Giữ đồng bộ 60 giây thường, 20 giây TV, bộ đếm giây, bảo vệ nháp, upload hiện hành, các file không liên quan.

## Triển khai
- Sao lưu dữ liệu Discourse và mã plugin trước. Dùng **patch-only** trên đúng v0.1.21 hoặc full ZIP nếu cần mã nguồn đầy đủ.
- Giải nén thư mục sorae-giai-dau; ghi đè các đường dẫn tương ứng ở repo/plugin đang dùng, không ghi đè DB hoặc uploads. Không cần xoá plugin cũ. Nếu Discourse lấy plugin từ GitHub trong hooks cấu hình app.yml, commit/push vào đúng repo/nhánh, kiểm tra trước rebuild.
- SSH: `cd /var/discourse && ./launcher rebuild app`. Đường dẫn /var/discourse là mặc định, đổi nếu cài nơi khác. Rebuild sẽ chạy migration mới như cơ chế Discourse thông thường.
- Sau rebuild, kiểm tra giải cũ, tài khoản chủ/admin, người đồng điều hành (không trong nhóm chủ), người xem thường, khách ẩn danh; thử thêm/gỡ quyền, dữ liệu riêng tư, nhận ô, báo cá trùng mã, loại cá/giải và TV.
- Migration mới chỉ tạo bảng sorae_tournament_operators cùng unique index và khóa ngoại. 13 migration trước không thay đổi. Không chạy down migration chỉ để hạ phiên bản: bảng mới chứa quyền đã cấp. Nếu cần quay lại, dùng code bản cũ và đối chiếu tương thích, hoặc theo quy trình khôi phục bản sao lưu đã kiểm chứng.

## Kiểm tra
- PASS Node syntax sau khi bỏ template/decorator; cân đối khối template; kiểm tra hồi quy Node về giao diện, xếp hạng, lịch/ca, báo cá và quà; XHR upload mô phỏng; kiểm tra CSS riêng tư; migration trước so byte.
- PASS check_release_022.cjs (mô hình UI TOP 3, đủ điều kiện, nhận nhanh, quyền preview; đối chiếu mã nguồn API/migration).
- Có RSpec mới spec/requests/sorae_release_022_spec.rb; chưa chạy vì môi trường không có Ruby/Rails/Discourse/PostgreSQL thực. Playwright UI không chạy được vì thiếu Chromium executable. Chưa chạy build Ember, thử Safari/iPhone/TV thật, gửi PM thật, migrate thật hoặc tải ảnh R2 thật. Các kiểm tra offline không chứng minh phân quyền/migration thực tế. Nên thử trên môi trường staging trước vận hành chính thức.
- Các ghi đồng thời được tuần tự hóa theo khóa giải; biểu mẫu sửa thông tin độc lập vẫn có thể ghi đè khi hai người cùng lưu, chưa triển khai version optimistic locking toàn bộ. Không chống trùng khi hai người cố ý tạo lượt cá riêng với mã yêu cầu khác nhau.
- Ảnh vẫn dùng đường dẫn upload công khai Discourse/R2 như phiên bản trước, không thay đổi chính sách bảo mật vật lý của ảnh.

## Danh sách file mới/thay đổi
- Mới: `NANG_CAP_0.1.22.md`
- Sửa: `app/controllers/sorae_tournaments/tournaments_controller.rb`
- Mới: `app/models/sorae_tournaments/operator.rb`
- Sửa: `app/models/sorae_tournaments/seat_event.rb`
- Sửa: `app/models/sorae_tournaments/tournament.rb`
- Sửa: `app/models/sorae_tournaments/visibility.rb`
- Sửa: `assets/javascripts/discourse/components/sorae-giai-dau-board.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-giai-dau-form.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-gifts.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-live-board.gjs`
- Sửa: `assets/javascripts/discourse/components/sorae-native-editor.gjs`
- Mới: `assets/javascripts/discourse/components/sorae-operators.gjs`
- Sửa: `assets/stylesheets/sorae-giai-dau.scss`
- Sửa: `config/routes.rb`
- Mới: `db/migrate/20261223000014_create_sorae_tournament_operators.rb`
- Sửa: `plugin.rb`
- Mới: `script/check_release_022.cjs`
- Mới: `spec/requests/sorae_release_022_spec.rb`

Tổng 121 file; 18 file mới/thay đổi; 103 file giữ nguyên byte.
