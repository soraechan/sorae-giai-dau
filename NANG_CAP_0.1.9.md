# SORAE TRỰC TIẾP v0.1.9 Beta — nâng cấp từ 0.1.8

**Ngày đóng gói:** 21/12/2026. Đây là mã nguồn beta để thử trên môi trường Discourse, không phải phiên bản đã xác nhận chạy tại sorae.vn. Không đưa trực tiếp lên web chính khi chưa hoàn tất mục kiểm thử staging.

## 1. Bảo toàn dữ liệu

- Tên repo, tên nội bộ plugin, cài đặt nhóm chủ hồ, tuyến /giai-dau giữ nguyên.
- 9 migration đã phát hành được giữ nguyên byte-for-byte. Migration số 10 bổ sung trường dừng giờ, giờ lên cá (điền từ giờ cân cũ), đặt trước, loại chương trình, lịch lặp, điều lệ Markdown, và hai bảng quà tặng. Không có lệnh DROP bảng dữ liệu cũ trong migration up.
- Điều lệ dạng khối và ảnh cũ, ảnh logo/ảnh trao giải, lịch sử kết quả, ô và ca được giữ. Không đổi public_slug cũ khi sửa tên.
- Thông tin giá ca hoặc giá trị quà chỉ để thông báo. Không có thu tiền, doanh thu, công nợ, đặt cọc, thu hộ, kế toán hoặc thuế. Giữ trường fee_text và fee_vnd cũ để không mất thông tin công khai.
- Bản migration 10 này thay thế draft 0.1.9 chưa phát hành. Nếu đã chạy bất kỳ migration số 10 khác trên server, DỪNG và đối chiếu schema trước khi nâng cấp; không chạy lại bằng đổi tên migration.

## 2. Trên Discourse Admin

1. Tạm thông báo bảo trì. Sao lưu đầy đủ cơ sở dữ liệu và uploads, tải bản backup về nơi an toàn. Sao lưu riêng bucket R2 hoặc bật versioning nếu có quyền và phù hợp cấu hình.
2. Kiểm tra backup khôi phục được trên bản staging, dùng đúng phiên bản core và cấu hình object storage tương đương. Không kiểm thử ghi dữ liệu lên bucket thật bằng staging.
3. Ghi lại Git commit hiện tại của repo plugin và URL dòng git clone trong containers/app.yml.

## 3. Thay mã nguồn

1. Giải nén ZIP và mở thư mục sorae-giai-dau. File plugin.rb nằm ngay gốc.
2. Tạo nhánh thử trên repository plugin đang dùng, ví dụ beta-019; đưa toàn bộ nội dung thư mục này lên đúng gốc repo, không tải ZIP như một file duy nhất. Giữ các migration 1–9.
3. Kiểm tra diff và commit. Không sửa URL repository đang dùng nếu vẫn cùng repo. Với staging, trỏ dòng clone tới nhánh beta-019 bằng tùy chọn -b; không cài hai bản plugin cùng lúc.
4. SSH vào staging, sao lưu cấu hình app.yml (file chứa bí mật, không đăng lên mạng):

    cd /var/discourse
    cp containers/app.yml containers/app.yml.before-sorae019
    ./launcher rebuild app

5. Kiểm tra rebuild hoàn tất, trạng thái web/worker. Mở Admin > Updates xem plugin 0.1.9; mở /giai-dau. Chạy các kịch bản trong KIEM_THU_0.1.9.md.
6. Chỉ khi staging đạt yêu cầu, hợp nhất nhánh beta-019 vào nhánh mà VPS chính đang clone; sao lưu lại lần cuối và chạy rebuild app ở máy chủ chính trong thời gian bảo trì.

## 4. Sử dụng tính năng mới

