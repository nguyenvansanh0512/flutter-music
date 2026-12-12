# Kiến trúc

## Thành phần

Flutter presentation (pages/widgets + Cubit/BLoC) → domain (entities, repository interfaces, use cases) → data (models, repositories, Supabase/HTTP services). `lib/service_locator.dart` đăng ký GetIt; `lib/main.dart` load `.env.public`, HydratedBloc theme storage, Supabase và dependencies trước khi render.

| Phần | Source chính | Trách nhiệm |
| --- | --- | --- |
| UI/state | `lib/presentation/`, `lib/shared/` | Premium UI, Auth, shell, catalog, library, listening, Admin; shared FavoritesCubit đồng bộ nút tim |
| Domain | `lib/domain/` | SongIdentity source/sourceId, repositories/use cases; listening tracker |
| Data | `lib/data/` | Supabase queries/RPC, Jamendo metadata parsing, repository implementations |
| Player | `lib/presentation/song_player/` | Một SongPlayerCubit/decoder dùng chung, queue snapshot, Mini/Full Player, timer/seek/speed; reset phiên |
| Backend | `supabase/migrations/`, `supabase/functions/music-catalog/` | PostgreSQL/RLS/RPC và Edge metadata |
| Config | `tool/prepare_public_env.cjs`, `lib/core/config/` | Whitelist public asset, Edge mặc định; release bỏ dev-direct/client ID |

## Dữ liệu và bảo mật

`auth.users` quản lý đăng nhập; `public."Users"` là profile. `admin_users` + RPC `is_admin` xác định Admin phía server. `Songs` và catalog nghệ sĩ/album/thể loại chứa nhạc nội bộ; ba bucket songs/song-covers/lyrics lưu file.

Favorites và Playlist items dùng source/source_id để nhận diện Supabase/Jamendo; nullable song_id liên kết native. History/Statistics/Charts dùng migration 009; tracker opt-in local, mặc định tắt, tính wall time và checkpoint, charts giữ ngưỡng ≥5 người nghe. RPC Admin 010 đọc aggregate và page 25 dòng. Không coi RLS đã nghiệm thu hai User chỉ vì fixture/SQL local đạt.

Flutter → Edge music-catalog → Auth xác minh User → quota RPC → Jamendo metadata. Handler allowlist operation/origin, không tin user_id do client gửi, fail closed nếu quota lỗi. Gateway `verify_jwt=false` đi kèm **handler bắt buộc xác thực**, không phải public catalog. Audio/cover phát/tải trực tiếp từ HTTPS URL; audio không đi qua Edge. Metadata ở state phiên/dedup in-flight, không mirror catalog vào database.

Storage và PostgreSQL không chung transaction. Admin upload giữ staged/old files khi lỗi hoặc thay file; không tự xóa khi chưa đối chiếu references. Khi Save status unknown phải Refresh, không retry mù.

## Giới hạn

Theme và session có local persistence; queue là snapshot, không cam kết khôi phục audio sau process chết. History có thể mất phần sau checkpoint khi app/browser bị đóng. Chưa có background service/notification/lock-screen controls mới; không suy từ decoder position ra âm thanh nghe thật. Xem [Known issues](KNOWN_ISSUES.md) và [checklist](FINAL_ACCEPTANCE_CHECKLIST.md).
