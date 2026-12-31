# SORAE Live 0.1.46 Beta

- Migration cộng thêm STT cố định theo từng giải (backfill theo thứ tự bản ghi cũ), nhóm đăng ký, thời điểm chốt kiểm phiếu, cài đặt công khai và ghi chú phí đăng ký/đã thu. Không thay đổi các migration trước.
- Mỗi suất ứng với một người và một ô, số ca là trường riêng; cấp số liên tục, không đánh lại STT khi xóa. Nhập nhóm bằng số lượng hoặc danh sách nhiều dòng; kiểm phiếu theo STT, nhóm hoặc từng người; cho phép bổ sung muộn.
- Khóa trực quan và nhập khoảng ô; không thay đổi sơ đồ hồ gốc. Xếp ô từ kết quả bốc thăm vật lý; đổi hai ô trước khi nhận. Không thêm bốc thăm điện tử.
- Nhận theo lô tối đa 25 suất. Live độc lập yêu cầu giờ kết thúc ca; Manager yêu cầu chọn gói ca và sử dụng đúng nghiệp vụ nhận ô hiện hành, không tự thu tiền hoặc cấn trừ cọc đăng ký. Ghi chú phí/cọc/đã thu không phải chứng từ.
- Xác nhận trước khi bắt đầu nếu còn suất chưa kiểm phiếu hoặc chưa nhận. Danh sách công khai mặc định tắt, chỉ hiện STT/tên/ô khi bật và cài đặt riêng tư cho phép. Nhật ký cá người xem thu gọn, mở chi tiết; tăng thông tin trạng thái quà.
- Không thêm danh sách dự bị, in A4/Excel mới, ví ca miễn phí; không sửa Home.
- Cần thử cả hai plugin trên bản sao Discourse/PostgreSQL trước khi đưa lên main. Môi trường hiện tại không có Ruby/Discourse; request specs mới chưa được thực thi. Không khẳng định đã build Ember hoặc kiểm tra trình duyệt thật.
