# Live UI smoke — tab IAB riêng, 11/12/2026

Không phải fixture. Browser khôi phục phiên Admin app hiện có; không đọc/copy JWT/password, không thao tác các cửa sổ Chrome Supabase/Google Sheets của owner. Tab kiểm thử đã đóng, web-server vẫn chạy.

| Đường kiểm tra | Kết quả quan sát |
| --- | --- |
| Startup/session/AdminGate | Tới Admin Overview, không màn lỗi startup. |
| Overview/RPC 010 | Songs/artists/albums/genres/added 30 days đều 0; recently added empty. |
| Songs/RPC 010 | Empty state, Page 1, Previous/Next disabled; submit `Nhạc Việt %_` không lỗi UI. Không có rows để nghiệm thu pagination nhiều trang/filter theo quan hệ. |
| Artists/Albums/Genres | Mỗi trang có Search/Create và empty state, không nhấn Create/Edit/Delete. |
| Media | List root songs, song-covers, lyrics đều thành công và rỗng; không cleanup. |
| Analytics/009 | Local Music only được chọn, App Charts empty, thông báo ít nhất 5 distinct listeners. Không tạo history hoặc gọi metadata Jamendo. |
| Health | Auth/Admin Available, schema 010 Available; kiểm tra songs Storage Available. Edge/Jamendo vẫn Not checked. |
| Upload Center/Form | Mở form đủ 6 phần, không chọn file. Nhấn Add Song khi Title/Artist trống: chỉ báo hai validation errors; source dừng trước upload/DB. Không phát sinh bài hát. |

Đã xem screenshot live Overview và Media qua công cụ; không lưu ảnh chứa session/credential. Các PNG trong `docs/screenshots/prompt11` là fixture, không đổi nhãn thành Chrome thật.

Không nghiệm thu đăng nhập bằng mật khẩu, đăng ký, playback, upload/CRUD, persistence, hai User, timer hết giờ hoặc Android. Metadata budget toàn lượt vẫn **2/20** (hai probe anonymous/invalid-session trước đó); không gọi upstream Jamendo thành công trong smoke này.
