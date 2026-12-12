# Prompt 10 — Admin Workspace

Ngày 11/12/2026. **PARTIALLY READY**: workspace và các kiểm tra cục bộ đã triển khai; migration 010 và nghiệp vụ ghi cloud cần owner nghiệm thu. Không tuyên bố production-ready.

## Audit và thay đổi

- Dashboard cũ tải toàn bộ Songs, không có guard tại từng trang, giao diện list đơn giản. Luồng upload đã phân biệt database rejection/network unknown nhưng chưa kiểm tra nội dung file, MIME audio cố định và picker/duration dễ thay đổi trong lúc xử lý.
- Thêm `AdminGate` ở Dashboard, Add/Edit Song, Catalog Admin: kiểm tra is_admin thật, fail closed, tháo nội dung khi logout/đổi owner, loại response cũ bằng generation. Editor kiểm tra owner giữa các giai đoạn; catalog dialog đóng khi đổi tài khoản. Login chặn double submit.
- Workspace sidebar 236px, drawer dưới 1024px, nội dung cuộn riêng; Overview/Songs/Artists/Albums/Genres/Upload Center/Media/Analytics/Health, account menu, Back to music và logout. Dùng Inter/design system Dark/Light/System hiện có. Theme menu dùng BlocProvider chung và được test persistence.
- Songs lấy 25 rows + lookahead tại server, search literal title/artist, filters artist/album/genre, sort added/title/release, paging và refresh. Desktop table có các trường thực; màn nhỏ dùng cards, không cuộn ngang toàn màn. Preview mở global player, Edit giữ UUID; Delete cần xác nhận và giữ media.
- Catalog tái sử dụng repository/cubit 007: create/edit/search, A–Z, Load more, thêm delete có xác nhận và HTTPS artwork URL. Sửa whitelist repository để nhận image_url/cover_url hợp lệ. FK hiện có giữ Songs khi xóa artist/album/genre; không đổi schema hay xóa media.

## Upload / consistency / bảo mật

- Sáu phần: information → catalog relationships → audio → cover → LRC → review/save. MP3/WAV có magic check, duration decoder >0 và <4 giờ cho file mới; cover PNG/JPEG/WebP decode được, ≤16 MP; LRC UTF-8 có timestamp/lời. App limits audio 50 MB, cover 5 MB, LRC 1 MB; bucket thật có thể thấp hơn, chưa xác minh cấu hình cloud trong lượt này.
- Hiện tên file/dung lượng/ảnh preview và các giai đoạn upload thật; không progress giả, không autoplay preview decoder. Decoder đo duration được dispose; preview nghe dùng singleton player chung. Khóa submit/picker trong lúc xử lý; không tạo row nếu audio upload thất bại. Chỉ báo thành công sau database xác nhận.
- Path random 192 bit + extension, không dùng tên/path của người dùng; upsert=false, MIME phù hợp. Lỗi upload/delete hiển thị thông điệp an toàn thay raw exception.
- Save không rõ kết quả khóa retry trong form, yêu cầu quay về Refresh/đối chiếu. Edit giữ UUID và file cũ; luồng mới **không gọi tự cleanup staged files** vì query-check rồi Storage remove không có khóa chung chống reference race. Media giữ lại để owner đối chiếu thủ công. Legacy discard helper còn để tương thích regression, không được gọi từ editor hiện tại; không coi helper đó là cơ chế cleanup đồng thời an toàn.
- Không đổi Storage policies/buckets/RLS/admin_users, không service_role, không truy cập auth.users. Users không hiển thị vì chưa có server thống kê được cấp quyền riêng. Không thêm ngoại lệ đọc Favorites/Playlist/History của người khác.
- Guard phía UI không thay thế RLS/RPC. Request đã gửi trước logout không thể thu hồi; thay đổi quyền cùng UID được server enforce, UI cập nhật khi kiểm tra lại. Chưa chứng nhận cloud authorization bằng test mock.

## Migration / analytics / health

- Cần **010** cho aggregate Overview và server-side admin song page; chỉ thêm hai RPC đọc + index, preflight/transaction/rerun giữ rows. RPC SECURITY DEFINER search_path rỗng, auth.uid/is_admin bắt buộc, EXECUTE authenticated, revoke PUBLIC/anon. Không đổi UUID/Songs/Favorites/Playlist/History hoặc quyền ghi.
- Overview đếm Songs/artists/albums/genres/thêm 30 ngày, genre distribution và recently added; không tải toàn catalog để đếm, không số online/doanh thu/uptime giả.
- Analytics tái sử dụng App Charts 009, mặc định Local Music; giữ ngưỡng ≥5 người nghe, không trả owner ID/history riêng và không gộp Jamendo Popular.
- Health kiểm tra auth/admin, RPC schema 010; nút kiểm tra songs Storage theo yêu cầu. Edge/Jamendo giữ **Not checked**, không tự gọi API lặp lại. Đây là kiểm tra tại thời điểm gọi, không uptime.

## Kiểm thử và Visual QA

