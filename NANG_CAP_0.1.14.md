# SORAE TRỰC TIẾP v0.1.14 Beta — bản vá giao diện
Nâng từ 0.1.13 Beta. Chỉ đổi bố cục trên trang danh sách chính, chương trình của tôi, lọc theo thành viên/hồ, và bỏ nút tạo chương trình lặp phía dưới bộ lọc.
- Trên 650px: hai cột bằng nhau; thẻ cuối không có cặp (kể cả nhóm chỉ có một) chiếm toàn bộ hàng.
- Từ 650px trở xuống: một cột. Không thay đổi khung TV, sơ đồ ô, các màn hình điều hành.
- Nút + Tạo chương trình ở đầu trang vẫn giữ nguyên quyền hiển thị. Không đổi JS nghiệp vụ, API, phân quyền, migration, dữ liệu, Rung hay upload.
- Ba file mã nguồn sửa: assets/stylesheets/sorae-giai-dau.scss, assets/javascripts/discourse/components/sorae-giai-dau-board.gjs (chỉ template), plugin.rb (chỉ số phiên bản).
- Kiểm tra JS và template tĩnh, script check_directory_013.cjs, đối chiếu ZIP và 11 migration. Chưa chạy rebuild trên VPS, trình duyệt/iPhone thực tế.
## Cài
Sao lưu repo đang chạy 0.1.13 và dữ liệu. Giải nén patch-only, chép đè nội dung thư mục sorae-giai-dau đúng đường dẫn gốc plugin, commit và push lên đúng repo/nhánh trong app.yml. Không cần thay đổi app.yml. SSH:
```bash
cd /var/discourse
./launcher rebuild app
```
Tải lại /giai-dau; xem nhóm 1, 2, 3 thẻ; kiểm tra điện thoại. Nếu lỗi, khôi phục commit 0.1.13 và rebuild, không xóa dữ liệu.
