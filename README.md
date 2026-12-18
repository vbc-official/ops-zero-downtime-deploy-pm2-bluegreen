# Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)

> **Nhóm chuyên môn:** Hạ tầng Cloud, VPS, DevOps & SecOps | **Kho độc lập:** `vbc-official/ops-zero-downtime-deploy-pm2-bluegreen` | **Giấy phép:** MIT

Thiết lập quy trình phát hành phiên bản mới không làm rớt kết nối người dùng (Zero-Downtime Deployment) bằng hai mô hình thực chiến: PM2 Cluster Reload (Graceful Shutdown) và Blue/Green Deployment chuyển đổi upstream trên Nginx/Caddy.

---

## 1. Chức năng cốt lõi của Skill

Skill này giúp AI Agent và người dùng thực hiện trọn vẹn nghiệp vụ **Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)** theo quy trình chuẩn hóa:
1. **Kiểm tra & thu thập đủ đầu vào bắt buộc:** Tự động rà soát 4 trường dữ liệu đầu vào trước khi xử lý.
2. **Thực thi theo quy trình 5 bước chuẩn:** Dẫn dắt từng bước từ phân tích điều kiện, áp dụng căn cứ pháp lý đến hoàn thiện hồ sơ/kết quả đầu ra.
3. **Kiểm soát rủi ro & nghiệm thu:** Áp dụng các quy tắc kiểm soát bắt buộc, cảnh báo lỗi thường gặp và xuất checklist nghiệm thu 4 điểm.

## 2. Khi nào kích hoạt & Câu lệnh gọi mẫu

- Mỗi lần deploy code mới người dùng bị lỗi 502 Bad Gateway trong vài giây hoặc bị ngắt giữa chừng khi đang gọi API/thanh toán.
- Ứng dụng Node.js chạy đơn luồng cần tận dụng đa nhân CPU và reload từng worker nối tiếp nhau.
- Cần khả năng quay lui (Rollback) tức thì trong vòng 5 giây nếu phiên bản mới phát sinh lỗi nghiêm trọng.

**Ví dụ câu lệnh gọi AI Agent (Prompt mẫu):**
- *"Áp dụng skill `ops-zero-downtime-deploy-pm2-bluegreen` để thực hiện: Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)."*
- *"Kiểm tra dữ liệu đầu vào và lập checklist nghiệm thu cho nghiệp vụ Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)."*
- *"Hướng dẫn chi tiết từng bước và cảnh báo lỗi thường gặp khi làm Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)."*

## 3. Căn cứ pháp lý & Chuẩn nghiệp vụ

- PM2 Cluster Mode & Graceful Shutdown Specification (tín hiệu SIGINT/SIGTERM và wait_ready).
- Blue/Green Deployment Pattern (Martin Fowler) cho chuyển đổi lưu lượng không gián đoạn và rollback nhanh.
- Nguyên tắc Graceful Connection Draining đảm bảo request đang xử lý hoàn tất trước khi tiến trình cũ thoát.

## 4. Dữ liệu đầu vào cần chuẩn bị

| Trường dữ liệu | Mô tả & Yêu cầu cụ thể |
| :--- | :--- |
| **Kiến trúc ứng dụng & số nhân CPU** | Loại ứng dụng (Node.js/PM2 hay Docker container) và số nhân vCPU của máy chủ. |
| **Cơ chế xử lý tín hiệu tắt (Shutdown)** | Thời gian tối đa một request hợp lệ cần để hoàn thành (kill_timeout) và cổng healthcheck. |
| **Chiến lược Database Migration** | Quy trình chạy schema migration tương thích ngược (expand-and-contract) trước khi đổi code. |
| **Reverse Proxy đang dùng** | Nginx hoặc Caddy làm lớp điều hướng lưu lượng bên ngoài. |

**Mẫu JSON đầu vào (`input.json`):**
```json
{
  "Kiến trúc ứng dụng & số nhân CPU": "<Loại ứng dụng (Node.js/PM2 hay Docker container)>",
  "Cơ chế xử lý tín hiệu tắt (Shutdown)": "<Thời gian tối đa một request hợp lệ cần để hoàn >",
  "Chiến lược Database Migration": "<Quy trình chạy schema migration tương thích ngượ>",
  "Reverse Proxy đang dùng": "<Nginx hoặc Caddy làm lớp điều hướng lưu lượng bê>"
}
```

## 5. Quy trình thực hiện chi tiết từng bước

### Bước 1: Cài đặt Graceful Shutdown trong mã nguồn ứng dụng
  - Lắng nghe tín hiệu SIGINT và SIGTERM: ngừng nhận kết nối mới (server.close()), đợi các request đang chạy hoàn tất rồi mới đóng kết nối Database/Redis.
  - Với PM2 wait_ready: gọi process.send('ready') ngay sau khi server lắng nghe cổng và kết nối DB thành công.

