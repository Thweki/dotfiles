#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="${HOME}"
SOURCE_HOME="${REPO_DIR}/home"
BACKUP_ROOT=""
LIST_MODULES=0
MODULES=(xprofile i3 kitty rofi dunst fcitx5 gtk qt nvim firefox)
SELECTED=()
INSTALL_PATHS=()
SOURCE_FILES=()
SOURCE_DIRS=()
FIREFOX=0
DRY_RUN=0
NO_BACKUP=0

usage() {
  cat <<'EOF'
用法:
  ./install.sh [--only 模块,模块] [--profile 文件] [--dry-run] [--no-backup]
  ./install.sh --list

参数:
  --list       列出可选模块和对应路径
  --only       只安装这些模块，逗号分隔，可重复
  --profile    读取纯文本模块清单，每行一个模块，可与 --only 合用
  --dry-run    仅显示将要执行的动作，不实际修改文件
  --no-backup  覆盖已有文件时不创建备份
  -h, --help   显示帮助
EOF
}

log_action() {
  printf '%-8s %s\n' "$1" "$2"
}

run_cmd() {
  if [ "$DRY_RUN" -eq 1 ]; then
    log_action "dry-run" "$*"
    return 0
  fi
  "$@"
}

select_module() {
  local name
  for name in "${MODULES[@]}"; do
    if [[ "$name" == "$1" ]]; then
      SELECTED+=("$name")
      return 0
    fi
  done
  printf '未知模块 %q，请用 --list 查看。\n' "$1" >&2
  return 1
}

read_profile() {
  local path="$1" line before=${#SELECTED[@]}
  if [[ ! -f "$path" || ! -r "$path" ]]; then
    printf '无法读取模块清单 %q\n' "$path" >&2
    return 1
  fi
  # Profiles are data. Reject anything other than a literal module name.
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]] && continue
    select_module "$line"
  done < "$path"
  if (( ${#SELECTED[@]} == before )); then
    printf '模块清单为空 %q\n' "$path" >&2
    return 1
  fi
}

parse_args() {
  local item
  local -a items
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --list) LIST_MODULES=1 ;;
      --only|--profile)
        if [[ -z "${2:-}" ]]; then
          printf '%s 缺少参数\n' "$1" >&2
          return 1
        fi
        if [[ "$1" == --profile ]]; then
          read_profile "$2"
        else
          if [[ "$2" == ,* || "$2" == *, || "$2" == *,,* || "$2" == *$'\n'* ]]; then
            printf '无效的模块列表 %q\n' "$2" >&2
            return 1
          fi
          IFS=, read -r -a items <<< "$2"
          for item in "${items[@]}"; do select_module "$item"; done
        fi
        shift
        ;;
      --dry-run) DRY_RUN=1 ;;
      --no-backup) NO_BACKUP=1 ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        printf '未知参数: %s\n' "$1" >&2
        usage >&2
        exit 1
        ;;
    esac
    shift
  done
}

