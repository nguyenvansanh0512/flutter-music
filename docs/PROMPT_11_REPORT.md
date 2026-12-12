# Prompt 11 — Final testing, security & performance

Ngày 11/12/2026. **PARTIALLY READY**. Web build và các đường đọc Admin đã xác minh; chưa đủ điều kiện READY FOR DEMO vì nghiệp vụ ghi/playback thật chưa nghiệm thu và Android còn blocker P1. Không deploy production.

## Baseline / môi trường

Baseline owner cung cấp: 183 Flutter PASS + 1 SKIP, migrations đến 010 đã áp dụng; không chạy lại SQL cloud. Các báo cáo cũ được dùng làm phạm vi regression và acceptance backlog.

- Flutter **3.47.5**, Dart **3.13.4**, Windows 11; SDK dùng absolute path vì Flutter/Dart chưa ở PATH. Chrome **158.0.8127.108**, Edge **158.0.4370.61**. [Doctor](prompt11-doctor.log), [devices](prompt11-devices.log), [emulators](prompt11-emulators.log), [resolved deps](prompt11-deps.log).
- Android SDK **36.0.0**, emulator Pixel_6a có cấu hình nhưng không chạy/kết nối. Thiếu cmdline-tools, license unknown. Android Studio bundled JDK **25.0.3** đã đọc version; wrapper khai báo **9.7.1**, AGP **7.3.0**, Kotlin **1.7.10** chưa được xác minh build cùng nhau.
- `settings.gradle` vẫn apply imperative `app_plugin_loader.gradle`; SDK hiện tại có exception từ chối đường này, còn Google Services Gradle của Firebase trong project Supabase. **APK/runtime BLOCKED**, chưa chạy build APK hoặc emulator vì toolchain chưa sẵn sàng. Không nâng SDK/Gradle/dependency hàng loạt. Hướng dẫn owner ở [checklist](FINAL_ACCEPTANCE_CHECKLIST.md).
- Windows desktop BLOCKED vì thiếu Visual Studio; generated Windows registrant chưa có decoder Windows được nghiệm thu. iOS chỉ source review, không build/run trên Windows, cần macOS/Xcode. Không triển khai background/notification mới.

## Lỗi và bản sửa có bằng chứng

| Mức | Phát hiện → xử lý / bằng chứng |
| --- | --- |
| P1 | Profile không theo dõi đổi owner, response cũ có thể hiện metadata phiên trước → listener/session fence/generation, reset khi logout, profile read kiểm tra owner sau await. Hai regression đổi User/logout đạt. Không phải phát hiện bypass RLS database. |
| P1 | Android release manifest thiếu INTERNET (debug manifest có) → thêm vào main manifest; có static regression, chưa PASS APK/runtime. |
| P2 | Unknown Auth exception đi ra UI nguyên văn → thông báo cố định; test payload/network chứa chuỗi nhạy cảm giả không bị forward. |
| P2 | Catalog/Profile/Favorites/Playlist reads và Admin authorization/media có thể chờ không giới hạn → timeout đường đọc, kiểm tra owner ở Favorites giữa các trang; timeout/retry mock đạt. Không tự thêm blind retry/cancellation cho mutations có commit chưa rõ. |
| P2 | Speed cũ còn sau resetSession, decoder mới 1x nhưng History tính theo speed trước → reset speed về 1; injected-clock regression kiểm tra đủ 5 giây wall-time sau đổi owner đạt. |
| P2 | `.env` đóng gói nguyên file, gồm ADMIN_EMAIL không cần cho client → giữ nguyên file gốc, chỉ bundle `.env.public` từ whitelist. Generator từ chối key secret/service_role, không in giá trị. App vẫn dùng dotenv/Supabase hiện có; không đổi cloud architecture. |
| P2 | Fixture 200% tràn Library grid 12px và Auth promo 118px → tăng card extent theo text scale và cho promo cuộn; toàn matrix fixture chạy lại đạt. |
| P2 | Queue getter dùng firstWhere cho từng ID O(n²) ở mỗi publish → index tạm theo entry ID, projection O(n), không thêm cache/state engine. Giữ order/duplicate IDs/snapshot immutable. |

