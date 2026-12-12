# Migration 003 — Favorites đa nguồn

## Trạng thái

Chưa áp dụng trên Supabase thật. Probe chỉ đọc `Favorites?select=source,source_id&limit=0` trả HTTP 400 / `42703`: schema thật còn thiếu cột mới. Không cần chạy lại database_setup.sql trên dự án đã khởi tạo.

## Trước và sau

| Thành phần | Trước | Sau |
|---|---|---|
| Songs | Kho nhạc nội bộ | Thêm album nullable; giữ dữ liệu và Storage |
| Favorites.song_id | Bắt buộc, FK Songs | Nullable cho Jamendo; FK cascade giữ nguyên cho Supabase |
| Định danh | song_id | source + source_id; unique theo user_id |
| Supabase | UUID Songs | source=supabase, source_id=UUID song_id |
| Jamendo | Chưa hỗ trợ | source=jamendo, source_id=ID số chuẩn, song_id=NULL |
| Users / admin_users | Hồ sơ / quyền Admin | Giữ nguyên |

Không lưu metadata, audio URL hay media Jamendo vào database/Storage. Metadata được tải lại theo lô ID; Player lấy lại metadata trước khi phát. Những bảng cho playlist/history/thống kê chưa được triển khai.

## Thứ tự chạy

1. Sao lưu database theo quy trình của bạn; chọn đúng Supabase project.
2. Mở SQL Editor bằng quyền postgres. Chỉ với database mới chưa có schema: chạy toàn bộ database_setup.sql trước. Dự án hiện tại bỏ qua bước này.
3. Chạy **toàn bộ** supabase/migrations/003_multi_source_music.sql trong một lần. File có transaction, kiểm tra trước/sau và schema reload; có thể chạy lại. Không chạy từng đoạn.
4. Chạy toàn bộ docs/VERIFY_003.sql. Kết quả cuối phải có **7 dòng OK**, thông báo Invalid favorite identities phải là 0. Danh sách constraint/index/policy/grant phía trên dùng để kiểm tra chi tiết. Thành công với bảng rỗng vẫn có thể hiển thị “No rows returned” ở truy vấn đếm nhóm của migration.
5. Nếu lỗi, giữ nguyên dữ liệu, lưu mã lỗi và dừng kiểm thử Favorites. Không bỏ constraint hoặc xóa hàng để ép migration chạy. Transaction bảo vệ các thay đổi chưa commit.
6. Reload ứng dụng, đăng xuất/đăng nhập lại bằng tài khoản bạn tự nhập. Không cần cấp lại Admin: admin_users và RPC is_admin giữ nguyên.

## Quyền và kiểm thử thật

Favorites chỉ SELECT/INSERT/DELETE của auth.uid(); UPDATE không cấp cho client. Restrictive owner guard giới hạn cả policy permissive cũ. Anonymous không được đọc Favorites. User không thể tự cấp Admin; quyền Songs/Admin hiện có được giữ lại. Client dùng key public, không dùng service_role.

Kiểm thử hai tài khoản trên Supabase thật: mỗi tài khoản chỉ thấy/xóa Favorites của mình; thử yêu thích cùng một bài; reload; Home/Search/Player/Profile đồng bộ. Thử User thường truy cập Admin. Kết quả PGlite không thay thế kiểm thử RLS triển khai thật.

## Rollback có giới hạn

Ưu tiên sửa tiến hoặc quay về client cũ: trigger giữ tương thích insert user_id/song_id cũ. Không xóa cột/dữ liệu sau khi đã dùng tính năng mới.

docs/ROLLBACK_003.sql chỉ khôi phục NOT NULL cho song_id khi **không có bất kỳ Favorites ngoài Supabase**. Nó giữ các cột, index, constraint, policy và dữ liệu bổ sung; đây là rollback tương thích, không khôi phục schema nguyên trạng. File tự từ chối nếu có Favorites Jamendo. Không xóa Favorites để vượt guard. Nếu đã có dữ liệu đa nguồn, giữ schema 003; muốn gỡ hoàn toàn cần kế hoạch chuyển dữ liệu và sự đồng ý riêng. Chạy lại 003 có thể bật lại hỗ trợ đa nguồn sau rollback này.

## Kiểm chứng cục bộ

`node test/sql/migration_003_test.cjs <đường-dẫn-module-@electric-sql/pglite>` (tham số tùy chọn; mặc định module trong TEMP/codex-music-sql-check). Dùng database tạm, roles/auth.uid mô phỏng Supabase; không kết nối cloud. Đạt 27 kiểm tra trên PostgreSQL 19 / PGlite 0.6.3.
