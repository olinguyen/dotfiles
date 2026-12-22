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
  if read -r prev_idle prev_total < "$CPU_STATE" \
    && [[ "${prev_idle:-}" =~ ^[0-9]+$ && "${prev_total:-}" =~ ^[0-9]+$ ]]; then
    d_idle=$((idle - prev_idle))
    d_total=$((total - prev_total))
    if (( d_total > 0 )); then
      cpu=$(( (100 * (d_total - d_idle)) / d_total ))
    fi
  fi
fi
printf '%s %s\n' "$idle" "$total" > "$CPU_STATE"

# 2. RAM usage via /proc/meminfo
ram="$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{if(t>0) printf "%d", ((t-a)*100)/t + 0.5; else print 0}' /proc/meminfo)"

# 3. PipeWire volume via wpctl
vol=0
muted=false
if vol_out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"; then
  [[ "$vol_out" == *"[MUTED]"* ]] && muted=true
  raw="${vol_out#Volume: }"
  raw="${raw%% *}"
  vol="$(awk -v v="$raw" 'BEGIN { printf "%d", (v * 100) + 0.5 }')"
fi

# 4. Network via nmcli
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

# 5. Bluetooth via bluetoothctl
bt="off"
bt_count=0
if bt_show="$(bluetoothctl show 2>/dev/null)"; then
  if [[ "$bt_show" == *"Powered: yes"* ]]; then
    bt="on"
    bt_count="$(bluetoothctl devices Connected 2>/dev/null | grep -c '^Device ' || true)"
  fi
fi

# 6. MPRIS Now Playing (pure qdbus, zero extra packages)
media_status=""
media_text=""
media_player=""
QDBUS="$(command -v qdbus-qt6 || command -v qdbus6 || true)"
if [[ -n "$QDBUS" ]]; then
  while IFS= read -r svc; do
    [[ -z "$svc" ]] && continue
    st="$("$QDBUS" "$svc" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player.PlaybackStatus 2>/dev/null || true)"
    if [[ "$st" == "Playing" || ( "$st" == "Paused" && -z "$media_status" ) ]]; then
      meta="$("$QDBUS" "$svc" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player.Metadata 2>/dev/null || true)"
      title="$(printf '%s\n' "$meta" | awk -F': ' '/^xesam:title:/{sub(/^xesam:title: /,""); print; exit}')"
      artist="$(printf '%s\n' "$meta" | awk -F': ' '/^xesam:artist:/{sub(/^xesam:artist: /,""); print; exit}')"
      if [[ -n "$title" ]]; then
        media_status="$st"
        media_player="$svc"
        if [[ -n "$artist" ]]; then
          media_text="${artist} — ${title}"
        else
          media_text="$title"
        fi
        [[ "$st" == "Playing" ]] && break
      fi
    fi
  done < <("$QDBUS" 2>/dev/null | awk '/org\.mpris\.MediaPlayer2\./{print $1}')
fi

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/ }"
  s="${s//$'\n'/ }"
  s="${s//$'\r'/ }"
  s="$(printf '%s' "$s" | tr -d '\000-\037')"
  printf '%s' "$s"
}

printf '{"cpu":%d,"ram":%d,"vol":%d,"muted":%s,"net":"%s","netLabel":"%s","bt":"%s","btCount":%d,"mediaStatus":"%s","mediaText":"%s","mediaPlayer":"%s"}\n' \
  "$cpu" "$ram" "$vol" "$muted" "$net" "$(json_escape "$net_label")" "$bt" "$bt_count" \
  "$(json_escape "$media_status")" "$(json_escape "$media_text")" "$(json_escape "$media_player")"
