# Prompt 03.1 — PARTIALLY READY

Ngày 10/12/2026. Đã đọc báo cáo Prompt 03. Không chạy lại migration, sửa schema, thay .env/.jamendo.local.json hoặc ghi dữ liệu Supabase. Không commit/push.

## Migration và kết nối thật

- Người dùng xác nhận VERIFY_003 có 7 OK và các kiểu/nullability đúng. Không coi đây là kết quả SQL do agent tự chạy.
- Probe GET bằng cấu hình hiện có: Songs chọn đủ trường, gồm album, HTTP 200; Auth settings HTTP 200. Không còn 42703 ở các probe mới.
- Favorites keys và Profile left join Songs đúng truy vấn source/source_id/album trả HTTP 401 / 42501 khi anonymous: quyền bị chặn, không còn lỗi thiếu cột. Anonymous không được đọc admin_users; RPC is_admin HTTP 200, false. Đây là kết quả đúng cho anonymous, chưa xác minh quyền Admin bằng phiên Admin.
- Chrome đã có phiên User sẵn; agent chỉ đọc qua UI, không lấy token/mật khẩu. Profile tải Favorites rỗng thành công, không báo migration 003 hoặc lỗi join/cột. Cùng với thông tin VERIFY do người dùng cung cấp, blocker thiếu cột 42703 đã được giải quyết trên các đường đọc được kiểm tra.

## Lỗi thực tế và bản sửa

Profile phát sinh `Unexpected null value`, stack tại profile.dart:76: fullName là nullable trong Users nhưng UI dùng dấu !. Sửa lib/presentation/profile/pages/profile.dart: tên trống dùng User, email nullable, avatar thiếu/tải lỗi có fallback; giữ bố cục hiện tại. Xác nhận lại Chrome: phần hồ sơ hiển thị, không còn màn hình lỗi, Favorites vẫn rỗng bình thường.

Thêm test/profile_nullable_test.dart mô phỏng hồ sơ không có tên/email/avatar và kiểm tra Favorites vẫn hiện. Không sửa/xóa regression test cũ. Không tìm thấy lỗi có bằng chứng khác cần sửa trong lượt kiểm tra này. Khi hot restart có một assertion engine window.dart thoáng qua; sau restart ứng dụng khởi tạo và Profile chạy bình thường, không sửa SDK vì chưa có lỗi tái hiện ổn định.

## Flutter analyze --no-pub

PASS: No issues found, sau bản sửa Profile.

## Flutter test --no-pub

PASS: 50 test đạt, 1 SKIP (live smoke opt-in); baseline trước sửa cũng 49 PASS / 1 SKIP. Các test Favorites đồng bộ, rollback, duplicate, user-switch và query-count là kiểm thử mock/widget, không phải thao tác ghi cloud thật.

## Build web

PASS: Built build/web (145,4 giây), sau bản sửa Profile, giữ --dart-define-from-file=.jamendo.local.json. Chỉ chạy lại vì có thay đổi source cần xác minh. Không chạy lại 27 PostgreSQL checks hoặc khảo sát API; giữ kết quả baseline và giới hạn môi trường của Prompt 03.

## Runtime và Jamendo thật

Chrome tại http://127.0.0.1:5173/, HTTP 200, debug service kết nối, Supabase init completed; tiến trình được giữ chạy. Home render và báo No songs available cho kho native hiện tại. Jamendo hiển thị danh sách thật, ảnh bìa, attribution/license. Mở Wish You Were Here: Player lấy lại metadata theo ID, tải audio với duration 04:30; bấm Play thấy tiến độ 00:04 rồi 00:08 và Chrome báo phát âm thanh; Pause chuyển về nút Play và dừng tiến độ. Không xác nhận chất lượng âm thanh bằng tai. Đã tạm dừng/đóng Player trước khi bàn giao. Chỉ các request UI cần cho khởi động, mở Player và reload; không khảo sát API hoặc tải media về file/Storage.

Profile đọc thành công danh sách rỗng trong phiên User thật. Đã hot restart và reload; Home/Jamendo hiển thị trở lại bằng phiên hiện có, không cần nhập lại mật khẩu. Không suy ra lưu Favorites thành công vì chưa tạo bản ghi. Search, tim nhiều màn hình và quyền hai tài khoản chưa có nghiệm thu nghiệp vụ thật trong lượt này.

## RLS và quyền Admin

Đối chiếu migration hiện có: restrictive owner guard, auth.uid(), unique identity, FK native và GRANT SELECT/INSERT/DELETE; quản lý Songs vẫn dựa is_admin/admin_users. VERIFY owner guard/RLS OK do người dùng báo; probe anonymous bị chặn như trên. Chưa PASS RLS cách ly hai User, chống ghi trái quyền hay CRUD Admin trên cloud vì không được phép tự ghi dữ liệu và chưa kiểm thử phiên Admin. Không dùng service_role.

## Người dùng cần kiểm thử trên UI

1. Với User hiện có hoặc tự đăng nhập User: phát Jamendo, bấm tim một bài, kiểm tra nút tim trong Player/Home và Profile có nhãn jamendo. Reload, vào Profile xác minh bài còn; bỏ tim và xác minh các màn hình đồng bộ. Agent chưa thêm/bỏ tim.
2. Khi có nhạc nội bộ hợp pháp: tim/phát native, kiểm tra Profile cả hai nguồn. Danh sách native hiện rỗng nên chưa nghiệm thu luồng này.
3. Tự đăng xuất/đăng nhập User thứ hai: kiểm tra Favorites cách ly và không truy cập quản lý Admin. Không gửi mật khẩu cho agent.
4. Tự đăng nhập Admin đã cấp: kiểm tra Dashboard, upload audio/cover/lyrics, thêm/sửa/xóa bài do bạn chọn. Agent chưa upload/tạo/xóa bản ghi hay file.
5. Kiểm tra Search, tua nhạc, reload sau save, nhấn tim nhanh, lỗi mạng và lyrics native. Nếu Profile đã mở khi thêm bài ở nơi khác, dùng Refresh để lấy metadata mới.

Kết luận PARTIALLY READY: migration đã được người dùng xác minh và các đường đọc mới chạy được; lỗi Profile đã sửa. Demo sẵn để tự kiểm thử, nhưng ghi Favorites, persistence có dữ liệu, RLS hai User và quản lý Admin thật còn cần nghiệm thu thủ công.
