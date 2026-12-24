# sorae-giai-dau v0.1.29 Beta

**Hướng dẫn hiện hành:** [NANG_CAP_0.1.29.md](NANG_CAP_0.1.29.md). Các phần dưới thuộc phiên bản cũ.

---

# sorae-giai-dau v0.1.28 Beta — điều hành tập trung và tài chính

**Hướng dẫn hiện hành:** [NANG_CAP_0.1.28.md](NANG_CAP_0.1.28.md). Các phần bên dưới thuộc các bản trước, chỉ dùng tham khảo lịch sử.

---

# sorae-giai-dau v0.1.27 Beta — tích hợp hai plugin

**Hướng dẫn hiện hành:** [NANG_CAP_0.1.27.md](NANG_CAP_0.1.27.md). Nội dung phần dưới là tài liệu của bản trước, chỉ dùng tham khảo lịch sử; quyền quản trị, thao tác trả ô/thu tiền và liên kết giải đã đổi.

---

# SORAE TRỰC TIẾP 0.1.26 Beta

**Bản cập nhật 0.1.26:** đọc [NANG_CAP_0.1.26.md](NANG_CAP_0.1.26.md). Bao gồm hotfix 0.1.25.1.

**Sửa lỗi hiển thị từ v0.1.25:** đọc [HOTFIX_0.1.25.1.md](HOTFIX_0.1.25.1.md).

**Nâng cấp từ v0.1.24:** đọc [NANG_CAP_0.1.25.md](NANG_CAP_0.1.25.md). Các mục lịch sử bên dưới không phải ghi chú phát hành của v0.1.25.

**Tên hiển thị:** SORAE TRỰC TIẾP. **Tên mã nguồn:** `sorae-giai-dau`.

Plugin Discourse dành cho Sorae.vn: tạo giải câu cá, đăng ký, duyệt danh sách, bốc thăm, nhập kết quả, công bố bảng xếp hạng. Giao diện tiếng Việt và sử dụng tài khoản Discourse.

**Bản thử nghiệm cho Discourse v2026.12.0-latest+879. Bản 0.1.1 đã xuất hiện trên trang quản trị và giao diện quản lý của Sorae; ảnh chụp từ Sorae.vn cho thấy giao diện LIVE của 0.1.2 đang hoạt động. Bản 0.1.9 chưa được chạy thử trong môi trường Discourse thật.** Mã nguồn không sửa core. Chưa build/chạy được trên đúng phiên bản Discourse thực tế do môi trường tạo plugin không có Ruby, Rails, PostgreSQL và mã nguồn Discourse. Vì vậy cần cài trên diễn đàn thử nghiệm trước; không bảo đảm tương thích tuyệt đối trước khi thử build và kiểm thử.

**Trước khi nâng cấp từ 0.1.8:** đọc [NANG_CAP_0.1.9.md](NANG_CAP_0.1.9.md) và [KIEM_THU_0.1.9.md](KIEM_THU_0.1.9.md). Các mục bên dưới là tài liệu lịch sử của các phiên bản trước.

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

## 5. Phạm vi và giới hạn chế độ đăng ký tài khoản (bản 0.1.1)

Chế độ LIVE mới có các chức năng riêng nêu ở mục 11.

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

## 11. Lịch sử bản 0.1.2 – LIVE theo số ô, TV và giá ca câu

Các mô tả trong phần 11 phản ánh bản 0.1.2; xem phần 12 để biết chức năng thay đổi trong 0.1.3.

**Không tạo plugin/repository mới.** Bản này sử dụng cùng tên sorae-giai-dau, cùng URL /giai-dau, cùng cài đặt và bảng dữ liệu. Sao lưu trước khi nâng cấp; trên repository GitHub đang cài, tải đè toàn bộ nội dung thư mục sorae-giai-dau của ZIP mới lên đúng gốc (không xóa các migration cũ). Commit vào branch mặc định đang cung cấp cho VPS. Sau đó thử rebuild trên staging; không sửa lại dòng clone trong app.yml nếu URL repo không đổi.

Migration 20261221000002_add_sorae_live_tournaments.rb thêm cột vào bảng cũ và tạo bảng sorae_tournament_weighings, không xóa giải hoặc đăng ký cũ. Giải cũ mặc định ở chế độ đăng ký. Giải chưa có đăng ký ở trạng thái mở có thể chỉnh sang LIVE; giải đã có đăng ký vẫn giữ chế độ cũ. Không rollback migration bằng cách xóa cột/bảng. Nếu cần quay về code cũ tạm thời, dùng bản backup repository/config; dữ liệu mới cần giữ nguyên.

### Sử dụng chế độ LIVE