- Tạo chương trình: giải xếp hạng, sự kiện Rung/tặng quà hoặc hồ theo ngày. Đăng ký tài khoản vẫn là chế độ giải riêng. Chủ hồ có thể sao chép cấu hình và ảnh từ chương trình cũ, không sao chép người tham gia, lượt cân, ô đã đặt hoặc kết quả.
- Báo cá: nhập giờ lên cá và giờ cân riêng. Ví dụ cá lên 17:58, cân 18:15, giải dừng lúc 18:00: vào trạng thái hết giờ/chờ tổng kết, bật xác nhận cân muộn. Sau khi cân xong mới công bố kết quả. Không xác nhận cá lên ngoài khung giờ.
- Đặt ô: bấm ô, chọn giữ trước, nhập tên/ghi chú nội bộ (chỉ quản lý xem). Nhận ô sẽ chuyển thành đang câu; nhập thời gian ca, nối ca giữ nguyên ô. Trả ô không xóa lượt cân.
- Rung/quà: trong khối Rung & tặng quà, khai báo tên, phần quà, thời gian, số lượng hoặc để trống, điều kiện loài/tối thiểu, số cá đổi quà, giới hạn mỗi ô. Có thể tạo nhiều chương trình cùng lúc. Nếu bật cộng dồn, một cá có thể đủ điều kiện ở nhiều chương trình cho phép cộng dồn. Chương trình xét theo thứ tự tạo khi không cho cộng dồn. Khi cân muộn, giờ lên cá quyết định cửa sổ nhận.
- Chỉ chủ hồ/Quản trị viên duyệt/đánh dấu đã trao. Có thể trao hàng loạt quà đã duyệt, cập nhật tổng số, dừng, hoặc thêm ảnh. Quà đã trao không tự thu hồi. Quà chưa trao có thể được phân bổ lại khi đính chính giờ/cá, bổ sung số quà hoặc cân cá muộn. Không nhập thông tin thanh toán cá nhân.
- Lịch lặp: chọn 0 = Chủ nhật, 1 = Thứ hai ... 6 = Thứ bảy, ngăn cách dấu phẩy; ví dụ 6 cho mỗi thứ bảy. Nếu bật tự tạo, job dự kiến chạy mỗi 15 phút để tạo phiên trong ngày phù hợp, chưa tự bắt đầu. Tắt lịch trên chương trình mẫu để ngừng. Lịch job chưa kiểm thử trên worker thật. Cũng có nút tạo lần kế tiếp thủ công. Không tự chuyển các ca đang câu giữa hai ngày.
- Trình chiếu TV: mở TV, toàn màn hình, chọn thời gian chuyển trang, tạm dừng hoặc chuyển trang tiếp. Màu mặc định theo Discourse, TV có tùy chọn sáng/tối riêng; chuông cần được người dùng bật.
- Điều lệ: mặc định dùng DEditor Markdown của Discourse cho nội dung mới. Dữ liệu dạng khối cũ tiếp tục mở trong trình biên tập màu/ảnh cũ. Với giải mới có thể chọn trình ảnh/màu chữ cũ; không đổi qua lại khi chưa lưu nội dung dài. Chưa xác minh được Rich Text WYSIWYG, dán/kéo ảnh và toolbar đầy đủ của phiên bản Discourse đang dùng.
- CSV: chủ hồ tải báo cáo lượt cân, trạng thái ô, quà. Các tệp là CSV UTF-8 mở được bằng Excel, không phải báo cáo tài chính.

## 5. Nếu lỗi trên máy chủ

Không xóa DB, thư mục shared, bucket R2 hoặc các migration. Lưu log và gửi phần lỗi, che token/mật khẩu. Có thể xem:

    cd /var/discourse
    ./launcher logs app

Nếu rebuild lỗi, trỏ Git về commit 0.1.8 đã ghi lại rồi rebuild trên staging để kiểm tra khả năng chạy với schema đã bổ sung. Không chạy rollback migration 10 (có chủ đích irreversible để tránh mất quà/đặt ô đã phát sinh). Nếu cần đưa DB về trước nâng cấp, chỉ khôi phục bản backup đầy đủ sau khi cân nhắc các dữ liệu mới phát sinh, vì khôi phục backup làm mất các thay đổi sau thời điểm sao lưu.
