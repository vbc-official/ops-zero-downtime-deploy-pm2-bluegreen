#!/usr/bin/env python3
"""Python runner and input validator for ops-zero-downtime-deploy-pm2-bluegreen."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List

SKILL_SPEC: Dict[str, Any] = json.loads(r"""{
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
}""")


def build_template() -> Dict[str, str]:
    """Create starter JSON keyed by every required field."""
    return {item["field"]: "" for item in SKILL_SPEC["inputsRequired"]}


def validate_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Validate input JSON against required fields."""
    missing: List[str] = []
    present: List[str] = []
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        val = payload.get(field)
        if val is None or (isinstance(val, str) and not val.strip()):
            missing.append(field)
        else:
            present.append(field)
    total = len(SKILL_SPEC["inputsRequired"])
    score = round((len(present) / total) * 100, 1) if total else 100.0
    return {
        "skill": SKILL_SPEC["slug"],
        "ready": len(missing) == 0,
        "readinessPercent": score,
        "presentFields": present,
        "missingFields": missing,
    }


def render_runbook(payload: Dict[str, Any]) -> str:
    """Render structured Markdown runbook from supplied inputs."""
    lines = [
        f"# Runbook: [{SKILL_SPEC['id']}] {SKILL_SPEC['title']}",
        f"- Category: {SKILL_SPEC['category']}",
        "",
        "## Provided Inputs",
    ]
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        lines.append(f"- **{field}**: {payload.get(field, '<missing>')}")
    lines.append("")
    lines.append("## Workflow Steps")
    for idx, step in enumerate(SKILL_SPEC["workflowSteps"], start=1):
        lines.append(f"{idx}. **{step['stepTitle']}**")
        for act in step["actions"]:
            lines.append(f"   - {act}")
    lines.append("")
    lines.append("## Checklist")
    for chk in SKILL_SPEC["checklist"]:
        lines.append(f"- [ ] {chk}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=f"Runner for {SKILL_SPEC['slug']}")
    parser.add_argument("--info", action="store_true")
    parser.add_argument("--checklist", action="store_true")
    parser.add_argument("--template", metavar="FILE")
    parser.add_argument("--validate", metavar="FILE")
    parser.add_argument("--runbook", metavar="FILE")
    args = parser.parse_args()

    if args.template:
        out_path = Path(args.template)
        out_path.write_text(json.dumps(build_template(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote starter input template to {out_path}")
        return 0
    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        report = validate_payload(data)
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if report["ready"] else 2
    if args.runbook:
        data = json.loads(Path(args.runbook).read_text(encoding="utf-8"))
        print(render_runbook(data))
        return 0
    if args.checklist:
        for idx, chk in enumerate(SKILL_SPEC["checklist"], start=1):
            print(f"{idx}. [ ] {chk}")
        return 0

    print(json.dumps({
        "id": SKILL_SPEC["id"],
        "slug": SKILL_SPEC["slug"],
        "title": SKILL_SPEC["title"],
        "category": SKILL_SPEC["category"],
        "requiredInputCount": len(SKILL_SPEC["inputsRequired"]),
        "workflowStepCount": len(SKILL_SPEC["workflowSteps"]),
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
