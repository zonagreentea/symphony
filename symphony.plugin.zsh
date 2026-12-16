#!/usr/bin/env zsh
# ==============================================================================
#  SYMPHONY — Pure Idiomatic Zsh Apple Ecosystem Connectivity Library
#  Commands : symphony | conductor | ecosystem
# ==============================================================================

emulate -L zsh
setopt EXTENDED_GLOB NO_NOMATCH
zmodload zsh/datetime 2>/dev/null

# Associative array mapping high-level layer keys to Apple subsystems/daemons
typeset -gA _SYM_LAYERS=(
  wifi      "com.apple.sharing com.apple.rapport com.apple.wifi com.apple.wifip2p com.apple.airplay mDNSResponder sharingd rapportd airportd"
  bt        "com.apple.bluetooth com.apple.nearbyinteraction bluetoothd"
  wired     "com.apple.CoreDevice com.apple.thunderbolt com.apple.amp remoted usbmuxd lockdownd AMPDevicesAgent 05ac IOUSB"
  cloud     "com.apple.ids com.apple.cloudkit com.apple.watchconnectivity identityservicesd bird cloudd"
  sim       "com.apple.CoreSimulator com.apple.Virtualization CoreSimulatorBridge"
  accessory "com.apple.hid com.apple.nfcd com.apple.homed searchpartyd nfcd homed"
  ipod      "iPod 05ac AMPDevicesAgent AMPLibraryAgent usbmuxd lockdownd IOUSB IOFireWire"
)

typeset -g _SYMPHONY_PRED='subsystem BEGINSWITH "com.apple.sharing" OR subsystem BEGINSWITH "com.apple.rapport" OR subsystem BEGINSWITH "com.apple.wifi" OR subsystem BEGINSWITH "com.apple.wifip2p" OR subsystem BEGINSWITH "com.apple.bluetooth" OR subsystem BEGINSWITH "com.apple.nearbyinteraction" OR subsystem BEGINSWITH "com.apple.hid" OR subsystem BEGINSWITH "com.apple.nfcd" OR subsystem BEGINSWITH "com.apple.ids" OR subsystem BEGINSWITH "com.apple.cloudkit" OR subsystem BEGINSWITH "com.apple.watchconnectivity" OR subsystem BEGINSWITH "com.apple.nanoregistry" OR subsystem BEGINSWITH "com.apple.groupactivities" OR subsystem BEGINSWITH "com.apple.airplay" OR subsystem BEGINSWITH "com.apple.ContinuityCapture" OR subsystem BEGINSWITH "com.apple.Sidecar" OR subsystem BEGINSWITH "com.apple.homed" OR subsystem BEGINSWITH "com.apple.matter" OR subsystem BEGINSWITH "com.apple.CoreDevice" OR subsystem BEGINSWITH "com.apple.thunderbolt" OR subsystem BEGINSWITH "com.apple.CoreSimulator" OR subsystem BEGINSWITH "com.apple.Virtualization" OR subsystem BEGINSWITH "com.apple.amp" OR subsystem == "com.apple.mDNSResponder" OR process IN {"sharingd","rapportd","airportd","bluetoothd","nfcd","identityservicesd","watchconnectivityd","nanoregistryd","groupactivitiesd","homed","remoted","usbmuxd","lockdownd","searchpartyd","AirPlayXPCHelper","ContinuityCaptureAgent","SidecarRelay","NetAuthAgent","CoreSimulatorBridge","AMPDevicesAgent","AMPLibraryAgent","MDCrashReportTool","MobileDeviceUpdater","bird","cloudd"} OR (process == "kernel" AND (eventMessage CONTAINS "05ac" OR eventMessage CONTAINS "iPod" OR eventMessage CONTAINS "iPhone" OR eventMessage CONTAINS "iPad" OR eventMessage CONTAINS "Watch" OR eventMessage CONTAINS "IOUSB" OR eventMessage CONTAINS "IOFireWire" OR eventMessage CONTAINS "IOThunderbolt" OR eventMessage CONTAINS "awdl"))'

