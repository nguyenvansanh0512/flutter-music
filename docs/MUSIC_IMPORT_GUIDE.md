# Nhập 10–20 bài nhạc Việt có quyền sử dụng

Repository chưa có bộ audio hợp pháp được xác nhận để nhập. Không tạo Songs giả hoặc tải nhạc từ nguồn bên ngoài. Dùng file của bạn và manifest `music_import_manifest.example.json`; manifest là checklist, chưa có chức năng import tự động.

1. Chuẩn bị 10–20 audio bạn có quyền sử dụng, ảnh bìa có quyền dùng và lyrics UTF-8/LRC nếu có. Lưu bằng chứng quyền tác giả/giấy phép, chủ sở hữu và phạm vi sử dụng; chỉ đánh dấu rights_confirmed khi đã xác nhận. Không đưa mật khẩu/token vào manifest.
2. Điền một entry cho mỗi bài: title, artist, album (nếu biết), genre, duration_seconds (giây), release_date, đường dẫn file trên máy và bằng chứng quyền. Không dùng URL phỏng đoán. Template rỗng không được dùng làm bản ghi Songs.
3. Sau migration 003 và VERIFY, đăng nhập Admin bằng tài khoản đã được cấp trong admin_users. Nhập thử 1–2 bài qua Dashboard: audio, cover, lyrics, metadata; lưu và kiểm tra phát/tua/tạm dừng, ảnh, lời đồng bộ. Sau đó mới nhập các bài còn lại, từng bài qua UI hiện tại. Album là nền tảng dữ liệu nullable; form hiện tại chưa có trường album.
4. Thử sửa metadata và thay file; tải lại Dashboard xác minh trước khi retry nếu trạng thái lưu không rõ. Thử xóa bài thử do bạn chủ động tạo, rồi kiểm tra Favorites native được cascade. Tác vụ này phải do bạn thực hiện; agent chưa upload/tạo/xóa dữ liệu thật.
5. Đăng nhập User khác: kiểm tra tìm kiếm, phát và Favorites; User không được sửa/xóa Songs hoặc cấp Admin.

## Database và Storage khi lỗi

Upload diễn ra trước khi lưu Songs. Nếu bước upload sau thất bại, form dừng lưu và cố dọn các file mới của chính lần thao tác đó sau khi kiểm tra chưa được Songs tham chiếu. Khi lưu thành công, file được giữ. Nếu lỗi mạng khiến không biết DB đã commit chưa, file được giữ và UI yêu cầu kiểm tra Dashboard trước khi retry để tránh mất media hoặc tạo trùng.

Storage và DB không có transaction chung. Lỗi cleanup được báo; file cũ sau thay file/xóa Songs được giữ để kiểm tra thủ công. Không có quét/xóa orphan tự động. Nếu cần dọn, trước hết xác minh không có Songs nào tham chiếu và giữ bản sao. Không xóa toàn bộ bucket.

Lyrics chỉ đồng bộ khi timestamp LRC phù hợp bản audio; Jamendo không được giả lập lyrics. Không chép media Jamendo vào ba bucket songs, song-covers, lyrics.
