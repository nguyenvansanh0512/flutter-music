# Prompt 04 — PARTIALLY READY

Ngày 10/12/2026. Đã triển khai code và kiểm thử offline. **Chưa chạy migration 004, cấu hình Secrets hoặc deploy Edge Function trên cloud. Chưa PASS tích hợp production.** Demo local vẫn dùng dev direct rõ ràng.

## Kiến trúc trước/sau và audit

Trước: JamendoApiService gọi Tracks trực tiếp, Client ID truyền qua dart-define. Các đường gọi gồm Home popular/Search, Favorites batch và Player lấy metadata mới theo ID; tất cả đều hội tụ tại service này. Đã đối chiếu config/model/repository/usecase/Cubit/DI, Supabase config, Favorites và Player; không viết lại domain hoặc nhạc Supabase.

Sau: mặc định service invoke Supabase Function music-catalog với session hiện có. Function xác minh Auth, kiểm quota, gọi duy nhất Tracks metadata; audio vẫn phát trực tiếp bằng just_audio. Production loại bỏ cả Client ID và nhánh metadata direct. Debug chỉ direct khi JAMENDO_DEV_DIRECT=true; constructor nhận clientId là seam explicit cho regression test cũ, cũng bị vô hiệu ở release. Không fallback khi Edge lỗi.

## Chức năng và giới hạn

