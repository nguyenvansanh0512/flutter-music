# PROMPT 02A — Jamendo local experiment
Ngày: 10/12/2026. **PARTIALLY READY**: tích hợp, 32 test thường, 1 smoke Chrome thật và build đạt. Demo sẵn sàng để nghe thử; chưa xác nhận âm thanh/Play-Pause-Resume bằng tai và regression Supabase nghiệp vụ thật.

## API thật
Đọc tài liệu tracks, authentication và API Terms of Use trước khi sửa Flutter.
Request danh mục dùng format=json, limit=20, order=popularity_total, audioformat=mp32, imagesize=500: thành công, headers.status=success, code=0, nhận 20 bài.
Mẫu: Wish You Were Here — The.madpix.project, 270 giây, có stream audio, ảnh, license và link Jamendo gốc.
Hai request search theo tên bài/nghệ sĩ: HTTP 200, success/0, mỗi request 20 kết quả; API CORS trả *.
HEAD stream: 200, audio/mpeg, Accept-Ranges=bytes. HEAD ảnh: 200, image/jpeg, CORS=*.
Tổng smoke chủ động: 7 request metadata (3 script, 1 + 1 ở hai lượt Chrome chưa hoàn tất, 2 ở lượt Chrome cuối). Không dùng audiodownload; không tải hàng loạt hoặc đưa media vào Storage.

## Triển khai
- Home thêm khu vực Discover Music — Jamendo, khoảng 20 bài, cover/title/artist/duration, mở player.
- Tìm riêng Jamendo theo track/artist khi bấm Search/Enter; giữ nguyên Search Supabase. Có loading/empty/error/Retry; không tự retry 429.
- Module service → repository → use case → Cubit; dùng http hiện có. Một use case có query tùy chọn phục vụ cả list/search để tránh lớp lặp.
- Xử lý timeout/network/HTTP/API error/JSON lỗi/metadata thiếu. Không đưa raw exception, URL có credential hoặc API error text lên UI.
- SongSource phân biệt Supabase/Jamendo; ID Jamendo có prefix jamendo:. Favorites bị khóa ở UI và chặn tiếp trong Supabase service.
- Tận dụng SongPlayerPage + just_audio, decoder là nguồn position/duration/buffering; không dùng bộ đếm giả. Không có LRC thì thông báo không có lyrics.
- Mỗi bài có tên nghệ sĩ, nguồn Jamendo, link track gốc và giấy phép CC nếu API có. Không có nút download/offline.
- Không sửa .env/schema/RLS/bucket/auth/Admin; không insert Songs, không tạo/xóa dữ liệu từ xa.
- url_launcher 6.3.2 được chuyển từ dependency gián tiếp sang trực tiếp cho link. audio_session, just_audio_web và flutter_web_plugins khai báo dev dependency để đăng ký plugin trong smoke test; không nâng phiên bản.

## File thay đổi trong Prompt 02A
Thêm:
- lib/core/config/jamendo_config.dart
- lib/data/models/jamendo_track_model.dart
- lib/data/services/jamendo_api_service.dart
- lib/data/repositories/jamendo_repository_impl.dart
- lib/domain/repositories/jamendo_repository.dart
- lib/domain/usecases/get_jamendo_tracks_usecase.dart
- lib/presentation/jamendo/bloc/jamendo_cubit.dart
- lib/presentation/jamendo/bloc/jamendo_state.dart
- lib/presentation/jamendo/widgets/jamendo_discover.dart
- lib/shared/widgets/song_attribution.dart
- test/jamendo_test.dart
- test/jamendo_live_web_test.dart
- test/support/web_plugins.dart
- test/support/web_plugins_stub.dart
- docs/PROMPT_02A_REPORT.md
- .jamendo.local.json: chỉ local, Git ignore, không đưa Client ID vào báo cáo.

Sửa: .gitignore, pubspec.yaml, pubspec.lock, lib/service_locator.dart,
lib/domain/entities/song_entity.dart, lib/data/services/song_supabase_service.dart,
lib/shared/widgets/favorite_button.dart, lib/presentation/home/pages/home.dart,
lib/presentation/song_player/pages/song_player.dart,
lib/presentation/song_player/bloc/song_player_cubit.dart.
Giữ nguyên 15 test trong test/widget_test.dart và các thay đổi Prompt 01 có sẵn.

## Analyze
Bản cuối: exit 0, No issues found.

## Test thường
32 test đạt: 15 regression cũ + 17 test mới. Phủ parse, list/search, timeout, 429,
JSON/API/network lỗi, metadata thiếu, empty, nguồn nhạc/Favorites, UI states, decoder
position/pause/resume/seek/buffering/chuyển bài/URL lỗi bằng test double.
Đây không phải bằng chứng âm thanh thật. Live web smoke chỉ chạy khi có cấu hình và nền tảng Chrome; mặc định skip.
Regression cuối: 32 test đạt, 1 live smoke được skip đúng thiết kế khi không chạy Chrome/cấu hình local.

