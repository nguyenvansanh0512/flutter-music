# Final acceptance — owner thực hiện

Trạng thái ngày 12/12/2026. Chỉ đổi sang PASS khi có bằng chứng thao tác thực tế (ngày, nền tảng, kết quả; screenshot che thông tin cá nhân). Không gửi mật khẩu/JWT. PASS fixture/mock không thay thế PASS cloud.

Mã trạng thái: **PASS**, **FAIL**, **BLOCKED**, **MANUAL PENDING**, **NOT APPLICABLE**. A–L chưa nghiệm thu đầy đủ; các smoke PASS một phần của Prompt 12 được ghi riêng bên dưới. M đã PASS build/startup/User login/Jamendo audio smoke, lifecycle OPEN; native/cloud writes còn MANUAL PENDING.

Chuẩn bị: migration đến 010 đã được owner xác nhận, không chạy lại. Có User A, User B và Admin do owner quản lý. Chuẩn bị một bài native có quyền sử dụng theo [hướng dẫn upload](ADMIN_MUSIC_UPLOAD_GUIDE.md). Trước run/build hoặc sau khi đổi `.env`, chạy `node tool/prepare_public_env.cjs`; file gốc không bị sửa, app chỉ dùng `.env.public` đã lọc.

| Mục / trạng thái | Thao tác | Kết quả mong đợi |
| --- | --- | --- |
| A · Authentication — MANUAL PENDING | Tự Register với email thử nghiệm, xác nhận email nếu project yêu cầu; thử email sai, password sai rồi login đúng. Reload và dùng Back/Forward. | Validation rõ, không raw exception/credential; phiên đúng khôi phục, người chưa đăng nhập không mở dữ liệu riêng. Token refresh/hết hạn cần kiểm tra thêm bằng phiên thực. |
| B · Jamendo — MANUAL PENDING | Xác nhận recording đang tắt trước khi agent/owner chỉ muốn nghe thử; chọn Popular/New Releases, Play/Pause/Resume/Seek, Next/Previous, speed/volume, mở/đóng Full Player, chuyển trang/theme. | Metadata qua music-catalog; audio trực tiếp, attribution/license hoạt động; một decoder, position không reset khi mở lại; không phát đồng thời hoặc auto-skip vô hạn. |
| C · Native/LRC — MANUAL PENDING | Admin tự upload bài được phép, sau đó User tìm theo tên/artist/album/genre; nghe, tua và mở Lyrics. Thử bài không có lyrics. | Bài có audio/artwork/duration thật, LRC khớp decoder; thiếu lyrics có empty state, không crash. Hiện đường đọc Songs công khai chưa trả bài native. |
| D · Favorites — MANUAL PENDING | Tim cả native và Jamendo; đối chiếu Home/Search/Full Player/Profile/Library, reload, bỏ tim. Thử lỗi mạng trên dữ liệu thử nghiệm. | Identity phân biệt hai nguồn, không trùng; persistence và rollback đúng; metadata mất vẫn giữ tham chiếu rõ ràng. |
| E · Playlist — MANUAL PENDING | Tạo/sửa tên tiếng Việt, thêm/bỏ hai nguồn, thêm trùng, reorder rồi reload. Hai tab cùng sửa revision; Play/Shuffle playlist, sửa/xóa playlist trong khi nhạc đang phát. | Membership đúng; conflict yêu cầu Refresh; queue là snapshot; xóa playlist không xóa bài gốc hoặc tự dừng bài đang nghe. |
| F · Search/Catalog — MANUAL PENDING | Submit tên tiếng Việt, ký tự `% _ , "`, query rỗng/dài; submit nhanh hai query, Load more; thử mất một nguồn. Mở artist/album/genre theo đúng ID. | Không gọi mỗi keystroke; stale response không ghi đè; giữ nguồn/trang đang có khi một request lỗi; track order và nhiều genre đúng dữ liệu thật. |
| G · History/Stats — MANUAL PENDING | Owner chủ động bật Record listening history; nghe ngắn rồi ≥30 giây, Pause/Seek/Buffer/speed/Repeat/Next. Xem Recent/7/30/all-time, reload. Tự xác nhận xóa riêng/toàn bộ rồi refresh. | Wall time, không tính Seek/Pause; checkpoint không cộng trùng, retry muộn không khôi phục history đã xóa. Tắt recording không dừng nhạc. Charts giữ ≥5 người nghe thật; không tạo lượt giả để thử. |
| H · Admin — MANUAL PENDING | Tự login Admin; Overview/filters/pages/catalog/Media/Health. Upload một bài, kiểm tra sau Save; Edit cùng UUID rồi kiểm tra references. Chỉ Delete dữ liệu owner chọn và hiểu tác động. | RPC 010 trả aggregate/25-row page; không sửa Jamendo; không success trước DB. Unknown save phải Refresh/đối chiếu trước retry; media giữ cho review, không tự cleanup. |
| I · Hai User/RLS — MANUAL PENDING | A tạo dữ liệu riêng; B trong browser profile khác không thấy/đổi/xóa được dữ liệu A hoặc tự cấp Admin. Thử truy cập theo ID đã biết bằng ngữ cảnh authenticated hợp lệ; Admin thường cũng bị chặn dữ liệu riêng của A. | RLS/owner guard từ chối trực tiếp, không chỉ ẩn UI. Không dùng owner/service_role để chứng minh RLS. UI list trống đơn thuần chưa chứng minh chống truy cập theo ID. |
| J · Logout khi phát — MANUAL PENDING | Khi đang phát, có queue và sleep timer, logout rồi login B; thử quay Back vào Profile/Player/Admin. | Nhạc dừng, decoder phiên cũ dispose; queue/timer/private state reset; response cũ không hiện lại dữ liệu A; B không kế thừa speed của A. |
| K · Sleep Timer — MANUAL PENDING | Đặt timer, chờ hết giờ thật; thử End of current track, Cancel; chuyển tab rồi quay lại. | Pause đúng, không timer cũ sau logout; tab suspend có giới hạn, không tuyên bố background service. |
| L · Responsive/Theme — MANUAL PENDING | Web 1920/1440/1280/768/390/320, Dark/Light/System, chữ 100/125/150/200%, Tab/Enter/focus/tooltip, cuộn/keyboard, Queue/Lyrics/Settings/Admin. | Không overflow/clipping; focus và touch targets dùng được. Có fixture đạt cho các luồng chính, chưa audit WCAG/thiết bị thật đầy đủ. |
| M · Android — PASS build/startup/audio smoke; OPEN lifecycle | Pixel_6a emulator-5554 Android 15/API 35 đã build/install/run; Auth UI và Supabase initialization đạt. User login, audio smoke, Library/Profile empty state đã kiểm tra ở Prompt 12; còn kiểm tra đầy đủ A–L, orientation, khóa màn hình, đổi app, mất mạng, picker. | Không suy ra playback/authenticated/cloud PASS từ startup. Không mặc định có notification/lock-screen/background playback. |

