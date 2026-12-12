# Kịch bản demo 5–10 phút

## Chuẩn bị trước buổi demo

Owner tự đăng nhập User/Admin, không chiếu password/JWT. Giữ Record listening history **tắt** trong smoke nghe thử; chỉ bật khi owner chủ động muốn ghi lịch sử. Chuẩn bị một bài native/cover/LRC có quyền sử dụng theo [hướng dẫn upload](ADMIN_MUSIC_UPLOAD_GUIDE.md). Kiểm tra mạng, Edge, bucket và có bài trong DB; không tạo lượt nghe giả để lấp Charts.

| Thời gian | Thao tác | Điều cần trình bày |
| --- | --- | --- |
| 0–1 phút | Giới thiệu kiến trúc và Home | Hai nguồn nhạc; metadata Jamendo qua Edge, audio trực tiếp; nhận diện hiện tại chưa chốt tên riêng |
| 1–3 phút | Play Jamendo, Pause/Resume/Seek, mở Queue rồi chuyển Search/Library | Một Global Player; Mini/Full Player giữ cùng bài và vị trí; mở attribution/license |
| 3–4 phút | Search bài/nghệ sĩ, Explore artist/album/genre | Submit query, partial-source states; không gõ liên tục để tạo request; All Search có thể dùng 3 request |
| 4–6 phút | Owner tự tim bài, tạo playlist, thêm bài/reorder rồi reload | Persistence đa nguồn; chỉ demo phần đã nghiệm thu, cloud writes do owner chủ động |
| 6–8 phút | Owner vào Admin, mở bài native/Edit; upload nếu đã chuẩn bị | Validation, metadata, cover/audio/LRC, UUID giữ nguyên khi sửa; không xóa bài thật để biểu diễn |
| 8–9 phút | Phát native, mở LRC; Profile/Statistics | Lyrics theo timestamp; Charts rỗng do ngưỡng privacy là trạng thái hợp lệ |
| 9–10 phút | Tổng kết kiểm thử và giới hạn | Tách build, authenticated playback, cloud/RLS và signing. Không gọi APK ký debug là production-ready |

Nếu giới hạn request là 10, chọn một Home + một lần refresh stream + một Search tracks (không All) và một artist/album cần thiết; không demo toàn bộ catalog bằng nhiều request. Theo dõi budget thực tế, không spam tạo 429.

Nếu Edge/network lỗi: dừng, trình bày thông báo lỗi và kết quả regression đã có; không chuyển direct API. Native chưa có dữ liệu thì để MANUAL PENDING, không ghi PASS. Kiểm tra âm thanh bằng tai do owner xác nhận, decoder position là bằng chứng riêng.

Các bước ghi History, xóa dữ liệu, logout khi đang phát, RLS hai User và sleep timer hết giờ cần phiên thử nghiệm riêng theo [checklist](FINAL_ACCEPTANCE_CHECKLIST.md).