1. Tạo giải, chọn LIVE – Chủ hồ điều hành theo số ô. Nhập tổng số ô (ví dụ 50), thời gian tính giải, giá ca câu dạng văn bản nhiều dòng, điều kiện loại cá/trọng lượng tối thiểu, các phần thưởng cá to/cá nhỏ. Có tùy chọn mỗi ô chỉ nhận một giải (ưu tiên cá to) và yêu cầu ảnh.
2. Từ trang chi tiết, khu **Điều hành của chủ hồ**, nhập số ô đã đặt (ví dụ 30); hiển thị còn 20. Đây là tổng số chủ hồ tự cập nhật, không xác định chính xác ô nào đã đặt. Người tham gia không cần tài khoản và không đăng ký trên Sorae.
3. Nhấn Bắt đầu LIVE. Không cần chốt danh sách hay bốc thăm. Một lượt cân tương ứng một con cá. Nhập số ô, kg (tối đa 3 chữ số thập phân), loại cá, giờ cân (mặc định hiện tại) và tùy chọn ảnh xác nhận JPEG/PNG/WebP ≤3 MB. Giờ cân phải trong thời gian tính giải, không ở tương lai. Ảnh thật do chủ hồ chụp/kiểm tra, không phải xác minh tự động.
4. Khi lưu, hệ thống ghi nhật ký, cập nhật thống kê và bảng xếp hạng. Một ô có thể có nhiều lượt cân; xếp hạng mỗi ô lấy con tốt nhất (lớn nhất, hoặc nhỏ nhất nếu chỉ thi cá nhỏ). Giải cá to lấy lượt cân nặng nhất đủ điều kiện; cá nhỏ lấy lượt nhẹ nhất đủ điều kiện. Bằng cân ưu tiên lượt cân sớm hơn, rồi ID ghi nhận. Nếu mỗi ô chỉ nhận một giải, bỏ ô thắng cá to khỏi lựa chọn cá nhỏ. Đây là giới hạn theo ô, không phải xác minh danh tính cần thủ.
5. Điều kiện tối thiểu và loại cá được cố định khi bắt đầu. Các lượt không đạt điều kiện vẫn được lưu trong nhật ký và thống kê cá đã cân, không tính giải. Cần nhập loại cá khớp tên đã cấu hình (không phân biệt hoa thường).
6. Nếu nhập sai, chủ hồ bấm Hủy lượt cân và nhập lý do; nhật ký quản lý vẫn giữ lượt đã hủy, không tính vào thống kê. Không chỉnh sửa cân sau kết thúc. Nếu hết thời gian dự kiến, chủ hồ chốt kết quả bằng nút Kết thúc & công bố; trong lúc chưa chốt vẫn có thể ghi lại lượt cân hợp lệ đã diễn ra trong thời gian tính giải.
7. Cần thủ vào trang giải xem tổng quan; nếu diễn đàn cho phép khách xem thì không cần đăng nhập để xem. Chọn Trình chiếu TV để mở màn hình riêng, dùng Toàn màn hình hoặc chế độ fullscreen của trình duyệt. Tự cập nhật khoảng 10 giây (polling), giờ đếm ngược hiển thị ở VN. TV hiển thị tối đa 10 hạng, 6 lượt cân gần nhất và sơ đồ toàn bộ ô; với nhiều ô cần cuộn. Sơ đồ là danh sách đánh số, không phải vị trí vật lý của hồ. Chủ hồ có thể chọn ô xem nhật ký 50 lượt gần nhất. Chuông báo cá phải bật bằng thao tác người xem, phụ thuộc trình duyệt.
8. Ảnh được tải qua trình xử lý UploadCreator của Discourse, kèm UploadReference giữ liên kết; ảnh công khai trên LIVE. Chưa hỗ trợ chế độ upload bảo mật/private, ảnh trên 3MB, HEIC, video, nhiều ảnh một lượt, nhận diện/kiểm chứng ảnh tự động. Hãy xin phép người có mặt trong ảnh trước khi công bố. Plugin không thu tên, số điện thoại hay thông tin liên lạc của người ngồi ô LIVE.

### Kiểm tra thêm cho 0.1.2 trên staging

