# Tự nhập kho nhạc Việt để demo

Chỉ dùng bản thu, ảnh và lời do bạn sở hữu hoặc được phép sử dụng/phân phối. Không lấy nhạc từ YouTube/Zing/NhacCuaTui hoặc sao chép audio Jamendo vào Storage.

## Chuẩn bị lần đầu

Migration 003/004/006/007/009 đã được owner xác nhận theo bối cảnh Prompt 10. **Không chạy lại**. Owner chạy toàn bộ `supabase/migrations/010_admin_management.sql`, tiếp theo `docs/VERIFY_010.sql` (6 OK), rồi reload. Xem [migration và rollback](DATABASE_MIGRATION_010.md). Chưa có 010 thì Overview/Songs báo cần cấu hình; Upload Center/catalog hiện có vẫn dùng quyền/schema nền. Agent không chạy SQL hoặc ghi dữ liệu cloud.

1. Mở http://127.0.0.1:5173/, vào Admin Login và tự nhập tài khoản đã có quyền trong admin_users. Đăng nhập thường không tự cấp Admin. Không gửi mật khẩu/token cho agent.
2. Trong **Artists**, nhấn Create. Nhập tên có dấu, biography và HTTPS artwork URL tùy chọn. Hai nghệ sĩ trùng tên vẫn có ID riêng; không tự gộp. Save xong Refresh để đối chiếu.
3. Trong **Albums**, Create, nhập tên/description, chọn đúng Artist và ngày YYYY-MM-DD nếu có. Artwork là HTTPS URL tùy chọn, chưa có picker upload ảnh catalog riêng. Album không bắt buộc cho một single.
4. Trong **Genres**, Create tên/description; tránh tạo tên trùng. Bài hát có thể chọn nhiều thể loại. Enter trong ô Search để tìm; Load more lấy trang tiếp theo. Danh sách hiện sắp xếp tên A–Z.

## Upload một bài

5. Mở **Upload Center → Open Upload Center** hoặc **Songs → Upload**. Quy trình: thông tin bài → quan hệ catalog → audio → artwork → lyrics → review/save.
6. Nhập Title, chọn Artist/Album/Genres bằng catalog fields. Dùng ID qua picker, không chỉ nhập tên giống nhau. Album phải thuộc đúng artist. Track number là số nguyên dương tùy chọn; không đặt số giả. Legacy text vẫn dùng được khi chưa gắn quan hệ, nhưng nên chọn catalog để hỗ trợ thống kê/link phía User.
7. Chọn **MP3 hoặc WAV**. App kiểm tra extension/chữ ký nội dung và decoder đo duration; không chỉ tin tên file. Giới hạn app 50 MB, duration ít nhất 1 giây và dưới 4 giờ khi chọn file mới. Bucket cloud có thể đặt giới hạn thấp hơn và vẫn là nơi quyết định chấp nhận file. Không đổi đuôi để vượt validation; chuyển đổi file bằng công cụ hợp pháp của bạn nếu cần.
8. Chọn cover **PNG/JPEG/WebP**, tối đa 5 MB và 16 megapixels; phải decode được. Có preview trong form. Giới hạn bucket thấp hơn có thể làm upload bị từ chối.
9. LRC không bắt buộc. Chọn file `.lrc` mã hóa **UTF-8**, có timestamp hợp lệ và lời không rỗng, tối đa 1 MB. Ví dụ định dạng: `[00:12.30]Dòng lời của bạn`. File `.txt` hoặc văn bản không timestamp không được coi là LRC đồng bộ.
10. Kiểm tra metadata tiếng Việt và release date, nhấn Add Song đúng một lần. UI khóa thao tác lúc xử lý; hiển thị giai đoạn audio/artwork/lyrics/database, không có phần trăm tiến độ giả. Chỉ báo thành công sau database xác nhận.

## Kiểm tra sau lưu / chỉnh sửa

