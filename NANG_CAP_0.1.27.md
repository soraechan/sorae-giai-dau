# SORAE TRỰC TIẾP v0.1.27 Beta

Bản vá từ v0.1.26, chỉ tập trung nhật ký chỉnh sửa/quản lý giải.
- Nhật ký 50 thao tác gần nhất trình bày tiếng Việt, tên tài khoản, ngày giờ Việt Nam 24h, icon và màu nhẹ theo nhóm.
- Diễn giải dữ liệu trước/sau: ô câu, số cá, trọng lượng kg, loại cá, kết quả hạng mục, rung/quà, thời gian và trạng thái. Không in ra JSON thô hoặc mã kỹ thuật.
- Ghi thêm thông tin cá biết được tại thời điểm báo cá mới. Nhật ký cũ không tự suy diễn hay sửa dữ liệu gốc; nội dung không có hoặc không thể diễn giải được thì hiển thị thông báo ngắn.
- Giữ nguyên quyền xem nhật ký (quản lý), lưu lịch sử, chống thao tác trùng, chấm giải, trao thưởng và các nghiệp vụ khác. Không đổi migration.

## Kiểm tra
- 44 tệp JavaScript kiểm tra cú pháp sau khi bỏ template/decorator, 21 template kiểm tra cân bằng block, 18 migration byte-for-byte giữ nguyên; script 027 kiểm tra các ràng buộc hiển thị và quyền.
- Hai kiểm thử lịch sử 018.1 và 023 không đạt cả ở nền 0.1.26 do kỳ vọng cũ; không sửa chức năng ngoài phạm vi. Kiểm thử browser 012 không chạy vì thiếu trình duyệt Playwright.
- Bổ sung request spec về nhật ký kết quả lồng nhau, ẩn token, giữ dữ liệu gốc và không cung cấp lịch sử cho người xem. Chưa chạy Ruby/Rails/RSpec hay Discourse thật; cần thử giải mới và giải cũ trên môi trường kiểm thử sau rebuild.

## Cập nhật
Sao lưu trước. Nếu repo đang ở 0.1.26, dùng patch-only; bản full dùng khi cần thay toàn bộ mã nguồn. Chép tệp bên trong thư mục sorae-giai-dau vào gốc repo, giữ đúng đường dẫn; commit/push. Nếu cập nhật cùng Manager, rebuild một lần sau khi cả hai repo đã cập nhật:
```bash
cd /var/discourse
./launcher rebuild app
```
