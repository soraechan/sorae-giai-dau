# SORAE TRỰC TIẾP v0.1.11 Beta
## Nâng cấp từ đúng gói sorae-giai-dau-v0.1.10-beta.zip
Ngày 22/12/2026. Đây là beta, không phải bản đã được xác nhận hoạt động trên máy chủ thật.

### Tính năng
- Quyền riêng tư: công khai, chỉ người có link, hoặc chỉ quản lý; 19 lựa chọn riêng về danh tính hồ, địa chỉ/giá ca, thời gian, tổng ô, số ô đã đặt, số ô còn, sơ đồ, tên, giờ ca, số cá, tổng cân, xếp hạng, nhật ký, ảnh, giải thưởng, Rung/quà, số lượng quà, lịch sử quà, điều lệ. Chủ hồ và admin thấy dữ liệu quản trị; TV dùng dữ liệu đã lọc. Link riêng có token ngẫu nhiên và có thể thu hồi bằng đổi token. Giải cũ vẫn công khai như trước; giải mới dùng mặc định theo loại chương trình hoặc cấu hình gần nhất của chủ hồ. Sao chép cài đặt, không sao chép người tham gia/Rung đã trao/token.
- Sơ đồ xuất hiện sau giải thưởng (giải đấu) hoặc Rung/quà (sự kiện). Bấm ô mở bảng thao tác ngay; trên điện thoại là ngăn từ dưới lên, trên màn lớn là bảng cạnh phải. Có tìm ô, lọc trạng thái, báo cá, nhận/trả, đặt trước, sửa giờ/tên, nối ca, đổi ô đặt trước, ca mới, lịch sử. Đổi ô giữa ca chỉ với chương trình ngoài giải đấu; nối ca giữ nguyên ô; kết quả cá cũ vẫn thuộc ô đã cân. Ca mới sau khi hết ca có thể chọn ô khác.
- Thanh công cụ TV/Chia sẻ/QR thu vào menu; chuông tách riêng. Chế độ TV luân phiên và đếm giờ được giữ, có lựa chọn khoảng thời gian luân phiên, sáng/tối. Giữ palette Discourse.
- Báo cá: danh sách ô ổn định trong lúc mở form, tạm dừng polling để tránh chọn ô chập chờn; nén ảnh như trước; XHR đo số byte thực tế gửi từ trình duyệt đến máy chủ, tỷ lệ, tốc độ trung bình làm mượt, thời gian còn lại ước tính. 100% chỉ là truyền xong, vẫn chờ phản hồi lưu. Nếu mất kết nối giữ payload và mã lần gửi để thử lại không ghi trùng; lỗi 422 có thể sửa form. Nếu đóng form sau lỗi mạng, kiểm tra nhật ký trước khi nhập lại. Khóa chỉ có hiệu lực cho cùng mã yêu cầu; không nhận diện lượt cân do người khác nhập độc lập.
- Rung đột xuất: chọn theo ô, ghi giá trị chưa xác định / mô tả tiền mặt / hiện vật / bí mật, nhà tài trợ, ghi chú riêng, chờ trao/đã trao, sửa hoặc hủy phần chưa trao. Không có sổ thu chi, doanh thu, thanh toán, báo cáo tài chính. Rung tiền mặt chỉ là nội dung mô tả quà tặng.
- Các nghiệp vụ cũ không liên quan giữ nguyên: editor Discourse, logo, ảnh giải thưởng, tiêu chí nhiều cá nhất và các hạng mục, thời gian bắt cá/cân cá, tổng kết/trao giải, sao chép, thùng rác, quyền tạo theo site setting.