# Native Zsh coprocess streamer
_sym_coproc() {
  local level="$1" dur="$2" d="$3" cb="$4"
  (
    export _SYMPHONY_DEPTH=$d
    setopt LOCAL_OPTIONS NO_NOTIFY NO_MONITOR
    coproc /usr/bin/log stream --level "$level" --style ndjson --predicate "$_SYMPHONY_PRED" 2>/dev/null
    local pid=$!
    trap "kill $pid 2>/dev/null; wait $pid 2>/dev/null" INT TERM EXIT
    local end=$(( dur > 0 ? EPOCHSECONDS + dur : 0 )) line q='"'
    while (( !end || EPOCHSECONDS < end )); do
      if IFS= read -r -t 0.2 -p line; then
        [[ "$line" == \{*${q}eventMessage${q}* ]] && "$cb" "$line" "$d"
      else
        kill -0 $pid 2>/dev/null || break
      fi
    done
  )
}

# 1. SYMPHONY — Live Stream & Lifecycle Wrapper
symphony() {
  local -a help
  zparseopts -D -E -F -- h=help -help=help 2>/dev/null
  if (( $#help )); then
    print -P -u2 "\n%B%F{cyan}symphony%f%b — Live Apple Connectivity Stream & Lifecycle Wrapper\n"
    print -P -u2 "  %Bsymphony%b [seconds]      Stream live NDJSON calls (0 = continuous)"
    print -P -u2 "  %Bsymphony pre%b            Emit pre-connect AWDL & USB state"
    print -P -u2 "  %Bsymphony post%b           Emit post-connect AWDL & USB state"
    print -P -u2 "  %Bsymphony wrap%b <cmd...>  Wrap command between pre and post snapshots\n"
    return 0
  fi

  local mode="stream" dur=0 d=$(( ${_SYMPHONY_DEPTH:-0} + 1 ))
  (( d > 4 )) && return 1
  if [[ "$1" == <-> ]]; then dur="$1"; elif [[ -n "$1" ]]; then mode="$1"; [[ "$2" == <-> ]] && dur="$2"; fi
  case "$mode" in
    pre|post)
      local awdl="down"; [[ "$(ifconfig awdl0 2>/dev/null)" == *"status: active"* ]] && awdl="active"
      local usb="none" u="$(ioreg -p IOUSB -l -w 0 2>/dev/null)"
      for k in iPod iPhone iPad Watch; do [[ "$u" == *"$k"* ]] && { usb="$k"; break; }; done
      [[ "$usb" == "none" && "$u" == *"05ac"* ]] && usb="Apple_05ac"
      print -r -- '{"phase":"'"${mode}"'_connect","depth":'"$d"',"awdl":"'"$awdl"'","usb":"'"$usb"'"}'
      ;;
    wrap)
      shift
      _SYMPHONY_DEPTH=$d symphony pre
      _SYMPHONY_DEPTH=$d "$@"; local rc=$?
      _SYMPHONY_DEPTH=$d symphony post
      return $rc
      ;;
    stream)
      _sym_emit() { print -r -- '{"depth":'"$2"',"call":'"$1"'}'; }
      _sym_coproc "info" "$dur" "$d" _sym_emit
      ;;
  esac
}

