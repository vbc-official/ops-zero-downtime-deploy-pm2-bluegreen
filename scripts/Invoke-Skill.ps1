<#
.SYNOPSIS
PowerShell runner for standalone skill repository ops-zero-downtime-deploy-pm2-bluegreen.
#>
[CmdletBinding()]
param(
    [ValidateSet('Info', 'Checklist', 'Template', 'Validate', 'InstallLocal', 'Playbook')]
    [string]$Mode = 'Info',
    [string]$Path = '',
    [string]$TargetDir = '.agents/skills/ops-zero-downtime-deploy-pm2-bluegreen'
)

$ErrorActionPreference = 'Stop'
$SkillId = '430'
$SkillSlug = 'ops-zero-downtime-deploy-pm2-bluegreen'
$RepoUrl = 'https://github.com/vbc-official/ops-zero-downtime-deploy-pm2-bluegreen.git'

$RequiredInputs = @(
    @{ Field = 'Kiến trúc ứng dụng & số nhân CPU'; Detail = 'Loại ứng dụng (Node.js/PM2 hay Docker container) và số nhân vCPU của máy chủ.' },
    @{ Field = 'Cơ chế xử lý tín hiệu tắt (Shutdown)'; Detail = 'Thời gian tối đa một request hợp lệ cần để hoàn thành (kill_timeout) và cổng healthcheck.' },
    @{ Field = 'Chiến lược Database Migration'; Detail = 'Quy trình chạy schema migration tương thích ngược (expand-and-contract) trước khi đổi code.' },
    @{ Field = 'Reverse Proxy đang dùng'; Detail = 'Nginx hoặc Caddy làm lớp điều hướng lưu lượng bên ngoài.' }
)
$Checklist = @(
    'Mã nguồn đã cài đặt Graceful Shutdown và healthcheck endpoint.',
    'Tệp ecosystem.config.cjs (nếu dùng PM2) hoặc script deploy-blue-green.sh tự động kiểm tra healthcheck trước khi switch.',
    'Kiểm thử thực tế cho thấy 0 request 502 Bad Gateway trong quá trình phát hành.',
    'Kịch bản Rollback một lệnh đã được kiểm chứng.'
)

$WorkflowSteps = @(
    @{ Step = 'Cài đặt Graceful Shutdown trong mã nguồn ứng dụng'; Actions = @('Lắng nghe tín hiệu SIGINT và SIGTERM: ngừng nhận kết nối mới (server.close()), đợi các request đang chạy hoàn tất rồi mới đóng kết nối Database/Redis.', 'Với PM2 wait_ready: gọi process.send(''ready'') ngay sau khi server lắng nghe cổng và kết nối DB thành công.') },
    @{ Step = 'Thiết lập PM2 Cluster Mode (nếu dùng PM2)'; Actions = @('Tạo ecosystem.config.cjs với exec_mode: ''cluster'', instances: ''max'' (hoặc số cụ thể), wait_ready: true, listen_timeout: 10000, kill_timeout: 5000.', 'Sử dụng lệnh pm2 reload ecosystem.config.cjs --update-env thay cho pm2 restart để PM2 khởi động worker mới và đợi ready trước khi tắt worker cũ.') },
    @{ Step = 'Thiết lập mô hình Blue/Green với Nginx/Docker (nếu dùng Container)'; Actions = @('Chạy hai slot cổng tách biệt: Blue (ví dụ 127.0.0.1:3001) và Green (127.0.0.1:3002), cùng tệp cấu hình upstream /etc/nginx/conf.d/app-upstream.inc.', 'Khi deploy bản mới vào slot đang nghỉ, kiểm tra healthcheck cục bộ đạt 200 OK liên tiếp trước khi cập nhật upstream sang slot mới và chạy nginx -s reload.') },
    @{ Step = 'Xử lý Database Migration tương thích ngược'; Actions = @('Áp dụng quy tắc Expand-and-Contract: chỉ thêm cột/bảng mới (nullable hoặc có default) trước khi chuyển lưu lượng; không xóa hoặc đổi tên cột đang được bản cũ sử dụng.', 'Chạy bước dọn dẹp cột cũ ở lần phát hành tiếp theo sau khi bản cũ đã ngừng hoàn toàn.') },
    @{ Step = 'Kiểm thử chịu tải trong lúc deploy và chuẩn bị Rollback'; Actions = @('Dùng kịch bản gọi API liên tục (như hey hoặc k6) trong lúc thực hiện pm2 reload hoặc chuyển đổi Blue/Green để xác nhận tỷ lệ lỗi 502/503 bằng 0%.', 'Giữ slot cũ ở trạng thái sẵn sàng trong 15-30 phút sau deploy để chuyển ngược upstream ngay nếu phát hiện lỗi.') }
)
$Rules = @(
    'Quy tắc PM2: Không bao giờ dùng pm2 restart trên Production; luôn dùng pm2 reload (và ứng dụng phải có Graceful Shutdown).',
    'Công thức thời gian chờ tắt: kill_timeout >= Thời gian xử lý request lâu nhất + 2 giây dự phòng.',
    'Mọi thay đổi Database Schema khi Zero-Downtime phải tương thích đồng thời cả phiên bản Blue và Green.'
)

switch ($Mode) {
    'Info' {
        [PSCustomObject]@{
            Id = $SkillId
            Slug = $SkillSlug
            Title = 'Triển khai cập nhật không gián đoạn (Zero-Downtime Blue/Green & PM2)'
            Category = 'Hạ tầng Cloud, VPS, DevOps & SecOps'
            RequiredInputs = $RequiredInputs.Count
            ChecklistItems = $Checklist.Count
            CloneCommand = "git clone $RepoUrl $TargetDir"
        } | Format-List
    }
    'Checklist' {
        for ($i = 0; $i -lt $Checklist.Count; $i++) {
            Write-Output ("{0}. [ ] {1}" -f ($i + 1), $Checklist[$i])
        }
    }
    'Playbook' {
        Write-Output "Playbook for $SkillSlug ($SkillId)"
        for ($i = 0; $i -lt $WorkflowSteps.Count; $i++) {
            Write-Output ("{0}. {1}" -f ($i + 1), $WorkflowSteps[$i].Step)
            foreach ($act in $WorkflowSteps[$i].Actions) { Write-Output "   - $act" }
        }
        Write-Output "Rules:"
        foreach ($r in $Rules) { Write-Output "  * $r" }
    }
    'Template' {
        $outPath = if ($Path) { $Path } else { "$SkillSlug-input.json" }
        $tpl = [ordered]@{}
        foreach ($item in $RequiredInputs) { $tpl[$item.Field] = '' }
        $tpl | ConvertTo-Json -Depth 4 | Set-Content -Path $outPath -Encoding UTF8
        Write-Output "Created template at $outPath"
    }
    'Validate' {
        if (-not $Path -or -not (Test-Path $Path)) { throw "Provide an existing JSON file via -Path." }
        $payload = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $missing = @()
        $present = @()
        foreach ($item in $RequiredInputs) {
            $f = $item.Field
            $val = $payload.$f
            if ($null -eq $val -or [string]::IsNullOrWhiteSpace([string]$val)) { $missing += $f } else { $present += $f }
        }
        [PSCustomObject]@{ Skill = $SkillSlug; Ready = ($missing.Count -eq 0); Present = $present; Missing = $missing } | ConvertTo-Json -Depth 4
        if ($missing.Count -gt 0) { exit 2 }
    }
    'InstallLocal' {
        git clone $RepoUrl $TargetDir
    }
}
