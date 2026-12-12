# Triển khai Web, phân phối Android và Git

## Điều kiện phát hành

Chỉ triển khai khi owner chốt domain, nhận diện và signing, nghiệm thu cloud theo [checklist](FINAL_ACCEPTANCE_CHECKLIST.md), review [báo cáo cuối](PROMPT_12_REPORT.md). Chưa deploy cloud trong lượt bàn giao. Domain/hosting chưa được cung cấp nên HTTPS thực, Auth redirect và Edge CORS của domain vẫn MANUAL PENDING.

## Web

1. Fresh clone theo README, điền public config local, chạy generator rồi `flutter build web --no-pub`. Chỉ upload **nội dung `build/web/`**, không upload repository, .env, docs hoặc credentials. Đây là static SPA, không có backend server Flutter để deploy.
2. Dùng domain HTTPS của owner. Kiểm tra `/`, reload, assets/fonts/cover và stream HTTPS không mixed content. App dùng Navigator imperative, chưa có named deep-link routes cho artist/album; không hứa URL từng trang. Nếu host yêu cầu SPA fallback, rewrite đường dẫn không tồn tại về `/index.html`, nhưng **chặn dotfiles/.env trước fallback**; cho phép riêng `/assets/.env.public` vì đây là public config có chủ đích. Không cache lỗi HTML như file JS.
3. Root hosting dùng base href `/`. Nếu subpath, build lại với `--base-href /music/` và cấu hình đường dẫn server tương ứng; chưa smoke subpath. Cập nhật cache policy cho index/bootstrap khi deploy version mới; kiểm tra trình duyệt cũ sau refresh, không giả định auto-update.
4. Supabase Dashboard → Authentication → URL Configuration: owner đặt Site URL thành URL HTTPS chính thức và allowlist Redirect URLs **chính xác** cần cho email confirmation/reset. Dev giữ `http://127.0.0.1:5173/` khi cần; tránh wildcard rộng trên production. App hiện email/password; chưa nghiệm thu callback email/mobile deep link, không tự thêm OAuth/reset flow.
5. Edge Secret `MUSIC_CATALOG_ORIGINS` thêm origin HTTPS chính xác (scheme + host + port nếu có, không path/slash cuối), giữ localhost khi owner còn cần demo. Không bỏ JWT authentication/quota. Tham khảo [Edge setup](JAMENDO_EDGE_FUNCTION_SETUP.md); hiện function/migration đã được owner triển khai, **không chạy lại migration/deploy chỉ để theo tài liệu**.
6. Owner smoke bằng domain: preflight đúng allow-origin, anonymous/invalid session bị từ chối, authenticated metadata 200; không có credential trong payload, không gọi Jamendo metadata trực tiếp. Audio/cover đi trực tiếp HTTPS. Không spam để tạo 429; quota/isolation cloud vẫn cần chứng minh riêng.

Tài liệu chính thức đã đối chiếu 12/12/2026: [Flutter Web](https://docs.flutter.dev/deployment/web), [Supabase Redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls). Domain chưa có không thể kết luận production deployment PASS.

## Android

`flutter build apk --release --no-pub` tạo `build/app/outputs/flutter-apk/app-release.apk`. **Release mode khác production signing**: Gradle hiện dùng `signingConfigs.debug`, không đổi trong lượt này, không tự tạo keystore. Artifact nếu build đạt chỉ phục vụ review/demo nội bộ.

Trước phát hành owner cần chốt applicationId/brand, quản lý và backup upload keystore riêng, cung cấp signing qua file local/secret manager, cấu hình release Gradle và build lại. Không commit `key.properties`, `.jks`, `.keystore`, mật khẩu hoặc private key. Giữ certificate và versionCode nhất quán khi cập nhật; khác certificate không nâng đè được app đang cài. Không tự uninstall app để xử lý vì sẽ mất local state.

Dùng Android build-tools `apksigner verify --print-certs <apk>` và `aapt dump badging <apk>`; đối chiếu fingerprint, debuggable, min/target SDK và ABI. APK đã kiểm tra không đồng nghĩa ARM device đã chạy. Phân phối file kèm SHA-256/trạng thái signing qua kênh owner chọn; không đăng lên store/cloud trong lượt này. Play Store/AAB cần quy trình riêng. [Flutter Android release](https://docs.flutter.dev/deployment/android).

## Git — owner review rồi mới chạy

Repository thực tế: origin `https://github.com/nguyenvansanh0512/flutter-music.git`, branch hiện tại `main`. Working tree chứa thay đổi tích lũy Prompt 01–12, không chỉ lượt cuối. Danh sách file xem `docs/prompt12-git-files.txt`; không stage logs/build/cache/credentials. Không dùng remote của README lịch sử.

```powershell
git status --short
git diff --check
git diff --stat
git diff
# Sau khi owner review toàn bộ inventory:
git switch -c codex/final-handover
# Stage từng file/nhóm đã review bằng git add -- <paths>; không git add . mù.
git diff --cached --stat
git diff --cached --check
git diff --cached
# Chạy secret audit trên index và review screenshot trước commit.
git commit -m "chore: finalize music app acceptance and handover"
git push -u origin codex/final-handover
```

Đây là lệnh chuẩn bị, agent chưa commit/push/tạo branch/deploy. Nếu branch đã có thì dùng tên mới sau review, không force-push. Secret scan hiện là heuristic và known-value scan, không thay thế review Git history hoặc OCR screenshot. Nếu phát hiện credential thật đã commit trong quá khứ, owner xử lý rotation/history riêng; không tự rewrite Git history.

## Đóng gói local có thể tái lập

Sau hai build thành công và kiểm tra signing/config, có thể dùng Python 3 (standard library):

```powershell
python test/support/inspect_android_apk.py build/app/outputs/flutter-apk/app-release.apk docs/prompt12-apk-inspection.json
python tool/package_handover.py
node test/support/release_audit.cjs
```

Tool đóng gói **artifact đã build**, không build hoặc ký thay owner. Output: `build/handover/web-release.zip`, `manifest.json`, `SHA256SUMS.txt`, cảnh báo phân phối; APK nằm nguyên ở `build/app/outputs/flutter-apk/app-release.apk`. Không commit các output build. Kiểm tra lại certificate sau mọi thay đổi signing; label trong package hiện đánh dấu debug/internal demo, chỉ đổi khi quy trình production signing được triển khai và xác minh riêng.