- [ ] Cập nhật đúng repository; migration chạy, các giải và đăng ký cũ còn nguyên.
- [ ] Tạo giải LIVE 50 ô, cập nhật 30 đã đặt, hiển thị còn 20.
- [ ] Người xem không có quyền cập nhật số ô/cân cá/kết thúc.
- [ ] Nhập giá ca câu nhiều dòng và hiển thị ở trang danh sách/chi tiết.
- [ ] Bắt đầu LIVE không cần có tài khoản cần thủ, cân nhiều con ở cùng ô, xét điều kiện loại/trọng lượng đúng.
- [ ] Ảnh JPEG/PNG/WebP nhỏ hiển thị, ảnh sai định dạng/quá kích thước bị từ chối; ảnh bắt buộc nếu bật tùy chọn. Kiểm tra ảnh vẫn còn sau background cleanup.
- [ ] Giải cá to/cá nhỏ đúng khi bật mỗi ô một giải và khi đồng trọng lượng.
- [ ] Sửa sai bằng hủy có lý do, tính lại kết quả.
- [ ] Mở TV riêng và quan sát thay đổi từ một trình duyệt khác sau khoảng 10 giây, kiểm tra chuông khi bật âm thanh.
- [ ] Test giao diện mobile, TV 16:9 và trình duyệt TV thực tế.
- [ ] Sau kết thúc không thể cân mới hoặc hủy cân.

Tại thời điểm phát hành 0.1.2, chưa có môi trường Discourse thực để chạy migration, biên dịch Ember hoặc thử UploadCreator. RSpec kèm theo chưa chạy. Đây vẫn là mã nguồn Beta cần kiểm tra thực tế trên staging.


## 12. Lịch sử bản 0.1.3 – Quản lý ô đang câu, Top 3 và báo cá bằng ảnh

### Nâng cấp
- Giữ nguyên repository GitHub, tên plugin và đường dẫn /giai-dau. Không thay đổi app.yml nếu URL repository không đổi.
- Sao lưu dữ liệu, uploads và mã nguồn hiện tại. Đưa toàn bộ nội dung trong thư mục sorae-giai-dau của ZIP lên gốc repository GitHub hiện tại, commit trên nhánh mà VPS đang sử dụng.
- Giữ cả ba migration. Migration 20261221000003_add_sorae_seat_occupancy.rb tạo hai bảng quản lý ô và thêm cột ghi chú cân cá. Không xóa giải, đăng ký hay kết quả cũ.
- Thử trên staging trước. Trong /var/discourse chạy ./launcher rebuild app. Sau đó kiểm tra trang quản trị, plugin phiên bản 0.1.3 và trang /giai-dau.

### Vận hành
1. Tạo hoặc mở giải LIVE, đặt tổng số ô và tổng số suất đã đặt như trước. Tổng suất đã đặt và số ô thực sự có người ngồi được hiển thị độc lập.
2. Bấm ô trống/chưa nhận để nhận ô, có thể nhập tên gọi hiển thị công khai hoặc để trống. Không cần tài khoản của cần thủ. Các giải từ bản cũ vẫn giữ số đặt và thành tích cũ nhưng trạng thái nhận ô ban đầu chưa xác định, cần chủ hồ nhận các ô thực sự có người.
3. Bấm ô đã nhận để đổi sang một ô đang trống, trả ô, hoặc báo cá. Đổi và trả ô KHÔNG chuyển hay xóa kết quả đã cân. Check-in tự nâng tổng suất đặt nếu số người ngồi vượt số đã đặt. Trả ô không tự giảm tổng suất đặt (có thể vẫn đặt ca sau); chỉnh tổng suất thủ công khi cần. Không cho phép tổng đã đặt thấp hơn số đang ngồi.
4. Khi giải đang diễn ra, bấm nút nổi Báo cá / Cân cá. Ưu tiên chọn ô đang có người ngồi; vẫn được cân ở ô chưa check-in để không bỏ sót lịch sử. Nhập kg, loại cá, giờ cân tùy chọn, ghi chú, rồi chọn chụp ảnh hoặc ảnh thư viện điện thoại. Nếu giải giới hạn loại cá, loại chưa ghi sẽ không tính giải.
5. Ảnh gốc tối đa 20 MB; trình duyệt giải mã rồi nén JPEG, cạnh lớn nhất 1600 px, dung lượng không quá 900 KiB (không giữ metadata EXIF). Một số trình duyệt không đọc được HEIC; có thể chọn ảnh JPEG thay thế. Ảnh được gửi tới backend Discourse, dùng UploadCreator và cấu hình kho ảnh có sẵn của Discourse, bao gồm Cloudflare R2 nếu được cấu hình cho ảnh công khai. Không dùng API key riêng, không tải trực tiếp từ trình duyệt tới R2. Dấu ảnh ở ô mở ảnh gần nhất còn hiệu lực của ô; không nhất thiết là ảnh của kỷ lục lớn nhất/nhỏ nhất. Nhật ký chứa ảnh của từng lượt. Chỉ công bố ảnh và tên gọi khi có sự đồng ý phù hợp.
6. Viền xanh và chấm xanh thể hiện có người ngồi; nền xanh ngọc thể hiện đã có lượt cân không bị hủy. Top 1–3 lấy cá đủ điều kiện lớn nhất theo mỗi ô, Min là giải cá nhỏ nhất theo điều lệ đã đặt. Một ô có thể có hai huy hiệu nếu điều lệ cho phép hoặc thuộc Top 2–3 và thắng Min. Không tạo thêm phần thưởng Top 2/3 tự động.
7. Lưu xong nhà hồ thấy cập nhật ngay khi đồng bộ thành công. Người xem và TV tự làm mới khoảng mỗi 10 giây. Người xem không cần đăng nhập nếu diễn đàn công khai. Chỉ chủ giải có quyền tạo giải và admin được sửa (chưa có phân quyền trọng tài riêng).
8. Giữ nhật ký nhận/đổi/trả ô trong cơ sở dữ liệu; 20 thao tác gần nhất hiện cho người quản lý. Khi giải kết thúc/hủy, ngừng thay đổi trạng thái ô và lưu kết quả.

