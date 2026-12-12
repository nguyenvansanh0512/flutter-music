# Android — project compatibility và chạy demo

Môi trường owner đã chuẩn bị: Flutter 3.47.5/Dart 3.13.4, Android toolchain doctor đạt, JDK Android Studio 25.0.3, Pixel_6a Android 15/API 35 tại `emulator-5554`. Không cần tạo emulator, Wipe Data, cài lại SDK hoặc chạy lại migration.

## Cấu hình project

Project tạm tạo bằng SDK hiện tại tại `.dart_tool/android_compat_probe` cung cấp bộ tham chiếu: AGP 9.1.0, Kotlin 2.4.0, Gradle 9.3.1. Project chính dùng Plugin DSL, Java/Kotlin target 17, applicationId/namespace `com.example.spotify`, MainActivity giữ nguyên. Firebase/Google Services Gradle cũ đã gỡ vì không còn Firebase trong Dart/dependencies.

`android.newDsl=false` và `android.builtInKotlin=false` là compatibility flags do template SDK sinh cho plugin hiện tại. Chúng không bỏ qua kiểm tra phiên bản dependency. `audio_session` và `shared_preferences_android` còn cảnh báo KGP legacy; ghi nhận để migrate có kiểm soát về sau, không nâng package hàng loạt trong lượt này.

Source plugin ở ổ C và project ở ổ E từng gây `different roots` khi Kotlin ghi incremental cache. Project đặt `kotlin.incremental=false` để biên dịch bình thường không dùng incremental cache. Không sửa source/package cache/SDK, không dùng ignore-validation flag.

`file_picker` 8.3.7 khai báo compile SDK 34 trong module, trong khi AAR lifecycle đã resolve yêu cầu 36. Root Gradle chỉ override `file_picker.android.compileSdk = 36`; giữ dependency validation và phiên bản package hiện tại. APK build/install thành công xác minh bản sửa này; mở/cancel picker thực tế vẫn cần phiên Admin.

Tham khảo: [Flutter Plugin DSL](https://docs.flutter.dev/release/breaking-changes/flutter-gradle-plugin-apply), [Kotlin compatibility](https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-app-developers).

## Build / chạy

Chạy từ repository trong PowerShell:

```powershell
$flutter = 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat'
node tool/prepare_public_env.cjs
if ($LASTEXITCODE -ne 0) { throw 'Public configuration preparation failed' }
& $flutter devices
& $flutter build apk --debug --no-pub
& $flutter run --no-pub -d emulator-5554
```

APK dự kiến: `build/app/outputs/flutter-apk/app-debug.apk`; kết quả thực tế, size và ABI xem [Prompt 11.1 report](PROMPT_11_1_REPORT.md). Không coi file tồn tại đơn thuần là runtime PASS. APK debug không phải bản phát hành production, release signing vẫn chưa được bàn giao.

Kiểm tra artifact/config cục bộ:

```powershell
node test/support/public_env_test.cjs
node test/support/android_compat_test.cjs
python test/support/inspect_android_apk.py
```

Giữ `.env` gốc local. App chỉ đóng gói `.env.public` đã lọc public keys/buckets; không dùng service_role, raw `.env`, Jamendo Client ID hoặc dev-direct flags. Không gửi token/password để nhờ kiểm tra.

## Đăng nhập và smoke test

Owner tự nhập tài khoản trên emulator. Trước playback smoke, kiểm tra **Record listening history đang tắt** nếu chưa muốn ghi dữ liệu cloud. Agent không bật recording, upload nhạc, thêm/bỏ Favorites/Playlist hoặc xóa dữ liệu thật.

Sau khi đăng nhập: Home → Play một bài Jamendo → Pause/Resume/Seek → mở Full Player, Queue → quay về Mini Player và chuyển trang. Thử theme/keyboard/Back/SafeArea, volume/speed và Sleep Timer. Metadata vẫn qua Edge Function; audio trực tiếp từ HTTPS stream, không qua Edge. Decoder position tăng chỉ chứng minh decoder hoạt động, không tự chứng minh đã nghe được bằng tai.

Kiểm tra khi đổi app/khóa màn hình/quay lại/mất mạng/logout bằng thao tác của owner hoặc phiên được phép. Không mặc định có background service, media notification hoặc lock-screen controls.

File picker/Admin: owner login Admin rồi mở Upload Center. Có thể thử validation và mở/cancel picker; chỉ chọn/lưu/upload file khi owner chủ động muốn tạo dữ liệu. Dùng bài có quyền theo [hướng dẫn upload](ADMIN_MUSIC_UPLOAD_GUIDE.md), kiểm tra native/LRC và tham chiếu sau Edit.

Các nghiệp vụ ghi, RLS hai User và persistence tiếp tục theo [FINAL_ACCEPTANCE_CHECKLIST.md](FINAL_ACCEPTANCE_CHECKLIST.md). Không đánh dấu PASS thay cho owner.

## Lỗi thường gặp

- Imperative loader: dùng Plugin DSL của project hiện tại, không gọi `app_plugin_loader.gradle` bằng `apply from`.
- Cross-drive Kotlin cache: giữ `kotlin.incremental=false`; không patch SDK/pub cache.
- AAR metadata yêu cầu SDK 36: giữ override riêng module `file_picker` trong root Gradle; không tắt dependency validation.
- Build chậm lần đầu: Gradle chuẩn bị dependencies/transforms; theo dõi dung lượng C/E, không xóa cache chung hoặc dừng tiến trình owner tùy tiện.
- Không có thiết bị: kiểm tra `flutter devices`; chọn đúng Pixel_6a đã có, không tự Wipe Data.
- Không có catalog khi chưa đăng nhập: Edge yêu cầu phiên User hợp lệ; không fallback direct API.
- Không phát được audio: giữ network HTTPS và kiểm tra INTERNET trong APK; lấy mã lỗi đã che URL/token. Không nới cleartext toàn ứng dụng chỉ để che lỗi.

## Kết quả release-mode Prompt 12

`flutter build apk --release --no-pub` đã build được APK 60.706.455 bytes, engine ARM64/ARMv7/x86_64, min SDK 24/target 36. `apksigner` xác nhận **Android Debug certificate**: chỉ internal demo, chưa production signing. Không tự tạo keystore. Xem [Prompt 12](PROMPT_12_REPORT.md), [Deployment guide](DEPLOYMENT_GUIDE.md), [artifact manifest](prompt12-artifacts.json).

Owner đã xác nhận nghe Jamendo trên Pixel_6a; User session khôi phục và Library/Profile empty state mở được. Emulator từng tự thoát và có System UI/Digital Wellbeing ANR sau restart, chưa rõ root cause; không coi lifecycle PASS hoặc Wipe Data để che lỗi. Native/LRC/cloud writes/RLS vẫn theo checklist.
