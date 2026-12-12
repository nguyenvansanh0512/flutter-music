# Prompt 06 — Playlist và thư viện cá nhân

Ngày hoàn tất: 11/12/2026. **PARTIALLY READY**: đã triển khai và kiểm thử cục bộ; agent chưa áp dụng migration 006 hoặc ghi dữ liệu nghiệp vụ Supabase thật.

## Chức năng và tích hợp

- Menu tài khoản Home → **Your Library**: Liked Songs dùng Profile/Favorites hiện có, playlist cá nhân, số bài, placeholder cover, tạo mới, tìm tên, sắp xếp theo tên/ngày tạo/cập nhật, refresh/retry và phân trang 30.
- Tạo/sửa tên 1–100 ký tự và mô tả tối đa 1000; trim và hỗ trợ tiếng Việt. Xóa có xác nhận. Chưa upload ảnh playlist, không tạo bucket hoặc đổi Storage RLS.
- Menu bài tại Home/native Search/Jamendo/Favorites/Full Player giữ Play Now/Next/Add to Queue và thêm **Add to playlist**. Chooser có membership và Create, chặn thao tác đang lưu; DB chống trùng. Mini mở Full để thêm, giữ nguyên bố cục Mini.
- Detail phân trang 50, nguồn nhạc, attribution/license/link Jamendo, metadata thiếu vẫn giữ item để xóa. Kéo reorder khi đã tải đủ các trang; Play/Shuffle Play/chọn bài và thêm toàn playlist hoặc từng bài vào queue. Tổng thời lượng chỉ hiện khi tất cả metadata đã có và hợp lệ.
- Dùng duy nhất Global Player cũ; thêm `playQueue` cho thao tác phát playlist rõ ràng. Test phát hiện chọn playlist có bài đầu đang phát sẽ bị quy tắc mở lại cùng bài của `selectSong` giữ queue cũ; đường mới thay queue đúng và không đổi hành vi mở Full Player. 22 Global Player regression ban đầu vẫn đạt.
- Queue là snapshot độc lập có entry ID riêng. Sửa/xóa playlist không dừng bài hoặc sửa queue đã phát. Logout/đổi User xóa state thư viện, bỏ async cũ; player vẫn theo vòng đời Prompt 05. Editor xóa nội dung khi session thay đổi.

## Database và quyền

`006_music_playlists.sql` tạo `public.playlists` (owner FK auth.users, name/description/timestamps/revision) và `public.playlist_songs` (playlist FK cascade, native song_id nullable FK Songs, source/source_id, position, added_at). Không sửa các bảng cũ. Native bị xóa giữ tham chiếu unavailable có thể bỏ khỏi playlist. Jamendo chỉ lưu source/ID, không tạo Songs giả hay lưu stream URL/metadata/media.

RLS owner cho cả cha/con, restrictive guards chống policy permissive mở rộng; client không được sửa owner hoặc trực tiếp ghi item. Add/remove/reorder qua RPC kiểm tra auth.uid(), search_path rỗng, khóa cha. Reorder kiểm tra đầy đủ tập item và revision, unique position deferred; stale request trả 40001 yêu cầu Refresh. Add trùng idempotent. Admin không có ngoại lệ đọc playlist riêng tư. Không dùng service_role trong Flutter.

Migration có preflight, transaction, chạy lại giữ dữ liệu và check sau COMMIT. VERIFY thiếu bảng không phát sinh 42P01. [Hướng dẫn migration/rollback](DATABASE_MIGRATION_006.md) gồm rollback khóa ghi, giữ bảng/dữ liệu và cách khôi phục GRANT. **Không coi schema OK là PASS RLS cloud.**

## Jamendo và lỗi đã xử lý

Detail lấy tối đa một batch 50 ID/trang qua service Edge hiện có, map theo ID để giữ thứ tự. Playback đọc references theo trang 500, không batch toàn bộ metadata/audio; chỉ bài được chọn được Global Player refresh URL. Không fallback direct, không tải file/cache media. Cooldown/429/Retry-After dùng service Prompt 04, không spam API thật.

Test mới đã giúp sửa việc chooser nhận Set bất biến rồi thêm membership, và lỗi refresh bị xóa khỏi state sau save thành công. Guard session và busy ngăn kết quả/tap cũ làm hiện dữ liệu tài khoản trước. Kết quả mạng không rõ không tự retry create; hướng dẫn Refresh để đối chiếu.

## File chính

- `supabase/migrations/006_music_playlists.sql`, `docs/VERIFY_006.sql`, `docs/DATABASE_MIGRATION_006.md`.
- `lib/domain/entities/music_playlist.dart`, `domain/repositories/playlist_repository.dart`, `domain/usecases/playlist_actions.dart`.
- `lib/data/repositories/playlist_repository_impl.dart`.
- `lib/presentation/library/library_cubit.dart`, `library_pages.dart`.
- `lib/service_locator.dart`, Home navigation, native Search menu, playback_ui và Full Player; SongPlayerCubit thêm đường phát queue playlist.
- `test/playlist_test.dart`, `test/sql/migration_006_test.cjs`. Không xóa hoặc thay regression cũ.

