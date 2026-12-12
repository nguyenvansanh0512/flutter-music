# PROMPT 01 — Báo cáo chuẩn bị demo
Ngày kiểm tra: 10/12/2026 (Asia/Saigon).

**Kết luận: PARTIALLY READY.** Mã nguồn đã analyze/test thành công và đã build web. Chrome đã khởi chạy, Supabase initialize thành công. Project thật chưa cung cấp schema ứng dụng qua REST; cần chạy SQL, cấp Admin và kiểm thử dữ liệu thật trước khi kết luận READY.

## 1. Tình trạng ban đầu
- Git status ban đầu sạch; .env có sẵn, được ignore và không tracked. Giữ nguyên .env; không commit/push.
- Kiến trúc giữ nguyên: presentation/Cubit → use case → repository → Supabase service; GetIt quản lý dependency, HydratedBloc lưu theme. just_audio phát nhạc; HTTP đọc LRC.
- Flutter 3.47.5, Dart 3.13.4; SDK tại E:\flutter_windows_3.47.5-stable\flutter. Flutter/Dart chưa có trong PATH.
- supabase_flutter 2.10.3, just_audio 0.10.5, hydrated_bloc 10.1.1 từ lock tương thích SDK đang dùng.

## 2. Lỗi phát hiện
- Admin chỉ kiểm tra email; SQL cho mọi authenticated user ghi/xóa nhạc và Storage.
- Đăng ký tự insert Users khi email confirmation chưa tạo session.
- SQL cũ không chạy lại an toàn vì CREATE POLICY trùng tên.
- Đồng hồ phát nhạc giả lập và buffer tự quản lý có thể treo, sai vị trí/thời lượng và lời hát.
- Nguồn audio bytes thử nghiệm không phù hợp để ưu tiên Chrome; lỗi đọc duration thiếu dispose/timeout.
- Test counter mặc định không liên quan ứng dụng; bootstrap web cũ, 17 cảnh báo/lint SDK ban đầu.
- Tìm kiếm nội suy trực tiếp ký tự đặc biệt; response cũ có thể ghi đè query mới.
- Database rỗng/lỗi không có thông báo rõ; yêu thích có thể bị bỏ khỏi UI khi request thất bại; một số async callback sau dispose.

## 3. Đã sửa
- Admin gọi RPC is_admin sau đăng nhập. RLS/Storage SQL dùng danh sách UID admin_users, client không có quyền quản lý bảng này.
- SQL transaction có thể chạy lại: tạo schema/PK/FK/unique/index cho cài mới, thêm cột media thiếu; tạo trigger hồ sơ và bổ sung hồ sơ thiếu của tài khoản sẵn có, giữ hồ sơ hiện có.
- Thay chính sách cũ thuộc ứng dụng; thêm restrictive guards để chính sách permissive khác không mở quyền ghi nhạc/Storage hoặc dữ liệu của người khác.
- Signup gửi metadata cho trigger; khi cần xác nhận email chuyển sang đăng nhập và hiển thị hướng dẫn.
- Vị trí/buffering/thời lượng/lời hát theo decoder just_audio; bỏ luồng buffer giả khỏi Cubit đang dùng. Audio bytes dùng data URI; timeout và dispose player khi đọc thời lượng.
- Sửa MIME ảnh PNG/WebP và giữ tên/đuôi upload. Update/delete yêu cầu trả về đúng dòng, tránh báo thành công khi không tác động dòng nào.
- Bảo vệ query tìm kiếm, kết quả async, trạng thái rỗng/lỗi, duration hiển thị, callback yêu thích và lifecycle.
- Parser LRC hỗ trợ timestamp lặp, giây không có phần thập phân, sắp xếp thời gian; sửa tua ngược về trước dòng đầu.
- Validate URL HTTPS và client key; bỏ Admin password/email khỏi mẫu cấu hình. Cập nhật tài liệu tránh hướng dẫn phân quyền cũ.
- pub get chỉ đổi 6 package bị SDK pin: characters, matcher, material_color_utilities, meta, test_api, vector_math. Không nâng cấp hàng loạt. Flutter tự thêm loại trừ thư mục build/platform vào analysis_options.yaml.

