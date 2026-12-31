# Đăng Group · ANZ

Tool xếp lịch đăng bài vào Facebook group theo rule giãn cách. Web tĩnh (GitHub Pages) + Supabase riêng. Đăng nhập Google.

- `index.html`, `config.js`, `sched.js` — giao diện + thuật toán xếp lịch (`sched.js`, có hàm `check` kiểm tra rule).
- `schema.sql` — dán vào Supabase SQL Editor để tạo bảng, phân quyền, hàm cho Claude.
- `SKILL.md`, `HUONG-DAN.md` — skill + hướng dẫn để **bất kỳ tài khoản Claude nào** đăng hộ theo lịch (duyệt 1 lần mỗi sáng).

Rule mặc định (An toàn): tối đa 8 group/ngày/tài khoản FB · cách nhau 25–45 phút ngẫu nhiên · 8h–21h · cùng group cách ≥ 3 ngày · câu mở đầu xoay vòng.
