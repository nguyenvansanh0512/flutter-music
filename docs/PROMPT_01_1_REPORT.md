# PROMPT 01.1 — Xác minh Supabase và chạy demo
Ngày: 10/12/2026 (Asia/Saigon).

**Kết luận: PARTIALLY READY** — kiểm tra kết nối và tự động đạt; các nghiệp vụ với tài khoản thật còn chờ người dùng kiểm thử. Không đánh dấu PASS cho đăng nhập/CRUD/phát nhạc chưa thực hiện.

## Bối cảnh và thay đổi
Đã đọc báo cáo Prompt 01, hướng dẫn SQL mới và mã đăng nhập Admin/upload hiện tại. Theo người dùng: setup đã chạy thành công, VERIFY có 8 EXISTS và đã cấp Admin cho [OWNER_ADMIN_EMAIL].
Giữ nguyên mọi thay đổi sẵn có; không sửa .env, SQL, Flutter, UI hoặc dependency trong lượt này. Chỉ thêm báo cáo này; không có lỗi thực tế mới cần sửa. Không chạy lại migration/build/doctor hoặc commit/push.

## Authentication — kiểm tra thật, chỉ đọc
GET /auth/v1/settings: HTTP 200; email provider bật và yêu cầu xác nhận email.
Key cấu hình là loại client được phép; không ghi key vào log/báo cáo.
Chưa đăng nhập Admin/User; không yêu cầu hoặc nhập mật khẩu.

## Database và các lỗi cũ
REST SELECT đúng các trường source dùng, limit=0:
- Songs: HTTP 200.
- Users: HTTP 200.
- Favorites: HTTP 200.

PGRST205 đã hết trên ba endpoint kiểm tra. limit=0 chỉ xác nhận schema/query hợp lệ, không chứng minh quyền đọc dữ liệu của một phiên đăng nhập.
42P01: người dùng đã xác nhận VERIFY có 8 EXISTS; REST hiện truy vấn được các bảng. Không tái chạy SQL Editor bằng quyền quản trị trong lượt này nên không coi đây là phép kiểm SQL trực tiếp độc lập.

## RPC is_admin
GET /rest/v1/rpc/is_admin: HTTP 200, false với request anon chưa đăng nhập.
PGRST202 đã hết. false là kết quả đúng cho anon; chưa chứng minh is_admin=true của Admin thật.
Tư cách Admin của tài khoản nêu trên là thông tin người dùng xác nhận, còn cần đăng nhập UI để kiểm tra.

## Storage — ba bucket thật
API liệt kê file (POST object/list, thao tác chỉ đọc) trả HTTP 200 cho:
- songs: danh sách hiện thấy rỗng.
- song-covers: danh sách hiện thấy rỗng.
- lyrics: danh sách hiện thấy rỗng.

URL public của file thử không tồn tại trong mỗi bucket trả Object not found; bucket tên không tồn tại dùng làm đối chứng trả Bucket not found.
API lấy metadata bucket bằng anon trả NoSuchBucket, nhưng không dùng kết quả này để kết luận bucket thiếu vì API liệt kê file đã hoạt động. Không mở rộng quyền chỉ để đọc metadata.
Chưa thử upload/sửa/xóa file; chưa có dữ liệu demo do agent tạo.

## flutter analyze
Exit 0: No issues found.

## flutter test
Exit 0: 15 test đạt. Bao gồm cấu hình key, LRC, đăng ký xác nhận email và metadata, Admin theo RPC, danh sách rỗng, tìm kiếm dấu câu và delete bị từ chối. Các test nghiệp vụ dùng HTTP giả lập; không thay thế kiểm thử Supabase thật.

## Runtime Chrome
Lệnh: E:lutter_windows_3.47.5-stablelutterinlutter.bat run -d chrome --web-hostname=127.0.0.1 --web-port=5173
Trạng thái: Flutter run đã khởi động Chrome (103,7 giây), tiến trình run được giữ chạy. GET trang gốc HTTP 200, có flutter_bootstrap.js; xác nhận có tiến trình Chrome mở URL demo. Debug service đã kết nối, main đã chạy; log xác nhận Supabase init completed. Chưa kiểm thử giao diện đăng nhập/nghiệp vụ.
URL: http://127.0.0.1:5173/
Không điều khiển đăng nhập hoặc chụp mật khẩu; người dùng trực tiếp thao tác UI.

## Kiểm thử thủ công còn cần thực hiện
1. Qua Get Started/chọn giao diện đến trang Register / Sign in, chọn **Admin Login**.
   Nhập [OWNER_ADMIN_EMAIL] và tự nhập mật khẩu → Login as Admin.
   Mong đợi Admin Dashboard. Nếu bị Access denied, chưa coi quyền Admin là đạt.
2. Trong Dashboard chọn nút thêm (+). Nhập Title/Artist, Genre/ngày phát hành nếu cần.
   Chọn audio MP3 nhỏ và đợi đọc thời lượng; chọn ảnh JPG/PNG và file LRC UTF-8.
   Bấm Add Song, đợi hoàn tất upload/lưu; kiểm tra bài hát xuất hiện.
3. Dùng nút sửa trên bài hát → đổi title/artist → Update Song; kiểm tra lại.
   Chỉ xóa bài demo khi muốn: nút xóa → xác nhận Delete. Muốn kiểm tra nghe nhạc trước thì giữ bài này đến cuối.
4. Logout Admin → Register tài khoản User riêng, xác nhận email → Sign in.
   Tải lại tab để kiểm tra khôi phục phiên; Logout/đăng nhập lại để kiểm tra phiên.
5. Tìm bài theo title/artist, cả tiếng Việt và dấu câu. Mở bài, bấm Play,
   Pause/Resume; tua tiến/lùi và đối chiếu thời gian, âm thanh.
6. Bấm tim thêm yêu thích → Profile → kiểm tra có bài; bỏ tim và kiểm tra lại sau khi tải lại.
7. Kiểm tra LRC khớp thời gian phát, đặc biệt sau tua tiến/lùi. LRC mẫu tự soạn:
   ~~~text
   [00:01.00]Dòng một
   [00:03.50]Dòng hai
   ~~~
8. Logout User, vào Admin Login và đăng nhập bằng tài khoản User:
   mong đợi Access denied, không vào Dashboard. Đây mới là kiểm tra UI;
   quyền ghi thực tế còn phải được kiểm chứng qua RLS khi có phiên User phù hợp.
   Không dùng email Admin để đăng ký User hoặc sửa .env để đổi vai trò.

Agent chưa thực hiện các bước trên, chưa xác nhận upload/CRUD, đăng ký/đăng nhập, khôi phục phiên, yêu thích, âm thanh, lời hát hoặc phân quyền trên phiên thật.