backup_if_exists() {
  local target="$1"
  if [ ! -e "$target" ] && [ ! -L "$target" ]; then
    return 0
  fi

  if [ "$NO_BACKUP" -eq 1 ]; then
    log_action "remove" "$target"
    run_cmd rm -rf "$target"
    return 0
  fi

  local rel
  case "$target" in
    "${HOME_DIR}/"*) rel="${target#"${HOME_DIR}/"}" ;;
    /*) rel="external/${target#/}" ;;
    *) printf 'Backup target must be absolute: %s\n' "$target" >&2; return 1 ;;
  esac
  local backup_path="${BACKUP_ROOT}/${rel}"
  log_action "backup" "${target} -> ${backup_path}"

  if [ "$DRY_RUN" -eq 1 ]; then
    return 0
  fi

  mkdir -p "$(dirname "$backup_path")"
  mv "$target" "$backup_path"
}

install_path() {
  local rel="$1"
  local src="${SOURCE_HOME}/${rel}"
  local dst="${HOME_DIR}/${rel}"

  backup_if_exists "$dst"
  log_action "install" "$dst"

  if [ "$DRY_RUN" -eq 1 ]; then
    return 0
  fi

  mkdir -p "$(dirname "$dst")"
  cp -a "$src" "$dst"
}

install_firefox_profile() {
  local firefox_root="${HOME_DIR}/.config/mozilla/firefox"
  local template_root="${SOURCE_HOME}/.config/mozilla/firefox/profile-template"

  if [ ! -d "$firefox_root" ]; then
    log_action "skip" "firefox profile not found at ${firefox_root}"
    return 0
  fi

  local profile_ini="${firefox_root}/profiles.ini"
  if [ ! -f "$profile_ini" ]; then
    log_action "skip" "firefox profiles.ini not found"
    return 0
  fi

  local profile_path
  profile_path="$(
    awk -F= '
      /^\[Install/ { in_install=1; next }
      /^\[/ { in_install=0 }
      in_install && $1 == "Default" { print $2; exit }
    ' "$profile_ini"
  )"

  if [ -z "${profile_path}" ]; then
    profile_path="$(
      awk -F= '
        /^\[Profile/ { in_profile=1; path=""; def=0; next }
        /^\[/ { if (in_profile && def && path) { print path; exit } in_profile=0 }
        in_profile && $1 == "Path" { path=$2 }
        in_profile && $1 == "Default" && $2 == "1" { def=1 }
        END { if (in_profile && def && path) print path }
      ' "$profile_ini"
    )"
  fi

  if [ -z "${profile_path}" ]; then
    log_action "skip" "firefox default profile not found"
    return 0
  fi

  local target_profile="${firefox_root}/${profile_path}"
  log_action "install" "firefox profile -> ${target_profile}"

  backup_if_exists "${target_profile}/user.js"
  backup_if_exists "${target_profile}/chrome/userChrome.css"
  backup_if_exists "${target_profile}/chrome/userContent.css"

  if [ "$DRY_RUN" -eq 1 ]; then
    return 0
  fi

  mkdir -p "${target_profile}/chrome"
  cp -a "${template_root}/user.js" "${target_profile}/user.js"
  cp -a "${template_root}/chrome/userChrome.css" "${target_profile}/chrome/userChrome.css"
  cp -a "${template_root}/chrome/userContent.css" "${target_profile}/chrome/userContent.css"
}

# One mapping drives listing, preflight and copying. The order is independent
# of the order in which modules appear in user-provided profiles.
plan_module() {
  local module="$1"
  local -a files=() dirs=()
  case "$module" in
    xprofile) files=(.xprofile) ;;
    i3|kitty|rofi|dunst|nvim) dirs=(".config/$module") ;;
    fcitx5) dirs=(.config/fcitx5 .local/share/fcitx5/themes/everforest) ;;
    gtk) files=(.gtkrc-2.0); dirs=(.config/gtk-3.0 .config/gtk-4.0) ;;
    qt) dirs=(.config/Kvantum .config/qt5ct .config/qt6ct) ;;
    firefox)
      FIREFOX=1
      local template=.config/mozilla/firefox/profile-template
      files=("$template/user.js" "$template/chrome/userChrome.css" "$template/chrome/userContent.css")
      ;;
    *) return 1 ;;
  esac
  if (( LIST_MODULES )); then
    if [[ "$module" == firefox ]]; then
      printf '%-10s %s\n' "$module" '默认 Firefox 配置中的 user.js、chrome/userChrome.css 和 chrome/userContent.css'
    else
      local -a paths=("${files[@]}" "${dirs[@]}")
      printf '%-10s %s\n' "$module" "${paths[*]}"
    fi
    return 0
  fi
  SOURCE_FILES+=("${files[@]}")
  SOURCE_DIRS+=("${dirs[@]}")
  if [[ "$module" != firefox ]]; then
    INSTALL_PATHS+=("${files[@]}" "${dirs[@]}")
  fi
}

main() {
  parse_args "$@"
  local module selected rel
  if (( ${#SELECTED[@]} == 0 )); then SELECTED=("${MODULES[@]}"); fi
  for module in "${MODULES[@]}"; do
    for selected in "${SELECTED[@]}"; do
      if [[ "$selected" == "$module" ]]; then
        plan_module "$module"
        break
      fi
    done
  done
  if (( LIST_MODULES )); then return 0; fi

  # Validate the complete selection before touching the first destination.
  if [[ "$HOME_DIR" != /* || ! -d "$HOME_DIR" || "$HOME_DIR" -ef / ]]; then
    printf 'HOME 必须是非根目录的现有绝对路径。\n' >&2
    return 1
  fi
  for rel in "${SOURCE_FILES[@]}"; do
    if [ ! -f "${SOURCE_HOME}/${rel}" ]; then
      printf 'Missing or invalid source file: %s\n' "${SOURCE_HOME}/${rel}" >&2
      return 1
    fi
  done
  for rel in "${SOURCE_DIRS[@]}"; do
    if [ ! -d "${SOURCE_HOME}/${rel}" ]; then
      printf 'Missing or invalid source directory: %s\n' "${SOURCE_HOME}/${rel}" >&2
      return 1
    fi
  done
  if (( ! NO_BACKUP )); then
    BACKUP_ROOT="${HOME_DIR}/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)-XXXXXX"
    if (( ! DRY_RUN )); then
      mkdir -p -- "${HOME_DIR}/.dotfiles-backup"
      BACKUP_ROOT="$(mktemp -d -- "$BACKUP_ROOT")"
    fi
  fi
  for rel in "${INSTALL_PATHS[@]}"; do install_path "$rel"; done
  if (( FIREFOX )); then install_firefox_profile; fi

  printf '\nDone.\n'
  if (( ! NO_BACKUP && ! DRY_RUN )); then
    printf 'Backups are in %s\n' "$BACKUP_ROOT"
  fi
}

main "$@"
