# Giải đấu câu cá Sorae 0.1.1 (beta)

**Tên plugin:** Giải đấu câu cá Sorae. **Tên mã nguồn:** `sorae-giai-dau`.

Plugin Discourse dành cho Sorae.vn: tạo giải câu cá, đăng ký, duyệt danh sách, bốc thăm, nhập kết quả, công bố bảng xếp hạng. Giao diện tiếng Việt và sử dụng tài khoản Discourse.

**Bản thử nghiệm cho Discourse v2026.12.0-latest+877 (thông tin từ ảnh quản trị ngày 21/12/2026).** Mã nguồn không sửa core. Chưa build/chạy được trên đúng phiên bản Discourse thực tế do môi trường tạo plugin không có Ruby, Rails, PostgreSQL và mã nguồn Discourse. Vì vậy cần cài trên diễn đàn thử nghiệm trước; không bảo đảm tương thích tuyệt đối trước khi thử build và kiểm thử.

## 1. Chuẩn bị

- Nếu bạn tự quản lý VPS và Discourse được cài bằng Docker chuẩn (thường ở `/var/discourse`), các bước dưới đây phù hợp. Nếu bạn thuê dịch vụ hosting quản lý, cần hỏi đơn vị hosting có chấp nhận plugin tùy chỉnh không.
- Sao lưu dữ liệu từ trang quản trị (kèm uploads nếu có) và lưu bản sao ngoài VPS.
- Khuyến nghị dựng một VPS thử nghiệm hoặc bản Discourse thử nghiệm riêng, đúng phiên bản. Không thử trực tiếp trên website đang có người dùng.
- Giải nén file ZIP. Thư mục `sorae-giai-dau` chứa `plugin.rb`, `app`, `assets`, `config`, `db`, `lib`, `spec`.
- Tạo repository GitHub cho plugin. Ví dụ `sorae-giai-dau`. Đưa **nội dung bên trong** thư mục giải nén lên thư mục gốc repository (phải nhìn thấy file `plugin.rb` ngay tại gốc). Không tải ZIP thay cho mã nguồn.
- Ưu tiên repository riêng tư nếu muốn giữ mã nguồn nội bộ. Bạn có thể chọn repository công khai nếu chủ động muốn công khai mã (mã không chứa mật khẩu hoặc cấu hình riêng của Sorae.vn). Chưa đặt giấy phép phân phối công khai; bạn quyết định nếu muốn cấp phép sau. Với repository riêng tư, cấu hình deploy key/read-only theo quy trình của đơn vị quản trị; không ghi token hay mật khẩu vào app.yml.

## 2. Cài đặt Docker (trên VPS thử nghiệm trước)

1. SSH vào VPS bằng tài khoản có quyền quản trị. Không gửi mật khẩu SSH qua chat.
2. Kiểm tra đường dẫn cài đặt và tên container:

   ```bash
   cd /var/discourse
   ls containers
   ```

   Các ví dụ dưới đây giả định container là `app` (`containers/app.yml`). Nếu có tên hoặc cách cài khác, cần điều chỉnh.

3. Sao lưu cấu hình và mở chỉnh sửa:

   ```bash
   cp containers/app.yml "containers/app.yml.bak.$(date +%Y%m%d-%H%M%S)"
   nano containers/app.yml
   ```

4. Tìm phần `hooks:` > `after_code:` > `exec:` > `cmd:` có các dòng tải plugin có sẵn. Thêm **một dòng** sau vào danh sách lệnh, giữ đúng căn lề và thay URL bằng URL repository thật của bạn:

   ```yaml
   - sudo -E -u discourse git clone https://github.com/TEN-GITHUB-CUA-BAN/sorae-giai-dau.git
   ```

   Ví dụ cấu trúc (không chép đè phần hooks hiện tại):

   ```yaml
   hooks:
     after_code:
       - exec:
           cd: $home/plugins
           cmd:
             - sudo -E -u discourse git clone https://github.com/discourse/docker_manager.git
             - sudo -E -u discourse git clone https://github.com/TEN-GITHUB-CUA-BAN/sorae-giai-dau.git
   ```

   Không tạo hai khối `hooks`. Không xóa dòng tải plugin khác. Trong nano dùng Ctrl+O, Enter, Ctrl+X để lưu và thoát.