- `flutter analyze --no-pub`: **No issues found** ([log](prompt10-analyze.log)). `flutter test --no-pub`: **183 PASS, 1 SKIP** ([log](prompt10-test.log)); giữ 160 regression và live smoke opt-in, thêm 23 test Admin. Hai fixture cũ được cấp mock Admin phù hợp guard mới; assertion navigation đổi sang drawer/tab catalog mới, không bỏ assertion nghiệp vụ.
- `flutter build web --no-pub`: **thành công**, Wasm dry run đạt ([log](prompt10-build.log)). Sau build chỉ đưa xử lý theme trước nhánh logout để loại lint async context; test theme/persistence riêng chạy lại đạt ([log](prompt10-theme-test.log)), analyze sạch. `git diff --check`: đạt. Không nâng dependency hoặc commit/push.
- PostgreSQL/PGlite 010: **20 checks PASS** ([log](prompt10-sql.log)): preflight/VERIFY/rerun, quyền anon/nonadmin, aggregate counts/genre, 25-row paging không overlap, Vietnamese/literal search/genre filter, invalid args, RLS/rows cũ giữ nguyên. Đây không phải cloud RLS hoặc kiểm thử tất cả FK/Storage policies.
- Flutter kiểm tra guard/logout/stale async, server page, media signatures/limits/UTF8, random path/MIME multipart, definitive-vs-ambiguous save, confirmation Cancel không mutation, theme/persistence và keyboard/text scaling. Chưa có automated end-to-end picker → Storage thật → RPC thật.
- 7 viewport: 1920×1080, 1440×900, 1280×720, 1024×768, 768×1024, 390×844, 320×640; hai theme. Fixture render Overview/Songs/Artists/Albums/Genres/Upload/Media/Analytics/Health, loading/empty/error; thêm confirmation và text 150%. 184 ảnh trong [screenshots/prompt10/verified](screenshots/prompt10/verified), hoàn toàn dữ liệu test, không phải Chrome/cloud.
- Đã xem ảnh đại diện các trang/viewport, sửa lỗi Material/ink sidebar, hai overflow duration/date khi chữ 150%, màu text audio trong dark và độ rộng cover. Form fixture bỏ catalog singleton thật để không đụng auth cloud; phần catalog được render/test riêng. Không kết luận Visual QA mọi tương tác/theme/text scale trên thiết bị thật đều PASS.

## Runtime / request budget

- Edge-mode web-server tại http://127.0.0.1:5173/, không flags direct/Client ID/define file. Server cũ đã dừng nên khởi chạy một tiến trình mới; không mở Chrome hoặc can thiệp người dùng đang thao tác.
- Đã hot reload source cuối; kiểm tra localhost **HTTP 200**. Web-server được giữ chạy cho owner; không có client Chrome được agent mở để nhập dữ liệu.
- Metadata Jamendo chủ động **0/10**. Không upload/tạo/xóa data thật, không migration cloud/redeploy Edge, không sửa .env, không bật tracking hoặc yêu cầu mật khẩu/token. Cloud migrations đến 009 được owner xác nhận trong prompt; agent không chạy lại.
- Chrome/cloud smoke và nghe native thật chưa thực hiện trong lượt này; HTTP/runtime chỉ chứng minh server phục vụ, không chứng minh CRUD/audio cloud.

## Chưa hoàn thiện / owner cần làm

| Phần | Giới hạn thực tế |
| --- | --- |
| Upload thật | Cần owner kiểm tra bucket limits, picker/decoder trên Web/Mobile và từng failure stage bằng file có quyền. Signature/decoder client không thay thế server content scanning. |
| Catalog chuyên sâu | Chưa có counts quan hệ chính xác trước delete, sort selector cho catalog, album track-order editor riêng hoặc upload artwork catalog; dùng fields bài hát/album hiện có. |
| Media | Inventory/folder/metadata phân trang, chưa có search filename hoặc kiểm chứng referenced/missing/orphan toàn kho; không có nút cleanup. |
| Analytics/Health | Chưa có daily admin series riêng, user counts, automatic Edge/upstream smoke; hiển thị Not checked khi chưa có phép đo. |
| Bulk | Manifest checklist và nhập từng bài, không bulk importer/drag-drop. |
| Nghiệp vụ tồn đọng | Admin CRUD/upload, native audio/LRC, Favorites/Playlist/History ghi thật và persistence, RLS hai User, logout khi phát, sleep timer hết giờ, accessibility đầy đủ, Android/iOS background chưa nghiệm thu. |

Owner: chạy [010](../supabase/migrations/010_admin_management.sql) rồi [VERIFY_010](VERIFY_010.sql), kỳ vọng **6 OK**; không chạy lại migration cũ. Reload, tự đăng nhập Admin và làm theo [ADMIN_MUSIC_UPLOAD_GUIDE.md](ADMIN_MUSIC_UPLOAD_GUIDE.md). Dùng nhạc được phép phân phối, thử một bài trước, Edit giữ UUID và đối chiếu reference, rồi mới thêm kho demo. Không giảm privacy threshold để tạo charts.

## File chính / Prompt 11

Mới: `admin_workspace_service.dart`, `admin_gate.dart`, `admin_song_table.dart`, `admin_workspace.dart`, `admin_media.dart`, migration/VERIFY/hướng dẫn 010, manifest và `admin_workspace_test.dart`. Sửa Dashboard/Login/AddEdit, catalog admin/repository, DI, application frame và tham số initialLocal của Charts; giữ mặc định User hiện có. Test fixture Catalog/Premium cập nhật dependencies/navigation, không xóa test.

Prompt 11 nên nghiệm thu cloud từng bước theo guide bằng hai User/Admin, ghi bằng chứng CRUD/Storage/persistence/native LRC và chỉ sửa lỗi thực tế; sau đó mới bổ sung counts/media-reference tooling/album track editor và accessibility sâu nếu cần.
