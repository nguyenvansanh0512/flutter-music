# Prompt 07 — Catalog và khám phá âm nhạc

11/12/2026 — **PARTIALLY READY**. Code và kiểm thử cục bộ hoàn tất; catalog mới trên cloud đang chờ owner chạy migration 007 và redeploy Edge. Agent không thực hiện hai thao tác đó.

## Baseline trước sửa

Đã đọc các báo cáo 03/04.1/05/06 và hướng dẫn 006. Người dùng xác nhận 006 và VERIFY 18/18. Agent kiểm tra UI phiên User hiện có: Library trả danh sách rỗng, không còn lỗi migration; Profile/Favorites rỗng; Home và native Search chạy, Mini hiện sau đóng Full và có chỉ báo audio Chrome. Không tạo Playlist/Favorites để kiểm tra. Không có bằng chứng lỗi baseline cần sửa trước mở rộng.

## Đã triển khai

- Artist Page: định danh theo nguồn + ID, ảnh/bio khi có dữ liệu, danh sách bài, popular Jamendo/latest native, Play all/Shuffle, album nghệ sĩ mở khi người dùng mở mục Albums.
- Album Page: metadata thật, liên kết artist, ngày phát hành nếu có, danh sách theo thứ tự track thật, đếm/tổng thời lượng khi tải đủ và hợp lệ; Play all tải tiếp các trang metadata cần thiết rồi dùng queue chung. Không preload audio.
- Explore: Local Music, Popular Tracks, New Releases, Artists, Albums, Browse Genres, Jamendo tags. Chỉ tải section đang mở. Thể loại native cần có song_genres thực tế; tag Jamendo là ô tra cứu riêng, không giả làm danh mục native có sẵn nhạc.
- Unified Search All/Songs/Artists/Albums, cả hai nguồn; submit rõ ràng, không API theo từng keystroke. State/pagination/retry riêng từng nhóm, chặn response cũ; lỗi một nguồn không xóa kết quả nguồn khác. Giữ Unicode và escape ký tự wildcard trong truy vấn native, không gộp theo tên.
- Home nối Search/Explore, các tab Albums/Artists/Genres và Popular Tracks thật. Bỏ banner album mẫu hardcode. Local Music dùng lại song tile có khả năng co theo màn hình.
- Tên nghệ sĩ/album ở Player, Home, Search, Playlist/Favorites điều hướng khi có ID hợp lệ. Legacy metadata thiếu ID tiếp tục hiển thị chữ, không đoán người từ tên.
- Admin tối thiểu: thêm/sửa artist/album/genre nội bộ; chọn artist/album/nhiều genre/track number tại Add/Edit Song. RPC lưu bài và genre nguyên tử. Chưa upload ảnh catalog hoặc tạo bucket mới; thiếu ảnh dùng placeholder. Không có lệnh sửa catalog Jamendo.
- Mọi đường phát dùng Global Player cũ, không thêm AudioPlayer. Queue snapshot không đổi khi sửa Playlist/catalog; FavoriteButton/state và Add to Playlist/menu queue được tái sử dụng. Logout/đổi User bỏ kết quả catalog/search cũ và giữ vòng đời player/library hiện có.

## Database và RLS

007 tạo artists, albums, genres, song_genres; Songs thêm artist_id/album_id FK SET NULL và track_number nullable dương. Giữ UUID và các cột artist/album/genre cũ, Favorites/Playlist và dữ liệu đã upload. Không xóa Songs khi xóa artist/album.

Không đủ bằng chứng để tự gộp/backfill artist/album từ tên. Chỉ backfill nhãn genre cũ, không đoán tách chuỗi; Admin liên kết ID chủ động. Backfill lần đầu, rerun không thêm lại genre đã bỏ. Trigger hỗ trợ client cũ sửa genre và giữ các nhãn khác. Album/Song có artist ID thì kiểm tra nhất quán. Có preflight/transaction, kiểm tra tập UUID trước/sau và sau COMMIT; VERIFY thiếu bảng không lỗi 42P01.

