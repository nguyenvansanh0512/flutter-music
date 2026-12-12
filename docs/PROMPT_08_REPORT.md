# Prompt 08 — Premium UI/UX Redesign

Ngày: 11/12/2026. **PARTIALLY READY**: source/build/test đạt; chưa nghiệm thu đầy đủ mọi màn hình và nghiệp vụ trên Chrome/cloud thật.

## Audit và hướng thiết kế

Đã đọc báo cáo Prompt 03–07, kiểm tra source và xem Home trước sửa ([ảnh trước](screenshots/prompt08/before-home.png)). Giao diện cũ thiếu shell responsive, phân cấp nội dung và component thống nhất; Profile chiếm nhiều chiều cao, form xác thực trải toàn màn hình, player chưa có bố cục desktop riêng.

Premium Dark: nền #09090F, surface #12121C, violet, typography Inter local có tiếng Việt, fallback Segoe UI/Arial; font và OFL nằm trong assets/fonts. Giữ tên **Spotify** theo yêu cầu, thay cách trình bày logo bằng wordmark + biểu tượng âm thanh trung tính. Không dùng ảnh nghệ sĩ giả hoặc nội dung lịch sử nghe giả. Light/System theme và lựa chọn đã lưu vẫn hoạt động.

Theme tập trung, spacing 8/12/16/24/32/48, radius chủ yếu 12, control khoảng 48px, hover/artwork transition ngắn; custom motion và lyrics tôn trọng disableAnimations. Không thêm package.

## Phạm vi đã sửa

- Splash, Get Started, Choose Mode, Sign in/Register, Admin Login: nhận diện mới, desktop split layout, mobile form, validation, show/hide password, loading/error, dispose controller. Giữ use case Auth cũ.
- Home: hero, quick actions, popular tracks, khám phá new releases, artist/album từ metadata đã tải, genres/tags và local music. CTA có điều hướng thật; không gọi thêm endpoint để trang trí Home. Sections mới được tải lazy khi mở.
- Search/Explore: search submit/clear, chips, phân nhóm nguồn, grid, skeleton/empty/error/retry; giữ paging/dedup/quota và submit-only.
- Artist/Album: hero có artwork/fallback, metadata thật, Play/Shuffle, danh sách dùng chung SongRow. Không tự tạo follower/listen count.
- Library/Playlist: hero, grid, search/sort/create, placeholder nhiều biến thể, dialog desktop/sheet mobile. Playlist dùng chung SongRow và giữ remove/reorder/revision/RPC/session guard.
- Profile/Settings: header gọn, Favorites, Library, Appearance, logout; không thêm setting giả.
- Admin: sidebar theo workspace, mobile Songs/Catalog, header, list và form đồng bộ theme; form Add/Edit giới hạn chiều rộng. Không đổi quyền hoặc tạo thống kê giả.
- Player/Queue/Lyrics/Sleep: desktop bar ba vùng, Mini trên bottom nav, Full hai cột/queue panel ở màn hình rộng, artwork lớn, progress/duration thật, volume chung state. Giữ speed/skip/stop/shuffle/repeat/timer và toàn bộ queue engine. Lyrics dừng tự cuộn khi người dùng cuộn tay và có Follow lyrics.

Shared UI: Button/IconButton, HoverSurface, Artwork/fallback, MusicCard variants, SongRow, SearchField, SectionHeader, SourceBadge, Empty/Error/Skeleton, dialog/sheet/toast.

## Shell và các lỗi đã sửa