### Bảo mật và giới hạn thiết kế
- Chỉ quyền xem của API plugin; không phải mã hóa hay thu hồi ảnh public đã tải vào CDN/R2. Link riêng là bearer token, có thể chuyển tiếp; không đăng trong nội dung công khai. Không bảo đảm xóa token khỏi nhật ký reverse proxy hay công cụ phân tích. Khi đổi token hoặc chế độ, yêu cầu API kế tiếp sẽ áp dụng quyền mới, không thu hồi bản sao đã tải.
- Công tắc thông tin là độc lập; nếu bật sơ đồ, người xem đếm được số ô; bật bảng xếp hạng/nhật ký có thể suy ra số cá, trọng lượng, giờ và ô. Tên giải, tình trạng chương trình vẫn hiện khi được phép xem. Slug cũ có thể chứa tên hồ/ngày; khi ẩn tên, link chia sẻ dùng ID nhưng các link cũ không biến mất. Không ghi dữ liệu bí mật vào nội dung tự do, ảnh hoặc điều lệ. Ảnh trong điều lệ chịu quyền điều lệ. Chỉ chế độ riêng tư mới chặn mọi người không có quyền xem API.
- Dữ liệu quản trị chỉ gửi cho admin và chủ của giải có quyền tạo theo cài đặt nhóm. TV không gửi trường quản lý kể cả mở bằng tài khoản admin. Quyền tạo nhóm giữ nguyên cài đặt v0.1.10. Giải đã xóa vẫn có thể khôi phục theo nghiệp vụ cũ.
- Chỉ tiến trình của yêu cầu báo cá mới có số byte/tốc độ; không đo riêng chặng server → R2 hay xử lý database. Ảnh logo/điều lệ/quà giữ cơ chế tải cũ. Các tính năng Rung đột xuất không tự trừ kho chương trình Rung định kỳ; là phần thưởng độc lập. Cảnh báo hết ca phụ thuộc tab đang hoạt động và quyền âm thanh thiết bị; không phải thông báo nền.
- Lịch sử ô: 20 thao tác gần nhất theo ô, 50 lượt cân gần nhất. Phần quản trị tạm dừng đồng bộ tự động khi bảng ô đang mở; đóng bảng để cập nhật toàn cảnh, thao tác lưu chủ động tải lại dữ liệu. Không thay đổi cách tính thành tích theo ô của bản cũ.
- Giữ lại giá ca/fee_text và fee_vnd cũ để tương thích, không thêm hay xóa thông tin tài chính; không có chức năng thu chi.

### Cách nâng cấp (Discourse Docker)
1. Xác nhận môi trường hiện chạy v0.1.10 Beta đúng nguồn. Trong Admin → Backups, tạo bản sao lưu gồm database và uploads; tải về nơi an toàn. Nếu R2 lưu ảnh, bảo đảm dữ liệu R2 được bảo vệ. Nên thử trên staging trước.
2. Tải ZIP patch (chỉ file mới/thay đổi) và giải nén trên máy tính. Giữ đường dẫn thư mục sorae-giai-dau. Ghi đè vào repository/source plugin v0.1.10 đang được hook app.yml clone. Không thay cả kho và không xóa file. Dùng Git: git status, git diff, git add -A, git commit -m "SORAE 0.1.11 Beta", git push. Chỉ thêm file thuộc plugin. Nếu app.yml pin tag/commit cần cập nhật pin. Không chép vào container đang chạy vì rebuild sẽ mất.
3. SSH server. Kiểm tra hooks after_code trong /var/discourse/containers/app.yml trỏ đúng repo/branch bạn vừa đẩy. Không sửa nếu đúng. Sao lưu app.yml và xác nhận đủ dung lượng:
   ```bash
   cd /var/discourse
   cp containers/app.yml containers/app.yml.before-sorae-011
   df -h
   ./launcher rebuild app
   ```
4. Sau khi rebuild thành công, Admin → Updates kiểm tra plugin; mở https://sorae.vn/giai-dau và tải lại trang (Ctrl+F5). Kiểm tra link cũ, tài khoản chủ hồ, người ngoài, iPhone và TV trước khi dùng chính thức.
5. Nếu lỗi, giữ log rebuild, chưa xóa database/migration, kiểm tra browser Console và logs. Có thể chuyển repo về commit trước rồi rebuild (chỉ khi bản trước tương thích với schema mở rộng). Không chạy db:rollback: migration mới cố ý không cho rollback tự động vì dữ liệu quyền riêng tư và quà mới sẽ mất. **Quan trọng:** bản cũ không hiểu quyền riêng tư mới; không phục vụ public bằng phiên bản cũ khi đã có giải riêng tư. Đưa website vào bảo trì hoặc khôi phục đồng bộ backup trước nâng cấp nếu cần.

