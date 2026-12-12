# Playlist migration 006

Agent không chạy SQL này trên Supabase thật. Sao lưu database trước khi áp dụng; dùng SQL Editor với quyền project owner, chạy **toàn bộ** file, không chạy riêng phần sau COMMIT.

1. Các bảng nền tảng hiện có giữ nguyên. Migration 003/004 đã chạy thì không chạy lại. 006 kiểm tra `auth.users`, `auth.uid()` và `public."Songs".id uuid`.
2. Chạy [006_music_playlists.sql](../supabase/migrations/006_music_playlists.sql). File có transaction, tạo hai bảng mới, policy/trigger/RPC và GRANT, reload schema rồi kiểm tra sau COMMIT. Chạy lại cùng phiên bản không xóa hoặc reset playlist hiện có.
3. Chạy [VERIFY_006.sql](VERIFY_006.sql), cần đủ **18 OK**. File vẫn chạy được khi thiếu bảng, trả `MISSING / CHECK REQUIRED` thay vì 42P01. OK schema không thay thế kiểm thử hai User thật.
4. Reload ứng dụng Edge mode. Menu tài khoản → Your Library → Create playlist. Nếu chưa áp dụng SQL/schema cache chưa cập nhật, ứng dụng báo rõ migration 006, Home/Favorites/player vẫn hoạt động. Khi SQL Editor đã COMMIT nhưng REST còn báo PGRST202/205, chờ schema reload hoặc chạy riêng `notify pgrst,'reload schema';`, rồi Retry.
5. Tự đăng nhập User A: tạo/sửa playlist tên tiếng Việt, thêm native/Jamendo từ menu, thêm lại cùng bài phải không trùng. Tải lại trang/đăng nhập lại kiểm tra persistence. Kéo reorder sau khi tải đủ các trang. Thử mở hai tab và reorder từ phiên bản cũ: phải yêu cầu Refresh.
6. Tự đăng nhập User B (kể cả Admin): không đọc/sửa/xóa playlist A hoặc gọi RPC trên ID A được. Anonymous không được đọc/call RPC. Quyền Admin Songs không mở rộng sang playlist riêng tư; không cần cấp Admin thêm cho Playlist.

## Dữ liệu và quyền

`playlists.user_id` FK `auth.users.id`, default `auth.uid()`, client chỉ được insert/update name, description; trigger chặn chuyển owner. SELECT/DELETE qua owner RLS, thêm restrictive guard để không bị policy permissive khác mở rộng. Không truyền owner từ frontend, không dùng service_role.

`playlist_songs` giữ UUID item, playlist FK cascade, source/source_id, native song_id FK nullable, position, added_at. Unique identity trong từng playlist; unique position deferred để swap nguyên tử. Jamendo chỉ lưu ID, không lưu title/cover/license/stream URL/media vào DB. Ảnh playlist dùng placeholder; upload ảnh để giai đoạn UI/UX, không tạo bucket hoặc thay quyền Storage.

Client chỉ SELECT các item qua quyền owner cha. RPC add/remove/reorder SECURITY DEFINER có search_path rỗng và luôn kiểm tra auth.uid(), khóa playlist cha FOR UPDATE. Không cấp EXECUTE cho anon/PUBLIC. Reorder nhận toàn bộ UUID item và revision: thiếu/trùng/null/ID ngoài playlist bị từ chối; revision cũ trả 40001, không tự ghi đè. Add trùng idempotent. RPC được gọi trong transaction request; lỗi rollback toàn bộ. Mạng mất sau save có thể khiến kết quả chưa rõ: Refresh để đối chiếu trước khi retry create (không tự retry tạo playlist).

Position có thể có khoảng trống sau remove; ORDER BY position vẫn ổn định. Reorder chuẩn hóa lại 0..N−1. Revision thay đổi theo item, không phải số lần bấm; không được giả định mỗi thao tác chỉ +1. Native bị xóa sẽ SET NULL song_id và giữ source_id để hiển thị unavailable, cho phép bỏ khỏi playlist; không xóa bài gốc khi xóa playlist. Thao tác FK đồng thời có thể bị PostgreSQL phát hiện deadlock (40P01), ứng dụng yêu cầu Refresh/retry, không chấp nhận trạng thái nửa chừng.

Metadata detail tải theo trang 50, tối đa một request Jamendo batch/trang; giữ đúng thứ tự bằng map ID. Chọn Play playlist đọc tham chiếu theo trang 500, không tải metadata/audio toàn bộ. Global Player refresh đúng bài được chọn. Queue là snapshot trong phiên, có ID entry riêng; sửa/xóa playlist không sửa queue đã tạo hoặc dừng bài hiện tại. Logout xóa state thư viện và player. Playlist lưu DB vẫn tồn tại.

## Rollback an toàn

Nếu 006 lỗi **trước COMMIT**, chạy `rollback;` trong cùng phiên nếu cần; transaction không thay đổi một phần schema. Nếu lỗi ở truy vấn kiểm tra **sau COMMIT**, không suy ra migration đã rollback: chạy VERIFY để xác định.

Sau khi đã có dữ liệu, không DROP bảng/cột và không restore snapshot đè dữ liệu mới. Rollback ứng dụng về bản trước Playlist vẫn tương thích với hai bảng được giữ lại. Để tạm khóa thao tác mới trong lúc sửa lỗi, owner có thể chạy transaction dưới đây; nó giữ dữ liệu và đường đọc, nhưng chặn cả client Playlist đang mở. Đây là thao tác do owner quyết định/thực hiện, agent chưa chạy:

```sql
begin;
revoke insert(name,description),update(name,description),delete on public.playlists from authenticated;
revoke execute on function public.playlist_add_song(uuid,text,text),
 public.playlist_remove_song(uuid,uuid),public.playlist_reorder(uuid,uuid[],bigint)
 from authenticated;
notify pgrst,'reload schema';
commit;
```

Sau khi sửa, chạy lại toàn bộ 006 và VERIFY để khôi phục các GRANT chuẩn mà không xóa dữ liệu. Nếu đã có schema 006 tùy chỉnh khác file này, đối chiếu trước; không dùng `IF NOT EXISTS` như công cụ tự sửa mọi schema không tương thích.