Không phát hiện P0 trong phạm vi đã kiểm tra; không coi đó là chứng nhận bảo mật toàn sản phẩm. P1 Android Gradle vẫn OPEN. Xem [KNOWN_ISSUES.md](KNOWN_ISSUES.md) để phân biệt lỗi, blocker và nghiệp vụ chưa có bằng chứng.

## Verification trên source cuối

- `flutter analyze --no-pub`: **No issues found** ([log](prompt11-analyze.log)).
- `flutter test --no-pub`: **216 PASS, 1 SKIP** ([log](prompt11-test.log)). Giữ 183 regression, thêm 8 stability/session/read-timeout, 1 queue benchmark và 24 UI matrix tests. Live Chrome smoke opt-in vẫn SKIP, không đổi thành PASS.
- `flutter build web --no-pub`: **thành công**, Wasm dry run đạt, compile **93.7s** ([log](prompt11-build.log)). Đây là thời gian build, không phải startup app. Đã làm sạch riêng artifact build/web để không giữ asset `.env` cũ; không xóa dữ liệu nghiệp vụ.
- `git diff --check`: đạt. **13 Node config/Android manifest checks PASS** ([log](prompt11-public-config-test.log)). Generator được harden thêm sau build; đã chạy lại checks và xác nhận bytes `.env.public` không đổi. Không đổi Dart production source sau regression/build cuối.
- SQL/Edge source không sửa, không tạo migration mới. Không rerun toàn bộ SQL/Edge suites cũ; Flutter Edge mock regressions hiện có vẫn chạy, gồm 401/403/429/502/503/504/timeout/Retry-After/no direct fallback. Các PostgreSQL 010 checks của Prompt 10 là bằng chứng lịch sử, không ghi lại thành PASS cloud mới.

## Security / cloud smoke

- `.env`, `.env.public`, `.jamendo.local.json` đều Git ignored, không tracked. Frontend chỉ bundle 5 public config keys; key hiện tại là Supabase publishable, không service_role. Raw `.env` runtime **404**, public config **200**, không ADMIN_EMAIL trong public asset/bundle. Known local Jamendo Client ID không nằm trong main JS hoặc bundled config. [Scan](prompt11-security.json), [runtime](prompt11-runtime.json). Scan heuristic không thay thế audit mọi secret/OCR screenshot hoặc Git history.
- Review source: restrictive owner guards Favorites/Playlist/History giữ nguyên; RPC 006/009/010 có auth/owner hoặc is_admin, SECURITY DEFINER search_path rỗng và grants hạn chế. Edge xác minh phiên với Auth server trước quota/upstream, allowlist CORS, quota RPC fail closed. Admin không được ngoại lệ đọc dữ liệu User riêng tư. Không sửa RLS/deployment/cloud grants hoặc dùng project-owner/service-role để thử RLS.
- Cloud anonymous read-only: Auth settings/Songs schema 200, Songs không có rows công khai; is_admin=false; Favorites/Playlist/History/admin_users/Admin RPC 010 đều 401/42501. CORS localhost 204 đúng origin; Edge anonymous và invalid-session 401. [Chi tiết](prompt11-cloud.json).
- Sau đó tab IAB riêng khôi phục phiên Admin app thật: Overview và Songs RPC 010 hoạt động, search literal tiếng Việt/ký tự đặc biệt không lỗi; catalog rỗng; list root ba bucket đều thành công/rỗng; Local Charts empty có threshold 5; Health Auth/schema/Storage Available. Mở form, submit trống chỉ lỗi Title/Artist, không chọn file/ghi DB. [Live UI log](prompt11-live-ui.md).
- Anonymous get-bucket metadata trả NoSuchBucket; không kết luận bucket thiếu, vì Admin list root đã hoạt động. Size/MIME/public/settings vẫn cần owner kiểm tra Dashboard. Không kiểm thử hai User thật, authenticated Jamendo upstream/playback, upload hoặc mutation cloud. Không lấy token/mật khẩu hay điều khiển các cửa sổ Chrome owner đang dùng.
- Metadata budget **2/20**: hai probe Edge bị từ chối authentication, **0 successful upstream metadata calls**. Admin/Charts kiểm tra native rỗng không gọi Jamendo. Không giả lập lượt nghe, bật tracking, tạo account hoặc upload/xóa dữ liệu cloud.