# 2. CONDUCTOR — Native Zsh Criteria Filter (zparseopts + Associative Layer Lookup)
conductor() {
  local -a help opt_dur opt_level opt_fmt
  zparseopts -D -E -F -- h=help -help=help -dur:=opt_dur -level:=opt_level -fmt:=opt_fmt 2>/dev/null
  if (( $#help )); then
    print -P -u2 "\n%B%F{cyan}conductor%f%b — Exhaustive Criteria-Based Apple Stream Filter\n"
    print -P -u2 "  %BUsage:%b conductor [criteria...] [seconds] [--level=info|debug] [--fmt=raw|compact]\n"
    print -P -u2 "  %Flayer=%f   ${(k)_SYM_LAYERS}"
    print -P -u2 "  %Feco=%f     all | wired | bluetooth | display_audio | continuity"
    print -P -u2 "  %Fdaemon=%f  Exact process name (rapportd, bluetoothd, usbmuxd, etc.)"
    print -P -u2 "  %Fapi=%f     Subsystem prefix (com.apple.sharing, com.apple.rapport, etc.)"
    print -P -u2 "  %Fmsg=%f     Substring match inside eventMessage"
    print -P -u2 "  %Fdepth=%f   Recursion depth (1..4)"
    print -P -u2 "  %Fnot=%f     Exclude events containing substring\n"
    return 0
  fi

  local dur="${opt_dur[-1]#*=}" level="${opt_level[-1]#*=}" fmt="${opt_fmt[-1]#*=}"
  : ${dur:=0} ${level:=info} ${fmt:=raw}
  local d=$(( ${_SYMPHONY_DEPTH:-0} + 1 )); (( d > 4 )) && return 1

  local -a req_daemons req_apis req_msgs req_depths req_nots req_ecos lp
  local arg hw_type hw_name line q='"'

  for arg in "$@"; do
    case "$arg" in
      <->)      dur="$arg" ;;
      layer=*)  lp+=(${=_SYM_LAYERS[${arg#*=}]}) ;;
      eco=*)    req_ecos+=("${arg#*=}") ;;
      daemon=*) req_daemons+=("${arg#*=}") ;;
      api=*)    req_apis+=("${arg#*=}") ;;
      msg=*)    req_msgs+=("${arg#*=}") ;;
      depth=*)  req_depths+=("${arg#*=}") ;;
      not=*)    req_nots+=("${arg#*=}") ;;
    esac
  done

  if (( ${#req_ecos} )); then
    for line in "${(@f)$(ecosystem)}"; do
      [[ "$line" == \{* ]] || continue
      hw_type="${${line#*${q}type${q}:${q}}%%${q}*}"
      hw_name="${${line#*${q}hardware${q}:${q}}%%${q}*}"
      [[ "$hw_type" == "host" || -z "$hw_name" ]] && continue
      (( ${req_ecos[(Ie)all]} || ${req_ecos[(Ie)$hw_type]} )) && req_msgs+=("$hw_name")
    done
  fi

  _sym_filter() {
    local line="$1" depth="$2" q='"' wrapped='{"depth":'"$2"',"call":'"$1"'}' item match ts sub proc msg
    for item in "${req_nots[@]}"; do [[ "$wrapped" == *"$item"* ]] && return; done
    if (( ${#lp} )); then match=0; for item in "${lp[@]}"; do [[ "$wrapped" == *"$item"* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_daemons} )); then match=0; for item in "${req_daemons[@]}"; do [[ "$wrapped" == *"/$item$q"* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_apis} )); then match=0; for item in "${req_apis[@]}"; do [[ "$wrapped" == *${q}subsystem${q}:${q}$item* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_msgs} )); then match=0; for item in "${req_msgs[@]}"; do [[ "$wrapped" == *"$item"* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_depths} )); then match=0; for item in "${req_depths[@]}"; do [[ "$wrapped" == *${q}depth${q}:$item,* ]] && { match=1; break; }; done; (( match )) || return; fi

    if [[ "$fmt" == "compact" ]]; then
      ts="${${line#*${q}timestamp${q}:${q}}%%${q}*}"
      sub="${line#*${q}subsystem${q}:${q}}"; [[ "$line" == *${q}subsystem${q}:* ]] && sub="${sub%%${q}*}" || sub="daemon"
      proc="${${${line#*${q}processImagePath${q}:${q}}%%${q}*}##*/}"
      msg="${${line#*${q}eventMessage${q}:${q}}%%${q},${q}*}"
      print -r -- "[$ts] (d:$depth) $proc | $sub -> $msg"
    else
      print -r -- "$wrapped"
    fi
  }

  _sym_coproc "$level" "$dur" "$d" _sym_filter
}

# 3. ECOSYSTEM — Native Zsh Deduplicated Connected Hardware Inventory
ecosystem() {
  local -a help
  zparseopts -D -E -F -- h=help -help=help 2>/dev/null
  if (( $#help )); then
    print -P -u2 "\n%B%F{cyan}ecosystem%f%b — Connected Hardware & Accessories Inventory\n"
    print -P -u2 "  Emits deduplicated NDJSON for all active USB, Thunderbolt, Bluetooth,"
    print -P -u2 "  Display, Audio, and Continuity hardware attached to this Mac.\n"
    return 0
  fi

  local -A seen
  local line val bus block="" q='"'

  _add_hw() {
    local kind="$1" device_state="$2" name="${${3#"${3%%[![:space:]]*}"}%"${3##*[![:space:]]}"}"
    name="${name%:}"
    name="${name#\"}"; name="${name%\"}"
    name="$(printf '%s' "$name" | /usr/bin/sed 's/\\/\\\\/g; s/"/\\"/g')"
    case "$name" in
      ""|0|1|USB*|Host\ Controller*|Apple\ T2*|Internal\ Memory*|Built-in*|Devices\ \(0\)*|Connected|Not\ Connected|Bluetooth|Audio|Graphics/Displays|Displays) return ;;
    esac
    (( ${+seen[${kind}:${name}]} )) && return
    seen[${kind}:${name}]=1
    print -r -- '{"status":"'"$device_state"'","type":"'"$kind"'","hardware":"'"$name"'"}'
  }

  _add_hw "host" "local" "$(scutil --get ComputerName 2>/dev/null) ($(sysctl -n hw.model 2>/dev/null))"

  for line in "${(@f)$(system_profiler SPUSBDataType SPThunderboltDataType 2>/dev/null)}"; do
    [[ "$line" == *":" && "$line" != *": "* ]] && _add_hw "wired" "connected" "$line"
  done
  for bus in IOUSB IOThunderbolt IOFireWire IOHIDDevice; do
    for line in "${(@f)$(ioreg -p "$bus" -l -w 0 2>/dev/null)}"; do
      case "$line" in (*Product\ Name\ =*|*Device\ Name\ =*) _add_hw "bus_${bus:l}" "connected" "${line#*= }" ;; esac
    done
  done

  for line in "${(@f)$(system_profiler SPBluetoothDataType 2>/dev/null)}"; do
    [[ "$line" == *"Connected:"* && "$line" != *"Not Connected:"* ]] && { block="yes"; continue; }
    [[ "$line" == *"Not Connected:"* ]] && { block="no"; continue; }
    [[ "$block" == "yes" && "$line" == *":" && "$line" != *": "* ]] && _add_hw "bluetooth" "connected" "$line"
  done

  for line in "${(@f)$(system_profiler SPDisplaysDataType SPAudioDataType 2>/dev/null)}"; do
    [[ "$line" == *":" && "$line" != *": "* ]] && _add_hw "display_audio" "detected" "$line"
  done

  for line in "${(@f)$(/usr/bin/log show --last 2m --style compact --predicate 'process == "ContinuityCaptureAgent" AND eventMessage CONTAINS "Nearby:1"' 2>/dev/null)}"; do
    val="${${line#*Name:}%% Capabilities:*}"
    [[ -n "$val" && "$val" != "$line" ]] && _add_hw "continuity" "nearby" "$val"
  done

}

# 4. ZSH COMPLETION SYSTEM (compdef)

_symphony_comp() {
  local -a subcmds=('pre:Pre-connect AWDL & USB snapshot' 'post:Post-connect AWDL & USB snapshot' 'wrap:Wrap command in pre/post snapshots')
  _describe -t commands 'symphony command' subcmds
}

_conductor_comp() {
  local -a keys=(
    ${^${(k)_SYM_LAYERS}/#/layer=}
    'eco=all:All active ecosystem devices' 'eco=bluetooth:Active Bluetooth devices'
    'eco=wired:Active wired devices' 'eco=continuity:Nearby Continuity devices'
    'daemon=:Filter by daemon name' 'api=:Filter by subsystem' 'msg=:Filter by payload substring'
    'depth=:Filter by recursion depth' 'not=:Exclude substring'
    '--level=debug:Debug log verbosity' '--fmt=compact:Single-line summary output'
  )
  _describe -t criteria 'conductor criteria' keys
}

if (( $+functions[compdef] )); then
  compdef _symphony_comp symphony
  compdef _conductor_comp conductor
fi
