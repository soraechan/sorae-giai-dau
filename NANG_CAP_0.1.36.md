# SORAE TRỰC TIẾP v0.1.36 Beta — SORAE SAFE
Ngày phát hành: 30/12/2026. Nâng từ v0.1.35; đi cùng SORAE Manager v0.4.18.

## Kiểm duyệt
- Chương trình mới, bản sao, chương trình định kỳ, sự kiện công khai/riêng tư/link đều bắt đầu Nháp. Chủ hồ được soạn, thiết lập và gửi duyệt.
- Hồ sơ yêu cầu khai báo nguồn/loại thưởng, tài trợ, các khoản thu, thể lệ và cam kết không cá độ. Lưu phiên bản cam kết, người và giờ xác nhận.
- Admin vào SORAE SAFE trên danh sách giải: xem hồ sơ, duyệt đăng tải, từ chối, yêu cầu bổ sung, đình chỉ, mở lại để duyệt lại. Không tự duyệt giải mình sở hữu, gửi thay hoặc đồng điều hành.
- Mọi thay đổi quan trọng về nội dung, thời gian, giải thưởng, quà, phí hoặc ngân sách liên kết đưa hồ sơ đã duyệt/chờ duyệt về Cần bổ sung. Phải gửi lại. Các thao tác nghiệp vụ thông thường không đổi hồ sơ.
- Chưa duyệt, đình chỉ hoặc tạm dừng toàn hệ thống: không công khai/TV/chia sẻ hay thi đấu, nhận ô liên kết, báo cá tính giải, trao thưởng. Quản trị viên vẫn xem hồ sơ và lịch sử; thanh toán/trả ô thông thường trong Manager vẫn hoạt động theo quy tắc cũ.
- Phản ánh gửi riêng đến admin, lưu nhật ký, giữ dữ liệu chương trình liên quan; admin xử lý và gỡ giữ dữ liệu có lý do. Khóa quyền tài khoản chủ giải, tạm dừng toàn hệ thống.
- Rung/quà đột xuất phải khai báo; lưu trước, duyệt lại khi thay đổi cấu hình, rồi xác nhận trao. Không có chức năng thu hộ tiền cược.
- SORAE SAFE là quy trình kiểm duyệt nội bộ, không phải giấy phép hay bảo đảm tính hợp pháp.
- Giao diện màu trạng thái, biểu tượng, hỗ trợ theme sáng/tối; trường nhập 16px, nút cao tối thiểu 44px, ở màn hình nhỏ ngắt dòng và chuyển một cột.

## Lưu ý khi nâng cấp
Migration mới chỉ thêm cột/bảng, không xóa dữ liệu. Để không có cơ chế lách kiểm duyệt, TẤT CẢ chương trình cũ (kể cả đã kết thúc) bắt đầu trạng thái Nháp. Hồ sơ lịch sử vẫn còn cho chủ hồ/admin, nhưng không xuất hiện công khai trước khi duyệt. Sắp xếp thời gian duyệt các giải hiện hành trước; không triển khai giữa giải nếu không chấp nhận tạm gián đoạn. Cần một tài khoản admin độc lập để duyệt giải của admin chủ hồ.
Hồ bị giữ dữ liệu không được xóa theo cơ chế lưu trữ 15 ngày cho đến khi admin gỡ giữ.

1. Sao lưu database và hai repository, thử trên máy chủ staging.
2. Chép patch lên đúng phiên bản v0.1.35 và Manager v0.4.17, hoặc dùng hai bản full. Không xóa migrations cũ.
3. Cập nhật cả hai plugin cùng lần, chạy `cd /var/discourse && ./launcher rebuild app`.
4. Kiểm tra tạo giải → gửi duyệt → admin khác duyệt → nhận ô/báo cá → đổi tiêu chí → gửi duyệt lại; kiểm tra link riêng tư/TV, đình chỉ, phản ánh, giữ dữ liệu.
5. Kiểm tra màn hình iPhone/PC/tablet thực tế, cả hai theme, trước khi dùng production.

## Kiểm tra
Node check_safe_036.cjs, check_release_035.cjs và check_static.py đã PASS (JS sau khi bỏ template/decorator, kiểm tra khối template, CSS và 19 migration cũ nguyên byte). Có thêm request spec sorae_safe_036_spec.rb nhưng chưa chạy Rails/RSpec hoặc Ember build trong môi trường hiện tại. Những spec cũ dựa vào giải được phép vận hành ngay cần bổ sung fixture gửi/duyệt khi chạy trong Discourse; chưa tuyên bố toàn bộ suite đạt. Chưa thử trực tiếp trình duyệt/iPhone, chỉ kiểm tra cấu trúc responsive. Không tự động triển khai hoặc đẩy GitHub.
