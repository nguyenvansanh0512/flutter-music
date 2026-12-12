# PROMPT 02B — Khảo sát Audius
Ngày: 10/12/2026 (Asia/Saigon).

**NO-GO cho Audius trong lượt này. PARTIALLY READY cho ứng dụng hiện tại:** Supabase/Jamendo được giữ nguyên; chưa đạt cổng tích hợp nguồn nhạc Việt. Chỉ thêm báo cáo, không sửa Flutter, schema, dependency, .env hoặc .jamendo.local.json.

## 1. API, xác thực và điều khoản
Đã đọc [trang chính](https://docs.audius.co/), [REST API](https://docs.audius.co/api/), [plans](https://api.audius.co/plans) và [SDK/auth](https://docs.audius.co/sdk/).
Search/detail công khai thực tế trả 200 không dùng API key/token; không mượn credential ứng dụng khác.
Tài liệu nêu gói Free 10 request/giây, 500.000 request/tháng. Nếu sau này cần key: Plans → Create API Key; public key có thể dùng ở client, Bearer Token chỉ ở server. Lượt này không cần đăng ký/mua gói.

Đã đọc [API Terms](https://audius.co/documents/ApiTerms.pdf) và [Open Music License](https://openaudiofoundation.org/open-music-license.pdf), cùng ngày cập nhật 02/07/2025. OML quy định quyền và attribution; API Terms yêu cầu tôn trọng hạn chế, quyền nội dung và dữ liệu. Cờ is_streamable không tự chứng minh tài khoản đăng có quyền với bản thu của nghệ sĩ khác. Trường license=null/All rights reserved cũng không tự đồng nghĩa cấm streaming qua OML.

## 2. Query và kết quả
GET https://api.audius.co/v1/tracks/search, query tương ứng, limit=20, app_name riêng cho thử nghiệm.
**13 search + 1 detail = 14 request metadata**, dưới trần 20. Tất cả HTTP 200; search có CORS=*.
188 dòng kết quả, 147 ID khác nhau sau loại trùng. Số trả về chỉ là trang khảo sát tối đa 20/query, không phải tổng catalog.

| Query | Trả về | Đủ tiêu chí nguồn + nhạc Việt để chốt tích hợp | Nhận xét |
|---|---:|---:|---|
| Vietnam | 20 | 0 | 1 ứng viên lời Việt; nhiều Vietnam/Vienna, nhạc khác và bản đăng lại |
| Vietnamese | 20 | 0 | Trùng ứng viên trên; nhiều nhạc tiếng Anh/tag Vietnamese và tài khoản tổng hợp |
| V-Pop | 20 | 0 | Pop quốc tế, không xác nhận được V-Pop phù hợp |
| Rap Việt | 13 | 0 | Nhiều kết quả khác chủ đề; bài B Ray do tài khoản khác đăng |
| Nhạc Việt | 20 | 0 | Liên khúc, remix, nội dung quảng bá/không phải bài nhạc |
| Sơn Tùng M-TP | 13 | 0 | Bản đăng lại/high-pitched/edit; chưa xác nhận nguồn được ủy quyền |
| HIEUTHUHAI | 5 | 0 | Tài khoản đăng không phải nghệ sĩ; chưa thấy bằng chứng ủy quyền |
| Đen Vâu | 20 | 0 | Chủ yếu Deja Vu, tên Van/De... không liên quan |
| Hoàng Thùy Linh | 3 | 0 | Speed-up, flip, mashup chưa rõ quyền nguồn |
| Chillies | 20 | 0 | Chilled/Chilling/Red Hot Chilli Peppers, không xác nhận được ban nhạc Việt |
| Son Tung M TP | 11 | 0 | Không bổ sung nguồn đạt tiêu chí so với query có dấu |
| Den Vau | 20 | 0 | Không bổ sung nguồn phù hợp |
| Hoang Thuy Linh | 3 | 0 | Cùng các remix trên |

**Kết quả chốt:** 0 bài được xác minh đủ điều kiện để đưa vào danh sách tuyển chọn; có **1 ứng viên sơ bộ** cần xác minh thêm, không phải 10 bài đạt.
Không kết luận Audius hoàn toàn không có nhạc Việt hoặc các upload này chắc chắn vi phạm. Không dùng riêng badge verified, tên query hay số lượng kết quả để xác nhận nguồn.

## 3. Mẫu đã xem
| Bài/nghệ sĩ được nhắc | Tài khoản đăng thực tế | Đánh giá khảo sát |
|---|---|---|
| [Vietnamese: Waterloo, kề vai, kề vai — Long Yi](https://audius.co/Alongyiproduction/vietnamese-waterloo-kề-vai-kề-vai-isrc-cb-gwt-26-00221) | Alongyiproduction | Có lời Việt, bio tự giới thiệu viết nhạc, ISRC trong tiêu đề; ứng viên, chưa xác minh độc lập |
| Lạc Trôi — tên Sơn Tùng M-TP trong tiêu đề | hoainguyen21 / hunghoang910 | Hai upload, không tính thành hai bản gốc hợp lệ |
| Mama Boy — tên HIEUTHUHAI trong tiêu đề | NolanLe66298259 | Chưa xác nhận tài khoản đại diện nghệ sĩ/quyền bản thu |
| See Tình speed-up / flip | raeej / IHaZo | Không tính remix chưa rõ nguồn vào ngưỡng 10 |
| Đừng Nói Tôi Điên | Anorm, tên hiển thị Vietnamese Music (VPOP) | Tài khoản tổng hợp; chưa đủ thông tin nguồn |

Người đăng khác nghệ sĩ là dấu hiệu cần kiểm tra, không tự nó chứng minh vi phạm. Không quy nhạc tiếng Anh thành nhạc Việt chỉ từ tag hoặc tên tài khoản.

## 4. Stream, ảnh, HTTPS và Range
Mẫu detail BRy5Mbm: HTTP 200; duration=160 giây, artwork HTTPS, is_streamable=true, is_available=true, is_stream_gated=false, stream_conditions=null, license=null.
- HEAD /v1/tracks/BRy5Mbm/stream: 302 sang creator node HTTPS, CORS=*.
- GET stream với Range bytes=0-1023: 206, audio/mpeg, Content-Range bytes 0-1023/6422805, Accept-Ranges=bytes, CORS=*. Đọc chunk đầu 958 byte rồi hủy reader, không lưu audio.
- HEAD ảnh: 200, image/jpeg, HTTPS, CORS=*.
- Không thử stream bài gated/trả phí; không dùng download endpoint hoặc vượt hạn chế.
- Đây là kiểm tra HTTP, **chưa phải tải/seek qua just_audio trên Chrome**, chưa xác nhận tiếng phát ra hoặc URL hết hạn.

## 5. Quyết định tích hợp
**NO-GO** vì chưa chứng minh được tối thiểu 10 bài Việt khác nhau với nguồn phù hợp; điều kiện playback Chrome của Audius cũng chưa xác nhận.
Các request khảo sát hoạt động và có đường đọc miễn phí, nhưng điều đó chưa đủ cho cổng nghiệm thu.
Dừng trước Giai đoạn B: không thêm SongSource.audius, module/UI/Favorites mới, không insert Songs, không migration, không triển khai Edge Function. Không chuyển sang API Zing/NhacCuaTui không chính thức.

## 6. File thay đổi
Chỉ thêm docs/PROMPT_02B_REPORT.md. Giữ nguyên các sửa đổi từ Prompt 01/02A đang có trong working tree; không commit/push.

## 7. flutter analyze
Exit 0 — No issues found.

## 8. flutter test
Exit 0 — 32 test hiện có đạt; 1 live Jamendo smoke được skip đúng thiết kế khi không chạy browser/config opt-in.
Không thêm test Audius vì không tích hợp. Live smoke Jamendo của Prompt 02A được giữ nguyên, không tính kết quả cũ thành kiểm thử mới.

## 9. flutter build web
Exit 0 — Built build/web, 140,6 giây; Wasm dry run thành công. Dùng --dart-define-from-file=.jamendo.local.json hiện có, không đổi cấu hình.

## 10. Runtime và kiểm thử chưa làm
Demo hiện có tại http://127.0.0.1:5173/ trả HTTP 200, dùng flutter_bootstrap.js; tiến trình Chrome/Flutter hiện có được giữ chạy.
Không có khu vực Audius vì NO-GO. Không chạy live Flutter smoke Audius khi chưa qua cổng nội dung; không đánh dấu Play/Pause/Resume/Seek/chuyển nguồn là PASS.
Các nghiệp vụ Supabase thật và âm thanh người dùng nghe trực tiếp vẫn cần kiểm thử thủ công như Prompt 02A.

## 11. Chạy ứng dụng hiện có
~~~powershell
$flutter = 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat'
& $flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173 --dart-define-from-file=.jamendo.local.json
~~~
Demo đang chạy thì dùng luôn URL, không chạy thêm tiến trình cùng cổng.
Sign in → Home → Discover Music — Jamendo → chọn bài → Play; tự nghe, pause/resume/tua. Nếu ở Admin Dashboard, Logout rồi vào Sign in thông thường.

## 12. Phương án nhạc Việt và Prompt 03
Dùng nguồn Supabase hiện có để bổ sung một bộ nhạc Việt được phép sử dụng:
- Tuyển ít nhất 10 bản thu tự sở hữu hoặc có giấy phép/văn bản cho phép streaming rõ ràng; giữ nguồn nghệ sĩ, chủ bản thu và điều kiện dùng.
- Bạn chủ động dùng Admin Dashboard upload audio/cover/LRC đã được phép; lưu qua luồng hiện có. Agent không upload hoặc tạo dữ liệu trong lượt này.
- Prompt 03 nên ưu tiên bộ demo có quyền sử dụng và kiểm thử thật Auth/Admin/User, upload/CRUD, Favorites, nghe nhạc và đồng bộ lời. Chưa cần thêm nguồn API hoặc đổi schema.
Chỉ xem lại Audius nếu có danh sách nghệ sĩ/track nguồn xác thực đủ ngưỡng, rồi kiểm thử playback Chrome trước khi triển khai.