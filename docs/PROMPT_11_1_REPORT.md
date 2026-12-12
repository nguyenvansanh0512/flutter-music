# Prompt 11.1 — Android compatibility & acceptance

Ngày 11/12/2026. **PARTIALLY READY**. Android blocker P1 về build đã giải quyết; build/install/startup và Auth UI đã xác minh. Chưa đánh dấu authenticated playback hoặc cloud acceptance PASS.

## Toolchain và bản sửa

- Trước: imperative loader, AGP 7.3.0/Kotlin 1.7.10, wrapper 9.7.1; cấu hình Firebase cũ còn sót.
- Sau: Plugin DSL, **AGP 9.1.0/Kotlin 2.4.0/Gradle 9.3.1**, tham chiếu project tạm từ Flutter 3.47.5. JDK Android Studio **25.0.3**, Java/Kotlin target **17**. Doctor Android toolchain đạt; Pixel_6a `emulator-5554`, Android 15/API 35.
- Giữ `com.example.spotify`, namespace/MainActivity. Gỡ Google Services/Firebase Gradle vì không còn Firebase trong Dart/dependencies. Không nâng pub dependencies, patch cache/SDK hoặc tắt dependency validation.
- Lần build đầu: Kotlin incremental cache không relative path được giữa pub cache C: và project E: → `kotlin.incremental=false` trong project. [Log](prompt11_1-apk-initial-failure.log).
- Lần build tiếp: `file_picker` compile SDK 34 không đáp ứng lifecycle AAR yêu cầu 36 → override compile SDK **riêng module file_picker = 36**, không đổi dependency. [Log](prompt11_1-apk-aar-failure.log).
- Giữ compatibility flags `android.newDsl=false`, `android.builtInKotlin=false` theo template SDK. `audio_session`/`shared_preferences_android` còn cảnh báo legacy KGP, cần migration có kiểm soát về sau.

Các file production sửa: `android/settings.gradle`, `android/build.gradle`, `android/app/build.gradle`, `android/gradle.properties`, `android/gradle/wrapper/gradle-wrapper.properties`. Không đổi Dart/UI, .env, schema, deployment hoặc cloud data.

## APK và bảo mật

- **PASS** `flutter build apk --debug --no-pub`, 73,3 giây sau hai bản sửa. [Log](prompt11_1-apk.log).
- **PASS** `flutter run --no-pub -d emulator-5554`: rebuild 54,7 giây, install 4,2 giây. APK hiện tại bị Flutter run thay bằng build tối ưu cho emulator, **163.778.792 bytes (~156,19 MiB)**; đường dẫn `build/app/outputs/flutter-apk/app-debug.apk`.
- SHA-256: `00e459955f2b7f48583d68cdca39aea55a21f39195d01c2c5295f2db0d1b027b`. [Artifact scan](prompt11_1-apk-inspection.json).
- APK build đầu có engine arm64-v8a/armeabi-v7a/x86_64; artifact sau `flutter run` có **libflutter.so x86_64**. aapt vẫn liệt kê cả ba ABI do thư viện plugin; không coi artifact cuối này là đã chạy trên ARM.
- Manifest APK: applicationId `com.example.spotify`, MainActivity giữ nguyên, min SDK **24**, target/compile SDK **36**. Có INTERNET/ACCESS_NETWORK_STATE và permission receiver nội bộ; không có broad storage permission. [Badging](prompt11_1-apk-badging.log), [permissions](prompt11_1-apk-permissions.log).
- **PASS phạm vi artifact**: raw `.env` không bundle; `.env.public` chỉ có 5 public keys/buckets. Không thấy ADMIN_EMAIL hoặc Jamendo Client ID đã biết trong config/kernel được quét. Generator vẫn kiểm tra secret/service_role. Đây không phải chứng nhận full static security scan.
- Không truyền dev-direct/client ID flags. Code transport Edge và RLS/quota giữ nguyên; chưa chứng minh authenticated native request bằng phiên thật trong lượt này.