## 4. File đã sửa/thêm
- .env.example
- README.md
- SECURITY_GUIDE.md
- SUPABASE_CONFIG.md
- analysis_options.yaml
- database_setup.sql
- lib/core/theme/app_theme.dart
- lib/core/usecase/base_usecase.dart
- lib/core/utils/lrc_parser.dart
- lib/data/repositories/admin_repository_impl.dart
- lib/data/services/admin_supabase_service.dart
- lib/data/services/auth_supabase_service.dart
- lib/data/services/song_supabase_service.dart
- lib/domain/repositories/admin_repository.dart
- lib/domain/usecases/admin/check_admin_usecase.dart
- lib/main.dart
- lib/presentation/admin/pages/add_edit_song.dart
- lib/presentation/admin/pages/add_edit_song_backup.dart
- lib/presentation/admin/pages/admin_dashboard.dart
- lib/presentation/admin/pages/admin_login.dart
- lib/presentation/auth/pages/signin.dart
- lib/presentation/auth/pages/signup.dart
- lib/presentation/choose_mode/pages/choose_mode.dart
- lib/presentation/home/bloc/news_songs_cubit.dart
- lib/presentation/home/bloc/play_list_cubit.dart
- lib/presentation/home/widgets/artist_list_tab.dart
- lib/presentation/home/widgets/news_songs.dart
- lib/presentation/home/widgets/play_list.dart
- lib/presentation/intro/pages/get_started.dart
- lib/presentation/profile/bloc/favorite_songs_cubit.dart
- lib/presentation/profile/bloc/profile_info_cubit.dart
- lib/presentation/search/bloc/search_cubit.dart
- lib/presentation/song_player/bloc/song_player_cubit.dart
- lib/presentation/song_player/core/audio_playback_controller.dart
- lib/presentation/song_player/core/audio_stream_handler.dart
- lib/presentation/splash/pages/splash.dart
- lib/shared/bloc/favorite_button/favorite_button_cubit.dart
- lib/shared/widgets/basic_app_bar.dart
- lib/shared/widgets/favorite_button.dart
- lib/shared/widgets/lyrics_display.dart
- lib/supabase_options.dart
- pubspec.lock
- test/widget_test.dart
- web/index.html
- docs/SUPABASE_VERIFY.sql (mới).
- docs/PROMPT_01_REPORT.md (mới).

Các registrant/plugin files dưới linux/macos/windows được Flutter tái sinh/chuẩn hóa xuống dòng; diff nội dung không thay đổi. .env không sửa.

## 5. Kiểm tra Supabase thật (chỉ đọc)
### Authentication
GET /auth/v1/settings: HTTP 200, email provider bật. URL được cấu hình và key là anon/publishable hợp lệ cho client; không dùng elevated key.

### Database
REST SELECT các trường ứng dụng dùng ở Songs, Users, Favorites: HTTP 404, PGRST205. GET RPC is_admin: HTTP 404, PGRST202. Schema/hàm chưa khả dụng trong API/schema cache; chưa thể chứng minh PK/FK/index/RLS thật. Xác minh bằng SQL Editor trước khi migration nếu project đã có schema riêng.

### Storage
GET /storage/v1/bucket: HTTP 200, danh sách rỗng với quyền anon hiện tại. Không đủ để khẳng định không tồn tại bucket bị ẩn bởi quyền truy cập.
Tên source và .env dùng mặc định: songs, song-covers, lyrics. LYRICS_BUCKET có thể bỏ trống vì source có default. ADMIN_EMAIL cũ trong .env không còn quyết định quyền.
Không thực hiện signup/login, insert/update/delete, upload, cấp Admin hoặc migration trên project thật.

## 6. Kết quả công cụ
### flutter doctor -v
Windows và Chrome đạt; Flutter/Dart chưa có PATH. Android thiếu cmdline-tools/license; Visual Studio C++ thiếu cho Windows desktop. Những điểm này không chặn web.

### flutter pub get
Thành công; không đổi pubspec.yaml, không flutter upgrade.

### flutter analyze
Bản cuối: exit 0, No issues found.

### flutter test
Exit 0, **15 test đạt**. Kiểm tra key, LRC, signup metadata với email confirmation, từ chối anonymous Admin, response RPC true/false/lỗi, danh sách rỗng, tìm kiếm ký tự đặc biệt và delete không tác động dòng. HTTP giả lập và bộ nhớ PKCE trong test, không phải xác nhận chức năng trên Supabase thật.
Fixture ban đầu thiếu PKCE storage và request metadata; đã sửa fixture đúng SDK, không bỏ test để đạt PASS.

### flutter build web
Build đầu thành công (exit 0, build/web), gồm Wasm dry run. Build xác nhận bản cuối: exit 0, Built build/web, 132,6 giây; Wasm dry run thành công.

