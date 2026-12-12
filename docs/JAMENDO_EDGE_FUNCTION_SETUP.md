# Triển khai music-catalog

## Trạng thái và kiến trúc

Chưa deploy cloud hoặc chạy migration 004. Production mặc định: Flutter → Supabase Functions music-catalog → Jamendo metadata. Audio/cover tiếp tục đi trực tiếp từ URL hợp lệ; không proxy audio, không sao chép catalog/media vào DB/Storage. Functions dùng Supabase Auth `/auth/v1/user` để xác minh JWT và lấy User; không tin JWT chỉ decode. Không dùng service_role hoặc Jamendo Client Secret.

Đã đối chiếu [Supabase Auth](https://supabase.com/docs/guides/functions/auth-legacy-jwt), [cấu hình JWT mới](https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys) và [Secrets](https://supabase.com/docs/guides/functions/secrets). `verify_jwt=false` chỉ tắt bước kiểm tra legacy ở gateway; handler vẫn bắt buộc xác minh Auth trước mọi metadata request. Không thay bằng handler không có bước này.

## Thứ tự triển khai do bạn thực hiện

1. SQL Editor, đúng project, quyền postgres: chạy toàn bộ `supabase/migrations/004_music_catalog_quota.sql`. Không chạy lại setup hoặc migration 003. Bảng mới chỉ chứa bộ đếm theo User; không sửa Songs/Favorites. Có transaction, chạy lại được, không xóa dữ liệu. Kiểm tra:

```sql
select to_regclass('public.music_catalog_quota');
select to_regprocedure('public.consume_music_catalog_quota(boolean)');
select has_function_privilege('authenticated','public.consume_music_catalog_quota(boolean)','EXECUTE') as authenticated_ok,
       has_function_privilege('anon','public.consume_music_catalog_quota(boolean)','EXECUTE') as anon_must_be_false;
select relrowsecurity from pg_class where oid=to_regclass('public.music_catalog_quota');
```

2. Dashboard → Edge Functions → Secrets: thêm `JAMENDO_CLIENT_ID` bằng ID hiện có của bạn và `MUSIC_CATALOG_ORIGINS` là danh sách origin chính xác phân cách bằng dấu phẩy, ví dụ `http://127.0.0.1:5173,https://your-app.example`. Origin không gồm path hoặc dấu `/` cuối. Không gửi giá trị cho agent. Không cần Client Secret. Runtime Supabase cấp SUPABASE_URL/SUPABASE_ANON_KEY; nếu project không có legacy anon key, đặt `MUSIC_CATALOG_PUBLISHABLE_KEY` bằng publishable key của cùng project. Không dùng secret/service_role key ở biến này.
3. Deploy theo một trong hai cách:
   - CLI đã cài chính thức: tự đăng nhập CLI, từ repo chạy `supabase functions deploy music-catalog --project-ref <project-ref> --no-verify-jwt`. Repo có config function, index.ts và handler.ts. Không cần chạy `supabase db push` vì bạn đã chạy SQL thủ công.
   - Dashboard tạo function tên `music-catalog`, đưa **cả** index.ts và handler.ts đúng cấu trúc cùng thư mục, deploy; tắt lựa chọn gateway **Verify JWT with legacy secret** vì handler xác minh qua Auth. Nếu editor chỉ hỗ trợ một file, dùng CLI thay vì bỏ import/logic handler.
4. Đăng nhập User trên Flutter, chạy **Edge mode** (không truyền Client ID/dev direct):

```powershell
& 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat' run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173
```

5. Trong Browser Network, request phải tới `/functions/v1/music-catalog`, không gọi trực tiếp `api.jamendo.com`. Audio vẫn đi tới stream Jamendo. Không sao chép JWT/headers vào báo cáo. Request sau đăng nhập: POST JSON `{"operation":"popular","limit":20,"offset":0}`. Response 200 có headers success/0 và results. Không đăng nhập/token sai phải 401; origin không cho phép 403. OPTIONS không cần JWT và trả 204 với origin hợp lệ.
6. Tự kiểm tra Home, Search, Load more, tim → Profile → reload → bỏ tim, phát/tua/Pause, khôi phục phiên và nhạc Supabase/Admin. Agent chưa thực hiện thao tác ghi cloud. Kiểm tra hai User tách biệt. Không dùng demo direct làm bằng chứng production PASS.

## Operations và giới hạn của ứng dụng

| operation | Tham số |
|---|---|
| popular | limit 1–50, offset 0–1000 (mặc định 20/0) |
| search | query 1–120 ký tự sau trim, limit/offset như trên |
| track | id chuỗi số dương chuẩn, tối đa 20 chữ số |
| batch | ids 1–50 ID; loại trùng, chuẩn hóa thứ tự |
| new_releases | limit/offset, order releasedate_desc |
| genre | genre chữ thường a–z, 2–24 ký tự; tags filter, limit/offset |
| artists / albums | Danh sách nghệ sĩ/album, limit 1–50, offset 0–1000 |
| artist / album | id dương chuẩn, lấy một thực thể |
| artist_tracks / artist_albums | id nghệ sĩ, limit/offset |
| album_tracks | id album, limit/offset trang track (mặc định 20/0) |
| search_artists / search_albums | query 1–120 ký tự, limit/offset; tính search quota |

Prompt 07 đã nối new_releases/genre vào Explore UI. Không nhận URL upstream, endpoint, order, audioformat hoặc client_id từ frontend. Chỉ allowlist cố định `/v3.0/tracks/`, `/artists/`, `/albums/`, `/albums/tracks/`; không theo redirect. Artist albums dùng albums lọc artist_id để tránh thêm một parser nested khác. Body tối đa 4KiB; upstream JSON tối đa 1MiB. Chỉ trả metadata cần thiết, có artist_id/album_id/position; không trả credential, download/ZIP hoặc payload tùy ý.

Album tracks lấy đúng một album, tối đa 1000 track metadata trong giới hạn byte, sắp theo position thật rồi trả một trang. Track thiếu position giữ thứ tự nguồn, không phát sinh số thứ tự. Không cache album lâu dài hoặc tải audio; mỗi trang là request có quota, chỉ dedup khi đang chạy. Response bổ sung has_more, tương thích client cũ vốn bỏ qua trường này. Album không tồn tại trả danh sách rỗng.

Sau thay đổi Prompt 07, owner redeploy **cả index.ts và handler.ts** như bước deploy ở trên. Giữ function name, Secret, origin và xác thực hiện có; không chạy migration 004 lại. Đường popular/search/track/batch cũ giữ nguyên. Flutter gặp 400 cho operation mới trên deployment cũ sẽ báo cần redeploy, không chuyển sang direct API. Không xem đây là đã deploy thành công trước nghiệm thu cloud.

Auth timeout 5s, quota RPC 5s, upstream 8s; Flutter có timeout riêng 15s. Không auto retry. 429 trả Retry-After và error.retry_after, Flutter khóa retry cùng phiên trong thời gian đó; sau đó người dùng retry thủ công. Upstream Retry-After giới hạn 1–3600s; không có header hợp lệ dùng 60s. CORS không thay thế xác thực.

## Quota và điều khoản

RPC khóa hàng User trong PostgreSQL; chính sách ứng dụng là **60 metadata requests/phút/User**, trong đó **12 search/phút/User**, fixed window bắt đầu từ request đầu. search, search_artists và search_albums đều tính search quota. All search có thể cần ba request Jamendo khi người dùng submit; không gọi mỗi keystroke. Mỗi request hợp lệ tiêu quota kể cả khi cùng upstream được gộp. User không đọc/sửa bảng, không truyền user_id hoặc tự reset. RPC chỉ consume quota của auth.uid(). Migration thiếu/RPC lỗi → 503 fail closed. Một hàng/User; không lưu query, token hoặc media. Xóa tài khoản cascade bộ đếm theo FK. Không có job xóa dữ liệu.

Đây là giới hạn ứng dụng dùng chung qua DB giữa các instance, **không phải quota Jamendo được xác nhận hoặc giới hạn tổng toàn bộ tài khoản Jamendo**. Số lượng nhiều User vẫn có thể chạm quota tài khoản; cần kiểm tra dashboard/thoả thuận của bạn, theo dõi 429 và điều chỉnh trước public launch. Chưa xác minh load/concurrency trên cloud.

[Tracks docs](https://developer.jamendo.com/v3.0/tracks) cho phép limit tối đa 200; ứng dụng cố ý chặn thấp hơn ở 50, batch 50 và offset 1000. [Terms §3.3/§4](https://devportal.jamendo.com/api_terms_of_use) cho phép áp hạn mức và chỉ cache khi cần cho ứng dụng; không có con số quota tài khoản chung được xác nhận từ tài liệu đã đọc. Chỉ dedup request đang chạy, metadata nằm trong state phiên; không có cache catalog dài hạn. Giữ attribution, original URL/license; Player lấy lại stream trước phát.

## Local khi chưa deploy

Chế độ debug **dev direct** phải bật rõ ràng; giữ nguyên `.jamendo.local.json`:

```powershell
& 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat' run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173 --dart-define-from-file=.jamendo.local.json --dart-define=JAMENDO_DEV_DIRECT=true
```

Dev direct không có bảo vệ quota server, Client ID nhìn thấy trong debug; chỉ dùng demo local. Release luôn Edge, bỏ Client ID ngay cả khi nhầm truyền hai defines trên. Production build bình thường: `flutter build web --no-pub` (không cần file Jamendo). Build kiểm chứng có truyền defines để thử loại bỏ, không phải hướng dẫn đưa ID vào production.

Live smoke cũ giữ nguyên; khi chủ động chạy direct smoke Chrome, thêm cả `--dart-define-from-file=.jamendo.local.json --dart-define=JAMENDO_DEV_DIRECT=true`. Không coi smoke direct là Edge smoke.

## Xử lý lỗi và rollback

401/403: đăng nhập lại, kiểm tra origin và JWT gateway đúng cấu hình; 404: chưa deploy/tên function sai; JAMENDO_NOT_CONFIGURED: thiếu Secret; QUOTA_UNAVAILABLE: kiểm tra 004/RPC; 429: chờ Retry-After; 502/504: upstream lỗi/timeout, retry thủ công. Không in raw response, token hoặc full upstream URL chứa Client ID. Handler không log dữ liệu nhạy cảm. Log nền tảng vẫn chịu chính sách truy cập/retention của Supabase.

Muốn dừng tính năng Edge: giữ nguyên bảng quota và schema; dùng dev direct chỉ local hoặc dừng gọi catalog. Không rollback bằng xóa bảng/Favorites. Deploy chưa đạt thì giữ trạng thái PARTIALLY READY, không âm thầm fallback production.

## Kiểm thử offline

`node --experimental-strip-types --test test/sql/music_catalog_test.mjs test/sql/music_catalog_007_test.mjs` giữ 10 mock cũ và thêm 6 test operation mới (16 PASS); không gọi API thật. `node test/sql/migration_007_test.cjs` kiểm tra schema/catalog RLS trên PGlite tạm. Bộ quota 004 cũ giữ nguyên, không cần chạy lại khi chỉ mở rộng operation. Không có Deno/CLI local trong môi trường nghiệm thu này; chưa type-check/run entrypoint Deno hoặc xác minh deployment mới trên gateway thật.