### Kiểm tra trước khi triển khai
- Các giải, lượt cân và ảnh cũ vẫn truy cập được; nhập số ô, nhận ô và trả ô thử.
- Đổi sang ô đã có người phải bị từ chối; chuyển sang ô trống chỉ chuyển tên/hiện diện, không chuyển kết quả.
- Tạo lượt cân đủ/không đủ điều kiện, Top 1–3, Min và trường hợp có hai huy hiệu trên cùng ô; hủy cân cập nhật lại thành tích.
- Chụp ảnh điện thoại, thử JPEG/PNG/WebP, kiểm tra xem ảnh công khai trên TV và xác minh một lượt upload thực tế ở bucket R2. Nếu cho phép người dùng không đăng nhập xem, thử tab ẩn danh.
- Thử tài khoản không phải chủ giải gửi thao tác, phải bị từ chối; thử TV, chế độ tối/sáng, màn hình điện thoại và chuông báo.
- Mã được đóng gói ở trạng thái beta; chưa chạy Rails/RSpec, biên dịch Ember, migration PostgreSQL hoặc thử trực tiếp với R2/TV và điện thoại thực tế. Cần kiểm thử staging trước khi cập nhật trang đang hoạt động.


## 13. Lịch sử bản 0.1.4 – Hồ câu, URL theo hồ, ca câu và album trao giải

**Lưu ý:** Phần hồ sơ hồ câu và URL theo hồ của bản này đã được thay thế ở mục 15 (bản 0.1.6).

### Cài đặt nâng cấp
- Dùng đúng repository sorae-giai-dau hiện tại, tải đè toàn bộ nội dung folder plugin; giữ nguyên ba migration đã chạy và bổ sung hai migration 00004/00005. Không cài plugin thứ hai.
- Sao lưu cơ sở dữ liệu, cấu hình và uploads (bao gồm R2). Thử trên staging có dữ liệu tương tự trước khi chạy ./launcher rebuild app trên máy chủ chính.
- Migration 00004 bổ sung giờ ca, mốc cảnh báo và ảnh; 00005 tạo bảng hồ câu, tự nhóm các giải cũ theo chủ tài khoản + tên hồ, tạo slug riêng (trùng tên khác chủ được thêm hậu tố), giữ nguyên ID giải và đường dẫn cũ /giai-dau?id=123. Không xóa bảng hay dữ liệu giải cũ; hai migration mới không hỗ trợ rollback tự động. Giải cũ không xác định được chủ sẽ giữ liên kết cũ.
- Sau nâng cấp, kiểm tra cả /giai-dau, /giai-dau/ho-cau-chi-kien và /giai-dau/ho-cau-chi-kien/123 (123 là ví dụ ID). URL thật được tạo tự động. Tên đường dẫn ổn định khi đổi tên hiển thị, không có chức năng tự sửa slug.
- Tên hồ và địa chỉ trên giải có hồ sơ liên kết lấy từ hồ sơ hiện tại; tên, địa chỉ lịch sử trước nâng cấp vẫn tồn tại trong bản ghi giải. Không chuyển giải giữa hai hồ bằng bản này.

