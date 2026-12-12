## Khắc phục khởi tạo database (10/12/2026)

**Lỗi đã xác nhận:** VERIFY cũ ép kiểu tên bảng sang regclass, gây 42P01 khi bảng
thiếu. Đã đổi sang to_regclass và tra catalog an toàn. Setup cũ tạo index genre
trước bước thêm cột này cho schema cũ; đã đảo thứ tự.

**Chưa thể kết luận vì sao project thật thiếu bảng:** setup có CREATE TABLE đúng
tên hoa/thường, đúng thứ tự FK và có COMMIT; đã thực thi thành công cục bộ.
“Success. No rows returned” chưa chứng minh toàn bộ file đã chạy. Cần kiểm tra
vùng chọn SQL, đúng project/branch/database và lỗi trước đó gây rollback.
RLS/GRANT không làm bảng biến mất khi tra tên đầy đủ trong SQL Editor.
public.users khác public."Users"; không tự đổi tên/xóa bảng đang có dữ liệu.

### Thứ tự chạy
1. Chọn đúng project và branch trong Dashboard, mở SQL Editor → New query,
   dùng role postgres.
2. Dán toàn bộ database_setup.sql bản mới, bỏ vùng chọn trước khi Run.
   Phải chạy từ BEGIN đến COMMIT và SELECT cuối; không chạy riêng COMMIT
   hoặc đoạn cấp Admin đang comment.
3. Kết quả cuối phải có 4 dòng EXISTS: public."Users", public."Songs",
   public."Favorites", public.admin_users. Nếu có lỗi, đọc lỗi đầu tiên;
   không coi transaction là thành công. Nếu chỉ có “Success. No rows returned”,
   kiểm tra lại vì chưa chạy đến SELECT xác nhận cuối file.
4. Query mới: chạy toàn bộ docs/SUPABASE_VERIFY.sql. Kết quả cuối hiển thị từng
   đối tượng EXISTS/MISSING; similar_table_names chỉ ra tên viết thường/schema
   khác. Bucket hiện trong Notices. Setup đủ phải có cả 8 mục EXISTS.
5. Tự đăng ký tài khoản Admin và xác nhận email. SQL Editor role postgres:
   thay YOUR_ADMIN_EMAIL tại cả hai chỗ rồi chạy riêng:
   ~~~sql
   insert into public.admin_users(user_id)
   select id from auth.users where email = 'YOUR_ADMIN_EMAIL'
   on conflict (user_id) do nothing;

   select u.id, u.email,
          exists(select 1 from public.admin_users a where a.user_id=u.id) as is_admin
   from auth.users u where u.email = 'YOUR_ADMIN_EMAIL';
   ~~~
   SELECT phải trả đúng tài khoản, is_admin=true. Không có dòng nghĩa là email
   chưa khớp tài khoản trong project này. Không dùng is_admin() trong editor để
   kiểm chứng quyền tài khoản ứng dụng: auth.uid() trong editor thường NULL.
6. Đăng nhập bằng Admin Login. Không cần sửa .env để cấp Admin.

### Kiểm thử thực thi
Không có psql/server PostgreSQL cục bộ; Docker daemon chưa chạy.
Đã thực thi trên PGlite 0.6.3 (PostgreSQL 19.0 WASM) trong bộ nhớ, với schema
auth/storage và roles Supabase giả lập. 14 kiểm tra đạt:
- VERIFY database rỗng không lỗi; setup báo rõ prerequisite thiếu.
- Setup commit trả 4 EXISTS; bổ sung hồ sơ và trigger hoạt động.
- Chạy lại giữ hồ sơ, bài hát, quyền Admin; VERIFY báo đủ đối tượng.
- User không là Admin, không ghi Songs hoặc tự cấp quyền; Admin ghi Songs được.
- Schema Songs cũ thiếu genre được bổ sung trước khi tạo index.

Chưa thực thi trên Supabase thật, chưa xác nhận trạng thái project hiện tại.
Lần sửa này không đổi .env, không xóa dữ liệu, không sửa Flutter.

Tham khảo: [PostgreSQL to_regclass](https://www.postgresql.org/docs/current/functions-info.html),
[COMMIT/rollback](https://www.postgresql.org/docs/current/sql-commit.html).

---

# Supabase demo setup
Use docs/PROMPT_01_REPORT.md for the verified state and test checklist.

1. Keep your existing .env. Required: SUPABASE_URL, SUPABASE_ANON_KEY (anon JWT or publishable key).
2. Bucket names: SONGS_BUCKET=songs, COVERS_BUCKET=song-covers, LYRICS_BUCKET=lyrics (defaults when absent).
3. In your project's SQL Editor, review and execute database_setup.sql. Run as project owner, never through Flutter.
4. Run docs/SUPABASE_VERIFY.sql to inspect columns, PK/FK/unique constraints, indexes, RLS, buckets and triggers. Existing incompatible schemas cause setup to fail transactionally; inspect rather than deleting data.
5. Auth > URL Configuration: Site URL and redirect allowlist include http://127.0.0.1:5173/ for local demo. Keep email confirmation on and verify the email.
6. Register your intended admin account yourself. SQL Editor: replace YOUR_ADMIN_EMAIL in the commented query at the end of database_setup.sql, then execute that query separately. Confirm exactly the intended UID is present in public.admin_users.
7. Storage: verify songs, song-covers and lyrics exist. New buckets are public; existing buckets retain their settings. getPublicUrl requires public buckets: review the content before changing an existing private bucket, or use fresh demo buckets and update both SQL and .env yourself.
8. Add a song through Admin UI only when ready to create demo data; use audio you can share, a JPG/PNG cover and UTF-8 LRC. No seed data is created by setup.

Admin permission comes from public.is_admin() and RLS, never from email/password variables in .env.
The anon key cannot execute migrations or grant admin. No elevated key belongs in Flutter.
Setup may be rerun: it preserves existing rows and bucket settings, replaces only this app's named policies/trigger and adds restrictive guards.
It creates missing profiles from existing auth accounts, without replacing existing profiles.

References: https://supabase.com/docs/guides/auth/managing-user-data and https://supabase.com/docs/guides/database/postgres/row-level-security.
