# Prompt 09 — Listening History / Statistics / Charts

Ngày 11/12/2026. **PARTIALLY READY**: triển khai và kiểm thử cục bộ đạt; chưa áp dụng migration 009 hoặc nghiệm thu ghi lịch sử trên Supabase thật.

## Kiến trúc và quy tắc

- `ListeningTracker` được inject vào `SongPlayerCubit` hiện có; dùng cùng decoder/global queue. Không tạo player hoặc timer giả để tính lượt nghe. Ghi bất đồng bộ, không await mạng trong playback.
- Session UUID bắt đầu khi decoder thực phát. Thời gian = min(monotonic elapsed, decoder advance / speed), chỉ cộng khi hai mẫu liên tiếp đang phát/ready. Pause, Buffering, Seek, gap >5 giây bị loại; có thể thiếu một ít ở ranh giới mẫu.
- Bài ≥30 giây cần 30 giây nghe thực; bài ngắn cần 80% duration. History bắt đầu từ 2 giây hoặc 80% với bài rất ngắn. Chưa qualified không tăng play count.
- Checkpoint cumulative đầu tiên, mỗi 15 giây nghe, khi qualified, pause/lifecycle và kết thúc. Retry tối đa 3 lần/checkpoint; dừng recording sau 3 checkpoint lỗi liên tiếp. Thiếu migration dừng ngay, chờ Retry chủ động. Queue RAM tối đa 20 session, không lưu pending/token vào disk.
- Completed/repeat/next mở session mới; mở lại cùng Player, Pause/Resume, Seek không tạo lượt mới. Logout/đổi tài khoản bỏ pending và kiểm tra owner phía RPC. Request đã gửi không thể thu hồi.

## Database / quyền / privacy

- Migration 009 có transaction, preflight, index; chạy lại giữ rows. `listening_history.id` là session ID, identity đa nguồn; native FK SET NULL vẫn giữ source/ID. Không lưu audio, URL phát hoặc toàn bộ metadata Jamendo.
- Client chỉ SELECT lịch sử của mình qua RLS; ghi/xóa qua RPC có `auth.uid()` + expected owner, search_path rỗng, quyền execute authenticated. Admin thường không được đọc lịch sử người khác; project owner vẫn có đặc quyền DB.
- Checkpoint dùng GREATEST, không cộng lại retry; session identity bất biến, ended không mở lại. Advisory lock, watermark xóa toàn bộ và receipts UUID ngăn retry muộn khôi phục lịch sử đã xóa. Xóa history không xóa Songs/Favorites/Playlist và giảm lại thống kê/charts.
- Recording opt-in theo **thiết bị/browser**, tắt mặc định, có thể bật/tắt tại Settings hoặc History. Tắt bỏ pending, không xóa rows đã ghi. Xóa riêng/toàn bộ cần xác nhận.

## Statistics / Charts / Made for You

- Stats riêng: 7/30 ngày/all-time, phút nghe/session/qualified plays/bài khác nhau, top songs/artists, genre native có quan hệ catalog thật, biểu đồ thời gian theo ngày. Aggregate tính trong SQL; metadata batch riêng, không tính toàn bộ history ở client.
- Múi giờ UTC+7; session gán ngày bắt đầu. All-time totals toàn bộ, daily series tối đa 90 ngày. Artist dựa source+ID, không gộp tên trùng; Jamendo không có genre xác thực thì không suy đoán.
- App Charts Today/Week/Month, lọc Local Music, tách Jamendo Popular. Chỉ qualified plays, ngưỡng ≥5 người nghe khác nhau/bài/cửa sổ; không trả owner ID. Thiếu dữ liệu hiển thị empty, không tạo số liệu giả. Đây không phải bảo đảm ẩn danh/chống gian lận tuyệt đối.
- Made for You chỉ xếp lại candidates đã tải: favorite +6, artist từng nghe +4, mỗi lần xuất hiện trong recent −3; dedup SongIdentity, tie giữ thứ tự, tối đa 4 bài. Thiếu history dùng catalog thật hiện có; không gọi AI/API mới hoặc gửi hồ sơ nghe upstream.
- History theo ngày, phân trang 50; Recently Played RPC dedup identity, tối đa 12 rồi Home hiển thị 4. Restore metadata native/Jamendo theo batch; giữ thứ tự/identity/số liệu nếu metadata thiếu hoặc 429, không fallback direct API. Không gọi metadata theo mỗi tick playback.

## Giao diện / file chính

- Library → History; Profile → My Listening Stats; Explore → App Music Charts; Settings → privacy control. Home thêm Recently Played/Made for You, dùng design system hiện tại và menu queue/favorite/playlist có sẵn.
- Mới: `lib/domain/listening/`, `lib/data/repositories/listening_repository_impl.dart`, `lib/presentation/listening/listening_pages.dart`, migration 009, VERIFY/hướng dẫn và `test/listening_test.dart`, `test/sql/migration_009_test.cjs`.
- Tích hợp: service locator, global player/lifecycle, Home, Library, Profile, Explore, Settings. Sửa lỗi thực tế attribution dereference sourceUrl null khi metadata không còn khả dụng; dùng canonical Jamendo track page khi ID hợp lệ. Tăng chiều cao card Home sau khi fixture phát hiện overflow.

## Kiểm thử

