# SORAE TRỰC TIẾP 0.1.41 Beta
Cặp tương thích: SORAE MANAGER 0.4.22 Beta; protocol 4.

- Sơ đồ vẫn là ô vật lý, nhưng cá, bảng xếp hạng, giải và quà phân biệt theo lượt câu. Khi trùng ô, hiện giờ vào/ra; khi chỉ có một lượt, không thêm dòng giờ.
- Nhận lại ô sau khi trả: bảo lưu kết quả đã xác nhận của lượt cũ; khách mới có kết quả riêng. Điều chỉnh kết quả cũ vẫn cần xác nhận và lý do theo quy trình hiện có. Dữ liệu cũ không xác định được lượt cần đối chiếu, không tự gán.
- Màn quản lý quà chung cho Live/Manager: duyệt/trao/tất cả, chọn nhóm, bỏ chọn, duyệt theo đúng tập ID đã chọn, điều chỉnh số lượng và nhật ký nhóm theo lượt.
- Không có migration mới. Không xóa dữ liệu. Không thay đổi điều lệ, ảnh, hay các chức năng ngoài phạm vi.

Kiểm tra offline: check_static.py, check_templates_038.py, check_release_038–041.cjs đạt. Không có Rails/Discourse và trình duyệt thiết bị thực ở workspace: request spec tích hợp chưa được chạy. Cần sao lưu và thử trên staging trước khi cập nhật production; cập nhật cả hai plugin cùng lúc.
