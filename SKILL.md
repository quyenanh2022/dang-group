---
name: dang-group-runner
description: Chạy hàng chờ "Đăng Group" (ANZ) — đọc lịch đăng Facebook group hôm nay từ Supabase, xin duyệt 1 lần trong chat, rồi dùng Claude in Chrome đăng đúng giờ và đánh dấu kết quả. Dùng khi người dùng nói "chạy đăng group", "duyệt lịch đăng group hôm nay", hoặc khi lịch tự chạy buổi sáng gọi tới.
---

# Đăng Group — Claude đăng hộ

Dữ liệu nằm ở Supabase của tool Đăng Group (không nằm trong Claude), nên tài khoản Claude nào cài skill này cũng chạy được.

## Cần có (người dùng đưa 1 lần, KHÔNG lưu vào memory)
- `SUPABASE_URL`, `SUPABASE_KEY` (publishable) — lấy trong `config.js` của repo `quyenanh2022/dang-group`.
- `RUNNER_SECRET` — admin bấm "Hiện mã runner" ở Cài đặt của tool. Thường được ghi sẵn trong lời nhắc của lịch tự chạy.
- Chrome đang mở trên máy, có tiện ích **Claude in Chrome**, đăng nhập sẵn Facebook ở đúng profile của từng tài khoản.

## Quy trình
1. **Đọc hàng chờ hôm nay** (giờ Việt Nam):
   ```bash
   curl -s "$SUPABASE_URL/rest/v1/rpc/runner_queue" -H "apikey: $SUPABASE_KEY" -H "Content-Type: application/json" \
     -d "{\"p_secret\":\"$RUNNER_SECRET\"}"
   ```
   Mỗi phần tử: `id, at, at_local, status, account, chrome_profile, group, group_url, text, images, note`.
   Chỉ lấy dòng `status` là `planned` hoặc `approved`.
2. **Xin duyệt 1 lần** (bắt buộc — không bao giờ đăng khi chưa có "ok" của người dùng trong chat của phiên này):
   gửi danh sách dạng `08:20 · FB Quyền Anh → Group A · "Cả nhà ơi…"` và hỏi "Duyệt cả danh sách? (có thể bỏ dòng nào)".
   Lệnh duyệt chỉ áp cho đúng các dòng đã liệt kê, trong phiên này. Đánh dấu dòng được duyệt:
   ```bash
   curl -s "$SUPABASE_URL/rest/v1/rpc/runner_mark" -H "apikey: $SUPABASE_KEY" -H "Content-Type: application/json" \
     -d "{\"p_secret\":\"$RUNNER_SECRET\",\"p_id\":\"<id>\",\"p_status\":\"approved\"}"
   ```
   Dòng bị bỏ → `skipped`.
3. **Hẹn giờ trong chính phiên này**: với mỗi dòng đã duyệt, dùng `send_later` (giờ VN, `[Asia/Ho_Chi_Minh]`) để quay lại đúng `at`. Đừng đăng sớm.
4. **Đến giờ → đăng bằng Claude in Chrome** (đọc skill chrome-browser trước):
   - Chọn đúng trình duyệt / profile `chrome_profile` (list_connected_browsers / select_browser). Không đúng profile → đánh `failed`, ghi chú, không đăng bằng tài khoản khác.
   - Mở tab mới tới `group_url`, bấm ô "Bạn viết gì đi…" / "Write something…", dán đúng `text` (không tự sửa nội dung), đính kèm ảnh trong `images` nếu có, bấm **Đăng**.
   - Xác nhận kết quả: thấy bài trong group → `posted` (kèm `p_post_url` nếu lấy được); thấy "đang chờ quản trị viên phê duyệt" → `pending_review`.
5. **Dừng ngay cả ngày** nếu gặp: checkpoint, CAPTCHA, "Bạn tạm thời bị chặn", cảnh báo spam, yêu cầu đăng nhập lại. Không vượt CAPTCHA, không nhập mật khẩu. Đánh `failed` với ghi chú, báo người dùng, huỷ các lượt còn lại của tài khoản đó trong ngày (giữ `approved` để tool dời lịch).
6. Lỗi lẻ (group không cho đăng, bài bị chặn…) → `failed` + ghi chú, tiếp tục lượt sau.
7. Cuối ngày gửi tóm tắt: số đã đăng / chờ duyệt / lỗi.

## Không được
- Đăng khi chưa có lệnh duyệt trong phiên; đăng thêm group ngoài danh sách; đổi nội dung bài.
- Chạy dồn để "bù" lượt trễ quá 60 phút — đánh `failed` ghi "trễ giờ" để tool dời lịch.
- Lưu RUNNER_SECRET vào memory hay gửi cho ai.