11. Refresh Songs, tìm tên bài/artist; thử các filter và sort. Trang lấy tối đa 25 bài, dùng Next/Previous. Desktop là table (cuộn trong table nếu thiếu chỗ), mobile là card. Không quản trị catalog Jamendo ở đây.
12. Chọn **Preview in global player** để nghe bằng player chung, không tạo decoder nghe thử song song. Hoặc Back to music, tìm bài native trong Search/Explore/các trang artist/album/genre. Kiểm tra Play/Pause/Resume/Seek/duration; mở Lyrics để xác minh timestamp bằng bản thu thực tế.
13. Chọn Edit: giữ UUID hiện tại, chỉ thay file khi bạn chọn file mới. Không đổi URL/UUID thủ công. Save, reload, kiểm tra Favorites/Playlist vẫn tham chiếu bài này và History còn định danh. File cũ được giữ để đối chiếu thủ công, không tự xóa khi thay cover/audio/LRC.
14. Delete song luôn có xác nhận. Đây là xóa row native, không phải xóa Storage. Favorites/playlist references theo FK hiện có; History giữ source/source_id theo migration 009. Kiểm tra ảnh hưởng trên tài khoản thử nghiệm trước demo. Không xóa dữ liệu chỉ để dọn giao diện.

## Khi gặp lỗi

| Thông báo/tình huống | Cách xử lý |
| --- | --- |
| Admin permission required | Kiểm tra đã đăng nhập đúng tài khoản có admin_users; không tự cấp quyền qua Flutter. |
| Require migration 010 | Owner chạy 010 rồi VERIFY, reload/Refresh. Không chạy lại migration cũ. |
| File empty/content mismatch | Chọn file gốc đúng định dạng; đổi extension không sửa được file hỏng. |
| Không đo được duration | Thử MP3/WAV hợp lệ khác; chờ decoder hoàn tất. Không tự nhập duration giả. |
| Storage upload failed | Kiểm tra network, bucket tồn tại, giới hạn size/MIME và Admin write policy trong Dashboard. Không nới RLS. |
| Database rejected | Sửa metadata/artist–album/track number theo lỗi giao diện, Refresh rồi lưu lại có kiểm soát. File đã upload có thể còn trong Storage. |
| Save status unknown | **Không bấm tạo lại**. Quay về Songs, Refresh/tìm bài; owner đối chiếu database/Storage. Mạng lỗi không chứng minh transaction đã thất bại. |
| File cũ/file upload dở còn trong Storage | Media Management chỉ đọc, không xác định orphan từ một trang dữ liệu. Owner đối chiếu mọi tham chiếu trước khi dọn thủ công trong Dashboard. |
| Charts chưa có dữ liệu | Giữ ngưỡng ≥5 người nghe thật, không tạo lượt nghe giả. |

Storage và PostgreSQL không chung transaction. Luồng mới giữ staged/old files khi lỗi hoặc thay file; không tự cleanup vì chưa có khóa chung đủ an toàn trước tham chiếu đồng thời. Đóng tab có thể để lại file đã upload nhưng chưa lưu metadata. Không cam kết exactly-once khi kết quả mạng không rõ; UI chặn retry mù trong cùng form.

## Chuẩn bị nhiều bài cho demo

Dùng [manifest mẫu](templates/native_music_manifest.json) như checklist **nhập thủ công**, không phải nút bulk import. Điền metadata và các tên file local, chọn đúng artist/album ID trong UI; upload một bài, nghe/kiểm tra LRC, rồi mới nhập bài tiếp. Không cần tự động bulk khi upload một bài chưa được nghiệm thu thật.

Tự kiểm thử thêm bằng hai User: tim/bỏ tim và reload; Playlist CRUD/reorder; bật Record listening history rồi nghe ≥30 giây, kiểm tra History/Stats và quyền riêng tư; logout khi đang phát; Sleep Timer hết giờ. Admin không được đọc Favorites/Playlist/History riêng tư của User khác. Không gửi credential hay ảnh chứa thông tin cá nhân.