- Operations popular/search/track/batch/new_releases/genre; hai operation cuối chỉ là endpoint, không thêm tab hoặc redesign UI. Input allowlist theo operation; giới hạn query 120, limit 50, offset 1000, batch 50, body 4KiB; không nhận upstream URL hay tùy chọn tùy ý. Order/tags theo [Tracks docs](https://developer.jamendo.com/v3.0/tracks).
- Auth `/auth/v1/user` xác minh token; không tin payload JWT tự decode. Anonymous/missing/invalid session bị chặn. CORS origin allowlist, OPTIONS riêng, timeout, no-store, allowlist response fields, lỗi chuẩn hóa; không log raw exception/credential. Không dùng service_role hoặc Client Secret. Cấu hình gateway và lý do verify_jwt=false có trong hướng dẫn [Supabase Auth](https://supabase.com/docs/guides/functions/auth-legacy-jwt) và [migration API keys](https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys).
- RPC quota transaction/row lock theo auth.uid(): 60 tổng/phút, trong đó 12 search/phút. Đây là lựa chọn đồ án, không phải quota Jamendo. DB dùng chung cho các instance; không tuyên bố đã đo multi-instance cloud hoặc có cap tổng tài khoản. User không đọc/sửa/reset bảng; không có user_id từ request. Mỗi request hợp lệ tiêu quota kể cả khi dedup upstream. RPC lỗi/migration thiếu fail closed.
- Dedup chỉ trong lúc cùng request đang chạy: Flutter dùng chung DI service, key gồm phiên + tham số chuẩn; server dedup theo verified user + params trong cùng instance. Không tuyên bố dedup giữa mọi instance. Không cache metadata dài hạn; Player vẫn refresh sau khi request trước hoàn tất.
- Search chỉ gửi khi Enter/bấm Search nên không request mỗi keystroke; Cubit bỏ kết quả cũ và chặn double submit khi đang tải. Home rebuild giữ Cubit. Load more 20 bài/lượt, giữ kết quả trước khi lỗi; Favorites batch vẫn 50 và giữ identity/native FK/attribution/license. 429 có Retry-After/error.retry_after, Flutter chặn retry cùng phiên trong thời gian đó, không retry tự động.
- Đối chiếu [Terms §3.3/§4](https://devportal.jamendo.com/api_terms_of_use): không có số quota tài khoản chung được xác nhận từ tài liệu; người sở hữu kiểm tra quota/thoả thuận của mình trước public launch. Không tải/catalog-copy hoặc lưu media Jamendo, giữ credit/link/license. State metadata chỉ trong phiên và request đang chạy.

## File thay đổi trong Prompt 04

- supabase/functions/music-catalog/index.ts, handler.ts; supabase/config.toml.
- supabase/migrations/004_music_catalog_quota.sql: bảng bộ đếm riêng và RPC; không sửa schema Songs/Favorites hiện có.
- lib/core/config/jamendo_config.dart; lib/data/services/jamendo_api_service.dart.
- Jamendo repository + interface phân trang riêng, GetJamendoTracksUseCase, Jamendo Cubit/state/Discover (Load more). Giữ chữ ký cũ để regression/fakes hiện có tương thích.
- test/jamendo_edge_test.dart; test/sql/music_catalog_test.mjs; test/sql/quota_004_test.cjs.
- docs/JAMENDO_EDGE_FUNCTION_SETUP.md và báo cáo này. Không thay .env/.jamendo.local.json, không đổi dependency, không commit/push. Thay đổi có sẵn từ các Prompt trước được giữ nguyên.

## Kiểm thử Edge Function

PASS **10 bài mock Fetch** qua Node 22 chạy TS strip-types. Bao phủ operations/params, valid request, missing/invalid/anonymous auth, OPTIONS/CORS, method, JSON/body lớn, thiếu Secret, quota unavailable, quota/upstream 429 + Retry-After, timeout, 5xx, JSON/API/ID lỗi, metadata tùy chọn thiếu, response không lộ credential và dedup in-flight. Không gọi Jamendo thật trong bộ test, không có Deno/Supabase CLI runtime ở môi trường này; chưa type-check/run entrypoint trên Deno hoặc gateway thật.

PASS **22 kiểm tra PostgreSQL/PGlite** cho migration 004: chạy lại, quyền anon/auth không phiên, search/total cap, User không đọc/sửa counters, hai User độc lập, reset cửa sổ hết hạn. Dùng database tạm/stub Auth, không ghi cloud; chưa stress concurrency hoặc chứng minh giới hạn vận hành cloud. 27 checks của migration 003 là baseline, không chạy lại.

## Flutter analyze

PASS `flutter analyze --no-pub`: No issues found trên source cuối.

## Flutter test

PASS `flutter test --no-pub`: **59 PASS, 1 SKIP**; giữ toàn bộ 50 regression và file live Chrome smoke, thêm 9 test. Test mới: default Edge/session, operations/batch/page, dedup và refresh metadata, session isolation, error/no fallback/429 cooldown, missing Secret/quota, timeout/response thiếu, invalid params và pagination. Favorites đa nguồn tiếp tục qua regression mock; không PASS nghiệp vụ ghi cloud.

Trong phát triển đã sửa lỗi callback cleanup trả về chính Future đang chờ; test dedup/refresh đã đạt. Một lần dart fix chạy chồng chỉnh file gây lỗi cú pháp; đã dừng, sửa đúng phần transport, chạy analyze/test/build trên source cuối. Không còn lỗi kiểm tra cuối.

## Flutter build web và production bundle

PASS build release cuối, 107,5s: `flutter build web --no-pub --dart-define-from-file=.jamendo.local.json --dart-define=JAMENDO_DEV_DIRECT=true`. Cố ý cung cấp config dev để kiểm tra release không bật direct; lệnh production thông thường không cần file config Jamendo.

PASS scan UTF-8 toàn bộ file build/web bằng giá trị Client ID đọc trong bộ nhớ, chỉ in số đếm: **0 file chứa giá trị đó**. main.dart.js không có hostname api.jamendo.com, có music-catalog. Không in credential hoặc nội dung bundle ra báo cáo. Đây là kiểm tra artifact vừa build, không chứng minh deployment đang phục vụ artifact ấy.

## Runtime

Chrome debug đang chạy http://127.0.0.1:5173/ với `.jamendo.local.json` hiện có và `JAMENDO_DEV_DIRECT=true`. HTTP 200, Supabase init completed; đã quan sát Home và catalog Jamendo/cover/attribution hiển thị. Không nghiệm thu lại Play/Pause bằng tai hoặc toàn bộ live smoke trong lượt này; live smoke mặc định SKIP, kết quả Prompt 03.1 vẫn là baseline. Không bấm tim/upload/xóa dữ liệu thật.

## Deploy, blocker và thao tác tiếp theo

Làm theo [JAMENDO_EDGE_FUNCTION_SETUP.md](JAMENDO_EDGE_FUNCTION_SETUP.md): chạy 004 bằng SQL Editor, cấu hình JAMENDO_CLIENT_ID và MUSIC_CATALOG_ORIGINS trong Secrets, deploy cả hai file function với gateway legacy JWT check tắt và handler Auth giữ nguyên. Agent chưa thay đổi project Supabase thật. Sau deploy chạy Flutter không flag dev direct hoặc Client ID.

Chưa kiểm thử thật: gateway/Auth User hợp lệ, quota nhiều instance, 429 thực tế, Edge Home/Search/batch/Profile, tim/bỏ tim sau reload, Player stream refresh/tua/Pause và hồi quy Admin/native. Cần người dùng tự đăng nhập/ghi dữ liệu qua UI; không gửi mật khẩu hoặc key cho agent. Không báo production PASS trước các bước này.

Đề xuất Prompt 05: nghiệm thu deployment Edge thật với hai User, quota và network request, rồi chỉ sửa lỗi có bằng chứng; chưa mở rộng player/playlist/AI/API mới.