### Quản lý hồ câu
- Tài khoản vẫn theo phân quyền cũ: quản trị viên hoặc thành viên nhóm được chỉ định trong sorae_giai_dau_nhom_chu_ho được tạo hồ. Chủ hồ cần tạo hồ trước khi tạo giải; chỉ chọn hồ mình quản lý (admin có quyền quản lý tất cả).
- Tại /giai-dau, nhấn Đăng ký hồ câu, nhập tên, địa chỉ, mô tả tối đa 1.000 ký tự. Trang danh bạ hiển thị logo, tên, địa chỉ, mô tả, số giải. Nhấn tên để vào trang hồ; ưu tiên giải đang thi đấu, đang nhận đặt, rồi giải đã kết thúc. Có phân trang 30 giải/hồ.
- Trong trang hồ, sửa tên, địa chỉ, giới thiệu hoặc tải logo, tạo giải. Logo hồ dùng chung cho toàn bộ giải của hồ. Tên/địa chỉ hồ được hiển thị theo hồ sơ, không thay từng giải. Logo riêng của giải có thể thêm sau khi công bố giải.
- Chia sẻ giải dùng URL theo hồ: mở menu chia sẻ thiết bị nếu hỗ trợ, nếu không sẽ sao chép link hoặc hiển thị hộp sao chép. Link query cũ vẫn sử dụng được.

### Giờ ca và cảnh báo
- Nhấn ô trống, đặt tên tùy chọn, giờ vào và hết ca theo giờ Việt Nam (có ngày tháng); chọn nhanh 5/6/10/12 giờ hoặc tự điền. Ca tối đa 72 giờ. Các ô đã nhận từ 0.1.3 chưa có giờ ca, hãy dùng Sửa giờ ca.
- Chủ hồ thấy số phút còn lại, cảnh báo trước 30 phút mặc định (chỉnh 1–180 phút trong Chỉnh sửa giải), nhắc gấp trước 10 phút hoặc trong ngưỡng đặt nếu ngắn hơn, trạng thái đã hết ca. Bấm hàng cảnh báo để mở ô. Chuông hết ca riêng chuông báo cá, cần bấm bật; chỉ hoạt động khi trang quản lý mở, trình duyệt không tạm dừng và có kết nối. Không gửi SMS/Zalo/notification nền.
- Nối ca: cùng ô, giữ giờ bắt đầu, chỉ cập nhật giờ kết thúc sau giờ cũ và thời điểm hiện tại; có nút +5/6/10/12 giờ tính từ giờ kết thúc cũ. Không tự trả ô khi hết giờ. Sửa giờ ca để đính chính; nhận ca mới có thể đổi sang ô trống khi ca cũ đã hết giờ, giờ bắt đầu mới không sớm hơn kết thúc cũ. Từ chối thao tác đổi ô tự do. Không có định danh riêng bắt buộc nên nhà hồ chịu trách nhiệm không dùng trả/nhận ô để lách luật.
- Thành tích vẫn tính theo ô lúc cân và thời gian tính giải, không chuyển theo người ngồi hoặc thay đổi khi nối ca. Nhà hồ phải xác nhận cá được cân ngay, không nhốt rọng; plugin không tự xác minh hành vi thực tế. Nhật ký giờ ca chỉ dành cho chủ hồ/admin, người xem không thấy thời gian cá nhân.

### Logo, ảnh và đính chính
- Chọn Quản lý logo và ảnh trao giải trong chi tiết giải. Mỗi giải có một logo riêng, một logo hồ dùng chung và tối đa 12 ảnh trao giải có chú thích. Ảnh công khai; chỉ đăng ảnh khi được đồng ý. Chọn từ máy/chụp điện thoại; logo PNG giữ trong suốt, tối đa 1.024 px và 900 KiB, ảnh trao giải JPEG tối đa 1.600 px và 900 KiB. Lưu qua UploadCreator vào kho Discourse đã cấu hình (R2 của Sorae), không cần thêm khóa.
- Chỉnh sửa thông tin hiển thị sau khi giải kết thúc: tên giải, hình thức, lệ phí/giá ca, văn bản điều lệ, mô tả giải thưởng; ảnh và logo vẫn sửa được. Thể thức xếp hạng, thời gian tính giải, tổng số ô, lượt cân và điểm đã chốt không được sửa hồi tố. Chỉnh điều lệ dạng chữ không tính lại điểm; không dùng để thay đổi điều kiện thực tế của giải đã công bố.
- Bản beta: kiểm tra JavaScript đã bỏ decorator/template, cân đối block template, YAML, ánh xạ route/controller, ba migration trước giữ nguyên. RSpec đã thêm hồ sơ, quyền quản lý, nối ca, cấm đổi ô giữa ca, sửa thông tin sau kết thúc; chưa chạy được RSpec/Rails, build Ember, migration PostgreSQL, upload R2 thực tế hoặc thử nghiệm trên điện thoại/TV. Trước cập nhật production, xem kỹ các tình huống đó tại staging.


## 14. Lịch sử bản 0.1.5 – Nhiều hạng mục trao giải trong một giải LIVE