### Kiểm thử bắt buộc trước vận hành
- Trước/sau rebuild: so số giải, kết quả cân, ảnh logo/trao giải, dữ liệu chỗ, đăng ký, thùng rác; xác minh URL cũ.
- Trên máy Discourse staging (có Rails/Ember/PostgreSQL): chạy RSpec `bundle exec rspec plugins/sorae-giai-dau/spec/requests` trong môi trường phát triển/test phù hợp, không chạy trên production DB. Build tài sản frontend và mở Console. Spec mới kiểm tra API token/thu hồi/list, ẩn dữ liệu, TV, phân quyền và gửi cân trùng; chưa chạy được ở workspace.
- Tài khoản owner, admin, member khác, khách chưa login: thử ID, slug, list, lọc pond/ngày, TV và POST API quản trị; bật/tắt từng công tắc. Dùng cửa sổ ẩn danh, test link trước/sau thu hồi.
- iPhone 12 Pro Max/Safari: mở 45 ô, bấm ô 1 khi ở đầu sơ đồ, thao tác không cuộn cuối; chọn ô trong form báo cá, đợi 15 giây, thử camera và thư viện, mạng chậm, ngắt mạng, thử lại, kiểm tra không cân trùng. Kiểm tra sáng/tối, keyboard, nút QR/TV/share, desktop.
- Chủ hồ thử giữ trước, nhận ô, chỉnh giờ/tên, nối ca, trả ô, đổi ô trống và đã đặt; nhận ca mới sau giờ hết; giải không đổi ô trong cùng ca. Thử nhiều loại Rung, ẩn giá trị, cập nhật bí mật, giao quà, hủy, kiểm tra lịch sử; test cá lên trước 18h, cân sau 18h, trao giải muộn.
- Đã thực hiện tại workspace: script/check_static.py (kiểm tra JS sau khi tách decorator/template, 17 cấu trúc block; 10 migration cũ y nguyên, không route/bảng tài chính); script/check_upload_011.mjs (XHR mô phỏng). Không có Ruby/Discourse chạy thật, không có PostgreSQL/Ember build hay R2 và thiết bị iPhone/TV thật; do đó chưa chạy RSpec, migration, thử giao diện hoặc tải ảnh thực tế.

### Danh sách file mới và thay đổi

| Loại | Đường dẫn trong plugin |
|---|---|
| Mới | `NANG_CAP_0.1.11.md` |
| Sửa | `app/controllers/sorae_tournaments/tournaments_controller.rb` |
| Sửa | `app/models/sorae_tournaments/recurring_copy.rb` |
| Sửa | `app/models/sorae_tournaments/seat_event.rb` |
| Mới | `app/models/sorae_tournaments/visibility.rb` |
| Sửa | `assets/javascripts/discourse/components/sorae-giai-dau-board.gjs` |
| Sửa | `assets/javascripts/discourse/components/sorae-gifts.gjs` |
| Sửa | `assets/javascripts/discourse/components/sorae-live-board.gjs` |
| Mới | `assets/javascripts/discourse/components/sorae-privacy.gjs` |
| Mới | `assets/javascripts/discourse/components/sorae-spontaneous-gifts.gjs` |
| Sửa | `assets/javascripts/discourse/controllers/sorae-giai-cua-ho.js` |
| Sửa | `assets/javascripts/discourse/controllers/sorae-giai-dau.js` |
| Sửa | `assets/javascripts/discourse/controllers/sorae-ho-cau.js` |
| Mới | `assets/javascripts/discourse/lib/sorae-upload-progress.js` |
| Sửa | `assets/javascripts/discourse/routes/sorae-giai-cua-ho.js` |
| Sửa | `assets/javascripts/discourse/routes/sorae-giai-dau.js` |
| Sửa | `assets/javascripts/discourse/routes/sorae-ho-cau.js` |
| Sửa | `assets/stylesheets/sorae-giai-dau.scss` |
| Sửa | `config/routes.rb` |
| Mới | `db/migrate/20261222000011_add_sorae_privacy_and_spontaneous_gifts.rb` |
| Sửa | `plugin.rb` |
| Mới | `script/check_upload_011.mjs` |
| Mới | `spec/requests/sorae_privacy_011_spec.rb` |

23 file mới/thay đổi; 62 file không đổi byte-for-byte; không xóa file.
