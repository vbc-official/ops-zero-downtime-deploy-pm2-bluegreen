#!/usr/bin/env bash
set -euo pipefail

SKILL_ID="430"
SKILL_SLUG="ops-zero-downtime-deploy-pm2-bluegreen"
REPO_URL="https://github.com/vbc-official/ops-zero-downtime-deploy-pm2-bluegreen.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

show_help() {
  cat <<EOF
Usage: bash scripts/quickstart.sh [--info | --inputs | --checklist | --template FILE | --validate FILE | --install DIR]
Skill: [${SKILL_ID}] ${SKILL_SLUG}
EOF
}

show_info() {
  printf 'Skill ID: %s\n' "${SKILL_ID}"
  printf 'Slug:     %s\n' "${SKILL_SLUG}"
  printf 'Repo:     %s\n' "${REPO_URL}"
}

show_inputs() {
  printf 'Required inputs for %s:\n' "${SKILL_SLUG}"
  printf '  - %s: %s\n' "Kiến trúc ứng dụng & số nhân CPU" "Loại ứng dụng (Node.js/PM2 hay Docker container) và số nhân vCPU của máy chủ."
  printf '  - %s: %s\n' "Cơ chế xử lý tín hiệu tắt (Shutdown)" "Thời gian tối đa một request hợp lệ cần để hoàn thành (kill_timeout) và cổng healthcheck."
  printf '  - %s: %s\n' "Chiến lược Database Migration" "Quy trình chạy schema migration tương thích ngược (expand-and-contract) trước khi đổi code."
  printf '  - %s: %s\n' "Reverse Proxy đang dùng" "Nginx hoặc Caddy làm lớp điều hướng lưu lượng bên ngoài."
}

show_checklist() {
  printf 'Verification checklist for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. [ ] Mã nguồn đã cài đặt Graceful Shutdown và healthcheck endpoint."
  printf '%s\n' "2. [ ] Tệp ecosystem.config.cjs (nếu dùng PM2) hoặc script deploy-blue-green.sh tự động kiểm tra healthcheck trước khi switch."
  printf '%s\n' "3. [ ] Kiểm thử thực tế cho thấy 0 request 502 Bad Gateway trong quá trình phát hành."
  printf '%s\n' "4. [ ] Kịch bản Rollback một lệnh đã được kiểm chứng."
}

MODE="${1:---info}"
case "${MODE}" in
  --help|-h) show_help ;;
  --info) show_info ;;
  --inputs) show_inputs ;;
  --checklist) show_checklist ;;
  --template)
    OUT_FILE="${2:-input-template.json}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --template "${OUT_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --template "${OUT_FILE}"; fi
    ;;
  --validate)
    IN_FILE="${2:?Missing input JSON file path}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --validate "${IN_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --validate "${IN_FILE}"; fi
    ;;
  --install)
    TARGET_DIR="${2:-.agents/skills/${SKILL_SLUG}}"
    git clone "${REPO_URL}" "${TARGET_DIR}"
    ;;
  *)
    show_help
    exit 1
    ;;
esac