### Nâng cấp
- Vẫn dùng repository sorae-giai-dau cũ; sao lưu và chạy thử staging trước, thay toàn bộ nội dung thư mục mã nguồn và rebuild. Giữ nguyên năm migration trước; migration 20261221000006 thêm hai cột JSONB cho hạng mục và kết quả thủ công. Không xóa dữ liệu, không đổi URL hoặc tên plugin.
- Giải LIVE cũ không có cấu hình mới vẫn sử dụng Cá to/Cá nhỏ theo chế độ đã lưu. Không cần nhập lại kết quả; không tự bật giải nhiều cá ở các giải cũ. Giải chưa bắt đầu có thể thay cấu hình; giải đã khóa chỉ chỉnh nội dung phần thưởng.
- Chức năng đa hạng mục này dành cho LIVE theo lượt cân từng con. Giải đăng ký tài khoản/tổng trọng lượng vẫn dùng thể thức cũ.

### Tạo hạng mục
- Trong Tạo giải / Chỉnh sửa giải LIVE, mục Hạng mục trao giải cho phép thêm tối đa 20 hạng mục, tối thiểu một. Cá to nhất, Cá nhỏ nhất, Nhiều cá nhất mỗi loại chọn một lần; các giải Khuyến khích / tùy chỉnh có thể thêm nhiều lần với tên và tiêu chí khác nhau. Mỗi hạng mục có phần thưởng dạng chữ, tối đa 250 ký tự; tên thủ công tối đa 100, tiêu chí 500 ký tự.
- Giải Cá to nhất: con đủ điều kiện nặng nhất; Cá nhỏ nhất: con đủ điều kiện nhẹ nhất. Nếu bằng trọng lượng, giờ cân trước thắng (sau đó ID lượt cân).
- Giải Nhiều cá nhất: tổng số lượt cân đủ điều kiện và chưa bị hủy (mỗi lượt một con) trong giải theo ô, không chuyển thành tích theo người hay theo ca. Bảng xếp hạng số cá hiển thị theo số lượng giảm dần. Nếu bằng số cá, ưu tiên ô đạt số lượng cuối cùng sớm hơn (giờ cân của con cuối), nếu vẫn bằng thì ô số nhỏ hơn. Điều kiện loại cá và cân tối thiểu chung của giải áp dụng cho tất cả ba hạng mục tự động. Không phải tổng trọng lượng.
- Nếu bật mỗi ô chỉ nhận một giải, hệ thống ưu tiên cá to → cá nhỏ → nhiều cá; hạng mục sau chọn ô đủ điều kiện tiếp theo, có thể không tìm được ô. Bảng xếp hạng vẫn phản ánh thành tích thực tế, không thay đổi thứ hạng để phân giải. Nếu tắt, một ô có thể thắng nhiều hạng mục. Giải thủ công cũng chịu giới hạn mỗi ô một giải khi bật.
- Sau khi kết thúc và chốt bảng xếp hạng, chủ hồ chọn ô nhận từng giải khuyến khích/tùy chỉnh (có thể nhập tên cần thủ và lý do/thành tích công khai). Mỗi hạng mục thủ công chọn một ô; thêm nhiều hạng mục nếu muốn nhiều giải khuyến khích. Có thể sửa/gỡ kết quả thủ công sau khi kết thúc, thời điểm xác nhận mới nhất hiển thị công khai; không sửa lượt cân hoặc giải tự động. Chưa có nhật ký đầy đủ các lần thay đổi kết quả thủ công.
- Sơ đồ ô và TV cập nhật huy hiệu riêng theo hạng mục, bảng nhiều cá và thẻ nhận giải. Khi đã khóa thể thức, có thể sửa chữ phần thưởng từng hạng mục; không thêm/bỏ hạng mục hay đổi tiêu chí tính giải. So sánh hiệu lực thực tế ở staging trước khi công bố.
- Kiểm thử: thêm các request spec cho nhiều hạng mục, cá không đủ điều kiện hoặc bị hủy, ưu tiên mỗi ô một giải, quyền công bố thủ công và khóa thể thức. Chưa chạy Rails/RSpec hoặc build Ember trên Discourse thật; kiểm tra cú pháp JavaScript tĩnh, cấu trúc template, YAML và ZIP không thay thế test ứng dụng.

## 15. Bản 0.1.6 – Sửa bố cục nhận ô và đường dẫn giải đấu

