#!/usr/bin/env bash
set -euo pipefail

# Antigravity 全局规则与技能 Git 同步脚本 (macOS / Linux)
# 覆盖路径:
#   - ~/.gemini/GEMINI.md
#   - ~/.gemini/AGENTS.md
#   - ~/.gemini/config/GEMINI.md
#   - ~/.gemini/config/AGENTS.md
#   - ~/.gemini/config/rules/
#   - ~/.gemini/config/skills/
#   - ~/.gemini/config/plugins/
#   - (兼容旧版 IDE) ~/.gemini/antigravity/skills/
#   - (兼容旧版 IDE) ~/.gemini/antigravity/global_workflows/

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GEMINI_DIR="${HOME}/.gemini"
CONFIG_DIR="${GEMINI_DIR}/config"
LEGACY_DIR="${GEMINI_DIR}/antigravity"

ROOT_STORE="${REPO_DIR}/root"
CONFIG_STORE="${REPO_DIR}/config"
LEGACY_STORE="${REPO_DIR}/legacy"

info()  { printf "\033[1;34m[INFO]\033[0m %s\n" "$*"; }
ok()    { printf "\033[1;32m[OK]\033[0m %s\n" "$*"; }
warn()  { printf "\033[1;33m[WARN]\033[0m %s\n" "$*"; }
err()   { printf "\033[1;31m[ERR]\033[0m %s\n" "$*" >&2; }

ensure_dirs() {
  mkdir -p "${ROOT_STORE}" "${CONFIG_STORE}/rules" "${CONFIG_STORE}/skills" "${CONFIG_STORE}/plugins"
}

sync_file_to_repo() {
  local src="$1"
  local dst="$2"
  if [[ -f "$src" ]]; then
    mkdir -p "$(dirname "$dst")"
    cp -p "$src" "$dst"
    info "收集文件: ${src}"
  elif [[ -f "$dst" ]]; then
    rm -f "$dst"
    warn "本地已删除，同步移除仓库文件: ${dst}"
  fi
}

sync_dir_to_repo() {
  local src="$1"
  local dst="$2"
  local label="$3"
  if [[ -d "$src" ]]; then
    mkdir -p "$dst"
    rsync -a --delete --exclude '.DS_Store' --exclude '.gitkeep' "${src}/" "${dst}/"
    info "收集目录 (${label}): ${src}"
  else
    # 仅在目标目录存在且有非 .gitkeep 内容时清理
    if [[ -d "$dst" ]]; then
      find "$dst" -mindepth 1 ! -name '.gitkeep' -delete 2>/dev/null || true
    fi
  fi
}

sync_file_from_repo() {
  local src="$1"
  local dst="$2"
  if [[ -f "$src" ]]; then
    mkdir -p "$(dirname "$dst")"
    cp -p "$src" "$dst"
    info "写入文件: ${dst}"
  fi
}

sync_dir_from_repo() {
  local src="$1"
  local dst="$2"
  local label="$3"
  if [[ -d "$src" ]] && find "$src" -mindepth 1 ! -name '.gitkeep' | grep -q .; then
    mkdir -p "$dst"
    rsync -a --delete --exclude '.DS_Store' --exclude '.gitkeep' "${src}/" "${dst}/"
    info "同步目录 (${label}): ${dst}"
  fi
}

backup_local() {
  local ts backup_dir has_files=0
  ts="$(date +%Y%m%d-%H%M%S)"
  backup_dir="${GEMINI_DIR}/.sync-backup-${ts}"

  for f in "${GEMINI_DIR}/GEMINI.md" "${GEMINI_DIR}/AGENTS.md" \
           "${CONFIG_DIR}/GEMINI.md" "${CONFIG_DIR}/AGENTS.md"; do
    [[ -f "$f" ]] && has_files=1
  done
  for d in "${CONFIG_DIR}/rules" "${CONFIG_DIR}/skills" "${CONFIG_DIR}/plugins" \
           "${LEGACY_DIR}/skills" "${LEGACY_DIR}/global_workflows"; do
    [[ -d "$d" ]] && has_files=1
  done

  if [[ "$has_files" -eq 0 ]]; then
    return 0
  fi

  mkdir -p "${backup_dir}/root" "${backup_dir}/config" "${backup_dir}/legacy"
  [[ -f "${GEMINI_DIR}/GEMINI.md" ]] && cp -p "${GEMINI_DIR}/GEMINI.md" "${backup_dir}/root/"
  [[ -f "${GEMINI_DIR}/AGENTS.md" ]] && cp -p "${GEMINI_DIR}/AGENTS.md" "${backup_dir}/root/"
  [[ -f "${CONFIG_DIR}/GEMINI.md" ]] && cp -p "${CONFIG_DIR}/GEMINI.md" "${backup_dir}/config/"
  [[ -f "${CONFIG_DIR}/AGENTS.md" ]] && cp -p "${CONFIG_DIR}/AGENTS.md" "${backup_dir}/config/"
  [[ -d "${CONFIG_DIR}/rules" ]] && cp -R "${CONFIG_DIR}/rules" "${backup_dir}/config/"
  [[ -d "${CONFIG_DIR}/skills" ]] && cp -R "${CONFIG_DIR}/skills" "${backup_dir}/config/"
  [[ -d "${CONFIG_DIR}/plugins" ]] && cp -R "${CONFIG_DIR}/plugins" "${backup_dir}/config/"
  [[ -d "${LEGACY_DIR}/skills" ]] && cp -R "${LEGACY_DIR}/skills" "${backup_dir}/legacy/"
  [[ -d "${LEGACY_DIR}/global_workflows" ]] && cp -R "${LEGACY_DIR}/global_workflows" "${backup_dir}/legacy/"
  ok "已自动备份当前本地规则、技能和插件到: ${backup_dir}"
}

