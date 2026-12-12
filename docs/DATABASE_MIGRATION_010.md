# Migration 010 — Admin read tools

Owner chạy toàn bộ `supabase/migrations/010_admin_management.sql`, sau đó `docs/VERIFY_010.sql` (6 mục OK). Không chạy lại 003/004/006/007/009. Reload Admin rồi Refresh. Agent không áp dụng SQL cloud.

Cần 010 vì Overview phải đếm tại server và Songs phải search/filter/sort/page tại server, không tải toàn database. Migration chỉ thêm index `songs_admin_created` và hai RPC đọc, không thay schema Songs/UUID, quyền ghi hoặc RLS. Preflight yêu cầu catalog 007 và Songs.created_at. BEGIN/COMMIT; chạy lại giữ dữ liệu.

RPC SECURITY DEFINER có search_path rỗng, kiểm tra auth.uid() và is_admin() trước truy vấn; chỉ authenticated được gọi, anonymous/PUBLIC bị thu hồi quyền. Không đọc auth.users, private Favorites/Playlist/History. Overview chỉ đếm native catalog/30 ngày và phân bố genre; không có số online/doanh thu/uptime.

Songs trả tối đa 25 rows + cờ lookahead, thứ tự có ID tie-break; search literal tên/artist, filter UUID artist/album/genre. Offset giới hạn 100000; catalog rất lớn cần tiếp tục đánh giá hiệu năng/index tìm kiếm với dữ liệu thật. Không cam kết search substring dùng index.

Analytics dùng history_charts của migration 009 hiện có, giữ ngưỡng 5 người nghe; không thêm đường đọc history riêng tư.

Rollback giữ dữ liệu: quay app về bản trước; owner có thể thu hồi quyền RPC (giữ functions/index/rows):

```sql
begin;
revoke execute on function public.admin_catalog_overview(), public.admin_song_page(text,integer,text,uuid,uuid,uuid) from authenticated;
notify pgrst,'reload schema';
commit;
```

Chạy lại 010 để khôi phục quyền. Không DROP/reset bảng hay xóa dữ liệu.