- **Thay đổi so với bản 0.1.5:** Bỏ chức năng đăng ký/tạo hồ sơ hồ câu từ giao diện và API. Danh sách /giai-dau trở lại danh sách giải chung, mới nhất trước; không chia theo hồ. Tạo giải trực tiếp bằng tên hồ, địa chỉ và tên giải. Quyền tạo/quản lý theo nhóm chủ hồ và chủ sở hữu giải như trước.
- Đường dẫn tự tạo từ tên hồ + tên giải + ngày bắt đầu theo giờ Việt Nam, bỏ dấu, dùng dấu gạch nối. Ví dụ /giai-dau/ho-cau-chi-kien-giai-cau-ca-khai-truong-21-12-2026. Nếu tên đã kết thúc bằng ngày này thì không thêm ngày lần nữa. Trùng đường dẫn thêm -2, -3... Đường dẫn đã tạo giữ nguyên khi chỉnh sửa tên/ngày để liên kết cũ không hỏng. Tên dài được rút gọn trong đường dẫn (không rút gọn tên hiển thị).
- Migration 20261221000007 bổ sung slug duy nhất vào bảng giải, lấy tên/địa chỉ hồ đang hiển thị theo hồ sơ cũ rồi lưu lại trong từng giải. Không xóa bảng hồ, giải, lượt cân, ca, ảnh, kết quả hay liên kết hồ cũ. Link cũ dạng ?id=123 và /giai-dau/ho-cau-.../123 vẫn xem được giải. Link trang hồ cũ trở về danh sách chung. Nút chia sẻ và TV dùng link mới.
- Logo hồ và logo giải thuộc từng giải. Logo chung đang hiển thị của hồ từ bản 0.1.5 được giữ cho giải cũ cho đến khi chủ giải thay/gỡ tại giải đó; không tác động đến giải khác.
- Nhận ô: tên cần thủ một hàng; hai trường giờ vào/hết ca có nhãn phía trên, nằm cạnh nhau ở màn hình rộng, xếp dọc ở màn hình hẹp. Nút thời lượng và nút lưu/báo cá có hàng riêng. Cùng bố cục cho sửa ca, nối ca và nhận ca mới. Giữ nguyên nghiệp vụ ca, thông báo, ảnh, giải thưởng, chế độ LIVE/TV, phân quyền và kết quả bản 0.1.5.
- Nâng cấp: sao lưu cơ sở dữ liệu và ảnh, giữ nguyên repository cũ, cập nhật toàn bộ mã nguồn (không đưa ZIP vào repository), chạy rebuild ở staging trước. Không sửa app.yml nếu đã cài plugin. Migration mới không đảo ngược tự động; quay lại bản cũ nên phục hồi bản sao lưu phù hợp. Kiểm tra giải cũ, trang chi tiết bằng link cũ và mới, tạo hai giải trùng tên/ngày, chia sẻ link, nhận ô và nối ca trên điện thoại/máy tính, TV và ảnh.
- Mã nguồn beta: chưa chạy được migration, RSpec, Ember build hay toàn bộ Discourse thực tế trong môi trường này.

## 16. Bản 0.1.7 – Quyền quản trị xóa giải và chỉnh sửa khi đang thi đấu

- **Chỉ tài khoản quản trị viên (admin) của Discourse** nhìn thấy nút Xóa giải đấu trên danh sách và trang chi tiết. Chủ hồ, thành viên và điều hành viên không có quyền admin không thể xóa/khôi phục kể cả qua API. Xóa cần xác nhận, đưa giải vào Thùng rác và gỡ khỏi danh sách công khai, chặn các đường dẫn cũ, mới và API quản lý. Không xóa vật lý dữ liệu. Quản trị viên có thể chọn Thùng rác tại /giai-dau, xem giải đã xóa và Khôi phục. Khi khôi phục, trạng thái cũ, đường dẫn và dữ liệu giải được giữ nguyên. Slug vẫn được dành riêng để tránh chuyển link cũ sang giải khác. Nếu TV đang mở giải đã xóa, lần tải dữ liệu tiếp theo nhận 404 sẽ trở về danh sách (phụ thuộc mạng). Ảnh công khai đã chia sẻ trực tiếp qua URL CDN vẫn có thể truy cập; xóa giải không phải thu hồi ảnh.
- Tất cả trạng thái (kể cả đang chạy, kết thúc, hủy) cho phép người có quyền quản lý sửa thông tin hiển thị. Khi giải còn mở, chốt hoặc đang chạy, được sửa giờ bắt đầu/kết thúc và tổng số ô/số cần thủ. Giữ tất cả lượt cân trong khoảng thời gian mới và không giảm số ô dưới số suất hoặc vị trí đã dùng trong lịch sử; không thay đổi tự động giờ ca của từng cần thủ. Sau khi kết thúc/hủy chỉ sửa thông tin hiển thị. Không đổi chế độ, hạng mục/tiêu chí tính điểm sau khi khóa thể thức; bảng xếp hạng, lượt cân và dữ liệu đăng ký không được tính lại. Đường dẫn không thay đổi khi sửa.
- Sửa lỗi giao diện LIVE mở biểu mẫu chỉnh sửa từ trạng thái cũ: yêu cầu dữ liệu mới nhất từ máy chủ trước khi mở form.
- Migration 20261221000008 bổ sung deleted_at, deleted_by_id và index. Không thay các migration trước, không xóa dữ liệu giải đang có. Sao lưu cơ sở dữ liệu/ảnh và chạy thử trên staging với admin, chủ hồ, thành viên trước khi rebuild production.
- Kiểm thử thêm: quyền admin/xác nhận khi xóa, chặn link/JSON cũ và mới khi giải ở thùng rác, khôi phục đăng ký/lượt cân, chỉnh lịch và số ô khi chạy, từ chối loại bỏ lượt cân/ô đã dùng, giữ nguyên kết quả. Chưa chạy được RSpec, Rails migration, build Ember hay kiểm tra thực tế trên Discourse trong môi trường tạo mã nguồn.

