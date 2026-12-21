# Đối chiếu tính năng và kiểm thử — SORAE TRỰC TIẾP v0.1.9 Beta

## Mức hoàn thành

Đây là bản triển khai theo các nhóm nghiệp vụ đã thống nhất, chưa thể chứng nhận hoàn thành từng đầu mục trong 180 mục. Truy xuất được tên và nội dung tổng hợp 12 nhóm + 8 mục soạn thảo, nhưng không có bản nguyên văn 1–172 để nghiệm thu từng dòng. Mọi dòng “Có mã” bên dưới vẫn cần kiểm thử thực tế.

| Dải mục | Có mã trong plugin | Chưa hoàn chỉnh hoặc chưa xác minh |
| --- | --- | --- |
| 1–10 | Giải có đăng ký, giải theo ô, sự kiện Rung/quà, quản lý theo ngày, sao chép, lịch lặp và job tạo phiên | Job chưa chạy thực tế; không chuyển tiếp ca qua ngày; mới có một quy tắc lịch theo thứ |
| 11–23 | Tên/địa chỉ, logo, thời gian, giá dạng văn bản, điều lệ, album, slug ổn định, trang hồ lọc theo ngày, QR | Hồ được gắn ngầm theo chủ/tên, không có thủ tục đăng ký riêng; hồ/QR cho bản ghi cũ chưa gắn profile chưa đầy đủ; chưa có trang hồ nâng cao |
| 24–41 | Đặt ô, nhận/trả, đổi ô/ca mới, nối ca, cảnh báo hết giờ, trạng thái, quyền riêng tư | Chưa test đồng thời nhiều quản lý, điện thoại, cảnh báo trình duyệt nền |
| 42–58 | Báo cá, ảnh, giờ lên/cân riêng, cân muộn, lịch sử, đính chính/hủy | Chưa test camera, ảnh R2, lỗi mạng thực tế; chưa có hàng đợi ảnh offline |
| 59–76 | To/nhỏ/nhiều/tổng/đầu/cuối/gần mục tiêu, theo loài, thủ công/khuyến khích/tùy chọn, ảnh | Chưa chốt từng tiêu chí trong 180 mục, chưa kiểm thử chấm điểm Rails |
| 77–87 | Kết thúc giờ → tổng kết → trao giải chính thức; chỉnh sửa/mở lại; lịch sử | Chưa test toàn bộ giao dịch sau công bố, tính lại kết quả, khôi phục |
| 88–114 | Nhiều Rung/quà, số hữu hạn/vô hạn, thời gian, loài, cân nặng, số cá, giới hạn theo ô, cộng dồn, duyệt, trao từng/hàng loạt, dừng/bổ sung số lượng, ảnh | Chưa có giao diện sửa toàn bộ tiêu chí sau khi phân bổ, giới hạn theo người/ca độc lập, chuyển quà đã trao, nhật ký đính chính quà chuyên biệt; chưa test tranh chấp nhiều quản lý |
| 115–129 | TV toàn màn hình, polling, luân phiên 4 trang, chọn nhịp, sáng/tối, QR, xếp hạng, nhật ký, sơ đồ, quà, ảnh | Chưa có đầy đủ hiệu ứng chúc mừng/phá kỷ lục chuyên biệt, kiểm thử TV thật |
| 130–145 | Thống kê vận hành cơ bản, ba CSV ô/lượt cân/quà, lịch sử | Chưa dashboard biểu đồ, báo cáo gộp ngày–tuần–tháng, báo cáo giờ đông/lượt khách/loại ca/nối ca đầy đủ, XLSX riêng |
| 146–152 | URL chia sẻ, khách xem công khai theo cấu hình diễn đàn, QR giải/sự kiện/hồ, tải PNG | Chưa quét camera trên site thật, QR cho hồ cũ chưa gắn profile |
| 153–161 | Việt hóa, giao diện kế thừa biến màu, nền TV tùy chọn, ẩn bảng xếp hạng ở sự kiện/hồ theo ngày | Chưa test bố cục trình duyệt/điện thoại/TV và tương phản đầy đủ |
| 162–172 | Nhóm chủ hồ, quyền admin/chủ sở hữu, xóa mềm/khôi phục, ảnh tham chiếu Upload, dữ liệu cũ giữ nguyên migration | Chưa test toàn bộ bảo mật, upload R2, hiệu năng, backup/restore |
| 173–180 | DEditor Markdown thật của Discourse, HTML được cook phía máy chủ, màu theo site; giữ trình cũ cho khối/ảnh cũ | Chưa thử Rich Text/WYSIWYG, dán/kéo ảnh, toolbar đầy đủ, lưu tham chiếu upload R2 từ Markdown, dùng editor đồng nhất ở mọi form |

## Kết quả chạy trong workspace