Catalog public SELECT giống Songs hiện có, ghi chỉ is_admin(), restrictive guards chống policy permissive mở rộng. RPC SECURITY INVOKER, kiểm tra auth.uid()/Admin, khóa bài và whitelist JSON/genre. Không đổi admin_users, Favorites/Playlist RLS hoặc dùng service_role. **RLS cloud chưa PASS**; xem kiểm thử cục bộ bên dưới.

## Jamendo và triển khai

Thêm 9 operation: artists, albums, artist, album, artist_tracks, artist_albums, album_tracks, search_artists, search_albums. Dùng endpoint cố định artists/albums/tracks/albums-tracks; artist albums dùng albums lọc artist_id. Album tracks flatten metadata một album, sort theo position thật rồi phân trang, giới hạn 1000 nested tracks/1MiB. Không nhận upstream URL tùy ý hoặc trả download/ZIP/credential.

Giữ Auth, CORS, timeout, quota RPC, 429/Retry-After, dedup in-flight, không cache media/catalog lâu dài. Tất cả ba loại search tính search quota; All submit có thể cần 3 request Jamendo. Flutter không fallback direct; deployment cũ vẫn chạy operation cũ và báo redeploy cho operation mới.

Đã đọc tài liệu chính thức [Tracks](https://developer.jamendo.com/v3.0/tracks), [Artists](https://developer.jamendo.com/v3.0/artists), [Albums](https://developer.jamendo.com/v3.0/albums), [Album tracks](https://developer.jamendo.com/v3.0/albums/tracks) và [điều khoản](https://devportal.jamendo.com/api_terms_of_use). Singles không bắt buộc album; metadata giữ trong bộ nhớ khi cần, attribution/license/original link được giữ, audio phát từ URL nguồn.

## Lỗi phát hiện trong triển khai

- Callback dọn request trả lại Future đang chờ chính nó làm load treo: sửa callback không trả Future, test dedup/refresh đã đạt.
- Load more lặp có thể vô hiệu hóa trang đang chờ: kiểm tra pending trước tăng ticket.
- Auth event đầu cùng User không được xóa load mới: so với owner ban đầu; đổi User vẫn clear/stale guard.
- Fixture widget phải đóng decoder khi đồng hồ giả còn được bơm; đã sửa fixture, không thay vòng đời production để né test.

## File chính

- SQL/docs: `supabase/migrations/007_music_catalog.sql`, `docs/VERIFY_007.sql`, `docs/DATABASE_MIGRATION_007.md`, cập nhật `JAMENDO_EDGE_FUNCTION_SETUP.md`.
- Domain/data: `domain/entities/catalog.dart`, `domain/repositories/catalog_repository.dart`, `data/repositories/catalog_repository_impl.dart`; SongEntity/SongModel/JamendoTrackModel giữ relation IDs qua favorite copy; JamendoApiService và handler.ts mở rộng catalog.
- UI: `presentation/catalog/catalog_cubit.dart`, `catalog_pages.dart`, `catalog_admin.dart`; Home/Search/Artist/Genre/Local Music, Player/Profile/Library links, service locator và form/Dashboard Admin.
- Test: `test/catalog_test.dart`, `test/sql/migration_007_test.cjs`, `test/sql/music_catalog_007_test.mjs`; giữ các regression và 10 mock Edge cũ.

## Flutter analyze --no-pub

**PASS**, No issues found (2,1 giây).

## Flutter test --no-pub

**119 PASS, 1 SKIP** (6 giây): 102 baseline + 17 test mới. Live Chrome smoke opt-in vẫn giữ nguyên/SKIP trong lệnh mặc định; không đổi thành PASS. Test mới bao phủ parser/thiếu metadata, ID hai nguồn, filter/paging, escape ký tự, dedup, lỗi một nguồn, stale/session, RPC Admin nguyên tử/payload, thiếu 007/Edge cũ, cooldown và widget album/search/Admin. Widget 320×640 kiểm tra album/queue/shuffle và giữ Favorite/menu. Mock không chứng minh ghi cloud thật.

## PostgreSQL và Edge

- **35 PostgreSQL checks PASS**, PGlite 0.6.3 / PostgreSQL 19.0, DB tạm: preflight/rerun, 33 VERIFY OK, backfill/legacy UUID/Favorites/Playlist giữ nguyên, người trùng tên tách ID, nhiều genre/unique, artist-album mismatch và số track sai bị chặn, save lỗi không sửa một phần, FK SET NULL, RLS User/anonymous/Admin và restrictive guard. Auth/role mô phỏng; chưa stress nhiều connection hoặc cloud RLS.
- **16 Edge mock tests PASS**: giữ 10 cũ + 6 mới, kiểm tra endpoint/validation, search quota mới, Unicode, album position/paging, lọc fields, dữ liệu nested lỗi và dedup. Chưa type-check Deno/gateway hoặc deploy handler mới trên cloud. Không gọi Jamendo thật trong mock.

## Build web

**PASS**, Built build/web (75,6 giây), Wasm dry run succeeded. Không đổi dependency. `git diff --check` sạch.

## Chrome thật và runtime

Đã chạy đúng `flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173`; HTTP **200**, Supabase init completed. Process boolean: dev direct=False, Client ID=False, define file=False. Giữ ứng dụng chạy tại http://127.0.0.1:5173/, Home với Mini đã Pause.

Quan sát trên code mới: Popular Tracks/ảnh/license tải được; Songs search trả native rỗng và nhiều kết quả Jamendo riêng biệt. Artists native hiện thông báo cần 007; search Artists Jamendo hiện cần redeploy. Không crash/fallback. Mở Wish You Were Here lấy metadata/decoder duration 04:30, Play tăng 00:00 → 00:03 và Chrome có chỉ báo audio. Đóng Full sang Home, mở Explore Local Music rỗng: Mini vẫn Pause icon và tiến độ tiếp tục; sau đó đã Pause. Không xác nhận chất lượng âm thanh bằng tai.

**5 request metadata chủ động**: track baseline trước sửa (1), popular khi chạy code mới (1), Unified Songs search (1), Unified Artists search bị deployment cũ từ chối (1), track trước playback code mới (1). Không gồm ảnh/audio/Auth/OPTIONS/RPC nội bộ; đếm theo thao tác kích hoạt service, không phải packet capture. Không tải toàn catalog hoặc spam 429. Các thao tác Library/Profile/native không gọi metadata Jamendo vì dữ liệu rỗng.

## Bàn giao và giới hạn

Owner cần chạy [007 + VERIFY 33 OK](DATABASE_MIGRATION_007.md), rồi [redeploy Edge](JAMENDO_EDGE_FUNCTION_SETUP.md). Không chạy lại 006 hoặc đổi cấu hình đang hoạt động. Sau đó tự tạo catalog thật trong Admin và thử artist/album/genre playback, các liên kết ID, nhiều genre, thiếu metadata và persistence.

Chưa nghiệm thu catalog mới/ghi Admin/RLS trên cloud, native playback/LRC, Playlist CRUD/persistence thật, Favorites đa nguồn và batch có dữ liệu, hai User, logout trong lúc phát, sleep hết thời gian thật và background Android/iOS. Giới hạn browsing offset 1000; quá giới hạn cần thu hẹp truy vấn, không cam kết đọc toàn catalog lớn. Chưa có popularity nội bộ, artist bio Jamendo không được tự chế, ảnh upload catalog để giai đoạn sau. Không đánh dấu PASS các nghiệp vụ còn lại.

Đề xuất Prompt 08: sau migration/redeploy, nghiệm thu dữ liệu thật và các mục tồn đọng, rồi chỉnh UI/UX theo kế hoạch bằng dữ liệu đã xác minh. Không mở rộng sang History/social/AI/API mới.

Không sửa .env, cấu hình Jamendo local, cloud SQL/deployment, dữ liệu nghiệp vụ hoặc dependency; không commit/push. Giữ các thay đổi từ prompt trước.