collect_from_local() {
  ensure_dirs
  sync_file_to_repo "${GEMINI_DIR}/GEMINI.md" "${ROOT_STORE}/GEMINI.md"
  sync_file_to_repo "${GEMINI_DIR}/AGENTS.md" "${ROOT_STORE}/AGENTS.md"
  sync_file_to_repo "${CONFIG_DIR}/GEMINI.md" "${CONFIG_STORE}/GEMINI.md"
  sync_file_to_repo "${CONFIG_DIR}/AGENTS.md" "${CONFIG_STORE}/AGENTS.md"
  sync_dir_to_repo  "${CONFIG_DIR}/rules"     "${CONFIG_STORE}/rules"   "全局规则"
  sync_dir_to_repo  "${CONFIG_DIR}/skills"    "${CONFIG_STORE}/skills"  "全局技能"
  sync_dir_to_repo  "${CONFIG_DIR}/plugins"   "${CONFIG_STORE}/plugins" "全局插件"

  # 兼容旧版 Antigravity IDE 目录（仅当本地存在时才收集）
  if [[ -d "${LEGACY_DIR}/skills" ]] && find "${LEGACY_DIR}/skills" -mindepth 1 | grep -q .; then
    mkdir -p "${LEGACY_STORE}/skills"
    sync_dir_to_repo "${LEGACY_DIR}/skills" "${LEGACY_STORE}/skills" "旧版全局技能"
  fi
  if [[ -d "${LEGACY_DIR}/global_workflows" ]] && find "${LEGACY_DIR}/global_workflows" -mindepth 1 | grep -q .; then
    mkdir -p "${LEGACY_STORE}/global_workflows"
    sync_dir_to_repo "${LEGACY_DIR}/global_workflows" "${LEGACY_STORE}/global_workflows" "旧版全局工作流"
  fi
}

apply_to_local() {
  mkdir -p "${GEMINI_DIR}" "${CONFIG_DIR}"
  sync_file_from_repo "${ROOT_STORE}/GEMINI.md"   "${GEMINI_DIR}/GEMINI.md"
  sync_file_from_repo "${ROOT_STORE}/AGENTS.md"   "${GEMINI_DIR}/AGENTS.md"
  sync_file_from_repo "${CONFIG_STORE}/GEMINI.md" "${CONFIG_DIR}/GEMINI.md"
  sync_file_from_repo "${CONFIG_STORE}/AGENTS.md" "${CONFIG_DIR}/AGENTS.md"
  sync_dir_from_repo  "${CONFIG_STORE}/rules"     "${CONFIG_DIR}/rules"   "全局规则"
  sync_dir_from_repo  "${CONFIG_STORE}/skills"    "${CONFIG_DIR}/skills"  "全局技能"
  sync_dir_from_repo  "${CONFIG_STORE}/plugins"   "${CONFIG_DIR}/plugins" "全局插件"

  if [[ -d "${LEGACY_STORE}/skills" ]]; then
    sync_dir_from_repo "${LEGACY_STORE}/skills" "${LEGACY_DIR}/skills" "旧版全局技能"
  fi
  if [[ -d "${LEGACY_STORE}/global_workflows" ]]; then
    sync_dir_from_repo "${LEGACY_STORE}/global_workflows" "${LEGACY_DIR}/global_workflows" "旧版全局工作流"
  fi
}

cmd_init() {
  local remote_url="${1:-}"
  if [[ -z "$remote_url" ]]; then
    err "用法: ./sync.sh init <私有Git仓库URL>"
    exit 1
  fi
  cd "${REPO_DIR}"
  if [[ ! -d .git ]]; then
    git init -b main
  fi
  if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
    git add -A
    git commit -m "init: Antigravity rules & skills sync toolkit"
  fi
  if git remote get-url origin >/dev/null 2>&1; then
    git remote set-url origin "$remote_url"
    ok "已更新远程仓库地址: ${remote_url}"
  else
    git remote add origin "$remote_url"
    ok "已绑定远程仓库地址: ${remote_url}"
  fi
  info "正在推送同步脚本框架到远程 main 分支..."
  git push -u origin main
  ok "初始化并推送成功！"
}