- PASS kiểm tra cú pháp JavaScript sau khi tách template/decorator: 35 file.
- PASS đối chiếu cặp khối Handlebars: 15 template. Không phải biên dịch Ember/Glimmer.
- PASS 9 migration cũ khớp từng byte với ZIP 0.1.8.
- PASS tìm đường dẫn API/tables/totals thu tiền: không thấy. Các trường thông tin giá công khai cũ được giữ.
- PASS tạo QR ba dạng URL (giải, hồ, slug dài 276 ký tự); kiểm tra biên quiet zone, tạo lại nhất quán và giới hạn chiều dài. Không phải bài test quét camera trên TV.
- Có bộ RSpec request giữ từ phiên bản trước và bổ sung kịch bản cân muộn, dự trữ ô, nhân bản, chấm tiêu chí, Rung quà và quyền. Chưa thể chạy RSpec vì không có Ruby/Rails/PostgreSQL/Discourse.
- Chưa chạy Ruby syntax checker hoặc biên dịch SCSS/Ember. Chưa deploy vào VPS thật, chưa xác nhận R2, Sidekiq job, giao diện, hiệu năng hoặc bảo mật có thể vận hành thực tế.

## Kịch bản nghiệm thu staging

| # | Thao tác | Mong đợi |
| --- | --- | --- |
| 1 | Khôi phục backup 0.1.8, ghi tổng lượng giải/ô/cân/ảnh rồi rebuild 0.1.9 | Không mất dữ liệu cũ; migration 10 chạy một lần |
| 2 | Mở link slug, numeric, pond/ID cũ | Vẫn mở đúng giải; xóa mềm ẩn mọi link |
| 3 | Chủ hồ khác thử sửa, xóa, POST quà, CSV; khách chưa login mở public | Bị chặn thao tác; khách chỉ xem thông tin công khai |
| 4 | Bố trí 50 ô, giữ trước 30, nhận vài ô, đặt ca 5h, nối thêm 5h | Số đặt/đang câu đúng, không tự chuyển thành ô trống khi hết giờ |
| 5 | Cân lúc 18:15 với giờ lên cá 17:58, giải hết giờ 18:00, chưa công bố | Được phép cân muộn có xác nhận; 9kg xếp tạm thời, công bố lúc 19h thành chính thức |
| 6 | Nhập giờ lên cá 18:01 | Bị từ chối trong ví dụ trên |
| 7 | Sao chép giải có ảnh, điều lệ dạng khối, Rung/quà | Cấu hình và ảnh giữ, không mang kết quả/ô/ca/lượt cân/quà đã trao |
| 8 | Rung 20 suất, 06:00–12:00; cân 21 cá trong khoảng | 20 phần tối đa, cá sau giờ không nhận |
| 9 | Quà gà vô hạn 06:00–21:00, hai chương trình cho cộng dồn | Tính đúng theo điều kiện; dừng không cấp suất cá lên sau giờ dừng |
| 10 | Quà theo 2 cá/ô, duyệt thủ công, giới hạn 1 phần mỗi ô | Hai cá đủ điều kiện mới thành một phần, không vượt giới hạn |
| 11 | Hai tài khoản quản lý cân đồng thời ở suất cuối; cân muộn và sửa cá | Không cấp quá stock, quà đã trao không tự đổi người |
| 12 | Ảnh cân/quà/logo/trao giải trên điện thoại | UploadCreator lưu đúng R2 của staging, ảnh công khai hiển thị, giữ UploadReference |
| 13 | Tạo Markdown bằng DEditor, lưu và tải lại; mở lại điều lệ khối có ảnh từ 0.1.8 | Văn bản/ảnh cũ không mất; kiểm tra toolbar, Preview, upload và cooked HTML |
| 14 | Đổi sáng/tối website; TV chế độ tự động, sáng riêng, tối riêng, chọn 8/12/20/30s | Màu rõ, tự chuyển trang, không lộ thao tác quản lý trên TV |
| 15 | Quét các QR bằng điện thoại, tải PNG | URL đúng giải/hồ, khách truy cập được |
| 16 | Bật lịch thứ bảy trên mẫu, ép chạy job hai lần trong cùng ngày | Tạo một phiên duy nhất, chưa bắt đầu, đúng giờ, không mang dữ liệu vận hành |
| 17 | CSV ô/lượt cân/quà, mở Excel | Tiếng Việt đúng, không có doanh thu/tiền/công nợ, chỉ quản lý tải |
| 18 | Giả lập rollback code và phục hồi backup trên staging | Có phương án phục hồi rõ, không rollback migration phá dữ liệu |

Chạy trong môi trường dev Discourse:
    LOAD_PLUGINS=1 bundle exec rspec plugins/sorae-giai-dau/spec/requests/giai_dau_spec.rb

Chạy kiểm tra tĩnh (không thay cho RSpec):
    python3 plugins/sorae-giai-dau/script/check_static.py /duong/dan/sorae-giai-dau-v0.1.8-beta.zip