## Build web
Build với --dart-define-from-file=.jamendo.local.json thành công (100 giây), Wasm dry run thành công. Build xác nhận bản cuối: exit 0, Built build/web, 220,2 giây; Wasm dry run thành công.

## Chrome và giới hạn bằng chứng
- Demo chính tại http://127.0.0.1:5173/ đã HTTP 200, main chạy và Supabase init completed; đang giữ tiến trình sau hot restart bản cuối; Supabase init completed.
- Live Flutter Chrome smoke đã xác nhận 20 bài thật hiển thị và ảnh mạng giải mã được.
- Smoke đầu bị kẹt do CanvasKit của runner 404 dù asset SDK có sẵn; cấp đúng asset SDK cho riêng runner qua debugger, không sửa API/audio, không tắt bảo mật trình duyệt.
- Phần audio của lượt đầu chưa đạt; phát hiện runner test web không sinh plugin registrant như app. Đã đăng ký audio plugin riêng cho test. Lượt sau xác nhận audio thật tải vào just_audio, duration > 0 và seek 10 giây hoạt động; chưa nghe trực tiếp. Lượt đó bị vướng thao tác Search trong animation quay lại; đã sửa harness chờ animation. Lượt cuối PASS (19 giây): 20 bài thật, ảnh decoded, audio load/duration/seek và search nghệ sĩ trên UI, 2 request metadata.
- Play/Pause/Resume được kiểm thử bằng decoder test double; audio load/duration/seek có bằng chứng Chrome thật. Âm thanh nghe thấy vẫn chưa xác nhận, không đánh dấu PASS.
- Supabase Songs sau tích hợp: HTTP 200, count=0; không có track Jamendo tự insert. Không kiểm thử lại đầy đủ CRUD/Favorites Supabase thật vì không được phép ghi dữ liệu. Regression tự động đạt; phần cần phiên thật còn thủ công.

## Cấu hình/chạy
Client ID đọc qua const String.fromEnvironment('JAMENDO_CLIENT_ID').
File .jamendo.local.json chứa cấu hình local được cung cấp, không có Client Secret; .env Supabase giữ nguyên.
dart-define vẫn lộ trong web bundle/network: chỉ thử nghiệm local, không triển khai public như cơ chế giữ bí mật.

~~~powershell
$flutter = 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat'
& $flutter analyze --no-pub
& $flutter test --no-pub
& $flutter build web --no-pub --dart-define-from-file=.jamendo.local.json
& $flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173 --dart-define-from-file=.jamendo.local.json
~~~
Cấu hình trên máy khác: tạo .jamendo.local.json với trường JAMENDO_CLIENT_ID bằng Client ID của bạn. Không commit file này.
Live smoke opt-in:
~~~powershell
& $flutter test --no-pub --platform chrome --dart-define-from-file=.jamendo.local.json test/jamendo_live_web_test.dart
~~~
Runner --platform chrome của SDK này là đường test framework đã deprecated; trên Windows đang gặp lỗi route asset CanvasKit nêu trên. Không coi việc runner lỗi trước khi gọi API là lỗi Jamendo; không sửa SDK hoặc tắt bảo mật trình duyệt để chạy demo.

## Tự trải nghiệm
1. Đăng nhập User bằng Sign in để vào Home. Nếu đang ở Admin Dashboard, Logout rồi dùng Sign in thông thường (không phải Admin Login).
2. Cuộn đến Discover Music — Jamendo, đợi danh sách; nhập tên bài/nghệ sĩ rồi Enter hoặc bấm Search Jamendo. Xóa query và Search để về danh mục phổ biến.
3. Bấm nút phát của bài để mở player, rồi bấm Play. Nghe trực tiếp, thử Pause/Resume, kéo thanh tua/±10s, kiểm tra duration/position.
4. Quay lại Home và chọn bài khác, kiểm tra bài trước ngừng; thử link Original track/License. Jamendo không có LRC trong thử nghiệm này và không lưu yêu thích.
5. Search/Favorites của nhạc Supabase vẫn dùng khu vực cũ. Không có bài Supabase thì trạng thái rỗng là bình thường.

## Đánh giá tích hợp chính thức
Nên tiếp tục pilot nếu kiểm thử nghe nhạc đạt. Chưa khuyến nghị production ngay:
chuyển metadata API sang Supabase Edge Function ở giai đoạn sau, kiểm soát quota/lỗi,
giữ attribution/license từng bài và đánh giá điều khoản cho mục đích sử dụng.
Terms hiện cho phép sử dụng API phi thương mại; mục đích thương mại cần làm việc với Jamendo.
Không tạo backend/Edge Function trong lượt này.

Nguồn: [Tracks](https://developer.jamendo.com/v3.0/tracks),
[Authentication](https://developer.jamendo.com/v3.0/authentication),
[Terms — sử dụng và attribution](https://devportal.jamendo.com/api_terms_of_use).