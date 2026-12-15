#!/usr/bin/env zsh
zmodload zsh/datetime 2>/dev/null

typeset -g _SYMPHONY_PRED='subsystem BEGINSWITH "com.apple.sharing" OR subsystem BEGINSWITH "com.apple.rapport" OR subsystem BEGINSWITH "com.apple.wifi" OR subsystem BEGINSWITH "com.apple.wifip2p" OR subsystem BEGINSWITH "com.apple.bluetooth" OR subsystem BEGINSWITH "com.apple.nearbyinteraction" OR subsystem BEGINSWITH "com.apple.hid" OR subsystem BEGINSWITH "com.apple.nfcd" OR subsystem BEGINSWITH "com.apple.ids" OR subsystem BEGINSWITH "com.apple.cloudkit" OR subsystem BEGINSWITH "com.apple.watchconnectivity" OR subsystem BEGINSWITH "com.apple.nanoregistry" OR subsystem BEGINSWITH "com.apple.groupactivities" OR subsystem BEGINSWITH "com.apple.airplay" OR subsystem BEGINSWITH "com.apple.ContinuityCapture" OR subsystem BEGINSWITH "com.apple.Sidecar" OR subsystem BEGINSWITH "com.apple.homed" OR subsystem BEGINSWITH "com.apple.matter" OR subsystem BEGINSWITH "com.apple.CoreDevice" OR subsystem BEGINSWITH "com.apple.thunderbolt" OR subsystem BEGINSWITH "com.apple.CoreSimulator" OR subsystem BEGINSWITH "com.apple.Virtualization" OR subsystem BEGINSWITH "com.apple.amp" OR subsystem == "com.apple.mDNSResponder" OR process IN {"sharingd","rapportd","airportd","bluetoothd","nfcd","identityservicesd","watchconnectivityd","nanoregistryd","groupactivitiesd","homed","remoted","usbmuxd","lockdownd","searchpartyd","AirPlayXPCHelper","ContinuityCaptureAgent","SidecarRelay","NetAuthAgent","CoreSimulatorBridge","AMPDevicesAgent","AMPLibraryAgent","MDCrashReportTool","MobileDeviceUpdater","bird","cloudd"} OR (process == "kernel" AND (eventMessage CONTAINS "05ac" OR eventMessage CONTAINS "iPod" OR eventMessage CONTAINS "iPhone" OR eventMessage CONTAINS "iPad" OR eventMessage CONTAINS "Watch" OR eventMessage CONTAINS "IOUSB" OR eventMessage CONTAINS "IOFireWire" OR eventMessage CONTAINS "IOThunderbolt" OR eventMessage CONTAINS "awdl"))'

_sym_coproc() {
  local level="$1" dur="$2" d="$3" cb="$4"
  (
    export _SYMPHONY_DEPTH=$d; setopt LOCAL_OPTIONS NO_NOTIFY NO_MONITOR
    coproc /usr/bin/log stream --level "$level" --style ndjson --predicate "$_SYMPHONY_PRED" 2>/dev/null
    local pid=$!; trap "kill $pid 2>/dev/null; wait $pid 2>/dev/null" INT TERM EXIT
    local end=$(( dur > 0 ? EPOCHSECONDS + dur : 0 )) line q='"'
    while (( !end || EPOCHSECONDS < end )); do
      if IFS= read -r -t 0.2 -p line; then [[ "$line" == \{*${q}eventMessage${q}* ]] && "$cb" "$line" "$d"; else kill -0 $pid 2>/dev/null || break; fi
    done
  )
}

symphony() {
  local mode="stream" dur=0 d=$(( ${_SYMPHONY_DEPTH:-0} + 1 )); (( d > 4 )) && return 1
  if [[ "$1" == <-> ]]; then dur="$1"; elif [[ -n "$1" ]]; then mode="$1"; [[ "$2" == <-> ]] && dur="$2"; fi
  (( d == 1 )) && print ""
  case "$mode" in
    pre|post)
      local awdl="down"; [[ "$(ifconfig awdl0 2>/dev/null)" == *"status: active"* ]] && awdl="active"
      local usb="none" u="$(ioreg -p IOUSB -l -w 0 2>/dev/null)"
      for k in iPod iPhone iPad Watch; do [[ "$u" == *"$k"* ]] && usb="$k" && break; done
      [[ "$usb" == "none" && "$u" == *"05ac"* ]] && usb="Apple_05ac"
      print -r -- '{"phase":"'"${mode}"'_connect","depth":'"$d"',"awdl":"'"$awdl"'","usb":"'"$usb"'"}' ;;
    wrap) shift; _SYMPHONY_DEPTH=$d symphony pre; _SYMPHONY_DEPTH=$d "$@"; local rc=$?; _SYMPHONY_DEPTH=$d symphony post; (( d == 1 )) && print ""; return $rc ;;
    stream) _sym_emit() { print -r -- '{"depth":'"$2"',"call":'"$1"'}'; }; _sym_coproc "info" "$dur" "$d" _sym_emit ;;
  esac
  (( d == 1 )) && print ""
}

