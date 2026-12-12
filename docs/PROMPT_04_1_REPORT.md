# Prompt 04.1 — PARTIALLY READY

Nghiệm thu ngày 10/12/2026. Edge deployment và đường nghe nhạc thật hoạt động. Phần ghi Favorites, batch có dữ liệu và phân quyền hai User chưa được nghiệm thu. Đã đọc PROMPT_04_REPORT.md/JAMENDO_EDGE_FUNCTION_SETUP.md; không chạy lại migration/SQL checks, không đổi schema, Secrets hoặc deployment cloud.

## 1. Deployment, Authentication và CORS thật

| Kiểm tra | Kết quả quan sát |
|---|---|
| OPTIONS origin http://127.0.0.1:5173 | 204; Access-Control-Allow-Origin đúng origin |
| POST không có phiên | 401 SESSION_REQUIRED từ handler |
| POST JWT tổng hợp sai định dạng | 401 UNAUTHORIZED_INVALID_JWT_FORMAT từ gateway |
| POST JWT tổng hợp đúng cấu trúc nhưng chữ ký giả | 401 UNAUTHORIZED_LEGACY_JWT từ gateway |
| OPTIONS origin ngoài allowlist | 403 ORIGIN_DENIED; không cấp origin |
| GET bảng music_catalog_quota bằng anon | 401 / PostgreSQL 42501 |
| Phiên User sẵn có trên Chrome | Metadata qua Edge thành công; Profile đọc được |

JWT probe là dữ liệu giả tự tạo, không phải token User. Không lấy/in token phiên, mật khẩu, Client ID hoặc Client Secret. Không mở/copy Authorization headers. Gateway và handler trả các mã khác nhau ở trên; đây là từ chối đúng dự kiến, không phải lỗi cần sửa Dashboard.

## 2. Jamendo, Secret và quota RPC

Home hiển thị catalog/cover; Load more nối thêm bài (ví dụ Possibilities xuất hiện sau trang đầu). Tìm tên Wish You Were Here và nghệ sĩ The.madpix.project đều trả kết quả. Player lấy lại metadata theo ID; Network quan sát fetch `/functions/v1/music-catalog` HTTP 200, preflight 204.

Đường 200 xác nhận deployment hiện tại dùng được Secret Jamendo, Auth User và RPC quota, vì handler chỉ gọi upstream sau khi cả ba bước đạt. Không gặp SERVER_CONFIG, JAMENDO_NOT_CONFIGURED, QUOTA_UNAVAILABLE hoặc lỗi upstream trong smoke này. Bảng 004 đã tồn tại theo xác nhận người dùng; không chạy lại migration hoặc gọi RPC riêng để tiêu thêm quota.

Kiểm tra Response/Payload của request metadata trong DevTools bằng kết quả đã lọc, không xuất raw response: metadata artist_name hiện diện; không thấy trường client_id/client_secret/access_token/refresh_token/service_role. Payload request không có Client ID/Secret; URL metadata chỉ là function endpoint. Không đối chiếu giá trị Secret bằng cách đọc nó hoặc khẳng định đây là audit tất cả response có thể có.

## 3. Transport Flutter và runtime

Không có listener cũ trên cổng 5173 lúc bắt đầu. Đã chạy đúng lệnh:

```powershell
& 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat' run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173
```

Kiểm tra process chỉ in các cờ boolean: dev direct=False, Client ID=False, define file=False. DI dùng JamendoApiService mặc định; không fallback direct. Network xác nhận request metadata từ browser_client.dart đến Supabase `/functions/v1/music-catalog`. Audio là media request tới storage Jamendo, HTTP 206, không đi qua function. Không truyền hoặc sửa .jamendo.local.json/.env.

Chrome đang giữ chạy tại http://127.0.0.1:5173/, HTTP 200, Supabase init completed. Sau reload, Home/catalog và Profile vẫn dùng phiên hiện có, không cần nhập lại mật khẩu. Để lại Home, âm thanh đã tạm dừng.