## Android runtime / Visual QA

- **PASS startup**: app PID 5551 tồn tại, FlutterJNI/Impeller OpenGLES hoạt động, log có Supabase init completed.
- **PASS Auth UI/navigation trước login**: Welcome → Get started → Choose mode (Dark) → Sign in; SafeArea và các nút nhìn thấy/dùng được trên Pixel_6a. Chưa suy ra theme matrix, keyboard, authenticated Back/dialogs hoặc toàn bộ responsive PASS.
- Log tiến trình tại thời điểm kiểm tra: **0 MissingPluginException, 0 FATAL EXCEPTION, 0 Unhandled Exception**. Đây là snapshot trước đăng nhập, không chứng minh toàn bộ phiên không lỗi.
- Một popup **System UI isn't responding** của emulator xuất hiện khi host tải nặng; chọn Wait, app tiếp tục điều hướng. Không phải bằng chứng app crash, nhưng lifecycle/performance vẫn cần owner kiểm tra.
- Owner đang tự đăng nhập trên UI; agent không nhập/đọc mật khẩu/token. **Authenticated runtime, Home/Search/Explore/Artist/Album/Library/Profile và playback: MANUAL PENDING** cho tới khi có phiên và thao tác thực tế.
- Decoder position, âm thanh nghe bằng tai, Play/Pause/Seek/Next/Queue/Repeat/Shuffle/Speed/Volume/Sleep Timer, lyrics, picker/Admin, đổi app/lock/offline/logout chưa nghiệm thu Android.

## Regression cuối

- Generator public env: PASS, .env gốc giữ nguyên.
- **PASS Flutter analyze --no-pub**, không lỗi (80,2 giây). [Log](prompt11_1-analyze.log). **PASS flutter test --no-pub: 216 PASS, 1 SKIP**, 66 giây. [Log](prompt11_1-test.log).
- **PASS Web build**, 103,6 giây. [Log](prompt11_1-web-build.log).
- **PASS 13 Node public config/manifest checks**, **14 Android source checks** bổ sung để khóa các bản sửa. Đây là static regression, APK build/runtime là bằng chứng riêng.
- **PASS git diff --check** (exit 0), chỉ có cảnh báo chuyển LF/CRLF của working tree.
- Giữ nguyên 216 Flutter regression tests và live Chrome smoke opt-in; không làm yếu assertion.

## Runtime, budget và acceptance còn lại

- Web `http://127.0.0.1:5173/` phản hồi **HTTP 200**, giữ tiến trình cũ, không khởi tạo server trùng cổng. Android `flutter run` và emulator vẫn được giữ chạy.
- **0/15 request metadata Jamendo thật chủ động** trong lượt này tại thời điểm lập báo cáo; chưa đăng nhập nên không đánh dấu upstream/playback PASS.
- Không upload, thêm/xóa Favorites/Playlist, bật History hoặc ghi/xóa cloud. Không migration/redeploy/commit/push.
- Cloud acceptance A–L còn MANUAL PENDING: owner tự thực hiện upload/native/LRC, Favorites/Playlist persistence, History/Stats và RLS giữa hai User/Admin theo [checklist](FINAL_ACCEPTANCE_CHECKLIST.md). Không tạo lượt nghe giả hoặc hạ privacy threshold.
- Build đầu kiểm tra C/E đủ chỗ; sau build C còn khoảng **1,9 GB**, E **28,38 GB**. Không xóa cache chung hoặc dừng tiến trình owner. Cần chuẩn bị dung lượng trước lượt release.
- Debug APK/release signing dùng debug hiện tại chưa phải production release. Windows/iOS và background service/media notification không được mở rộng trong lượt này.

Hướng dẫn build và kiểm thử tiếp: [ANDROID_SETUP_GUIDE.md](ANDROID_SETUP_GUIDE.md).


