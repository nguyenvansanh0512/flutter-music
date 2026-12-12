# Bàn giao đồ án — Flutter Music

Ngày 12/12/2026. Trạng thái **PARTIALLY READY**, chưa production-ready. Source triển khai đầy đủ phạm vi feature freeze; mức nghiệm thu từng phần xem [Prompt 12](PROMPT_12_REPORT.md) và [Final acceptance](FINAL_ACCEPTANCE_CHECKLIST.md).

## Thành phần bàn giao

- Source Flutter, `pubspec.lock`, public config generator và `.env.example`; không kèm .env/credentials.
- Database setup + migrations 003/004/006/007/009/010, VERIFY và regression giữ nguyên. Existing project đã đến 010, không chạy lại.
- Edge `music-catalog` gồm index.ts + handler.ts, cấu hình JWT handler/CORS/quota hiện có; Jamendo Client ID chỉ ở Edge Secrets.
- Web output `build/web/` và Android output trong `build/app/outputs/flutter-apk/` là artifacts local, Git ignored. Kết quả build/hash/signing ghi trong báo cáo; không suy release mode thành production signing.
- Tài liệu [kiến trúc](ARCHITECTURE.md), [Android](ANDROID_SETUP_GUIDE.md), [deploy/Git](DEPLOYMENT_GUIDE.md), [demo](DEMO_SCRIPT.md), [Admin upload](ADMIN_MUSIC_UPLOAD_GUIDE.md).

## Thiết lập và vận hành

Fresh clone theo [README](../README.md): Flutter 3.47.5, Dart 3.13.4, Node, pub get từ lockfile, copy .env.example chỉ khi chưa có .env, điền public URL/key/buckets, generator rồi run/build. Không truyền Jamendo Client ID hoặc dev-direct. Admin membership quản lý ở admin_users, không có mật khẩu mặc định/client email bypass.

Project mới hoàn toàn: owner review `database_setup.sql`, verify baseline rồi theo thứ tự migrations **003 → 004 → 006 → 007 → 009 → 010** và VERIFY tương ứng trong docs. Các số bị thiếu là lịch sử prompt, không tạo migration giả. Đọc riêng hướng dẫn từng migration và Edge setup; backup/kiểm tra đúng project trước mọi thay đổi. Agent không áp dụng SQL trong bàn giao.

Chạy Web `127.0.0.1:5173` và Android theo README; giữ emulator hiện có, không Wipe Data. Kiểm thử 216 regression + live smoke opt-in, 13 public config checks + 14 Android checks; log cuối xem report. Người nhận cần có quyền tài khoản Supabase/hosting/keystore của owner qua kênh bảo mật riêng, không qua Git/chat này.

## Nhận diện

Hiện UI wordmark Spotify với biểu tượng graphic_eq tự render; pubspec package spotify, Web title/manifest và Android label spotify, applicationId/namespace com.example.spotify, MainActivity giữ nguyên. Icon launcher/Web còn của project hiện tại, chưa được nghiệm thu nhận diện riêng. SVG Spotify và ảnh/pattern cũ không còn references đã loại khỏi asset bundle; không đổi logo đang render.

Đề xuất **Mây Nhạc**, lựa chọn khác **Giai Điệu** hoặc **Echo Garden**. Owner chưa chọn; các tên chưa được tra cứu quyền/trùng tên. Cần chốt display name/logo/icon/domain và applicationId trước public distribution. Chưa tự rename package/imports/app identity.

## Checklist nhận bàn giao

- [ ] Owner review Git inventory/diff, secret scan và screenshot, chọn commit/push.
- [ ] Owner chọn tên/nhận diện, domain HTTPS và production signing; kiểm tra certificate trước phân phối.
- [ ] Nghiệm thu native audio/LRC và Admin upload/edit trên cloud bằng dữ liệu có quyền.
- [ ] Favorites/Playlist CRUD/reorder/reload, History/Stats opt-in, RLS User A/B/Admin theo checklist.
- [ ] Sleep Timer hết giờ thật, logout khi phát, offline/lock/background/lifecycle trên thiết bị; không mặc định có media service.
- [ ] Domain Auth redirect/CORS và fresh-browser callback email được kiểm tra thực tế.
- [ ] Owner kiểm tra bucket MIME/size/public/policies; không nới RLS hoặc tự cleanup staged files.

Không điền PASS thay owner. Regression fixture, build, decoder progression, âm thanh owner xác nhận và cloud mutation acceptance là các loại bằng chứng riêng.
