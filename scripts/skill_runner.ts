import fs from "node:fs";
import path from "node:path";

export interface SkillInputSpec {
  field: string;
  detail: string;
}

export interface WorkflowStepSpec {
  stepTitle: string;
  actions: string[];
}

export interface SkillSpecification {
  id: string;
  slug: string;
  title: string;
  description: string;
  category: string;
  language: string;
  inputsRequired: SkillInputSpec[];
  workflowSteps: WorkflowStepSpec[];
  rules: string[];
  pitfalls: string[];
  checklist: string[];
}

export interface ValidationSummary {
  slug: string;
  ready: boolean;
  readinessPercent: number;
  presentFields: string[];
  missingFields: string[];
}

export const SKILL_SPEC: SkillSpecification = {
  "id": "430",
  "slug": "ops-zero-downtime-deploy-pm2-bluegreen",
  "title": "Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)",
  "description": "Thiết lập quy trình phát hành phiên bản mới không làm rớt kết nối người dùng (Zero-Downtime Deployment) bằng hai mô hình thực chiến: PM2 Cluster Reload (Graceful Shutdown) và Blue/Green Deployment chuyển đổi upstream trên Nginx/Caddy.",
  "category": "Hạ tầng Cloud, VPS, DevOps & SecOps",
  "language": "vi",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Kiến trúc ứng dụng & số nhân CPU",
      "detail": "Loại ứng dụng (Node.js/PM2 hay Docker container) và số nhân vCPU của máy chủ."
    },
    {
      "field": "Cơ chế xử lý tín hiệu tắt (Shutdown)",
      "detail": "Thời gian tối đa một request hợp lệ cần để hoàn thành (kill_timeout) và cổng healthcheck."
    },
    {
      "field": "Chiến lược Database Migration",
      "detail": "Quy trình chạy schema migration tương thích ngược (expand-and-contract) trước khi đổi code."
    },
    {
      "field": "Reverse Proxy đang dùng",
      "detail": "Nginx hoặc Caddy làm lớp điều hướng lưu lượng bên ngoài."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Cài đặt Graceful Shutdown trong mã nguồn ứng dụng",
      "actions": [
        "Lắng nghe tín hiệu SIGINT và SIGTERM: ngừng nhận kết nối mới (server.close()), đợi các request đang chạy hoàn tất rồi mới đóng kết nối Database/Redis.",
        "Với PM2 wait_ready: gọi process.send('ready') ngay sau khi server lắng nghe cổng và kết nối DB thành công."
      ]
    },
    {
      "stepTitle": "Thiết lập PM2 Cluster Mode (nếu dùng PM2)",
      "actions": [
        "Tạo ecosystem.config.cjs với exec_mode: 'cluster', instances: 'max' (hoặc số cụ thể), wait_ready: true, listen_timeout: 10000, kill_timeout: 5000.",
        "Sử dụng lệnh pm2 reload ecosystem.config.cjs --update-env thay cho pm2 restart để PM2 khởi động worker mới và đợi ready trước khi tắt worker cũ."
      ]
    },
    {
      "stepTitle": "Thiết lập mô hình Blue/Green với Nginx/Docker (nếu dùng Container)",
      "actions": [
        "Chạy hai slot cổng tách biệt: Blue (ví dụ 127.0.0.1:3001) và Green (127.0.0.1:3002), cùng tệp cấu hình upstream /etc/nginx/conf.d/app-upstream.inc.",
        "Khi deploy bản mới vào slot đang nghỉ, kiểm tra healthcheck cục bộ đạt 200 OK liên tiếp trước khi cập nhật upstream sang slot mới và chạy nginx -s reload."
      ]
    },
    {
      "stepTitle": "Xử lý Database Migration tương thích ngược",
      "actions": [
        "Áp dụng quy tắc Expand-and-Contract: chỉ thêm cột/bảng mới (nullable hoặc có default) trước khi chuyển lưu lượng; không xóa hoặc đổi tên cột đang được bản cũ sử dụng.",
        "Chạy bước dọn dẹp cột cũ ở lần phát hành tiếp theo sau khi bản cũ đã ngừng hoàn toàn."
      ]
    },
    {
      "stepTitle": "Kiểm thử chịu tải trong lúc deploy và chuẩn bị Rollback",
      "actions": [
        "Dùng kịch bản gọi API liên tục (như hey hoặc k6) trong lúc thực hiện pm2 reload hoặc chuyển đổi Blue/Green để xác nhận tỷ lệ lỗi 502/503 bằng 0%.",
        "Giữ slot cũ ở trạng thái sẵn sàng trong 15-30 phút sau deploy để chuyển ngược upstream ngay nếu phát hiện lỗi."
      ]
    }
  ],
  "rules": [
    "Quy tắc PM2: Không bao giờ dùng pm2 restart trên Production; luôn dùng pm2 reload (và ứng dụng phải có Graceful Shutdown).",
    "Công thức thời gian chờ tắt: kill_timeout >= Thời gian xử lý request lâu nhất + 2 giây dự phòng.",
    "Mọi thay đổi Database Schema khi Zero-Downtime phải tương thích đồng thời cả phiên bản Blue và Green."
  ],
  "pitfalls": [
    "Dùng pm2 reload nhưng code không có process.send('ready') hoặc không bắt SIGINT, khiến PM2 cắt ngang kết nối đang chạy.",
    "Chạy migration xóa cột hoặc đổi kiểu dữ liệu ngay trước khi deploy, làm phiên bản đang chạy sập hàng loạt.",
    "Tắt container Blue ngay lập tức sau nginx -s reload mà không chờ vài giây cho các kết nối đang mở hoàn tất."
  ],
  "checklist": [
    "Mã nguồn đã cài đặt Graceful Shutdown và healthcheck endpoint.",
    "Tệp ecosystem.config.cjs (nếu dùng PM2) hoặc script deploy-blue-green.sh tự động kiểm tra healthcheck trước khi switch.",
    "Kiểm thử thực tế cho thấy 0 request 502 Bad Gateway trong quá trình phát hành.",
    "Kịch bản Rollback một lệnh đã được kiểm chứng."
  ]
};