- >=1024px: sidebar 240px; 600–1023px: rail 88px; <600px: bottom navigation 72px. Player desktop từ 1200px; Full hai cột từ 850px, queue panel từ 1400px.
- Navigator/route observer hiện có được giữ; shell không tạo lại singleton SongPlayerCubit/FavoritesCubit khi điều hướng. Position tick chỉ vào các vùng Bloc riêng, không rebuild Home/sidebar theo tick. Không preload audio/catalog.
- Tìm thấy lỗi **No Overlay** của NavigationBar/slider/tooltip ngoài Navigator trên SDK hiện tại: thêm Overlay ổn định cho shell; test desktop/mobile bắt được lỗi và đã chạy lại đạt.
- Sửa sidebar tràn khi cửa sổ thấp, giữ Settings/account ở footer; sửa Home app bar 320px bằng Search icon; giới hạn artwork hero trên desktop; player compact cho màn hình thấp và tên dài, nền Full phủ toàn vùng.
- Volume được publish vào playback state sau khi decoder cập nhật; không thay decoder/queue engine.

File chính: [theme](../lib/core/theme/app_theme.dart), [shared UI](../lib/shared/widgets/music_ui.dart), [shell](../lib/presentation/shell/application_frame.dart), [Home](../lib/presentation/home/widgets/premium_home.dart), [catalog UI](../lib/presentation/catalog/music_catalog_views.dart), [Library](../lib/presentation/library/library_pages.dart), [Full Player](../lib/presentation/song_player/pages/song_player.dart), [controls](../lib/presentation/song_player/widgets/premium_controls.dart), [Auth](../lib/presentation/auth/pages/music_auth.dart), [UI tests](../test/premium_ui_test.dart).

## Visual QA và ảnh

Đã **xem ảnh render**, không chỉ chạy test. Chrome responsive dùng Fit to window nên ảnh desktop được thu nhỏ trong cửa sổ công cụ; ảnh fixture giữ đúng logical size. Fixture chỉ có trong test, không đi vào sản phẩm/Supabase.

| Viewport | Chrome thật | Flutter fixture đã xem |
|---|---|---|
| 1920×1080 | Home | Home, Full + queue panel |
| 1440×900 | Home | Home, Full, 9 trang phụ |
| 1280×720 | Home | Home, Full hai cột |
| 1024×768 | Home | Home, Full |
| 768×1024 | Home | Home/rail, Full dọc |
| 390×844 | Home, Mini, Full/playback | Home, Full, 9 trang phụ |
| 360×800 | Home | Home, Full |
| 320×640 | Home, Mini, Full/seek/Queue | Home, Full tên Việt dài |

9 trang phụ: Sign in, Register, Artist, Album, Library, Playlist, Profile, Admin Songs, Local Catalog; xem ở 1440×900 và 390×844 bằng fixture. Profile dùng tài khoản **preview@example.test** tổng hợp, không chụp email thật.

Ảnh ở [screenshots/prompt08](screenshots/prompt08/): `chrome-*` là Chrome thật; `balanced-*` là bộ Home/Full cuối; `review-*` là các trang phụ. Ảnh Chrome được chụp trước một số tinh chỉnh compact cuối; fixture cuối xác minh các tinh chỉnh đó. Màn hình nhỏ cuộn dọc để truy cập phần controls/attribution bên dưới; carousel ngang là chủ đích.

Chưa gắn Visual QA PASS toàn ứng dụng: chưa xem mọi trang ở cả tám viewport; Search/Explore/Settings/Lyrics/timer và form Admin chưa được nghiệm thu Chrome cuối. Chưa audit WCAG AA, text scaling lớn hoặc thiết bị cảm ứng thật.

## Deployment, metadata và playback thật

Trước redesign: native Artists đọc được, không còn thông báo thiếu 007; Jamendo Artists search “WE ARE FM” qua Edge hoạt động. Không chạy lại migration hoặc deploy.

Sau redesign trên Chrome với phiên hiện có: Home có popular tracks/ảnh thật; Network quan sát `music-catalog` HTTP 200, preflight 204; audio Jamendo trực tiếp 206. Bài Wish You Were Here có duration **04:30**, Play tăng **00:00 → 00:05**, thu gọn vẫn phát, Pause giữ vị trí, seek **02:09** và mở lại Full vẫn giữ vị trí. Mini trên bottom navigation; Queue có Now Playing/Up Next. Attribution hiện được khi cuộn. Không xác nhận chất lượng âm thanh bằng tai.

