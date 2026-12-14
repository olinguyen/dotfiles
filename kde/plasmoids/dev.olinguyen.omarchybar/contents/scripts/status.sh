#!/usr/bin/env bash
# Lightweight status snapshot for dev.olinguyen.omarchybar (outputs single JSON line)
set -u

# 1. CPU usage via /proc/stat delta stored in /tmp
CPU_STATE="/tmp/omarchybar-cpu-${UID}"
read -r _ u n s i iw irq sirq st _ < /proc/stat
idle=$((i + iw))
total=$((u + n + s + i + iw + irq + sirq + st))
cpu=0
if [[ -f "$CPU_STATE" ]]; then
  read -r prev_idle prev_total < "$CPU_STATE"
  d_idle=$((idle - prev_idle))
  d_total=$((total - prev_total))
  if (( d_total > 0 )); then
    cpu=$(( (100 * (d_total - d_idle)) / d_total ))
  fi
fi
printf '%s %s\n' "$idle" "$total" > "$CPU_STATE"

# 2. PipeWire volume via wpctl
vol=0
muted=false
if vol_out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"; then
  [[ "$vol_out" == *"[MUTED]"* ]] && muted=true
  raw="${vol_out#Volume: }"
  raw="${raw%% *}"
  vol="$(awk -v v="$raw" 'BEGIN { printf "%d", (v * 100) + 0.5 }')"
fi

# 3. Network via nmcli
net="off"
net_label="Disconnected"
if nm_line="$(nmcli -t -f TYPE,STATE,CONNECTION dev status 2>/dev/null | awk -F: '$2=="connected"{print $1":"$3; exit}')"; then
  if [[ -n "$nm_line" ]]; then
    ntype="${nm_line%%:*}"
    nconn="${nm_line#*:}"
    if [[ "$ntype" == "wifi" ]]; then
      net="wifi"
    else
      net="eth"
    fi
    net_label="$nconn"
  fi
fi

# 4. Bluetooth via bluetoothctl
bt="off"
bt_count=0
if bt_show="$(bluetoothctl show 2>/dev/null)"; then
  if [[ "$bt_show" == *"Powered: yes"* ]]; then
    bt="on"
    bt_count="$(bluetoothctl devices Connected 2>/dev/null | grep -c '^Device ' || true)"
  fi
fi

# Escape net_label for JSON
net_label="${net_label//\\/\\\\}"
net_label="${net_label//\"/\\\"}"

printf '{"cpu":%d,"vol":%d,"muted":%s,"net":"%s","netLabel":"%s","bt":"%s","btCount":%d}\n' \
  "$cpu" "$vol" "$muted" "$net" "$net_label" "$bt" "$bt_count"
