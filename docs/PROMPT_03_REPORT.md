# Prompt 03 — PARTIALLY READY

Ngày kiểm tra: 10/12/2026. Đã triển khai nền tảng Supabase + Jamendo và Favorites đa nguồn. **Blocker triển khai: người sở hữu cần chạy migration 003 trên Supabase thật.** Agent chưa chạy migration hoặc tạo/upload/xóa dữ liệu cloud.

## 1. Audit và lỗi thực tế đã sửa

- Catalog trước đây kiểm tra tim từng bài (N+1); nút tim có state riêng, Jamendo không hỗ trợ và Profile phụ thuộc FK Songs. Nay trạng thái tim dùng chung theo user, tải tập identity theo trang 500, cache trong phiên và tải lại khi đăng nhập/reload. Home và News dùng chung request đang chạy; không truy vấn tim mỗi bài.
- Profile lấy một trang Favorites bằng left join Songs và tối đa một request metadata Jamendo theo lô 50 ID. Ánh xạ theo ID vì thứ tự API trả về có thể khác. Có tải thêm, refresh/retry, nhãn nguồn; bài mất metadata vẫn hiển thị để bỏ tim, không phát URL giả.
- Optimistic UI có rollback, khóa theo bài trong lúc lưu; bỏ kết quả cũ khi đổi user/đóng Cubit. Search debounce 400ms được hủy khi dispose; giữ cơ chế chặn kết quả tìm kiếm cũ ghi đè.
- Admin trước đây có thể tiếp tục lưu sau lỗi upload phụ; nay dừng, chỉ dọn file mới chưa được tham chiếu. Kết quả DB không rõ do lỗi mạng giữ file và yêu cầu kiểm tra Dashboard trước khi retry. Không có transaction nguyên tử DB/Storage; file cũ sau sửa/xóa được giữ cho kiểm tra thủ công.
- Metadata native parse an toàn hơn khi thiếu trường. Player Jamendo tải lại metadata/nguồn phát theo ID; bài không còn khả dụng báo lỗi có kiểm soát. Attribution, nguồn gốc và license được giữ.

## 2. Mô hình và migration

Trước: Favorites(user_id, song_id NOT NULL FK Songs), chỉ native. Sau: thêm source/source_id; unique(user_id,source,source_id); song_id nullable chỉ cho Jamendo. Native vẫn bắt buộc FK và identity khớp UUID, cascade giữ nguyên. Jamendo chỉ lưu ID dương chuẩn, không tạo Songs giả, không lưu stream URL/metadata/media lâu dài. Songs thêm album nullable; Users/admin_users giữ nguyên.

Migration có transaction, preflight, backfill giữ ID/ngày/dữ liệu cũ, check constraint, index theo user/ngày, đếm hàng trước/sau và schema reload. Chạy lại được; trigger hỗ trợ client cũ insert song_id. Rollback tương thích có guard, từ chối khi có Favorites Jamendo; không xóa dữ liệu/cột.

