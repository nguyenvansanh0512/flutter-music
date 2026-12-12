# Prompt 12 — Final acceptance, release & handover

Ngày 12/12/2026. **PARTIALLY READY — chưa production-ready**. Feature freeze, không thêm tính năng hoặc đổi kiến trúc/nhận diện. Kết quả build/signing được tách khỏi authenticated runtime và cloud acceptance.

## Nghiệm thu Android thực tế

- Owner tự đăng nhập User trên Pixel_6a Android 15/API 35; agent không nhập/đọc credential. Home hiển thị catalog Jamendo và cover thành công; Settings xác nhận **Record listening history OFF** trước playback.
- **PASS phạm vi smoke**: Wish You Were Here tải duration 4:30; Play có position 00:02 → 00:07; Pause giữ 00:07; Seek đến 01:46, Resume lên 01:47. Queue hiện đúng bài đang phát/up next, Mini Player đồng bộ khi chuyển Full Player/Queue.
- Next chọn **RED LIGHT**, cover/metadata và duration 3:10 tải được. Owner lần đầu báo không nghe được; kiểm tra Android không mute, volume media 5/15, app volume 50%, emulator không no-audio. Bật Play và để chạy lần nữa: **owner xác nhận nghe được RED LIGHT**, position đến 00:49/00:55; đã Pause sau smoke. Không kết luận lỗi source hoặc sửa audio khi chưa có bằng chứng.
- Log snapshot sau thử: 0 MissingPluginException, 0 Unhandled Exception, 0 lỗi AudioTrack/AudioSink/PlaybackException theo bộ lọc. Đây không phải chứng nhận mọi lifecycle PASS.
- **Blocker lifecycle chưa xác định**: cửa sổ emulator và adb device biến mất khi chuyển Library; owner xác nhận không đóng. Không thấy bằng chứng đủ để quy cho Flutter app; kiểm tra Windows event log không trả sự kiện crash qemu trong khoảng khảo sát. Đã mở lại cùng AVD, không Wipe Data/cài SDK/tạo emulator. Theo dõi log `prompt12-emulator.log`; trạng thái cuối được bổ sung khi bàn giao.
- Search/Explore/artist/album sau login, Previous/Shuffle/Repeat/Speed/Sleep Timer/logout/lock/offline và file picker chưa đủ bằng chứng trong lượt này. Native/LRC, Admin upload/edit, Favorites/Playlist/History writes, RLS hai User vẫn **MANUAL PENDING**; không tự ghi/xóa cloud hoặc tạo lượt nghe giả.
- Metadata budget: **2 thao tác metadata chủ động** (resolve bài đầu + Next), cộng **1 Home catalog do owner login**, thêm **1 Home catalog sau restart**, tổng ghi nhận **4/10 theo luồng source**, không có packet counter/gateway logs để chứng nhận tổng traffic. Không load more/search/refresh tự động để thử quota; audio/cover không tính metadata. Không tuyên bố cloud quota/isolation PASS.
- Android smoke dùng app debug đã cài từ 11.1; không coi là runtime của APK release cuối hoặc ARM thật.

## Chuẩn hóa source / nhận diện

- README cũ chứa hướng dẫn credentials Admin mặc định, schema/Storage policies lỗi thời, remote clone sai và phần lặp → thay bằng fresh-clone/run/build hiện tại, liên kết migration/Admin/Edge an toàn. Không còn hướng dẫn password trong .env.
- Đã xác minh không có import/reference thực thi trong lib/test/tool cho form backup, AppImages/AppVectors và asset paths cũ → bỏ `add_edit_song_backup.dart`, hai constants và 10 ảnh/vector cũ, bỏ hai asset directories khỏi pubspec. Giữ fonts, active wordmark, tests/migrations/tài liệu lịch sử. Không đổi UI.
- `.gitignore` bổ sung env variants (ngoại trừ .env.example), APK/AAB, keystore/key.properties và Supabase temp/branches. `.env.example` hiện đã đúng public-only nên giữ nguyên nội dung trong lượt này.
- Secret scan phát hiện một giá trị cá nhân trong `docs/PROMPT_01_1_REPORT.md`; che bằng placeholder, giữ phần kết quả lịch sử. Không in giá trị ra tool/report.
- Giữ tên UI Spotify, package spotify, label/web identity và `com.example.spotify`. Logo đang render là graphic_eq + wordmark; icon cũ chưa chuẩn hóa. Đề xuất **Mây Nhạc**, chưa chọn/tra cứu trùng tên và chưa rename. Chi tiết [bàn giao](PROJECT_HANDOVER.md).
- Fresh-clone runbook/lockfile/public generator đã rà soát; chưa clone máy sạch và tạo Supabase project mới, không ghi PASS cho việc đó.

## Build và regression trên source cuối

Dung lượng trước build C **52,88 GB**, E **28,39 GB**, đủ bắt đầu. Không xóa dữ liệu cá nhân/cache chung.

| Hạng mục | Kết quả |
| --- | --- |
| Public config generator | PASS; .env gốc không sửa, chỉ whitelist 5 public fields |
| Flutter analyze --no-pub | PASS, 70,3 giây; lần đầu bị dừng vì không tiến triển/log trống, chạy lại verbose đạt |
| Flutter test --no-pub | **216 PASS, 1 SKIP**, 77 giây; live smoke opt-in giữ nguyên SKIP |
| Web build --no-pub | PASS, 153,4 giây; Wasm dry run đạt |
| Android release-mode build | PASS, lần đầu 593,1 giây; debug signing, không production release |
| 13 Node + 14 Android source checks | PASS, giữ toàn bộ regression |
| Git diff --check | PASS, exit 0 sau chuẩn hóa EOF; build được kiểm tra lại bên dưới |