5. Rebuild trên bản thử nghiệm:

   ```bash
   ./launcher rebuild app
   ```

   Lệnh có thể làm ngừng truy cập tạm thời và tải bản Discourse theo cấu hình Docker hiện tại. Theo dõi log và lưu thông báo lỗi nếu build thất bại. Không tự ý chạy lại nhiều lần. Nếu muốn giữ chính xác một commit, cần quản lý cấu hình version và repository tương ứng.

   Tài liệu chính thức: https://meta.discourse.org/t/install-plugins-on-a-self-hosted-site/19157

## 3. Kích hoạt và phân quyền trong Discourse

- Quản trị > Nhóm > tạo nhóm tên chính xác `chu-ho-cau` (tên hiển thị có thể là Chủ hồ câu).
- Chỉ quản trị viên được thêm thành viên sau khi xác minh chủ hồ. Không bật đăng ký tự do vào nhóm đó.
- Quản trị > Cài đặt trang web > tìm `sorae_giai_dau_bat`, bật. Mặc định plugin tắt để có thể kiểm tra trước khi công bố.
- Tìm `sorae_giai_dau_nhom_chu_ho`: giữ `chu-ho-cau` hoặc thay bằng tên nhóm thực tế.
- Mở `https://sorae.vn/giai-dau` (trên staging dùng domain staging). Menu Giải đấu dự kiến tự xuất hiện trên thanh bên của Discourse. Nếu không, dùng tính năng tùy biến liên kết thanh bên của Discourse và đặt URL `/giai-dau`.
- Admin được tạo và quản lý mọi giải. Chủ hồ được tạo giải và quản lý giải mình tạo. Thành viên thường chỉ đăng ký, xem giải, xem lịch bốc thăm và kết quả đã công bố; không được gọi API quản lý.

## 4. Quy trình vận hành

1. Chủ hồ chọn **Tạo giải đấu**, điền tên, hồ câu, địa chỉ, hình thức câu, thời gian (giờ Việt Nam UTC+7), số lượng, lệ phí, điều lệ, giải thưởng.
2. Giải công bố ngay ở trạng thái "Mở đăng ký"; kết thúc nhận đăng ký tại thời điểm bắt đầu dự kiến hoặc khi chủ hồ chốt danh sách. Những đăng ký chờ duyệt không chiếm chỗ chính thức.
3. Cần thủ sử dụng tài khoản Discourse để đăng ký. Chủ hồ đối chiếu thông tin/lệ phí thủ công rồi duyệt hoặc từ chối. Số người được duyệt không thể vượt quá giới hạn.
4. **Chốt danh sách**: không thể mở lại; người đang chờ duyệt bị từ chối. Không chỉnh sửa thông tin giải sau khi có người đăng ký.
5. **Bốc thăm vị trí**: gán ngẫu nhiên số ghế từ 1 đến số người được duyệt; mỗi giải chỉ bốc thăm một lần. Không hỗ trợ sơ đồ hồ, khu A/B, vị trí bỏ trống hoặc bốc thăm nhiều vòng.
6. **Bắt đầu thi đấu**: nhập tổng trọng lượng theo gram, số cá cho từng người và nhấn Lưu ở mỗi dòng. Cần thủ không bắt được cá nhập 0 và 0.
7. **Công bố kết quả**: chỉ được công bố khi tất cả người được duyệt có kết quả. Xếp trọng lượng giảm dần, rồi số cá giảm dần; đồng hạng nếu cả hai bằng nhau. Các hạng kiểu 1, 1, 3. Sau công bố khóa kết quả.
8. **Hủy giải**: chỉ trước khi bắt đầu thi đấu. Việc hoàn lệ phí xử lý thủ công ngoài plugin.

## 5. Phạm vi và giới hạn beta

- Hỗ trợ giải cá nhân, 1–500 người; không hỗ trợ giải đội, nhiều hiệp, cách tính điểm theo khu, loại cá, phân hạng mùa giải hay hệ số.
- Không có thanh toán QR/API, hóa đơn, xác nhận chuyển khoản tự động, hoàn tiền, email, thông báo Discourse tự động, liên kết topic diễn đàn, ảnh bìa tải lên, bản đồ hồ, hồ sơ hồ câu riêng hoặc bảng xếp hạng toàn hệ thống.
- Lệ phí chỉ là số tiền hiển thị. Dữ liệu hồ câu và hình thức câu nhập bằng chữ.
- Khi bốc thăm, tên tài khoản và vị trí công khai; khi công bố kết quả, tên tài khoản và thành tích công khai. Không thu thập số điện thoại/email/chi tiết chuyển khoản trong plugin.
- Mỗi giải được lưu dưới bảng PostgreSQL riêng; khi tắt plugin, dữ liệu giữ nguyên. Không xóa bảng để gỡ plugin nếu cần bảo toàn dữ liệu.
- Xóa tài khoản Discourse: plugin không giữ bản sao email hay tên; các bản ghi còn lại hiển thị “Tài khoản đã xóa”. Cần bổ sung quy trình xóa/ẩn dữ liệu thành tích theo chính sách Sorae nếu cần.
- Giao diện giả định website dùng domain gốc (không phải Discourse cài dưới subfolder).
- Đây là bản mã nguồn beta, không phải bản đã kiểm thử đầy đủ trên production. Cần xác nhận build Ember, migration và RSpec với đúng commit Discourse.