conductor() {
  local dur=0 level="info" fmt="raw" d=$(( ${_SYMPHONY_DEPTH:-0} + 1 )); (( d > 4 )) && return 1
  local -a req_daemons req_apis req_msgs req_depths req_nots req_layers lp; local arg l
  for arg in "$@"; do
    case "$arg" in
      <->) dur="$arg" ;; --dur=*) dur="${arg#*=}" ;; --level=*) level="${arg#*=}" ;; --fmt=*) fmt="${arg#*=}" ;;
      layer=*) req_layers+=("${arg#*=}") ;; daemon=*) req_daemons+=("${arg#*=}") ;; api=*) req_apis+=("${arg#*=}") ;;
      msg=*) req_msgs+=("${arg#*=}") ;; depth=*) req_depths+=("${arg#*=}") ;; not=*) req_nots+=("${arg#*=}") ;;
    esac
  done
  for l in "${req_layers[@]}"; do
    case "$l" in
      wifi) lp+=("com.apple.sharing" "com.apple.rapport" "com.apple.wifi" "com.apple.wifip2p" "com.apple.airplay" "mDNSResponder" "sharingd" "rapportd" "airportd") ;;
      bt) lp+=("com.apple.bluetooth" "com.apple.nearbyinteraction" "bluetoothd") ;;
      wired) lp+=("com.apple.CoreDevice" "com.apple.thunderbolt" "com.apple.amp" "remoted" "usbmuxd" "lockdownd" "AMPDevicesAgent" "05ac" "IOUSB") ;;
      cloud) lp+=("com.apple.ids" "com.apple.cloudkit" "com.apple.watchconnectivity" "identityservicesd" "bird" "cloudd") ;;
      sim) lp+=("com.apple.CoreSimulator" "com.apple.Virtualization" "CoreSimulatorBridge") ;;
      accessory) lp+=("com.apple.hid" "com.apple.nfcd" "com.apple.homed" "searchpartyd" "nfcd" "homed") ;;
      ipod) lp+=("iPod" "05ac" "AMPDevicesAgent" "AMPLibraryAgent" "usbmuxd" "lockdownd" "IOUSB" "IOFireWire") ;;
    esac
  done
  _sym_filter() {
    local line="$1" depth="$2" q='"' wrapped='{"depth":'"$2"',"call":'"$1"'}' item match ts sub proc msg
    for item in "${req_nots[@]}"; do [[ "$wrapped" == *"$item"* ]] && return; done
    if (( ${#lp} > 0 )); then match=0; for item in "${lp[@]}"; do [[ "$wrapped" == *"$item"* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_daemons} > 0 )); then match=0; for item in "${req_daemons[@]}"; do [[ "$wrapped" == *"/$item$q"* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_apis} > 0 )); then match=0; for item in "${req_apis[@]}"; do [[ "$wrapped" == *${q}subsystem${q}:${q}$item* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_msgs} > 0 )); then match=0; for item in "${req_msgs[@]}"; do [[ "$wrapped" == *"$item"* ]] && { match=1; break; }; done; (( match )) || return; fi
    if (( ${#req_depths} > 0 )); then match=0; for item in "${req_depths[@]}"; do [[ "$wrapped" == *${q}depth${q}:$item,* ]] && { match=1; break; }; done; (( match )) || return; fi
    if [[ "$fmt" == "compact" ]]; then
      ts="${line#*${q}timestamp${q}:${q}}"; ts="${ts%%${q}*}"; sub="${line#*${q}subsystem${q}:${q}}"; [[ "$line" == *${q}subsystem${q}:* ]] && sub="${sub%%${q}*}" || sub="daemon"
      proc="${line#*${q}processImagePath${q}:${q}}"; proc="${proc%%${q}*}"; proc="${proc##*/}"; msg="${line#*${q}eventMessage${q}:${q}}"; msg="${msg%%${q},${q}*}"
      print -r -- "[$ts] (d:$depth) $proc | $sub -> $msg"
    else print -r -- "$wrapped"; fi
  }
  print ""; _sym_coproc "$level" "$dur" "$d" _sym_filter; print ""
}
