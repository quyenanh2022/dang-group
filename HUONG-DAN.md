# Cài "Claude đăng hộ" trên một tài khoản Claude bất kỳ

Dùng khi đổi sang tài khoản Claude khác (cần gói có Cowork / lịch tự chạy và Claude in Chrome).

1. **Cài skill**: trong Claude, nói: *"Tạo skill từ file https://github.com/quyenanh2022/dang-group/blob/main/SKILL.md"* rồi bấm lưu trên thẻ đề xuất.
2. **Lấy mã runner**: mở tool Đăng Group → Cài đặt → *Hiện mã runner* (chỉ admin thấy).
3. **Tạo lịch tự chạy** — trong Claude (task đã liên kết máy Mac), nói:
   > Tạo scheduled task "Đăng Group buổi sáng", chạy mỗi ngày 7:40 giờ Việt Nam, cần máy tính này. Nội dung:
   > "Dùng skill dang-group-runner. SUPABASE_URL=…, SUPABASE_KEY=…, RUNNER_SECRET=…. Đọc hàng chờ hôm nay, gửi danh sách cho tôi duyệt, chỉ đăng sau khi tôi trả lời ok."
4. Mỗi sáng điện thoại nhận thông báo → mở phiên đó → trả lời **ok** (hoặc "bỏ dòng 3"). Claude tự đăng đúng giờ trong ngày.

Điều kiện: Mac bật, Chrome mở, tiện ích Claude in Chrome đã kết nối ở **từng profile** có Facebook.

Hết gói trả phí: lịch tự chạy tạm dừng. Đổi các tài khoản FB sang chế độ **Tự đăng** trong tool — lịch và rule giữ nguyên, bạn bấm *Mở & copy* rồi dán và đăng.

## Đổi sang Supabase khác
1. Tạo project mới → SQL Editor → dán và chạy `schema.sql`.
2. Authentication → Sign In / Providers → Google: bật, dán Client ID + Secret của OAuth client Google.
3. Authentication → URL Configuration: Site URL = link GitHub Pages của tool; thêm Redirect URL `<link>/**`.
4. Google Cloud → OAuth client → thêm redirect `https://<project>.supabase.co/auth/v1/callback` và JavaScript origin `https://quyenanh2022.github.io`.
5. Sửa `config.js` (SUPABASE_URL, SUPABASE_KEY) → commit.
