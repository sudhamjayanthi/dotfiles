#!/usr/bin/env bash
set -euo pipefail

SAMPLES="${1:-20}"
INTERVAL="${2:-3}"

BAT="/sys/class/power_supply/macsmc-battery"

readf() {
  local f="$1"
  if [[ -r "$f" ]]; then
    cat "$f"
  else
    echo "N/A"
  fi
}

to_wh() {
  awk -v x="$1" 'BEGIN { printf "%.2f", x / 1000000 }'
}

to_w() {
  awk -v x="$1" 'BEGIN { if (x < 0) x = -x; printf "%.2f", x / 1000000 }'
}

if [[ ! -d "$BAT" ]]; then
  echo "macsmc battery sysfs not found. This script targets Apple Silicon Asahi systems."
  exit 1
fi

echo "== System =="
uname -a
echo

echo "== Battery =="
status="$(readf "$BAT/status")"
capacity="$(readf "$BAT/capacity")"
cycle_count="$(readf "$BAT/cycle_count")"
energy_now="$(readf "$BAT/energy_now")"
energy_full="$(readf "$BAT/energy_full")"
energy_full_design="$(readf "$BAT/energy_full_design")"
power_now="$(readf "$BAT/power_now")"
charge_start="$(readf "$BAT/charge_control_start_threshold")"
charge_end="$(readf "$BAT/charge_control_end_threshold")"

health_pct="$(awk -v f="$energy_full" -v d="$energy_full_design" 'BEGIN { if (d > 0) printf "%.1f", (f / d) * 100; else print "N/A" }')"

echo "status: $status"
echo "capacity: ${capacity}%"
echo "cycle_count: $cycle_count"
echo "energy_now_Wh: $(to_wh "$energy_now")"
echo "energy_full_Wh: $(to_wh "$energy_full")"
echo "energy_full_design_Wh: $(to_wh "$energy_full_design")"
echo "battery_health_pct: $health_pct"
echo "power_now_W: $(to_w "$power_now")"
echo "charge_thresholds: start=$charge_start end=$charge_end"
echo

echo "== Power Sample (${SAMPLES}x every ${INTERVAL}s) =="
sum=0
min=999999999
max=0
for ((i = 1; i <= SAMPLES; i++)); do
  p="$(readf "$BAT/power_now")"
  p_abs="$(awk -v x="$p" 'BEGIN { if (x < 0) x = -x; print x }')"
  (( p_abs < min )) && min="$p_abs"
  (( p_abs > max )) && max="$p_abs"
  sum=$((sum + p_abs))
  printf "%s%s" "$(to_w "$p_abs")" "$([[ $i -lt $SAMPLES ]] && echo ", " || true)"
  sleep "$INTERVAL"
done
echo

avg="$(awk -v s="$sum" -v n="$SAMPLES" 'BEGIN { if (n > 0) print s / n; else print 0 }')"
avg_w="$(to_w "$avg")"
min_w="$(to_w "$min")"
max_w="$(to_w "$max")"

echo "min_W: $min_w"
echo "max_W: $max_w"
echo "avg_W: $avg_w"

est_full="$(awk -v e="$energy_full" -v p="$avg" 'BEGIN { if (p > 0) printf "%.2f", (e / p); else print "N/A" }')"
est_now="$(awk -v e="$energy_now" -v p="$avg" 'BEGIN { if (p > 0) printf "%.2f", (e / p); else print "N/A" }')"

echo "est_runtime_full_h_at_avg: $est_full"
echo "est_runtime_now_h_at_avg: $est_now"
echo

echo "== CPU Policies =="
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  [[ -d "$p" ]] || continue
  b="$(basename "$p")"
  drv="$(readf "$p/scaling_driver")"
  gov="$(readf "$p/scaling_governor")"
  minf="$(readf "$p/scaling_min_freq")"
  maxf="$(readf "$p/scaling_max_freq")"
  echo "$b: driver=$drv governor=$gov min_khz=$minf max_khz=$maxf"
done
echo

echo "== Power Stack =="
echo "tuned_active_profile: $(readf /etc/tuned/active_profile)"
echo "tuned_profile_mode: $(readf /etc/tuned/profile_mode)"
echo "pcie_aspm_policy: $(readf /sys/module/pcie_aspm/parameters/policy)"
echo "workqueue_power_efficient: $(readf /sys/module/workqueue/parameters/power_efficient)"
echo

echo "== Radios =="
if command -v rfkill >/dev/null 2>&1; then
  rfkill list 2>/dev/null || echo "rfkill unavailable"
else
  echo "rfkill command not found"
fi
echo

echo "== PCI Runtime PM =="
for dev in 0000:01:00.0 0000:01:00.1 0000:02:00.0; do
  base="/sys/bus/pci/devices/$dev/power"
  [[ -d "$base" ]] || continue
  echo "$dev: control=$(readf "$base/control") runtime_status=$(readf "$base/runtime_status") wakeup=$(readf "$base/wakeup")"
done
echo

echo "== Top CPU (instant) =="
ps -eo comm=,%cpu= --sort=-%cpu | awk 'NR<=200{a[$1]+=$2} END{for(k in a) printf "%8.1f %s\n", a[k], k}' | sort -nr | head -n 15