## 4. Playback thật

Wish You Were Here tải ảnh/title/artist/license/link attribution, duration 04:30. Play tăng từ 00:00 lên 00:07; Pause ở khoảng 00:11; seek bằng thanh trượt tới 02:12; Resume tăng tới 02:32; đã Pause lại ở 02:37 rồi đóng Player. Chrome có chỉ báo phát âm thanh. Đây là bằng chứng decoder/progress/control thật trên Chrome; chưa xác nhận chất lượng âm thanh bằng tai. Stream tải trực tiếp để phát, không lưu file hoặc upload Storage.

## 5. Request budget và giới hạn bảo mật

**9 POST metadata chủ động**: 6 thao tác UI (popular khởi động, track trước Play, Load more, search tên, search nghệ sĩ, popular sau reload) và 3 probe bị từ chối (thiếu phiên, sai định dạng, sai chữ ký). Đếm theo thao tác kích hoạt service; Network kiểm chứng endpoint/status cho track. Không gồm OPTIONS, ảnh/audio, Auth hoặc RPC nội bộ. Không tự retry hoặc khảo sát API khác. Profile rỗng nên không phát sinh batch metadata.

Không spam để tạo 429, không quan sát 429/Retry-After thật; giữ kết quả mock baseline cho đường này. Không PASS cap quota cloud, concurrency nhiều instance, cách ly hai User hoặc quyền truy cập bảng quota của **authenticated** bằng probe riêng (chỉ đã thử anonymous). Nguồn migration có REVOKE/RLS và row lock; đường metadata 200 chứng minh RPC tương thích, chưa chứng minh toàn bộ hiệu lực giới hạn dưới tải.

## 6. Lỗi và regression

Không phát hiện lỗi source/deployment có bằng chứng cần sửa. Chỉ tạo báo cáo này; không thay mã ứng dụng hoặc thêm feature.

- `flutter analyze --no-pub`: PASS, No issues found.
- `flutter test --no-pub`: **59 PASS, 1 SKIP**, giữ nguyên test và live Chrome smoke. Lượt UI Edge thật ở trên là smoke thủ công, không biến test opt-in bị skip thành PASS.
- Không build lại vì không thay source. Production build/scan Client ID của Prompt 04 là baseline, không phải phép kiểm tra mới.
- Không chạy lại 10 mock Edge hoặc 22 PGlite quota/27 SQL checks; không commit/push.

## 7. Cần người dùng kiểm thử

Profile tải bình thường và báo No favorites yet; kho native cũng chưa có Songs hiển thị. Vì vậy chưa PASS batch Favorites hoặc Favorites đa nguồn có dữ liệu. Agent không bấm tim, thêm/xóa Favorites, upload/sửa Songs, đổi quyền hoặc đăng nhập tài khoản khác. Request metadata bình thường có tiêu/cập nhật quota qua function theo thiết kế; không ghi dữ liệu nghiệp vụ.

Bạn tự thực hiện trên UI:

1. Tim ít nhất hai bài Jamendo, mở Profile để kích hoạt batch, xác nhận nguồn/cover; reload và kiểm tra còn dữ liệu; bỏ tim, kiểm tra đồng bộ Home/Player/Profile.
2. Với nhạc native có quyền sử dụng, kiểm tra Favorites cả hai nguồn và playback native.
3. Dùng User thứ hai xác nhận cách ly Favorites/không có quyền Admin; tự đăng nhập Admin để kiểm tra Dashboard/CRUD/upload. Không gửi mật khẩu hoặc token.
4. Nếu có lỗi, gửi mã HTTP/error code và thao tác tái hiện, không gửi Authorization headers/credentials. Hiện không có chỉnh sửa Dashboard nào được xác định là cần thiết.

Kết luận **PARTIALLY READY**: Edge/Auth/CORS/Jamendo/Player/khôi phục phiên đã có bằng chứng thật; phần còn lại phụ thuộc dữ liệu và thao tác User được nêu rõ, không đánh dấu PASS trước kiểm thử.