## 6. Kiểm thử trước khi đưa lên trang thật

Trong môi trường phát triển/test Discourse có Ruby, bundle, PostgreSQL và plugin cài trong `plugins/sorae-giai-dau`, chạy từ thư mục gốc Discourse:

```bash
LOAD_PLUGINS=1 bundle exec rspec plugins/sorae-giai-dau/spec/requests/giai_dau_spec.rb
```

Kiểm thử thủ công trên staging:

- [ ] Plugin xuất hiện trong trang quản trị; bật/tắt được.
- [ ] `/giai-dau` mở được bằng máy tính/điện thoại, light/dark.
- [ ] Khách xem được giải nếu site không yêu cầu đăng nhập.
- [ ] Tài khoản thường không thấy nút tạo giải; API tạo bị 403.
- [ ] Chủ hồ A không sửa được giải của chủ hồ B.
- [ ] Đăng ký trùng không phát sinh bản ghi trùng.
- [ ] Duyệt quá số người tối đa bị từ chối.
- [ ] Bốc thăm không trùng chỗ; không bốc thăm hai lần.
- [ ] Điểm chưa công bố không hiển thị cho người khác.
- [ ] Không công bố khi còn thiếu điểm; xếp hạng đúng với trường hợp đồng điểm.
- [ ] Tắt plugin không thay đổi dữ liệu diễn đàn hoặc gây lỗi trang khác.

## 7. Tắt hoặc gỡ bỏ nếu phát sinh lỗi

Nếu admin còn vào được, tắt `sorae_giai_dau_bat` và tải lại trang. Để gỡ code khỏi container, lưu bản sao cấu hình hiện tại rồi xóa đúng dòng clone plugin khỏi `containers/app.yml`, sau đó chạy `./launcher rebuild app`. Không xóa plugin khác. Nếu cần rollback toàn bộ, dùng bản sao cấu hình và backup đã tạo; lưu ý phục hồi backup sẽ mất thay đổi sau thời điểm sao lưu. Việc thêm/gỡ plugin theo cách này không tự xóa bảng dữ liệu plugin.

## 8. Cấu trúc mã nguồn

- `plugin.rb`, `lib/`: đăng ký plugin, Rails Engine.
- `config/`: routes, site settings, từ ngữ.
- `app/models/`: mô hình/validation.
- `app/controllers/`: API, phân quyền, quy trình giải.
- `db/migrate/`: tạo hai bảng dữ liệu và unique index.
- `assets/`: trang Ember, menu, giao diện responsive.
- `spec/requests/`: bộ kiểm thử đề xuất (chưa chạy ở môi trường tạo bản này).

## 9. Kiểm tra tại thời điểm đóng gói

Đã kiểm tra cấu trúc YAML, cú pháp phần JavaScript sau khi tách template/decorator Ember, đối chiếu các khối template và ánh xạ route/controller. Các kiểm tra đó không thay thế việc biên dịch Ember, chạy migration Rails, hoặc chạy RSpec trên Discourse.

## 10. Nếu đã cài bản Beta 0.1.0

Bản 0.1.1 đổi tên plugin và đường dẫn thành tiếng Việt. Không cài đồng thời cả hai bản. Sao lưu trước khi nâng cấp; tắt plugin cũ, thay dòng git clone cũ bằng repository mới trong app.yml, rebuild trên staging, rồi bật cấu hình mới `sorae_giai_dau_bat` và chọn nhóm trong `sorae_giai_dau_nhom_chu_ho`. Bảng dữ liệu và migration được giữ nguyên để tránh đổi tên dữ liệu hiện có. Các liên kết cũ cần cập nhật sang `/giai-dau`. Quy trình chuyển từ plugin cũ chưa được chạy thử trên Discourse thực tế.
