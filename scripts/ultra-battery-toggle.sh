#!/usr/bin/env bash
set -euo pipefail

AUDIT_SCRIPT="/home/sdm/code/asahi-battery-audit.sh"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/asahi-ultra-battery"
STATE_FILE="$STATE_DIR/state.env"
LOG_DIR="$STATE_DIR/logs"
DEFAULT_SAMPLES=10
DEFAULT_INTERVAL=2
WORKQUEUE_PATH="/sys/module/workqueue/parameters/power_efficient"
LAST_AUDIT_FILE=""

log() {
  printf '[ultra-battery] %s\n' "$*"
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

read_file() {
  local path="$1"
  [[ -r "$path" ]] && cat "$path" || echo "unknown"
}

ensure_dirs() {
  if mkdir -p "$STATE_DIR" "$LOG_DIR" >/dev/null 2>&1; then
    return 0
  fi

  # Fallback for restricted environments where ~/.local/state is not writable.
  STATE_DIR="/tmp/asahi-ultra-battery-${USER:-user}"
  STATE_FILE="$STATE_DIR/state.env"
  LOG_DIR="$STATE_DIR/logs"
  mkdir -p "$STATE_DIR" "$LOG_DIR"
}

load_state() {
  if [[ -f "$STATE_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$STATE_FILE"
  fi
}

write_state() {
  ensure_dirs
  {
    printf 'ACTIVE=%q\n' "${ACTIVE:-0}"
    printf 'PREV_TUNED_PROFILE=%q\n' "${PREV_TUNED_PROFILE:-unknown}"
    printf 'PREV_WORKQUEUE=%q\n' "${PREV_WORKQUEUE:-unknown}"
    printf 'PREV_BT_SOFT=%q\n' "${PREV_BT_SOFT:-unknown}"
    printf 'APPLIED_TUNED=%q\n' "${APPLIED_TUNED:-0}"
    printf 'APPLIED_WORKQUEUE=%q\n' "${APPLIED_WORKQUEUE:-0}"
    printf 'APPLIED_BT=%q\n' "${APPLIED_BT:-0}"
  } > "$STATE_FILE"
}

run_privileged() {
  if [[ "${EUID}" -eq 0 ]]; then
    "$@"
    return $?
  fi
  if have_cmd sudo; then
    sudo "$@"
    return $?
  fi
  return 127
}

set_sysfs_value() {
  local path="$1"
  local value="$2"
  if [[ -w "$path" ]]; then
    printf '%s' "$value" > "$path"
    return 0
  fi
  if have_cmd sudo; then
    printf '%s\n' "$value" | sudo tee "$path" >/dev/null 2>&1
    return $?
  fi
  return 1
}

bt_soft_state() {
  if ! have_cmd rfkill; then
    echo "unknown"
    return 0
  fi
  local v
  v="$(rfkill list bluetooth 2>/dev/null | awk -F': ' '/Soft blocked/ {print $2; exit}')"
  [[ -n "$v" ]] && echo "$v" || echo "unknown"
}

set_bluetooth_blocked() {
  local mode="$1" # block|unblock
  if ! have_cmd rfkill; then
    return 1
  fi
  rfkill "$mode" bluetooth >/dev/null 2>&1 && return 0
  run_privileged rfkill "$mode" bluetooth >/dev/null 2>&1
}

set_tuned_profile() {
  local profile="$1"
  if ! have_cmd tuned-adm; then
    return 1
  fi
  tuned-adm profile "$profile" >/dev/null 2>&1 && return 0
  run_privileged tuned-adm profile "$profile" >/dev/null 2>&1
}

audit_to_file() {
  local tag="$1"
  local samples="$2"
  local interval="$3"
  local ts
  ensure_dirs
  ts="$(date +%Y%m%d-%H%M%S)"
  local out="$LOG_DIR/${tag}-${ts}.log"
  if [[ ! -x "$AUDIT_SCRIPT" ]]; then
    log "audit script missing or not executable: $AUDIT_SCRIPT"
    return 1
  fi
  log "running audit ($tag): samples=$samples interval=${interval}s"
  "$AUDIT_SCRIPT" "$samples" "$interval" | tee "$out"
  LAST_AUDIT_FILE="$out"
}

extract_metric() {
  local file="$1"
  local key="$2"
  awk -F': ' -v k="$key" '$1==k {print $2; exit}' "$file"
}

show_metric_delta() {
  local before_file="$1"
  local after_file="$2"
  local before_avg after_avg before_rt after_rt
  before_avg="$(extract_metric "$before_file" "avg_W")"
  after_avg="$(extract_metric "$after_file" "avg_W")"
  before_rt="$(extract_metric "$before_file" "est_runtime_now_h_at_avg")"
  after_rt="$(extract_metric "$after_file" "est_runtime_now_h_at_avg")"

  if [[ -n "$before_avg" && -n "$after_avg" ]]; then
    local delta_w
    delta_w="$(awk -v a="$after_avg" -v b="$before_avg" 'BEGIN { printf "%.2f", a - b }')"
    log "avg_W: before=$before_avg after=$after_avg delta=$delta_w (negative is better)"
  fi

  if [[ -n "$before_rt" && -n "$after_rt" ]]; then
    local delta_rt
    delta_rt="$(awk -v a="$after_rt" -v b="$before_rt" 'BEGIN { printf "%.2f", a - b }')"
    log "est_runtime_now_h_at_avg: before=$before_rt after=$after_rt delta=$delta_rt"
  fi
}

apply_impl() {
  load_state
  if [[ "${ACTIVE:-0}" == "1" ]]; then
    log "ultra-battery mode already active."
    return 0
  fi

  PREV_TUNED_PROFILE="$(read_file /etc/tuned/active_profile)"
  PREV_WORKQUEUE="$(read_file "$WORKQUEUE_PATH")"
  PREV_BT_SOFT="$(bt_soft_state)"
  APPLIED_TUNED=0
  APPLIED_WORKQUEUE=0
  APPLIED_BT=0
  local applied_count=0

  if set_tuned_profile powersave; then
    APPLIED_TUNED=1
    applied_count=$((applied_count + 1))
    log "set tuned profile to powersave."
  else
    log "could not set tuned profile (needs root/sudo?)."
  fi

  if [[ "$PREV_WORKQUEUE" != "unknown" ]] && set_sysfs_value "$WORKQUEUE_PATH" Y; then
    APPLIED_WORKQUEUE=1
    applied_count=$((applied_count + 1))
    log "set workqueue_power_efficient=Y."
  else
    log "could not set workqueue_power_efficient."
  fi

  if set_bluetooth_blocked block; then
    APPLIED_BT=1
    applied_count=$((applied_count + 1))
    log "blocked bluetooth."
  else
    log "could not change bluetooth rfkill state."
  fi

  if (( applied_count == 0 )); then
    ACTIVE=0
    log "no changes were applied."
    return 0
  fi

  ACTIVE=1
  write_state
  log "ultra-battery mode applied."
}

revert_impl() {
  load_state
  if [[ "${ACTIVE:-0}" != "1" ]]; then
    log "ultra-battery mode is not active."
    return 0
  fi

  if [[ "${APPLIED_TUNED:-0}" == "1" && "${PREV_TUNED_PROFILE:-unknown}" != "unknown" ]]; then
    if set_tuned_profile "$PREV_TUNED_PROFILE"; then
      log "restored tuned profile to $PREV_TUNED_PROFILE."
    else
      log "could not restore tuned profile to $PREV_TUNED_PROFILE."
    fi
  fi

  if [[ "${APPLIED_WORKQUEUE:-0}" == "1" && "${PREV_WORKQUEUE:-unknown}" != "unknown" ]]; then
    if set_sysfs_value "$WORKQUEUE_PATH" "$PREV_WORKQUEUE"; then
      log "restored workqueue_power_efficient=$PREV_WORKQUEUE."
    else
      log "could not restore workqueue_power_efficient."
    fi
  fi

  if [[ "${APPLIED_BT:-0}" == "1" ]]; then
    if [[ "${PREV_BT_SOFT:-unknown}" == "yes" ]]; then
      set_bluetooth_blocked block && log "restored bluetooth to blocked."
    elif [[ "${PREV_BT_SOFT:-unknown}" == "no" ]]; then
      set_bluetooth_blocked unblock && log "restored bluetooth to unblocked."
    fi
  fi

  rm -f "$STATE_FILE"
  log "ultra-battery mode reverted."
}

status_cmd() {
  load_state
  log "active=${ACTIVE:-0}"
  log "current_tuned_profile=$(read_file /etc/tuned/active_profile)"
  log "current_workqueue_power_efficient=$(read_file "$WORKQUEUE_PATH")"
  log "current_bt_soft_blocked=$(bt_soft_state)"
  if [[ -f "$STATE_FILE" ]]; then
    log "state_file=$STATE_FILE"
  fi
}

measure_cmd() {
  local samples="$1"
  local interval="$2"
  audit_to_file measure "$samples" "$interval"
  log "audit_log=$LAST_AUDIT_FILE"
}

with_measure() {
  local action="$1"
  local samples="$2"
  local interval="$3"
  local before_file after_file

  audit_to_file before "$samples" "$interval"
  before_file="$LAST_AUDIT_FILE"
  if [[ "$action" == "apply" ]]; then
    apply_impl
  else
    revert_impl
  fi
  audit_to_file after "$samples" "$interval"
  after_file="$LAST_AUDIT_FILE"

  log "before_audit=$before_file"
  log "after_audit=$after_file"
  show_metric_delta "$before_file" "$after_file"
}

usage() {
  cat <<'EOF'
Usage:
  ultra-battery-toggle.sh toggle [samples] [interval]
  ultra-battery-toggle.sh apply [samples] [interval]
  ultra-battery-toggle.sh revert [samples] [interval]
  ultra-battery-toggle.sh status
  ultra-battery-toggle.sh measure [samples] [interval]

Defaults:
  samples=10 interval=2
EOF
}

main() {
  local cmd="${1:-toggle}"
  local samples="${2:-$DEFAULT_SAMPLES}"
  local interval="${3:-$DEFAULT_INTERVAL}"

  case "$cmd" in
    toggle)
      load_state
      if [[ "${ACTIVE:-0}" == "1" ]]; then
        with_measure revert "$samples" "$interval"
      else
        with_measure apply "$samples" "$interval"
      fi
      ;;
    apply)
      with_measure apply "$samples" "$interval"
      ;;
    revert)
      with_measure revert "$samples" "$interval"
      ;;
    status)
      status_cmd
      ;;
    measure)
      measure_cmd "$samples" "$interval"
      ;;
    -h|--help|help)
      usage
      ;;
    *)
      usage
      exit 1
      ;;
  esac
}

main "$@"
