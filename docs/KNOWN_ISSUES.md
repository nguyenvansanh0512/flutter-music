# Known issues — 12/12/2026

Không có phát hiện P0 trong phạm vi đã kiểm tra; chưa đủ bằng chứng để kết luận không còn P0 trên cloud/thiết bị thật. Trạng thái chung **PARTIALLY READY**.

| ID / mức | Trạng thái | Bằng chứng / bước tiếp theo |
| --- | --- | --- |
| ANDROID-01 · P1 | FIXED build/startup · 11.1 | Plugin DSL; AGP 9.1.0/Kotlin 2.4.0/Gradle 9.3.1 theo template Flutter hiện tại. Sửa Kotlin cache cross-drive và file_picker compile SDK 36. APK build/install, Supabase init và Auth UI trên Pixel_6a API 35 đạt; Prompt 12 đã PASS User login/Jamendo playback smoke (owner nghe được); cloud writes/lifecycle còn pending. Xem PROMPT_11_1_REPORT.md. |
| CLOUD-01 · acceptance blocker | MANUAL PENDING | Đã dùng phiên Admin app khôi phục trong tab riêng để kiểm tra các đường đọc, không lấy token. Overview/catalog/Songs hiện rỗng. Chưa nghiệm thu upload/native/LRC/Favorites/Playlist/History/RLS hai User. Không ghi FAIL khi chỉ thiếu bằng chứng. |
| STORAGE-01 · acceptance blocker | MANUAL PENDING | Bucket metadata anonymous: 400/NoSuchBucket. Sau đó phiên Admin đã list thành công root của cả ba bucket, đều rỗng; không còn coi đây là bằng chứng thiếu bucket. Owner vẫn cần kiểm tra giới hạn size/MIME/public/policies trong Dashboard; không nới RLS. |
| NETWORK-01 · P2 | LIMITED | Các đường đọc chính có timeout; request HTTP nền không luôn hủy được. Upload/auth/mutation chưa có cancellation/end-to-end timeout đồng bộ toàn luồng; không tự retry khi trạng thái commit không rõ. Kiểm tra offline/slow writes bằng tài khoản thử nghiệm. |
| PRIVACY-01 · P1 | FIXED local | Profile cũ có thể còn khi đổi owner/response tới muộn. Thêm session listener/generation/owner fence, reset state; regression đạt. Không phải chứng nhận cloud RLS hai User. |
| ERROR-01 · P2 | FIXED local | Unknown Auth errors từng forward raw text. Thay bằng thông báo cố định, kiểm tra lỗi chứa dữ liệu giả nhạy cảm không đi ra UI. |
| CONFIG-01 · P2 | FIXED build | `.env` từng đóng gói nguyên vẹn gồm ADMIN_EMAIL. Chuyển asset sang whitelist `.env.public`; giữ nguyên `.env` gốc; generator và public-asset regression. **Phải chạy generator sau thay đổi `.env` hoặc fresh clone trước run/build.** Supabase publishable/anon key vẫn công khai theo thiết kế, cần RLS. |
| PLAYER-01 · P2 | FIXED local | Speed của phiên trước có thể lệch decoder mới và history. Reset speed khi resetSession; kiểm thử injected clock + decoder đạt. |
| UI-01 · P2 | FIXED fixture | Overflow 200% ở playlist grid Library và promo Auth; grid tăng height theo text scale, promo cuộn. Không coi là audit WCAG đầy đủ. |
| ANDROID-02 · P1 | FIXED APK verified | APK merge có INTERNET; app startup và Supabase init thành công. Không có MissingPluginException trong log tiến trình ở thời điểm kiểm tra. Prompt 12 đã nghiệm thu Jamendo audio smoke; file picker/native/cloud còn pending. |
| PERF-01 · P2 | FIXED measured VM | Queue projection O(n²) → O(n), giữ ID/order/duplicate entries. Microbenchmark có số trước/sau; không suy ra frame rate/startup/memory Web hoặc Android. |
| PLATFORM-01 | BLOCKED / NOT APPLICABLE | Windows thiếu Visual Studio và chưa có decoder Windows được nghiệm thu; iOS chỉ source review trên Windows, không build/run. Không triển khai background service/media notification mới. |

Giới hạn giữ nguyên: browser close/suspend có thể mất phần history sau checkpoint; charts ≥5 người nghe không phải chống gian lận/ẩn danh tuyệt đối; media inventory không chứng minh orphan; staged/old Storage files giữ để review; bulk import là checklist thủ công. Chi tiết còn lại: [Prompt 10](PROMPT_10_REPORT.md), [checklist nghiệm thu](FINAL_ACCEPTANCE_CHECKLIST.md).

Android 11.1: plugin audio_session/shared_preferences_android còn cảnh báo legacy KGP; cần migration có kiểm soát về sau. Một popup System UI không phản hồi của emulator đã được chọn Wait, app tiếp tục điều hướng. Không coi đây là crash app, cũng không chứng nhận lifecycle ổn định. Ổ C từng còn 1,9 GB ở Prompt 11.1; Prompt 12 trước build có 52,88 GB và sau build còn 52,85 GB. Release signing vẫn dùng debug như trước, chưa sẵn sàng phát hành production.


Prompt 12: C đã có 52,88 GB trống trước build, blocker dung lượng 1,9 GB lịch sử đã gỡ. Release signing vẫn debug; production release BLOCKED cho tới owner chuẩn bị certificate/brand/domain. Android User login/Jamendo decoder + audible output, Play/Pause/Resume/Seek/Next và Queue/Mini/Full sync đã smoke PASS; không đồng nghĩa cloud writes/native/RLS PASS.

ANDROID-LIFECYCLE · OPEN: emulator đột ngột biến mất khỏi cửa sổ/adb khi chuyển Library; owner không đóng. Chưa xác định root cause host/emulator/app. Đã mở lại cùng AVD với log, không Wipe Data. Không tuyên bố Library/lifecycle PASS hoặc sửa source tùy đoán.

Sau restart Prompt 12: xuất hiện ANR Digital Wellbeing/System UI; chọn Wait rồi User session khôi phục, Library/Profile empty state mở được. Không tái hiện được lỗi app Library, root cause emulator exit chưa rõ. APK release-mode build đạt nhưng certificate CN=Android Debug nên production signing vẫn BLOCKED. Web release root/public asset 200, raw env 404; Admin Overview phiên khôi phục đọc được (catalog 0).