## Bằng chứng đã có trong Prompt 11

- **PASS — cloud read-only:** Auth settings và Songs schema trả 200; is_admin anonymous=false; Favorites/Playlist/History/admin_users và RPC 010 trả 401/42501 cho anonymous. CORS preflight localhost 204; Edge anonymous/invalid session 401. [Kết quả](prompt11-cloud.json). Không phải PASS đăng nhập hợp lệ hoặc RLS hai User.
- **BLOCKED — bucket metadata:** anonymous nhận 400/NoSuchBucket ở ba endpoint. Owner vào Dashboard → Storage kiểm tra bucket `songs`, `song-covers`, `lyrics`, file-size/MIME/public/policies. Kết quả này chưa chứng minh bucket thiếu, cũng chưa xác minh giới hạn bucket.
- **PASS — đọc UI với phiên Admin thật trong tab kiểm thử riêng:** Overview/RPC 010 và Songs trả danh sách rỗng, tìm kiếm tiếng Việt/ký tự đặc biệt không lỗi; Artists/Albums/Genres có empty state. Media list root ba bucket đều thành công/rỗng. Analytics Local Music giữ threshold và empty state; Health báo Auth/Admin + schema 010 Available. Mở Upload Form và submit trống chỉ báo thiếu Title/Artist, không chọn/upload file. Đây không phải PASS ghi CRUD/upload hoặc phát nhạc.
- **PASS — local regression/fixture:** xem [báo cáo](PROMPT_11_REPORT.md), không đánh dấu sẵn PASS các thao tác cloud A–L.
- **NOT APPLICABLE trên máy này:** iOS build/run cần macOS/Xcode; Windows desktop đang BLOCKED vì thiếu Visual Studio và chưa có nghiệm thu decoder Windows.