## 17. Bản 0.1.8 – Chủ hồ tự quản lý, ảnh từng phần thưởng, trình soạn điều lệ

- Chủ hồ (tài khoản thuộc nhóm được cấp quyền tạo giải) được xóa/khôi phục giải của mình ở mọi trạng thái. Admin vẫn quản lý tất cả; chủ hồ không xem thùng rác hoặc thao tác giải của chủ hồ khác. Xóa mềm vào Thùng rác, không xóa vật lý dữ liệu; duy trì đường dẫn và ảnh đã lưu khi khôi phục.
- Cho phép sửa giờ bắt đầu/kết thúc và tổng số ô dù đã kết thúc hoặc hủy. Khoảng thời gian mới phải hợp lệ; lượt cân cũ vẫn lưu, lượt ngoài khoảng giờ mới không tính giải, nếu đưa lại vào khung giờ thì tính lại theo tiêu chí đã khóa. Không giảm số ô dưới dữ liệu lịch sử. Không tự sửa ca câu. URL giữ nguyên.
- Giải đã kết thúc có thể đính chính lượt cân (ô, trọng lượng, loại cá, giờ cân, ghi chú), hủy lượt cân, sửa điểm kiểu đăng ký tài khoản; yêu cầu lý do khi sửa điểm cũ, sửa/hủy cân. Mở lại giải có lý do để tiếp tục cân và công bố lần nữa. Giải thủ công cần xác nhận lại khi mở lại hoặc khi trùng ô thắng tự động theo điều lệ. Nhật ký quản lý lưu người sửa, giờ, trước/sau, lý do; hiển thị 50 thao tác gần nhất, nội dung dài được rút gọn hiển thị nhưng dữ liệu đầy đủ vẫn lưu. Không đổi thể thức/tiêu chí hoặc xóa dữ liệu lịch sử đã ghi tùy tiện.
- Trong thẻ từng hạng mục trao giải trực tiếp có nút Thêm ảnh phần thưởng (tùy chọn) sau khi công bố giải; thay/gỡ cũng được. Một ảnh mỗi hạng mục, chỉ chủ hồ/admin tải; dùng cơ chế nén và UploadCreator của Discourse (R2 nếu đã cấu hình), không chép ảnh vào DB. Ảnh hiển thị công khai trên giải và chế độ TV; tách riêng album ảnh trao giải. 
- Điều lệ có trình soạn định dạng riêng tích hợp trong giao diện plugin: từng đoạn có cỡ chữ, bảng màu, đậm/nghiêng/gạch chân, căn lề; chèn ảnh xen giữa đoạn văn, sắp xếp, xem trước. Tối đa 40 đoạn, 10.000 ký tự và 4 ảnh tùy chọn; ảnh nén trên máy và tải khi lưu giải, kể cả lần tạo đầu tiên. Đây không phải toàn bộ trình soạn bài đăng Discourse; lưu cấu trúc giới hạn thay vì HTML tùy ý để không chèn mã độc. Văn bản điều lệ cũ vẫn hiển thị và chỉnh sửa được. Ảnh dùng uploader Discourse/R2; không bắt buộc có ảnh.
- Việt hóa giao diện "SORAE TRỰC TIẾP", "Bắt đầu thi đấu", "Quản lý giải đấu", "Ô còn trống đặt chỗ", "Cá nhỏ nhất". Không đổi tên kỹ thuật plugin/route/cấu hình.
- Migration 20261221000009 bổ sung bảng lịch sử, cột rules_blocks và award_key cho media, không sửa các migration cũ. Sao lưu và kiểm thử staging trước khi rebuild. Chưa chạy được Rails/RSpec hoặc build Ember và kiểm tra R2 thật trong môi trường này.