### flutter run -d chrome
Đã mở Chrome tại http://127.0.0.1:5173/, log Supabase init completed. Đã khởi động lại bằng mã cuối; HTTP GET trang gốc trả 200, sử dụng flutter_bootstrap.js. Chưa xác nhận toàn bộ flow qua UI; công cụ chụp cửa sổ trả ảnh không khớp cửa sổ Chrome nên không tính là bằng chứng giao diện PASS.

## 7. Đã kiểm tra thành công
- Analyze, 15 test tự động và build web bản cuối; git diff --check không có lỗi whitespace.
- Supabase Authentication settings và Storage API phản hồi; ứng dụng khởi tạo SDK thật.
- Hành vi key, đăng ký, vai trò, tìm kiếm, danh sách rỗng, LRC và delete bị từ chối: chỉ đạt trong kiểm thử tự động giả lập nêu trên.

## 8. Chưa xác nhận/hoàn thành
- Chưa áp dụng SQL; tính chạy lại của migration mới kiểm tra tĩnh, chưa thực thi PostgreSQL.
- Chưa kiểm thử thật đăng ký/xác nhận email/đăng nhập/đăng xuất/khôi phục phiên; User/Admin; CRUD và upload audio/cover/LRC; tìm kiếm có dữ liệu; phát/tạm dừng/tua, tiếng phát ra và đồng bộ lời; thêm/xóa yêu thích.
- Không có tài khoản/dữ liệu kiểm thử được cho phép tạo. Không tự tạo seed.
- Không kiểm thử Android hoặc Windows desktop. Việc sửa code không đồng nghĩa các chức năng này PASS.

## 9. Thao tác trên Supabase Dashboard
1. Mở đúng project → SQL Editor → New query. Kiểm tra nếu đã có bảng riêng; review rồi chạy toàn bộ database_setup.sql bằng quyền project owner. Không dán secret key vào Flutter.
2. Chạy docs/SUPABASE_VERIFY.sql, kiểm tra tên bảng có phân biệt hoa thường, các cột/PK/FK/unique/index/RLS, trigger. Nếu schema khác làm transaction lỗi, đối chiếu trước; không xóa dữ liệu để thử lại.
3. Storage: kiểm tra 3 bucket songs/song-covers/lyrics. Bucket mới public; bucket cũ giữ nguyên setting. Source dùng getPublicUrl nên cần public media đã được bạn cho phép công khai. Nếu dùng bucket tên khác, đồng bộ tên trong SQL và .env trước khi chạy.
4. Authentication → URL Configuration: Site URL và Redirect URLs có http://127.0.0.1:5173/. Giữ email confirmation; tự đăng ký và xác nhận email.
5. Cấp Admin cho tài khoản dự định bằng câu insert ... select ở cuối database_setup.sql, thay YOUR_ADMIN_EMAIL rồi chạy riêng. Kiểm tra đúng UID trong admin_users; không đặt Admin password vào .env.
6. Với quyền User, kiểm tra chỉ đọc nhạc, Favorites chỉ của mình và không thể CRUD/upload. Với Admin, kiểm tra CRUD/upload. Đây là kiểm thử ghi dữ liệu: chỉ thực hiện khi bạn chủ động cho phép, ưu tiên project demo.

## 10. Chạy và kiểm thử thủ công
PowerShell tại thư mục repo:
~~~powershell
$env:Path = 'E:\flutter_windows_3.47.5-stable\flutter\bin;' + $env:Path
flutter pub get
flutter analyze
flutter test
flutter build web
flutter run -d chrome --web-hostname=127.0.0.1 --web-port=5173
~~~
- Sau migration, kiểm tra danh sách rỗng trước. Tự tạo User, xác nhận email, đăng nhập, tải lại tab để kiểm tra khôi phục phiên rồi đăng xuất.
- Cấp Admin như trên, vào Admin Login. Khi bạn muốn tạo dữ liệu demo: upload một audio nhỏ thuộc quyền sử dụng của bạn, ảnh JPG/PNG, UTF-8 LRC; nhập title/artist rồi lưu. Kiểm tra sửa/xóa chỉ với dữ liệu demo được phép.
- Dùng User: tìm title/artist (có dấu và dấu câu), phát bằng thao tác bấm để tuân thủ autoplay Chrome, pause/resume, seek tiến/lùi, so thời gian/lời hát; favorite/unfavorite rồi mở lại Profile.
- LRC mẫu tự soạn: [00:01.00]Dòng một và [00:03.50]Dòng hai trên hai dòng riêng. Chỉ upload khi chủ động tạo dữ liệu demo.

Nguồn đối chiếu: [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [User profiles/trigger](https://supabase.com/docs/guides/auth/managing-user-data).
