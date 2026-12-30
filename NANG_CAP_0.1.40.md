# SORAE TRỰC TIẾP v0.1.40 Beta

Nền GitHub: c4e7e3e5fd693558e68805baf80356da813170cb (v0.1.39).
Cập nhật cùng SORAE MANAGER v0.4.21.

## Nội dung
- Chỉnh sửa điều kiện/tên quà trong lúc chạy; phiên bản điều kiện theo thời điểm lên cá. Quà đã ghi nhận khi sửa được giữ nguyên tên và số lượng. Khoảng xác nhận giờ không rõ nếu nằm qua ranh giới sửa không tự gán điều kiện mới.
- Duyệt theo lượt câu, tách lượt dùng lại cùng ô. Chọn nhiều lượt, duyệt, xác nhận trao một phần hoặc tất cả phần đã chọn; yêu cầu có mã chống lặp. Điều chỉnh +/- theo nhóm quà, lý do bắt buộc, không giảm quà đã trao và không vượt tồn kho. Nếu giảm hết về 0 thì nhóm biến mất khỏi danh sách xử lý, vẫn còn nhật ký; chưa có chức năng khôi phục trực tiếp nhóm đã giảm hết.
- Nhật ký quà ghi tên, ô, thời gian, người trao; mặc định 5 dòng, lọc ô/tên quà/chương trình, xem thêm. Dữ liệu cũ thiếu định danh lượt không thể luôn phục hồi chính xác; không gán nhầm sang lượt mới.
- Dùng chung cửa sổ quà với Manager; quà đột xuất nằm ở giao diện toàn chương trình, không gộp nhầm vào lượt khác.
- Banner giải rộng tối đa 318px (gấp 3 mức 106px), giữ tỷ lệ ảnh. Điều lệ và giải thưởng khác dùng nội dung đã nhập và trình bày Markdown hiện có.
- Không thay đổi công thức thu chi, tính giải, hay các chức năng ngoài phạm vi.

## Triển khai và rollback
- Sao lưu database Discourse trước khi deploy. Cập nhật cả hai plugin cùng lúc; migration mới bổ sung lịch sử/ảnh chụp trạng thái quà, chuyển cột weighing_id cho phép null đối với quà bổ sung thủ công.
- Bản patch-only chứa tệp thay đổi/thêm so với commit nền nêu trên. Chép đè đúng thư mục repo; không xóa tệp cũ. Bản full giữ toàn bộ tệp nền.
- Sau khi đẩy hai repo, thử trên bản staging: `cd /var/discourse && ./launcher rebuild app`. Kiểm tra lịch sử quà cũ, báo cá, sửa điều kiện, duyệt nhiều lượt, giao một phần, trả ô và quyền xem.
- Migration không có down tự động; không chỉ đưa code về bản cũ khi đã ghi quà mới. Nếu rollback toàn bộ, cần bản sao database tương ứng; cân nhắc dữ liệu phát sinh sau backup.

## Kiểm thử
Kiểm tra JS và template offline, kiểm tra xếp hạng 038, album 039, nghiệp vụ chọn/trao quà 040. Thêm ca kiểm thử request Ruby trong spec 020, chưa chạy vì môi trường không có Rails/Ruby. Chưa kiểm chứng hiển thị thực tế PC/tablet/iPhone hoặc rebuild; cần staging trước production.
