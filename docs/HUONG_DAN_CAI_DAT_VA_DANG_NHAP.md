# Hướng dẫn cài đặt và đăng nhập

## 1. Tài khoản

- **Admin hiện tại:** `sanh@gmail.com` — đã được xác nhận có trong `public.admin_users`.
- **Mật khẩu:** dùng mật khẩu bạn đã tự đặt khi đăng ký Supabase Auth. Mật khẩu không được lưu trong tài liệu này và tôi không thể xem lại.
- **User thường:** tự đăng ký bằng email của bạn trên màn hình Sign up; mật khẩu do bạn tự đặt.
- Không có tài khoản hoặc mật khẩu mặc định. Quyền Admin được cấp riêng trong bảng `public.admin_users`.

## 2. Chạy Web trên Windows

Mở PowerShell tại thư mục dự án:

```powershell
cd E:\DNTDD\flutter-music-supabase
$flutter = 'E:\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat'
& $flutter pub get
node tool/prepare_public_env.cjs
if ($LASTEXITCODE -ne 0) { throw 'Public configuration failed' }
& $flutter run --no-pub -d web-server --web-hostname=127.0.0.1 --web-port=5173
```

Khi PowerShell báo `lib\main.dart is being served at http://127.0.0.1:5173`, mở địa chỉ đó trên trình duyệt. Giữ PowerShell mở khi sử dụng; nhấn `q` để dừng. Chế độ `web-server` đang được dùng vì kết nối debugger Chrome trên máy đã timeout.

## 3. Đăng nhập

1. Mở ứng dụng tại `http://127.0.0.1:5173`.
2. Chọn **Sign in**.
3. Đăng nhập Admin bằng `sanh@gmail.com` và mật khẩu bạn đã tự đặt.
4. Để tạo User thường, chọn **Sign up**, nhập email và tự đặt mật khẩu.

Nếu tài khoản Admin vẫn vào giao diện User, đăng xuất, tải lại ứng dụng rồi đăng nhập lại. Kiểm tra rằng SQL cấp quyền được chạy trong đúng Supabase project mà `.env` của ứng dụng đang cấu hình.

## 4. Cấu hình an toàn

- Không ghi mật khẩu, `service_role` key hoặc Jamendo secret vào tài liệu, mã nguồn hay `.env.public`.
- `node tool/prepare_public_env.cjs` tạo/cập nhật `.env.public` từ cấu hình public được cho phép; không thay đổi `.env` gốc.
- Không chạy lại migration của project hiện tại chỉ để khởi động ứng dụng.
