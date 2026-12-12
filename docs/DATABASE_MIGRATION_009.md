# Migration 009 — Listening History

Owner thực hiện trên Supabase; agent không tự áp dụng cloud. Yêu cầu setup + 003/004/006/007 đã hoạt động. Sao lưu database theo quy trình của project trước migration.

## Thứ tự

1. Chạy toàn bộ [009_listening_history.sql](../supabase/migrations/009_listening_history.sql) trong SQL Editor bằng project owner. File có BEGIN/COMMIT; nếu preflight lỗi, xử lý migration nền, không chạy từng đoạn bỏ qua lỗi.
2. Chạy [VERIFY_009.sql](VERIFY_009.sql): 14 mục OK. File VERIFY an toàn cả khi thiếu bảng.
3. Reload ứng dụng. Mở Library → History hoặc Settings → Record listening history. Bật tùy chọn khi bạn muốn thử ghi; mặc định tắt. Nếu đã thử trước migration và có thông báo chưa sẵn sàng, nhấn Retry trong History và Retry recording trong privacy control.
4. Tự đăng nhập User, nghe ≥30 giây thực tế, Pause/Seek/chuyển bài; mở History/Stats, reload để kiểm tra persistence. Không gửi mật khẩu/token. Không cần cấp thêm Admin.
5. Dùng User khác và Admin thường để xác minh không đọc/xóa lịch sử riêng của nhau. Test SQL cục bộ không thay thế bước này.

## Schema / quyền

`listening_history.id` chính là playback_session_id UUID, duy nhất toàn bảng. Các checkpoint là tổng milliseconds tích lũy, cập nhật bằng GREATEST, không cộng delta. Source/ID/owner/started_at bất biến. Native song_id UUID FK SET NULL, source/source_id vẫn giữ khi bài bị xóa. Không lưu audio, stream URL, cover, tên bài hoặc toàn bộ Jamendo metadata; chỉ giữ artist ID cho thống kê theo định danh.

Client chỉ SELECT lịch sử của mình qua RLS; không INSERT/UPDATE/DELETE trực tiếp. RPC ghi/xóa kiểm tra auth.uid(), expected owner để chống đổi JWT giữa lúc gọi, định danh, elapsed time và giới hạn tham số; SECURITY DEFINER search_path rỗng và EXECUTE chỉ authenticated. Admin thường không có ngoại lệ đọc lịch sử. Service/project owner vốn có đặc quyền quản trị DB; không tuyên bố RLS ngăn project owner.

`listening_history_controls` lưu watermark xóa toàn bộ; `listening_history_deleted` chỉ giữ owner/session UUID của mục đã xóa. Advisory lock theo owner đồng bộ write/delete, ngăn checkpoint/retry muộn khôi phục dữ liệu đã xóa. Receipts cũ hơn 48 giờ được dọn khi owner checkpoint tiếp; write chỉ chấp nhận session bắt đầu trong 24 giờ. Không giữ bản sao lịch sử đã xóa.

Stats/Recently Played/Charts đọc từ dữ liệu gốc nên xóa lịch sử cũng giảm thống kê và App Charts. App Charts chỉ trả SongIdentity/rank/tổng qualified plays của bài có ≥5 người nghe khác nhau trong cửa sổ; không trả user_id. Đây là ngưỡng hạn chế lộ hành vi, không phải bảo đảm ẩn danh tuyệt đối hoặc chống Sybil.

## Quy tắc và giới hạn

- Thời gian nghe: min(monotonic elapsed, decoder advance / speed), chỉ khi phát và ready ở hai mẫu liên tiếp. Bỏ khoảng gián đoạn >5 giây và jump bất thường; Seek chủ động reset continuity. Không tính Pause/Buffering/metadata/mở trang.
- ≥30 giây duration: cần 30 giây nghe thực; bài ngắn: 80% duration theo thời gian thực. Fast playback của bài ngắn có thể kết thúc mà chưa đạt ngưỡng wall-time này. Không lấy file position làm số phút nghe.
- Recently Played ghi từ 2 giây thực, hoặc 80% nếu duration rất ngắn. Chưa qualified vẫn có session history, không tăng play count. Duration native ưu tiên catalog; Jamendo dựa trên decoder/client có giới hạn phía SQL.
- Checkpoint đầu, mỗi 15 giây tích lũy, khi qualified và khi kết thúc. Cumulative retry tối đa 3 lần/checkpoint, dừng recording sau 3 checkpoint lỗi liên tiếp; missing migration dừng ngay tới khi Retry chủ động. Playback không await mạng history.
- Repeat/Completed thực mở session mới; mở lại cùng Player, Pause/Resume và Seek về đầu không tạo lượt mới.
- Tùy chọn recording theo **thiết bị/browser**, tắt mặc định. Tắt bỏ pending, không xóa lịch sử cũ. Logout/đổi User bỏ pending; không giữ token cũ để retry. Request đã gửi trước logout không thể thu hồi.
- Close/suspend browser có thể mất phần từ checkpoint cuối; không cam kết chính xác 100%. Không lưu pending vào disk hoặc dùng unload/beacon có credential cũ.
- Mỗi session tối đa 4 giờ nghe; RPC chỉ nhận session bắt đầu trong 24 giờ. Các giới hạn này bảo vệ dữ liệu, có thể làm thiếu số liệu của phiên nghe rất dài.
- Stats theo Asia/Ho_Chi_Minh (UTC+7), 7/30 ngày lịch gồm hôm nay. All-time totals toàn bộ, chart ngày tối đa 90 ngày. Session gán vào ngày bắt đầu; không chia chính xác một phiên qua nửa đêm. Tuần bắt đầu thứ Hai. Genre chỉ từ native catalog, một session nhiều genre có thể được tính trong nhiều genre.
- Frontend có thể sửa và tự dựng session/timestamp; elapsed bounds/idempotency không phải chống gian lận tuyệt đối. Không dùng số liệu làm căn cứ thanh toán.

## Rollback giữ dữ liệu

Tắt Record listening history và quay về phiên bản app trước 009. Owner có thể chạy các lệnh thu hồi quyền dưới đây; giữ tables/index/RLS/receipts để không mất dữ liệu. Không DROP TABLE, không reset Songs/Favorites/Playlist. Chạy lại 009 sẽ khôi phục quyền và hàm, giữ rows.

```sql
begin;
revoke execute on function public.history_checkpoint(uuid,text,text,timestamptz,bigint,bigint,text,boolean,uuid), public.history_delete(uuid,boolean,uuid), public.history_recent(), public.history_stats(integer), public.history_charts(text,boolean) from authenticated;
revoke select on public.listening_history from authenticated;
notify pgrst,'reload schema';
commit;
```

Tham chiếu: [PostgreSQL RLS](https://www.postgresql.org/docs/current/ddl-rowsecurity.html), [Supabase database functions](https://supabase.com/docs/guides/database/functions).