export function createInputTemplate(): Record<string, string> {
  const template: Record<string, string> = {};
  for (const item of SKILL_SPEC.inputsRequired) {
    template[item.field] = "";
  }
  return template;
}

export function validateSkillInput(payload: Record<string, unknown>): ValidationSummary {
  const presentFields: string[] = [];
  const missingFields: string[] = [];
  for (const item of SKILL_SPEC.inputsRequired) {
    const raw = payload[item.field];
    const hasValue = raw !== undefined && raw !== null && String(raw).trim().length > 0;
    if (hasValue) presentFields.push(item.field);
    else missingFields.push(item.field);
  }
  const total = SKILL_SPEC.inputsRequired.length;
  const readinessPercent = total > 0 ? Math.round((presentFields.length / total) * 1000) / 10 : 100;
  return { slug: SKILL_SPEC.slug, ready: missingFields.length === 0, readinessPercent, presentFields, missingFields };
}

function runCli(): void {
  const args = process.argv.slice(2);
  if (args.includes("--checklist")) {
    console.log(SKILL_SPEC.checklist.map((item, idx) => `${idx + 1}. [ ] ${item}`).join("\n"));
    return;
  }
  const tplIdx = args.indexOf("--template");
  if (tplIdx !== -1 && args[tplIdx + 1]) {
    const outPath = path.resolve(args[tplIdx + 1]);
    fs.writeFileSync(outPath, JSON.stringify(createInputTemplate(), null, 2) + "\n", "utf8");
    console.log("Wrote template:", outPath);
    return;
  }
  const valIdx = args.indexOf("--validate");
  if (valIdx !== -1 && args[valIdx + 1]) {
    const parsed = JSON.parse(fs.readFileSync(path.resolve(args[valIdx + 1]), "utf8")) as Record<string, unknown>;
    const result = validateSkillInput(parsed);
    console.log(JSON.stringify(result, null, 2));
    if (!result.ready) process.exitCode = 2;
    return;
  }
  console.log(JSON.stringify({
    id: SKILL_SPEC.id,
    slug: SKILL_SPEC.slug,
    title: SKILL_SPEC.title,
    category: SKILL_SPEC.category,
    inputs: SKILL_SPEC.inputsRequired.map((x) => x.field),
  }, null, 2));
}

if (process.argv[1] && process.argv[1].endsWith("skill_runner.ts")) {
  runCli();
}
