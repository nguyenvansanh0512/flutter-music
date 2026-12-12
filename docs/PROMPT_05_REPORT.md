# Prompt 05 — Global Player, Mini Player và Playback Queue

Ngày kiểm tra: 10/12/2026. Kết luận: **PARTIALLY READY**.

## Kiến trúc và chức năng

Trước đây Player gắn với trang chi tiết; đóng trang có thể kết thúc vòng đời decoder. Nay DI quản lý một SongPlayerCubit dùng chung, tạo AudioPlayer khi cần trong phiên đăng nhập. Mini/Full Player dùng chung state, chuyển trang không tạo decoder mới. Logout/đổi User xóa queue, sleep, state; hủy subscription và dispose decoder. Phiên kế tiếp tạo decoder mới. Fallback cục bộ chỉ dành cho widget/live test độc lập không khởi tạo DI.

Position, duration, buffered position, loading và completed lấy từ just_audio; không dùng Timer giả lập tiến độ. Timer duy nhất dành cho sleep. Lệnh decoder được tuần tự hóa, generation guard loại kết quả metadata/setUrl cũ. Lỗi giữ queue để người dùng retry, không tự bỏ qua/retry vô hạn.

Đã triển khai Mini Player, queue theo danh sách đang hiển thị, Play Now/Next/Add, chọn/xóa/đổi thứ tự/Clear Upcoming, Next/Previous ngưỡng 3 giây, Auto Next, Shuffle, Repeat Off/One/All; sleep 5/10/15/30/60 phút, hết bài và hủy. Queue dùng ID riêng cho từng lần xuất hiện, phân biệt với SongIdentity; chỉ tồn tại trong phiên. Không lưu queue hoặc cache audio.

Jamendo chỉ refresh metadata bài được chọn qua music-catalog; mở lại cùng bài không reset decoder. Audio dùng URL nguồn trực tiếp. Giữ attribution/license, Favorites và lyrics native. Hai file controller/stream handler cũ không nằm trong đường phát đang dùng; không sử dụng cơ chế tiến độ/cache cũ. Tiện ích đọc duration khi upload Admin là luồng sẵn có riêng, không phải player nghe nhạc song song.

## File chính

- `lib/presentation/song_player/bloc/song_player_cubit.dart`, `song_player_state.dart`: vòng đời, queue và điều khiển.
- `lib/presentation/song_player/widgets/playback_ui.dart`: shell, mini, queue, menu và sleep.
- `lib/presentation/song_player/pages/song_player.dart`: Full Player dùng state chung.
- `lib/main.dart`, `lib/service_locator.dart`: shell/routing và singleton theo phiên.
- Các điểm chọn bài Home/playlist/news/search/artist/genre, Jamendo Discover và Profile: truyền danh sách làm queue; thêm menu queue phù hợp.
- `test/global_player_test.dart`: 22 test mới. Giữ baseline 59 test và live Chrome smoke opt-in.

## Lỗi phát hiện và sửa

- Mini nằm ngoài Navigator nên Tooltip thiếu Overlay: bỏ Tooltip tại các nút Mini, giữ nhãn semantic.
- Play Next khi shuffle phải cập nhật cả thứ tự gốc và thứ tự phát.
- Chrome phát lại bài đã completed có thể phát sinh Completed cũ sau seek, khiến Repeat All chuyển nhầm bài. Chỉ arm completion lại khi decoder ready; bổ sung regression mô phỏng sự kiện trễ, kiểm tra lại Chrome thành công.
- Position vượt duration rất nhỏ ở cuối bài: giới hạn hiển thị theo duration decoder; completed hiển thị đúng cuối bài.

## Kiểm thử tự động

- `flutter analyze --no-pub`: **PASS**, No issues found (8,7 giây).
- `flutter test --no-pub`: **81 PASS, 1 SKIP** (12 giây). Skip là live test opt-in, không đổi thành PASS.
- `flutter build web --no-pub`: **PASS**, Built build/web (171 giây), sau bản sửa completed cuối cùng.
- `git diff --check`: không có lỗi whitespace; Git cảnh báo chuyển LF/CRLF ở các file hiện có.

Test mới bao phủ decoder dùng chung/lazy/dispose, Mini/Full và màn hình 320×640, queue rỗng/trùng/hỗn hợp nguồn, chỉnh queue, next/previous, completed trùng, shuffle/repeat, metadata stale và setUrl chạy tuần tự, lỗi decoder/retry, logout/đổi User, timer thay thế/hủy và ưu tiên hết bài. Kiểm tra timer theo thời gian giả lập, không tuyên bố đã chờ đủ 60 phút thật.

## Chrome thật, Edge mode

Trong phiên User hiện có đã quan sát decoder/progress và chỉ báo audio Chrome:

- Wish You Were Here tải duration 04:30; đóng Full sang Home/Search/Profile vẫn tiến triển; Mini đồng bộ, mở lại Full không reset vị trí.
- Đổi sang tab trống rồi quay lại sau khoảng 10 giây vẫn phát. Đây chỉ là kiểm tra đổi tab ngắn.
- Next chuyển REDLIGHT, duration 03:10; Previous sau 3 giây về đầu, Previous khi đang pause ở đầu chuyển bài trước.
- Queue: kéo đổi thứ tự, xóa, Clear Upcoming, thêm bản trùng bằng Play Next và chọn trực tiếp; bài hiện tại tiếp tục phát khi chỉnh các bài khác.
- Seek sát cuối Wish kích hoạt Auto Next sang REDLIGHT. Bật Shuffle giữ bài hiện tại; quan sát các chế độ repeat.
- Sleep hết bài dừng đúng với Repeat One/All. Sau sửa race, Play lại REDLIGHT giữ đúng bài và tiến triển 00:00 → 00:05.
- Đã mở đủ lựa chọn sleep và chọn 5 phút; chưa xác minh hết 5 phút thực tế.

Chưa xác nhận chất lượng âm thanh bằng tai. Native Songs và Favorites hiện rỗng nên chưa nghiệm thu phát native/LRC thật hoặc batch Favorites có dữ liệu. Không tự ghi Favorites, upload, CRUD hoặc đổi quyền cloud.

Trước khi cửa sổ demo cũ đóng, smoke sử dụng **9 request metadata chủ động**: 2 popular (khởi động/hot restart) và 7 lần chọn/chuyển bài, gồm lần tái hiện lỗi đã sửa. Không preload toàn queue, không spam 429. Không gồm OPTIONS/ảnh/audio/Auth/RPC nội bộ. Số sau khởi chạy lại được cập nhật ở mục runtime bên dưới. Đếm theo thao tác kích hoạt service, không phải capture toàn bộ packet.

## Giới hạn và phần chưa nghiệm thu

Logout/đổi User và hủy timer đã PASS test tự động; logout khi phát chưa nghiệm thu Chrome vì cửa sổ phiên smoke đã đóng trước bước này. Không đánh dấu PASS runtime cho bước đó. Chưa nghiệm thu hai User thật, Admin CRUD, Favorites có dữ liệu, native LRC hoặc lỗi nguồn thật.

Web có thể trì hoãn/suspend timer ở tab nền. Deadline tuyệt đối được kiểm tra khi resume và nhận position; không bảo đảm tắt đúng giây khi trình duyệt/OS suspend. Chưa triển khai hoặc kiểm thử Android/iOS background, lock screen, media notification. Tham khảo [just_audio AudioPlayer](https://pub.dev/documentation/just_audio/latest/just_audio/AudioPlayer-class.html) và [giới hạn timer trình duyệt](https://developer.mozilla.org/en-US/docs/Web/API/Window/setTimeout#reasons_for_delays_longer_than_specified).

## Kiểm thử thủ công tiếp theo

1. Đăng nhập User trên http://127.0.0.1:5173/, Play Jamendo, chuyển Home/Search/Profile rồi mở Mini: nhạc và vị trí phải liên tục.
2. Menu bài hát: Play Next/Add to Queue; mở queue, chọn/kéo/xóa/Clear Upcoming; kiểm tra bản trùng, Next/Previous, shuffle và cả ba repeat.
3. Thử sleep 5 phút/hủy/thay timer và hết bài; logout khi đang phát: nhạc dừng, Mini/queue/timer biến mất. Đăng nhập lại không được mang queue phiên trước.
4. Tự kiểm tra Favorites đa nguồn/reload; dùng dữ liệu native hợp lệ để thử audio/LRC; tự đăng nhập Admin kiểm tra chức năng hiện có. Không gửi mật khẩu/token.

Đề xuất Prompt 06: nghiệm thu dữ liệu native/Favorites và hai User thật, rồi kiểm thử vòng đời/background trên thiết bị Android/iOS trước khi quyết định bổ sung dịch vụ nền.

Không sửa .env, cấu hình Jamendo, schema/migration/deployment cloud hoặc dependency trong Prompt 05; không commit/push. Các thay đổi từ prompt trước được giữ nguyên.

## Runtime cuối

Đã khởi chạy lại Chrome bằng `flutter run --no-pub -d chrome --web-hostname=127.0.0.1 --web-port=5173`, không truyền direct/Client ID/define file (cả ba boolean False). HTTP **200**, Flutter kết nối debug thành công, Supabase init completed; UI Home khôi phục phiên và hiển thị catalog Jamendo. Giữ tiến trình chạy để người dùng kiểm thử.

Lần khởi chạy lại thêm **1 popular**, tổng **10 request metadata chủ động** trong lượt smoke (giới hạn 15). Thử click Play cuối bị công cụ chặn trước khi gửi input vì phát hiện người dùng đang thao tác; không tính là request đã chạy. Để nguyên phiên User và không tiếp tục can thiệp UI. Chưa kiểm tra logout thật; người dùng thực hiện bước 3 ở trên.