### Bước 2: Thiết lập PM2 Cluster Mode (nếu dùng PM2)
  - Tạo ecosystem.config.cjs với exec_mode: 'cluster', instances: 'max' (hoặc số cụ thể), wait_ready: true, listen_timeout: 10000, kill_timeout: 5000.
  - Sử dụng lệnh pm2 reload ecosystem.config.cjs --update-env thay cho pm2 restart để PM2 khởi động worker mới và đợi ready trước khi tắt worker cũ.

### Bước 3: Thiết lập mô hình Blue/Green với Nginx/Docker (nếu dùng Container)
  - Chạy hai slot cổng tách biệt: Blue (ví dụ 127.0.0.1:3001) và Green (127.0.0.1:3002), cùng tệp cấu hình upstream /etc/nginx/conf.d/app-upstream.inc.
  - Khi deploy bản mới vào slot đang nghỉ, kiểm tra healthcheck cục bộ đạt 200 OK liên tiếp trước khi cập nhật upstream sang slot mới và chạy nginx -s reload.

### Bước 4: Xử lý Database Migration tương thích ngược
  - Áp dụng quy tắc Expand-and-Contract: chỉ thêm cột/bảng mới (nullable hoặc có default) trước khi chuyển lưu lượng; không xóa hoặc đổi tên cột đang được bản cũ sử dụng.
  - Chạy bước dọn dẹp cột cũ ở lần phát hành tiếp theo sau khi bản cũ đã ngừng hoàn toàn.

### Bước 5: Kiểm thử chịu tải trong lúc deploy và chuẩn bị Rollback
  - Dùng kịch bản gọi API liên tục (như hey hoặc k6) trong lúc thực hiện pm2 reload hoặc chuyển đổi Blue/Green để xác nhận tỷ lệ lỗi 502/503 bằng 0%.
  - Giữ slot cũ ở trạng thái sẵn sàng trong 15-30 phút sau deploy để chuyển ngược upstream ngay nếu phát hiện lỗi.

## 6. Công thức, Định mức & Quy tắc kiểm soát

- Quy tắc PM2: Không bao giờ dùng pm2 restart trên Production; luôn dùng pm2 reload (và ứng dụng phải có Graceful Shutdown).
- Công thức thời gian chờ tắt: kill_timeout >= Thời gian xử lý request lâu nhất + 2 giây dự phòng.
- Mọi thay đổi Database Schema khi Zero-Downtime phải tương thích đồng thời cả phiên bản Blue và Green.

## 7. Lỗi thường gặp & Checklist nghiệm thu

### Lỗi thực tế cần tránh
- [!] Dùng pm2 reload nhưng code không có process.send('ready') hoặc không bắt SIGINT, khiến PM2 cắt ngang kết nối đang chạy.
- [!] Chạy migration xóa cột hoặc đổi kiểu dữ liệu ngay trước khi deploy, làm phiên bản đang chạy sập hàng loạt.
- [!] Tắt container Blue ngay lập tức sau nginx -s reload mà không chờ vài giây cho các kết nối đang mở hoàn tất.

### Checklist đầu ra bắt buộc
- [ ] Mã nguồn đã cài đặt Graceful Shutdown và healthcheck endpoint.
- [ ] Tệp ecosystem.config.cjs (nếu dùng PM2) hoặc script deploy-blue-green.sh tự động kiểm tra healthcheck trước khi switch.
- [ ] Kiểm thử thực tế cho thấy 0 request 502 Bad Gateway trong quá trình phát hành.
- [ ] Kịch bản Rollback một lệnh đã được kiểm chứng.

## 8. Hướng dẫn Cài đặt & Cấu trúc Kho

### Cài đặt trực tiếp vào dự án / công cụ AI
```bash
git clone https://github.com/vbc-official/ops-zero-downtime-deploy-pm2-bluegreen.git
```

- **Antigravity Plugin:** chép thư mục này vào `%USERPROFILE%\.gemini\config\plugins\ops-zero-downtime-deploy-pm2-bluegreen` (Windows) hoặc `~/.gemini/config/plugins/ops-zero-downtime-deploy-pm2-bluegreen` (macOS/Linux).
- **Standalone Skill (Antigravity / Claude Code / Codex / Cursor / Gemini CLI):** chép `skills/ops-zero-downtime-deploy-pm2-bluegreen/` vào `.agents/skills/ops-zero-downtime-deploy-pm2-bluegreen` hoặc `.claude/skills/ops-zero-downtime-deploy-pm2-bluegreen`.

### Cấu trúc tệp trong Repository
```text
ops-zero-downtime-deploy-pm2-bluegreen/
├── SKILL.md                              # Hướng dẫn chuẩn cho AI Agent (YAML + 6 mục)
├── skills/ops-zero-downtime-deploy-pm2-bluegreen/SKILL.md         # Bản tương thích Plugin/Agents
├── plugin.json                           # Metadata Antigravity Plugin
├── README.md                             # Tài liệu hướng dẫn đầy đủ
└── assets/icon.svg
```

## Giấy phép

MIT License - Copyright (c) 2026 Vietnam Enterprise Community Development Co., Ltd. (VBC).
