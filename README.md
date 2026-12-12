# Flutter Music — đồ án nhạc đa nguồn

Ứng dụng Flutter dùng Supabase cho tài khoản, nhạc nội bộ và thư viện cá nhân; Jamendo metadata qua Edge Function `music-catalog`, audio phát trực tiếp từ URL HTTPS. Giữ Clean Architecture, BLoC/GetIt và một Global Player cho Mini/Full Player/Queue.

Tên trong UI/package hiện vẫn là Spotify/`spotify`, Android `com.example.spotify`. Chưa chọn nhận diện riêng; không phải sản phẩm chính thức của Spotify. Đề xuất owner cân nhắc **Mây Nhạc** (tên đề xuất, chưa kiểm tra trùng tên). Chưa đổi app identity.

## Trạng thái

Feature freeze. Kết quả cuối và những mục chưa nghiệm thu xem [Prompt 12](docs/PROMPT_12_REPORT.md), [Known issues](docs/KNOWN_ISSUES.md), [checklist](docs/FINAL_ACCEPTANCE_CHECKLIST.md). Build thành công không thay thế authenticated runtime/cloud acceptance. APK release mode ký debug chỉ dùng nghiệm thu nội bộ, chưa đủ điều kiện production.

Các luồng đã triển khai: Auth/Admin, nhạc Supabase + Jamendo, Home/Search/Explore/artist/album/genre, Global Player/queue/lyrics, Favorites đa nguồn, Playlist, History/Stats/Charts, Admin quản lý metadata/media. Mức nghiệm thu từng luồng được ghi riêng, không mặc định PASS cloud.

## Fresh clone / cấu hình

Môi trường đã kiểm chứng: Flutter 3.47.5/Dart 3.13.4, Node.js, Android Studio JDK 25.0.3 và Android SDK; chi tiết [Android setup](docs/ANDROID_SETUP_GUIDE.md). Giữ `pubspec.lock`, không nâng dependencies tự động.

```powershell
git clone https://github.com/nguyenvansanh0512/flutter-music.git
cd flutter-music
$flutter = 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat'
& $flutter pub get
Copy-Item .env.example .env
# Owner điền Supabase URL + publishable/anon key và tên bucket trong .env local.
node tool/prepare_public_env.cjs
if ($LASTEXITCODE -ne 0) { throw 'Public configuration failed' }
& $flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173
# Hoặc thiết bị đã có:
# & $flutter run --no-pub -d emulator-5554
```

Không ghi đè `.env` đang có. Generator cần chạy trước mọi run/build sau fresh clone hoặc đổi config; app chỉ bundle `.env.public` gồm 5 public keys/buckets. Không đưa password, ADMIN_EMAIL, service_role hay Jamendo credentials vào client. Không dùng dev-direct flags để che lỗi Edge.

Project Supabase hiện tại đã migration đến 010: **không chạy lại**. Project hoàn toàn mới cần owner review `database_setup.sql`, rồi migrations 003 → 004 → 006 → 007 → 009 → 010 và VERIFY tương ứng; xem [bàn giao](docs/PROJECT_HANDOVER.md). Không chạy các SQL ví dụ lịch sử để thay schema hiện tại.

Admin đăng nhập bằng Supabase Auth thông thường và được cấp membership trong `public.admin_users` bởi owner qua SQL Editor; không có tài khoản/mật khẩu Admin mặc định. Xem [setup](SUPABASE_CONFIG.md), [Admin upload](docs/ADMIN_MUSIC_UPLOAD_GUIDE.md), [Edge setup](docs/JAMENDO_EDGE_FUNCTION_SETUP.md).

## Kiểm thử / đóng gói

```powershell
node tool/prepare_public_env.cjs
node test/support/public_env_test.cjs
node test/support/android_compat_test.cjs
& $flutter analyze --no-pub
& $flutter test --no-pub
& $flutter build web --no-pub
& $flutter build apk --release --no-pub
git diff --check
```

Web: `build/web/`. APK: `build/app/outputs/flutter-apk/app-release.apk`. Kiểm tra certificate trước phân phối; cấu hình hiện tại vẫn debug signing, không gọi đây là production release. Không tự tạo signing credential hoặc deploy.

## Tài liệu

- [Bàn giao và checklist](docs/PROJECT_HANDOVER.md)
- [Kiến trúc](docs/ARCHITECTURE.md)
- [Triển khai/phân phối/Git](docs/DEPLOYMENT_GUIDE.md)
- [Demo 5–10 phút](docs/DEMO_SCRIPT.md)
- [Nghiệm thu thực tế](docs/FINAL_ACCEPTANCE_CHECKLIST.md)
- [Giấy phép mã nguồn](LICENSE)

Quyền sử dụng audio/cover/lyrics là trách nhiệm của người nhập dữ liệu. Giữ attribution/license Jamendo; không có offline download, AI hoặc background service/media notification mới.