- `flutter analyze --no-pub`: **không có issue**; đã sửa cảnh báo braces trong test.
- `flutter test --no-pub --dart-define=HISTORY_SCREENSHOTS=true`: **160 PASS, 1 SKIP**; giữ 135 baseline và live Chrome smoke opt-in, thêm 25 test. Log: [test](prompt09-test.log), [analyze](prompt09-analyze.log).
- `flutter build web --no-pub`: **thành công**, Wasm dry run đạt; log [build](prompt09-build.log). Chỉ sửa test/tài liệu sau build, không đổi production source.
- PostgreSQL/PGlite: **25 checks PASS** ([log](prompt09-sql.log)): preflight/missing schema, VERIFY an toàn, rerun giữ dữ liệu, idempotency, qualified/stats/recent, owner/anonymous/expected owner, deny raw write, elapsed bounds, delete/late retry, chart privacy threshold, FK delete. Không phải chứng nhận RLS cloud hoặc stress test đồng thời.
- Flutter kiểm tra tracking (speed/seek/buffer/repeat/Completed trùng/reopen/chuyển nhanh/logout/retry), DB lỗi không dừng player, privacy/delete confirmation, batch metadata/missing migration/429, personalization và responsive. Pagination thực với dữ liệu lớn, autoplay trên Chrome và nghe thật vẫn cần nghiệm thu.
- Fixture test ở 1440×900, 390×844, 320×640, Dark/Light: 42 ảnh cho History/Stats/Charts/Home và error/empty/loading, trong [screenshots/prompt09-final](screenshots/prompt09-final). Đây là **fixture**, không phải Chrome thật hoặc dữ liệu production. Kiểm tra layout tự động không thấy exception/overflow; rà ảnh trực quan đại diện được ghi nhận trong lượt nghiệm thu này.
- Đã xem trực quan ảnh đại diện History 320 dark/390 light, Stats 1440 dark/320 dark, Charts 1440 dark/390 light, Home 1440 light/390 light/320 dark, error 320 light, empty 390 light, loading 390 dark. Một số chữ/icon trong link attribution dùng font mặc định của test hiển thị thành vạch/ô; chưa coi fixture là chứng nhận typography/link trên Chrome. Nội dung dài và phần dưới viewport cần cuộn.
- `git diff --check`: đạt. Không commit/push, không sửa .env/dependency/cloud deployment trong Prompt 09.

## Runtime / cloud / request budget

- Giữ web-server Edge mode hiện có tại **http://127.0.0.1:5173/**, không tạo tiến trình trùng cổng hoặc mở lại Chrome. Không truyền Client ID/dev-direct/define file Jamendo. Không kích hoạt tracking trong phiên User thật.
- Sau hot reload: `Recompile complete. No client connected.`; kiểm tra localhost trả **HTTP 200**, tiến trình web-server cổng 5173 không có direct define. Server vẫn chạy; đây không phải kiểm thử UI/âm thanh Chrome.
- Request metadata thật chủ động: **0/15**. Không ghi/xóa dữ liệu Supabase, không chạy SQL cloud, không redeploy Edge Function. Playback/metadata cloud trong Prompt 09 chưa nghiệm thu; test transport là mock.
- Thiếu 009: UI báo rõ cần migration + VERIFY và Retry; cache unavailable ngăn gọi lỗi liên tục, không cản playback. Không kết luận schema cloud hiện đã có 009.

## SQL và kiểm thử thủ công

1. Owner chạy toàn bộ [009_listening_history.sql](../supabase/migrations/009_listening_history.sql), sau đó [VERIFY_009.sql](VERIFY_009.sql), kỳ vọng 14 mục OK. Xem [hướng dẫn/rollback giữ dữ liệu](DATABASE_MIGRATION_009.md); không cần cấp thêm Admin.
2. Reload app, đăng nhập User, bật Record listening history. Nghe ≥30 giây, Pause/Buffer/Seek, chuyển bài/repeat; kiểm tra History/Recently Played/Stats sau refresh/reload. Bật/tắt recording phải không dừng nhạc.
3. Tự xác nhận xóa một mục/toàn bộ và kiểm tra thống kê giảm, retry không khôi phục rows. Thử hai User và Admin thường để kiểm tra quyền riêng tư. Không cần cung cấp mật khẩu/token.
4. App Charts có thể empty vì chưa đủ 5 người nghe thật; không tạo lượt nghe giả để lấp bảng. Kiểm tra batch metadata, 429 và bài bị xóa khi có dữ liệu phù hợp.

## Hạn chế / còn cần nghiệm thu / Prompt 10

- Browser close/suspend có thể mất đoạn sau checkpoint; session tối đa 4 giờ, bắt đầu trong 24 giờ. Cumulative/elapsed bounds không chứng minh người thật nghe; frontend có thể bị sửa. Không dùng thống kê để thanh toán. Multi-tab mỗi decoder có session riêng; không khử trùng nghe đồng thời giữa thiết bị.
- Checkpoint conservatively undercounts, không chia session qua nửa đêm. Phân trang offset không là snapshot khi dữ liệu thay đổi; refresh để cập nhật. Artist Jamendo thiếu metadata hiển thị ID, số liệu vẫn giữ. Home refresh khi mở/quay lại route, không liên tục theo tick.
- Chưa nghiệm thu cloud 009/RLS hai User, tracking/persistence/playback thật, Favorites ghi thật, Playlist CRUD/reorder/persistence, Admin CRUD/upload, native playback/LRC, logout khi phát Chrome, sleep timer hết giờ thật, accessibility/text scaling và Android/iOS background playback.
- Visual QA trang phụ Prompt 08 không được mở rộng thành redesign mới. Test regression vẫn chạy; không coi đó là nghiệm thu thao tác thật.
- Đề xuất Prompt 10: owner áp dụng 009, nghiệm thu các luồng cloud trên với tài khoản thật và quyền ghi chủ động; rà accessibility, xử lý lỗi có bằng chứng trước khi thêm tính năng.