## Flutter analyze --no-pub

**PASS**, No issues found (2,1 giây), sau sửa lint cuối.

## Flutter test --no-pub

**102 PASS, 1 SKIP** (7 giây): giữ 81 test baseline, thêm 21 test Playlist. Live Chrome smoke opt-in giữ nguyên và vẫn SKIP trong lệnh mặc định; không đổi thành PASS. HTTP/decoder/widget test dùng mock, không ghi cloud.

Bao phủ CRUD/empty/validation, payload không owner/stream URL, hai nguồn, membership, batch/order/missing metadata/429, thiếu migration, DB conflict, pagination revision, stale searches/save và đổi User/logout, play queue và shuffle, queue độc lập với sửa playlist, responsive 320×640 và giữ menu/Favorites. Các kiểm tra database bên dưới bổ sung unique/owner/anonymous/RLS.

## PostgreSQL cục bộ

**42 checks PASS**, PostgreSQL 19.0 / PGlite 0.6.3, DB tạm. Bao gồm preflight, VERIFY thiếu bảng, chạy lại migration, đủ 18 VERIFY OK, CRUD/quyền cột, identity/unique/native FK, atomic position swap, stale/duplicate/null reorder từ chối và không đổi revision, owner/child RLS, User2/Admin không được đọc User1, anonymous/UID rỗng bị chặn, native deletion, cascade và giữ dữ liệu qua rerun. Thử policy permissive quá rộng vẫn bị restrictive guard; SQL rollback trong hướng dẫn đã thực thi cục bộ và khôi phục quyền thành công.

auth.uid()/roles được mô phỏng. Stale revision được kiểm tra tuần tự; chưa stress nhiều connection đồng thời hoặc nghiệm thu RLS deployment thật. Không chạy lại migration/khảo sát API cũ.

## Build web và runtime

`flutter build web --no-pub`: **PASS**, Built build/web (131 giây), Wasm dry run succeeded. `git diff --check` không có lỗi whitespace. Không nâng dependency.

Đã chạy đúng `flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173`. Runtime HTTP **200**, kết nối debug thành công, Supabase init completed; quan sát Home render bình thường, native hiện No songs available. Kiểm tra process: dev direct=False, Client ID=False, define file=False. DI vẫn dùng JamendoApiService mặc định Edge, không thêm fallback.

**1 request metadata chủ động** từ popular khi Home khởi động, trong giới hạn 15. UI lúc quan sát catalog còn loading, chưa xác nhận response/playback thật trong lượt này. Không gọi probe, batch thật hay khảo sát API; mock test mới không tính vào budget. Thử mở menu tài khoản bị công cụ chặn trước khi gửi click vì phát hiện input của người dùng; dừng điều khiển, không đóng/đăng xuất hoặc đổi phiên. Để ứng dụng chạy cho người dùng kiểm thử.

Chưa nghiệm thu Library/CRUD/playlist playback hoặc thông báo thiếu migration trên Chrome thật. Thông báo migration và responsive đã PASS widget/HTTP mock; không suy ra migration 006 đã được áp dụng, cũng không suy ra RLS cloud PASS. Sau khi owner chạy SQL, các bước dưới đây mới là nghiệm thu tính năng lưu thật.

## Người dùng cần thực hiện

1. Chạy toàn bộ [migration 006](../supabase/migrations/006_music_playlists.sql) trong Supabase SQL Editor; sau đó chạy [VERIFY_006.sql](VERIFY_006.sql), cần 18 OK. Chi tiết và rollback: [DATABASE_MIGRATION_006.md](DATABASE_MIGRATION_006.md). Agent chưa chạy cloud SQL.
2. Mở http://127.0.0.1:5173/, menu tài khoản → Your Library. Tạo/sửa playlist tiếng Việt, thêm Jamendo/native từ menu, kiểm tra không trùng và membership.
3. Play/Shuffle Play, chọn bài, mở Mini/Full và chuyển trang, chỉnh playlist trong lúc nghe: queue hiện tại giữ nguyên. Kéo reorder, reload/đăng nhập lại để kiểm tra persistence. Thử hai tab stale reorder.
4. Tự thử xóa playlist có xác nhận và kiểm tra bài gốc còn; thử User khác/Admin không thấy playlist riêng tư. Không gửi mật khẩu/token.

Giữ các nghiệm thu tồn đọng: ghi Favorites/persistence, batch có dữ liệu thật, RLS hai User cloud, Admin CRUD/upload, native playback/LRC, logout lúc phát trên Chrome và sleep hết giờ thật. Chưa đánh dấu PASS các mục này. Web có thể suspend tab; không triển khai native background/lock screen/notification.

Đề xuất Prompt 07: sau khi owner chạy 006, nghiệm thu Playlist và Favorites đa nguồn/persistence bằng hai User thật, rồi sửa các lỗi có bằng chứng. Không mở rộng API/AI/social/history trong lượt nghiệm thu.

Không sửa .env, Edge deployment cloud, schema cloud, dependency hoặc dữ liệu nghiệp vụ; không commit/push. Giữ các thay đổi từ prompt trước.