Đã đối chiếu [Jamendo API Terms](https://devportal.jamendo.com/api_terms_of_use), đặc biệt mục 3.3 về cache, và [Tracks API](https://developer.jamendo.com/v3.0/tracks). Thiết kế chỉ giữ tham chiếu cá nhân tối thiểu; metadata trong bộ nhớ phiên và tải lại khi cần, không offline/cache media. Đây không phải xác nhận pháp lý hoặc giấy phép triển khai thương mại.

## 3. RLS và bảo mật

SELECT/INSERT/DELETE Favorites chỉ auth.uid(); restrictive guard còn giới hạn policy permissive cũ; không cấp UPDATE client hoặc đọc anonymous. RPC is_admin và quyền quản lý Songs giữ nguyên; không thay .env/.jamendo.local.json, không thêm service_role vào Flutter. Không commit/push.

PGlite đã thử User không tự cấp Admin/quản lý Songs và không truy cập Favorites User khác. **Chưa PASS RLS hoặc Favorites trên Supabase thật.** Probe chỉ đọc cloud trả 42703 cho source/source_id còn thiếu, không phải lỗi mất bảng; cần migration 003.

## 4. File triển khai chính

- SQL: supabase/migrations/003_multi_source_music.sql; docs/VERIFY_003.sql; docs/ROLLBACK_003.sql; test/sql/migration_003_test.cjs.
- Domain/model: song_identity.dart, song_entity.dart, favorite_page.dart, song_model.dart, jamendo_track_model.dart; FavoritesRepository và GetFavoriteSongsUseCase.
- Data: favorites_repository_impl.dart; song_supabase_service.dart; jamendo_api_service.dart; admin_supabase_service.dart và các lớp repository/usecase cleanup tương ứng.
- State/UI: shared/bloc/favorites/favorites_cubit.dart, shared/widgets/favorite_button.dart, Profile Cubit/state/page, Jamendo Discover, Player Cubit/page, SearchBar, Admin form/dashboard, service_locator.dart.
- Test: test/multi_source_favorites_test.dart; giữ bộ kiểm thử cũ và live smoke. Hai kỳ vọng cũ về việc Jamendo không hỗ trợ Favorites/thông báo Player được cập nhật theo yêu cầu mới; các regression khác tiếp tục chạy.
- Hướng dẫn: DATABASE_MIGRATION_003.md, MUSIC_IMPORT_GUIDE.md, music_import_manifest.example.json. Các thay đổi có sẵn từ Prompt 01/02 được giữ lại; git working tree chưa sạch từ trước.

## 5. Flutter analyze

PASS — `flutter analyze --no-pub`: No issues found.

## 6. Flutter test

PASS — `flutter test --no-pub`: **49 passed, 1 skipped**. Live Chrome smoke là test opt-in, không chạy lại trong lượt này; kết quả cũ không được tính thành PASS mới.

Test bổ sung bao phủ identity, upsert tối thiểu/idempotent, bỏ tim, lỗi FK/save và rollback UI, nhấn tim liên tục, hai nút đồng bộ, đổi user/stale request, metadata mất/API lỗi, pagination, query batch không N+1, cleanup file và giữ file khi kết quả lưu không rõ. Kiểm thử HTTP/widget dùng mock, không ghi Supabase thật.

## 7. Flutter build web

PASS — `flutter build web --no-pub --dart-define-from-file=.jamendo.local.json`: Built build/web; Wasm dry run succeeded. Không nâng dependency hàng loạt hoặc sửa cấu hình.

## 8. PostgreSQL thử nghiệm

PASS — **27 checks**, PostgreSQL 19.0 / PGlite 0.6.3, database tạm. Bao gồm VERIFY khi thiếu bảng, preflight, chạy migration hai lần, bảo toàn Favorites cũ, hai nguồn, unique/check/FK, cascade native, restrictive RLS chống policy rộng, quyền anon/client, client cũ và rollback guard không mất dữ liệu. Supabase auth/roles được mô phỏng; không thay thế xác minh trên deployment thật.

## 9. Jamendo và hiệu năng

Một request metadata thật theo lô hai ID: HTTP 200, API code 0, trả đủ hai bài (thứ tự đảo). Không khảo sát API lại hoặc tải audio về. Query-count được kiểm chứng bằng mock (catalog 30 bài đồng thời News/Home không N+1; Favorites batch metadata); không công bố benchmark tốc độ.

Home/Search hiện giới hạn 50 kết quả, News lấy 3 bài mới nhất; chưa có UI phân trang toàn bộ catalog. Profile có phân trang 50. Tập identity Favorites được tải theo trang 500 để đồng bộ tim toàn ứng dụng; không tải media. Những giới hạn này cần đánh giá lại khi kho nhạc lớn hơn demo 10–20 bài.

## 10. Runtime và kiểm thử thủ công

Ứng dụng debug được mở lại trên Chrome tại http://127.0.0.1:5173/ với cấu hình Jamendo hiện có và giữ tiến trình chạy. HTTP 200; Chrome kết nối debug service, main đã chạy và log `Supabase init completed`. Đây là kiểm tra khởi động, không phải PASS nghiệp vụ đăng nhập/phát nhạc/Favorites. Không đăng nhập thay người dùng hoặc yêu cầu mật khẩu.

Sau khi chạy toàn bộ migration và VERIFY theo DATABASE_MIGRATION_003.md:

1. Reload, đăng nhập Admin bằng tài khoản đã cấp; tự nhập mật khẩu. Upload thử audio/cover/LRC hợp pháp; kiểm tra thêm/sửa/xóa bài và xử lý lỗi upload.
2. Đăng ký/đăng nhập User; tìm kiếm, phát/tua/tạm dừng; kiểm tra lời native. Không đánh giá lyrics Jamendo như native.
3. Tim native và Jamendo tại Home/Search/Player, xem Profile, bỏ tim, reload, thử bấm nhanh; bài Jamendo mất metadata vẫn bỏ tim được. Nếu Profile đang mở khi thêm bài từ nơi khác, dùng Refresh để tải metadata mới.
4. Dùng User thứ hai xác minh tách Favorites; thử truy cập Admin bằng User thường. Kiểm tra RLS deployment thật và các bucket songs/song-covers/lyrics qua luồng upload của bạn.

Các nghiệp vụ thật trên chưa được agent thực hiện; chưa đánh dấu PASS.

## 11. Chưa hoàn thành và Prompt 04

Chưa áp dụng SQL thật, chưa có bộ nhạc native hợp pháp 10–20 bài, chưa kiểm thử đăng nhập/upload/Favorites/RLS nghiệp vụ thật. Chưa xây Playlist, Listening History, Global/Mini Player, thống kê, bảng danh mục nghệ sĩ/album/genre hoặc Edge Function. Không AI/Audius/API nhạc mới.

Đề xuất Prompt 04: sau khi bạn áp dụng 003 và nhập nhạc có quyền, kiểm thử end-to-end hai tài khoản, đối chiếu RLS/Storage thật và chỉ sửa lỗi có bằng chứng. Chốt PARTIALLY READY đến khi các bước này hoàn thành.