Logs local `docs/prompt12-*.log` Git ignored. Không commit generated/cache/build/logs. Artifact và signing được xác minh ở phần kết quả đóng gói; **Gradle đang signingConfigs.debug**, không tự tạo keystore, không coi APK release mode là production release.

## Security / deploy / Git

Source + Web known-value/heuristic scan có báo cáo JSON riêng; không thay thế full audit, Git history/index review hoặc OCR screenshot. `.env`, `.env.public`, local Jamendo config và signing artifacts Git ignored; chưa có forbidden tracked artifacts trong scan. APK release AOT/libapp.so đã được quét riêng sau build, không thấy known-value credential trong phạm vi kiểm tra.

Chưa có domain/hosting production được owner chọn. Web root/imperative Navigator được source review, không hứa deep-link routes. HTTPS/domain actual, Supabase Site URL/redirect URLs và Edge CORS **MANUAL PENDING** vì không có quyền/config domain được cung cấp. Không tự thay Dashboard/deploy hoặc nới RLS; [Deployment guide](DEPLOYMENT_GUIDE.md) có bước owner thực hiện.

Origin thực tế `https://github.com/nguyenvansanh0512/flutter-music.git`, branch `main`; working tree chứa thay đổi tích lũy 01–12. [File inventory](prompt12-git-files.txt). Đã chuẩn bị commit message và push branch `codex/final-handover` trong guide, **chưa stage/commit/push/tạo branch**.

## Tài liệu và còn lại

Đã chuẩn hóa README, tạo [PROJECT_HANDOVER](PROJECT_HANDOVER.md), [ARCHITECTURE](ARCHITECTURE.md), [DEPLOYMENT_GUIDE](DEPLOYMENT_GUIDE.md), [DEMO_SCRIPT](DEMO_SCRIPT.md) và báo cáo này; cập nhật Known issues/Final acceptance theo bằng chứng mới. Không sao chép toàn bộ báo cáo cũ.

Trước public release: owner chốt brand/domain/signing, nghiệm thu cloud writes/native/LRC/RLS và xác minh lifecycle emulator/thiết bị. Web build PASS và audio smoke PASS không tự giải quyết các mục này.

## Kết quả đóng gói và runtime bổ sung

- APK release build đầu: **60.706.455 bytes**, SHA-256 `d430b92d9446d0bd9e6e2a01ca09675a65f9e0d39b9502dde6aac4fa0144be9f`. ARM64/ARMv7/x86_64 engine đầy đủ, min SDK 24, target/compile 36, applicationId/MainActivity giữ nguyên. apksigner verify **exit 0/v2**, DN **CN=Android Debug**; production signing **BLOCKED**, không tự tạo keystore. Không cài đè APK release lên phiên owner.
- Artifact config scan mở cả AOT `lib/*/libapp.so`: không raw .env, chỉ 5 public fields, không thấy Admin identity/Jamendo Client ID đã biết. [APK scan](prompt12-apk-inspection.json). Scan không phải chứng nhận mọi secret hoặc runtime release.
- Web scan: **47 files, 44.391.430 bytes**, main JS 3.769.114 bytes; không privileged token/known Jamendo ID/Admin identity trong phạm vi quét. [Web security](prompt12-web-security.json). `.env` local còn ADMIN_EMAIL nhưng generator không copy vào client, giữ nguyên file gốc.
- Phục vụ **Web release artifact** bằng static loopback server, HTTP root 200/public asset 200/raw env 404. IAB mở được Admin Overview từ phiên có sẵn, các aggregate hiện 0; không upload/CRUD. Không phải deployment HTTPS/domain PASS. [HTTP smoke](prompt12-web-runtime.json).
- Sau emulator restart: Digital Wellbeing và System UI báo ANR, đã chọn Wait. Không có bằng chứng để sửa Dart/Gradle theo suy đoán. Khi hệ thống phản hồi lại, mở app đã cài: Supabase init thành công, User session tự khôi phục về Home/Jamendo, **Library và Profile/Liked Songs đọc empty state thành công**, không cần nhập mật khẩu lại. Không có dữ liệu native/playlist/favorites để nghiệm thu mutation/persistence đa nguồn.
- Emulator/session được giữ chạy, audio đã Pause, không tự phát tiếp để tiêu request. Lifecycle vẫn OPEN vì đã có emulator tự thoát/ANR, dù khôi phục thành công. Không Wipe Data hoặc reset user state.
- Tạo Web ZIP và checksum/manifest tại `build/handover/`, chỉ artifacts, không repo/.env gốc. ZIP kiểm tra CRC và đủ index/public asset, có cảnh báo internal-demo/debug-signing. Số cuối và hash: [artifact manifest](prompt12-artifacts.json). Các build/artifact local được Git ignore.
- Sau diff check đã bỏ blank line dư EOF trong pubspec/web index (không đổi Dart logic), chạy lại hai build để xác nhận artifacts cuối. Build cuối PASS: Web 157,8 giây, APK release 35,8 giây. SHA APK giữ nguyên; ZIP cuối 15.208.097 bytes, SHA-256 `c06b42f7fca41e7e0343d61c3dd5df2eee03ea97861e0f257971fbc2327a11b6`. Không đổi Dart logic sau analyze/test. Runtime cuối: Web HTTP 200, emulator-5554 device, app PID 5111. C còn 52,85 GB/E 27,38 GB sau build.

- Secret/source scan cuối: không findings trong 1.135 files inventory, không forbidden tracked artifacts; .env/config/signing/build ignore checks đạt. Đã che thông tin cá nhân lịch sử, không sửa .env. Git diff --check cuối exit 0. Scan không thay thế owner review screenshot/Git history. Runtime Web release đang hiển thị Admin Overview; Android đang ở Profile/Liked Songs, không phát nhạc.