cmd_status() {
  info "=== 本机 Antigravity 全局规则与技能 ==="
  local found=0
  for f in "${GEMINI_DIR}/GEMINI.md" "${GEMINI_DIR}/AGENTS.md" \
           "${CONFIG_DIR}/GEMINI.md" "${CONFIG_DIR}/AGENTS.md"; do
    if [[ -f "$f" ]]; then
      echo "  [规则文件] $f"
      found=1
    fi
  done
  if [[ -d "${CONFIG_DIR}/rules" ]] && find "${CONFIG_DIR}/rules" -mindepth 1 | grep -q .; then
    find "${CONFIG_DIR}/rules" -maxdepth 2 -type f | sed 's/^/  [规则] /'
    found=1
  fi
  if [[ -d "${CONFIG_DIR}/skills" ]] && find "${CONFIG_DIR}/skills" -mindepth 1 | grep -q .; then
    find "${CONFIG_DIR}/skills" -maxdepth 2 -name 'SKILL.md' | sed 's/^/  [技能] /'
    found=1
  fi
  if [[ -d "${CONFIG_DIR}/plugins" ]] && find "${CONFIG_DIR}/plugins" -mindepth 1 | grep -q .; then
    find "${CONFIG_DIR}/plugins" -maxdepth 1 -mindepth 1 -type d | sed 's/^/  [插件] /'
    found=1
  fi
  if [[ -d "${LEGACY_DIR}/skills" ]] && find "${LEGACY_DIR}/skills" -mindepth 1 | grep -q .; then
    find "${LEGACY_DIR}/skills" -maxdepth 2 -name 'SKILL.md' | sed 's/^/  [旧版技能] /'
    found=1
  fi
  if [[ -d "${LEGACY_DIR}/global_workflows" ]] && find "${LEGACY_DIR}/global_workflows" -mindepth 1 | grep -q .; then
    find "${LEGACY_DIR}/global_workflows" -maxdepth 2 -type f | sed 's/^/  [旧版工作流] /'
    found=1
  fi
  if [[ "$found" -eq 0 ]]; then
    echo "  (当前本机暂无自定义全局规则或技能)"
  fi

  echo ""
  info "=== 同步仓库 Git 状态 ==="
  cd "${REPO_DIR}"
  if [[ ! -d .git ]]; then
    echo "  仓库尚未初始化，请安装 Git 后运行: ./sync.sh init <私有Git仓库URL>"
    return 0
  fi
  if git remote get-url origin >/dev/null 2>&1; then
    echo "  远程仓库: $(git remote get-url origin)"
  else
    echo "  远程仓库: (未绑定，请先运行 ./sync.sh init <URL>)"
  fi
  git status --short
}

cmd_push() {
  local msg="${1:-sync rules & skills from $(hostname -s) ($(date '+%Y-%m-%d %H:%M'))}"
  cd "${REPO_DIR}"

  if git remote get-url origin >/dev/null 2>&1; then
    info "先检查远程更新..."
    git pull --rebase origin main || warn "远程暂无提交或拉取跳过，继续执行推送"
  fi

  collect_from_local
  git add -A

  if git diff --cached --quiet; then
    ok "本地规则和技能没有新变化，无需提交。"
    return 0
  fi

  info "本次变更："
  git status --short
  git commit -m "$msg"

  if git remote get-url origin >/dev/null 2>&1; then
    git push -u origin main
    ok "已成功推送到远程仓库！"
  else
    warn "已提交到本地仓库，但尚未绑定远程仓库。请运行: ./sync.sh init <私有Git仓库URL>"
  fi
}

cmd_pull() {
  cd "${REPO_DIR}"
  if ! git remote get-url origin >/dev/null 2>&1; then
    err "尚未绑定远程仓库，请先运行: ./sync.sh init <私有Git仓库URL>"
    exit 1
  fi

  info "正在从远程仓库拉取最新规则和技能..."
  git pull --rebase origin main
  backup_local
  apply_to_local
  ok "同步完成！重启或新开对话即可生效。"
}

usage() {
  cat <<'EOF'
Antigravity 全局规则与技能同步脚本 (macOS / Linux)

用法:
  ./sync.sh status               查看本机已有的全局规则/技能及仓库状态
  ./sync.sh init <Git仓库URL>    绑定私有 Git 仓库并推送框架
  ./sync.sh push [提交说明]      将本机的规则和技能收集并推送到远程仓库
  ./sync.sh pull                 从远程仓库拉取并同步到本机（同步前自动备份）
EOF
}

case "${1:-}" in
  init)   cmd_init "${2:-}" ;;
  status) cmd_status ;;
  push)   shift; cmd_push "${*:-}" ;;
  pull)   cmd_pull ;;
  *)      usage ;;
esac
