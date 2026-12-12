# Migration 007 — Catalog nội bộ

Agent chưa áp dụng migration hoặc sửa deployment thật. Sao lưu trước khi chạy SQL bằng project owner.

## Thứ tự triển khai

1. Giữ nguyên 003/004/006 đã áp dụng; không chạy lại các migration đó. VERIFY_006 18/18 do người dùng xác nhận; baseline UI đã đọc Library rỗng thành công.
2. Chạy **toàn bộ** [007_music_catalog.sql](../supabase/migrations/007_music_catalog.sql) trong Supabase SQL Editor. Cần Songs.id uuid và is_admin(). File có preflight, transaction, giữ tập UUID Songs và kiểm tra sau COMMIT.
3. Chạy [VERIFY_007.sql](VERIFY_007.sql), cần **33 OK**. Thiếu bảng vẫn trả MISSING / CHECK REQUIRED, không phát sinh 42P01. Chưa thay thế kiểm thử quyền Admin/User thật.
4. Redeploy `music-catalog` với cả index.ts và handler.ts mới theo [hướng dẫn Edge](JAMENDO_EDGE_FUNCTION_SETUP.md). Không sửa Secret/Origin/JWT gateway đang chạy đúng; giữ xác thực handler. Không cần migration quota mới.
5. Reload ứng dụng chạy không cờ direct/Client ID. Chưa có 007: Local Music cũ vẫn đọc/phát, Library/Favorites không phụ thuộc schema mới; catalog chuẩn hóa báo cần 007. Edge cũ: các operation cũ vẫn chạy, operation mới báo cần redeploy, không fallback direct.
6. Tự đăng nhập Admin → biểu tượng Local catalog trong Dashboard: tạo/sửa nghệ sĩ, album, thể loại; sau đó chọn quan hệ trong Add/Edit Song. Ảnh dùng placeholder khi chưa có URL thật, không có upload/bucket mới.

## Trước và sau

Songs giữ `artist`, `album`, `genre`, UUID, URL và các trường cũ. Thêm `artist_id`, `album_id` nullable FK SET NULL và `track_number` nullable dương. Bảng artists cho phép trùng tên vì tên không chứng minh hai người là một. Albums có artist FK SET NULL; không xóa dây chuyền Songs khi xóa nghệ sĩ/album. Không suy diễn track number hoặc tạo album từ chuỗi trống.

Chỉ backfill thể loại từ **toàn bộ nhãn genre cũ** đã có trong Songs, trim và so sánh không phân biệt hoa thường; không tự tách chuỗi có dấu phẩy hoặc đoán tên người. Nhãn dài hơn 100 ký tự giữ nguyên tại cột cũ, không tự cắt. Song_genres là quan hệ nhiều-nhiều, PK chống trùng. Backfill chỉ lần tạo đầu, rerun không thêm lại thể loại đã được Admin bỏ. Trigger nối genre cũ khi client cũ thêm/sửa bài và giữ các nhãn nhiều thể loại không liên quan.

Không đủ bằng chứng định danh để tự backfill artist/album: các bài cũ tiếp tục hiển thị chữ cũ và phát được, Admin chủ động chọn ID. RPC `catalog_save_song` lưu bài và danh sách genre trong một transaction, khóa bài đang sửa, kiểm tra input/genre/Admin, không nhận id qua JSON để đổi UUID. Album và Song có cả hai artist ID thì phải khớp; constraint trigger deferred vẫn cho FK SET NULL hoàn tất khi xóa artist. FK/index phục vụ artist, album/track order và genre ngược.

Album track order dùng track_number thật, thiếu số thì giữ NULL và sắp xếp ổn định bằng UUID; không hiển thị số tự tạo. Metadata tổng thời lượng chỉ được trình bày sau khi tải đủ danh sách hợp lệ. Chưa có chỉ số popularity nội bộ: Local Music sắp theo ngày phát hành, Popular Tracks lấy Jamendo.

## RLS

Catalog nội bộ là dữ liệu công khai như Songs hiện có: anon/authenticated chỉ SELECT. INSERT/UPDATE/DELETE cần is_admin(), có restrictive guard riêng cho từng thao tác để policy permissive khác không mở quyền. RPC SECURITY INVOKER, search_path rỗng, kiểm tra auth.uid()/is_admin() rồi vẫn chịu RLS. Không cấp quyền admin_users hoặc dùng service_role; không đổi Favorites/Playlist RLS. Admin Flutter chỉ sửa Supabase, không có lệnh sửa/xóa Jamendo.

## Rollback giữ dữ liệu

Nếu lỗi trước COMMIT, rollback transaction trong cùng phiên; nếu kiểm tra **sau COMMIT** báo lỗi, chạy VERIFY để xác định, không coi như đã rollback. Chạy lại cùng file không xóa/reset Songs hoặc catalog.

Sau khi có dữ liệu, rollback Flutter/Edge về phiên bản trước nhưng **giữ các bảng/cột/ID, FK và RLS mới**. Client cũ đọc Songs vẫn tương thích. Không DROP hoặc phục hồi snapshot đè dữ liệu mới. Có thể tạm chặn riêng RPC mới bằng SQL owner dưới đây; giữ GRANT catalog cho Admin vì trigger genre phục vụ client cũ cần chúng:

```sql
begin;
revoke execute on function public.catalog_save_song(jsonb,uuid[],uuid) from authenticated;
notify pgrst,'reload schema';
commit;
```

Bản Flutter mới sẽ báo lưu thất bại rõ ràng; giữ app cũ trong lúc sửa. Khi khôi phục, chạy lại 007 và VERIFY. Không tự xóa genre/artist/album để rollback. Nếu cần tháo hẳn schema, phải lập phương án riêng có backup/đối chiếu quan hệ và phê duyệt; không có script hủy dữ liệu trong lượt này.

## Nghiệm thu do người dùng thực hiện

- Admin chọn hai nghệ sĩ trùng tên nhưng ID khác: không được gộp; thử album/artist sai quan hệ phải bị từ chối, Songs/Favorites/Playlist vẫn giữ UUID.
- Một bài nhiều thể loại, bài không album, album có thứ tự thật; kiểm tra Search All/Songs/Artists/Albums, Load more theo từng nguồn, ảnh/bio thiếu và lỗi một nguồn.
- Play Artist/Album/Genre và Shuffle, Mini/Full/Queue; tim, Add to Playlist, reload và tự kiểm tra ghi/persistence. Không gửi token hoặc mật khẩu.
- Dùng User thường/anonymous thử ghi catalog phải bị chặn; User/Admin vẫn không được mở playlist riêng tư của User khác. Agent mới kiểm tra RLS trên PGlite, chưa PASS cloud RLS.