## Android — cập nhật Prompt 11.1

Ngày 11/12/2026: blocker toolchain/build đã giải quyết, APK debug và startup thực tế PASS trên Pixel_6a API 35. Màn hình Welcome → Choose mode → Sign in hoạt động; chưa có bằng chứng đăng nhập User/playback Android. Không tạo emulator hoặc Wipe Data, không cài lại SDK.

Bộ toolchain đã build: AGP 9.1.0, Kotlin 2.4.0, Gradle 9.3.1, JDK 25.0.3, Java/Kotlin target 17. MainActivity/applicationId giữ nguyên. Xem [hướng dẫn](ANDROID_SETUP_GUIDE.md) và [kết quả thực tế](PROMPT_11_1_REPORT.md).

Owner tự nhập tài khoản trên màn hình Android đang mở, giữ recording tắt trước smoke nghe nhạc. Kiểm tra lần lượt Home/Search/Explore/Library/Profile, Play/Pause/Seek/Next/Previous, Queue, Mini/Full Player, Sleep Timer; sau đó các mục ghi dữ liệu A–L do owner chủ động. Chỉ đổi trạng thái từng mục khi thực sự đã thử.

## Bằng chứng bổ sung Prompt 12 — 12/12/2026

- PASS có giới hạn: owner tự login User trên Pixel_6a; Home/cover Jamendo hiện, History recording OFF; Play/Pause/Seek/Resume, Next, Queue và Mini/Full Player đồng bộ. Owner xác nhận nghe được RED LIGHT. Đây là runtime app debug từ 11.1, không phải runtime release/ARM.
- A đăng nhập đúng đã smoke; register/invalid password/refresh/expiry chưa đủ chứng cứ. B playback smoke đạt; Load more/attribution link/quota chưa thử. Không chuyển toàn bộ A/B thành PASS.
- M build/startup/audio smoke đạt; emulator tự thoát khi chuyển Library (owner không đóng), root cause chưa rõ, lifecycle OPEN. Library/Profile/Explore/Search/artist/album/picker còn cần kiểm tra.
- C–K ghi cloud/native/LRC/RLS hai User và timer/logout/offline vẫn MANUAL PENDING. Không upload/tim/playlist/history recording hoặc xóa dữ liệu trong lượt agent.
- Production signing/domain/HTTPS/Auth redirect/CORS phải nghiệm thu riêng theo DEPLOYMENT_GUIDE.md, không suy từ Web build hoặc APK debug signing.

- Sau restart cùng AVD: User session tự khôi phục, Home/Jamendo và Library/Profile/Liked Songs empty state đã đọc được. Không tạo dữ liệu. Digital Wellbeing/System UI ANR được ghi nhận, lifecycle vẫn OPEN; chưa phải lỗi Library được tái hiện. Web release local khôi phục Admin Overview (0 rows) đã đọc được; native upload/CRUD vẫn pending.