## Performance và UI

Microbenchmark test VM, 300 queue entries / 300 reads, median 5 rounds: **67,393µs → 9,171µs** ở hai lượt đo, khoảng 7.3× cho riêng phép chiếu queue. [Trước](prompt11-queue-before.log), [sau](prompt11-focused.log). Không suy ra cải thiện tương đương cho FPS/startup/mobile; không dùng ngưỡng timing để làm assertion.

| Artifact | Trước | Sau |
| --- | ---: | ---: |
| main.dart.js | 3,767,204 B | 3,769,114 B |
| gzip bằng Node zlib | 1,119,004 B | 1,119,920 B |
| toàn build/web | 44,802,267 B | 44,804,244 B |

Code stability tăng khoảng 1.9 KB JS; không giảm bundle bằng cách bỏ tính năng. Chưa đo browser frame timing, memory, startup/Home/search/player latency thật. Native không có dữ liệu, không benchmark giả; anonymous REST timing trong log không được coi là benchmark User.

- 96 ảnh **fixture** tại [screenshots/prompt11](screenshots/prompt11), gồm Signin/Library/Full Player/Upload. Sáu viewport 320/390/768/1280/1440/1920; hai theme. Chữ 100/125/150/200% ở hai mobile widths, 200% ở các widths lớn, reduced motion. Source/fixture baseline còn kiểm tra các trang phụ, Admin/Queue/History/Stats.
- Đã xem trực quan ảnh đại diện Library 390/200% dark và Auth 1440/200% light, cùng các ảnh mobile/tablet/player/upload; xem live Admin Overview/Media trong IAB. Không đổi fixture thành screenshot Chrome thật; không lưu credential. Keyboard/focus được regression hỗ trợ, không tuyên bố WCAG, text scaling mọi màn hoặc thiết bị thật PASS toàn bộ.

## Bàn giao / Prompt 12

Runtime Edge mode được khởi động lại tại **http://127.0.0.1:5173/**, một web-server, không dev-direct/Client ID/Jamendo define file. HTTP **200**, tab smoke riêng đã đóng, server giữ chạy. Không commit/push, không deploy, không sửa `.env` gốc, không upgrade dependency.

**Trước run/build mới hoặc sau đổi cấu hình:** `node tool/prepare_public_env.cjs`. Chỉ public config được copy; không đưa ADMIN_EMAIL/server secrets vào asset. Generator cần Node (đã có trong môi trường kiểm thử).

Owner cần nghiệm thu A–M theo [FINAL_ACCEPTANCE_CHECKLIST.md](FINAL_ACCEPTANCE_CHECKLIST.md), trước tiên upload một bài được phép, native/LRC, persistence Favorites/Playlist/History và RLS hai User; kiểm tra bucket limits, logout khi phát và sleep timer hết giờ. Hoàn thiện Android toolchain/Plugin DSL và build/runtime trước khi coi đồ án đa nền tảng đã sẵn sàng.

Prompt 12 nên bắt đầu bằng xử lý các blocker này và thu bằng chứng nghiệm thu; chỉ sau đó mới Deployment & Handover. Không đồng nhất READY FOR DEMO với production-ready.