**6 request metadata chủ động**: popular baseline (1), artist search baseline (1), ba lần khởi tạo/khởi động lại Home trong quá trình chạy (3), metadata track cho playback (1). Resize, ảnh/audio, Auth, OPTIONS, native reads và fixture không tính là metadata request. Hot reload/web-server không có client không phát sinh catalog request. Đếm theo thao tác kích hoạt service, không phải packet capture toàn bộ. Không spam 429; không ghi dữ liệu nghiệp vụ cloud.

## Kiểm thử

- `flutter analyze --no-pub`: **không có issue** (6,9 giây).
- `flutter test --no-pub`: **135 PASS, 1 SKIP** (27 giây) trên source cuối. Lượt lưu ảnh trước đó cũng đạt 135 PASS/1 SKIP. Giữ 119 regression + live Chrome opt-in, thêm 16 UI test. Chỉ cập nhật selector/cấu hình phiên giả lập cho UI mới, không xóa kiểm tra hành vi.
- Sau tinh chỉnh nền Full cuối, chạy lại nhóm responsive: **8/8 PASS**, 28 giây; render lại Home/Full ở tám viewport.
- `flutter build web --no-pub`: **PASS**, 138,7 giây, Wasm dry run succeeded.
- `git diff --check`: sạch. Không chạy lại SQL/Edge suites đã hoàn thành; các baseline 35 SQL/16 Edge không được ghi là kết quả mới của lượt này.

Test UI bao phủ shell/nav desktop-mobile, decoder/position khi mở đóng Full, text Việt dài/320px, Auth/light theme/keyboard, search không gọi theo keystroke/filter/clear, artwork lỗi, loading/empty/error, playlist sheet validation, queue/session reset và fixture trang phụ. Log: [analyze](prompt08-analyze.log), [tests](prompt08-test.log), [responsive](prompt08-responsive.log), [build](prompt08-build.log).

## Runtime bàn giao

Đã chạy đúng lệnh `flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173` và kiểm thử Chrome thật. Sau đó Chrome đóng, tiến trình báo Application finished. Đã dừng điều khiển UI, không mở lại Chrome giành màn hình.

Giữ **web-server debug chạy nền** bằng `flutter run --no-pub -d web-server --web-hostname=127.0.0.1 --web-port=5173`; localhost trả **HTTP 200**, đã recompile source cuối. Mở [demo](http://127.0.0.1:5173/) trong Chrome; đăng nhập trực tiếp nếu browser chưa có phiên. Runtime cuối không phải tiến trình `-d chrome` còn mở. Không dùng dev-direct, Client ID hoặc define file Jamendo; transport vẫn Edge, không fallback direct metadata.

## Phần cần người dùng nghiệm thu

1. Đăng nhập User, thử Home/Search/Explore/artist/album, phát/pause/seek/queue, theme và bàn phím.
2. Tự thêm/bỏ Favorites; tạo/sửa/xóa/reorder Playlist; reload và kiểm tra persistence/membership.
3. Tự đăng nhập Admin và thử upload/Songs/catalog, tài khoản User bị chặn Admin.
4. Native audio/LRC, lyrics auto-follow sau cuộn tay, sleep hết giờ thật, logout khi đang phát, hai User/RLS và thiết bị mobile thật.

Không thay .env, .jamendo.local.json, schema/RLS, cloud deployment, dependency hoặc dữ liệu Supabase; không commit/push. Các thay đổi từ Prompt trước được giữ. Không tuyên bố production-ready hoặc nghiệm thu cloud/native dựa trên mock.

Đề xuất Prompt 09: nghiệm thu các nghiệp vụ cloud còn tồn đọng, hoàn tất visual/accessibility QA các trang phụ và text scaling trước khi mở rộng tính năng tiếp theo.
