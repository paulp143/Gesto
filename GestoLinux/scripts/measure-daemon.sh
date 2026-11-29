#!/bin/bash
# Measures CPU time and memory of the running Gesto daemon and agent (issue #167). No extra tools:
# everything comes from /proc.
#
# Usage: measure-daemon.sh [--help] <seconds>
#
# Procedure on the test laptop:
#   1. Start gesto (and wait until it reports "status: running").
#   2. measure-daemon.sh 60 while the mouse rests          -> idle cost
#   3. measure-daemon.sh 60 while moving the mouse nonstop -> cost per motion
#   4. Stop gesto with Ctrl+C; it prints the latency summary (LatencyHistogram) on stderr.
#
# Targets: idle 0 % CPU, continuous motion below 1 % of one core, p99 added latency below 1 ms,
# resident memory gesto <= 25 MB and gesto-agent <= 35 MB. The 25 MB are the honest floor: an empty
# Swift program with Foundation already needs about 19 MB, and GestoCore needs Foundation for JSON.
set -euo pipefail

usage() {
    echo "usage: $0 [--help] <seconds>" >&2
}

case "${1:-}" in
    --help|-h)
        sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    '')
        usage
        exit 64
        ;;
esac
seconds="$1"
if [[ ! "$seconds" =~ ^[1-9][0-9]*$ ]]; then
    usage
    exit 64
fi
if [ ! -r /proc/self/stat ]; then
    echo "measure-daemon.sh needs Linux (/proc)." >&2
    exit 1
fi

# utime + stime in clock ticks; fields 14 and 15 of /proc/<pid>/stat, counted after the last ")"
# because the command name may contain spaces.
cpu_ticks() {
    local stat rest fields
    stat=$(cat "/proc/$1/stat")
    rest=${stat##*) }
    read -r -a fields <<< "$rest"
    # After ")" the state is index 0, so utime (field 14) is index 11 and stime (field 15) index 12.
    echo $(( fields[11] + fields[12] ))
}

memory_kb() {
    awk -v key="$2:" '$1 == key { print $2 }' "/proc/$1/status"
}

daemon_pid=$(pgrep -x gesto | head -n 1 || true)
if [ -z "$daemon_pid" ]; then
    echo "gesto is not running." >&2
    exit 1
fi
agent_pid=$(pgrep -x gesto-agent | head -n 1 || true)
ticks_per_second=$(getconf CLK_TCK)

names=(gesto)
pids=("$daemon_pid")
if [ -n "$agent_pid" ]; then
    names+=(gesto-agent)
    pids+=("$agent_pid")
fi

declare -a before
for index in "${!pids[@]}"; do
    before[index]=$(cpu_ticks "${pids[index]}")
done
echo "measuring for $seconds s ..."
sleep "$seconds"
for index in "${!pids[@]}"; do
    pid=${pids[index]}
    used=$(( $(cpu_ticks "$pid") - before[index] ))
    percent=$(awk -v used="$used" -v hz="$ticks_per_second" -v s="$seconds" 'BEGIN { printf "%.2f", used / hz / s * 100 }')
    printf '%-12s cpu %6s %% of one core   rss %6s kB   peak rss %6s kB\n' \
        "${names[index]}" "$percent" "$(memory_kb "$pid" VmRSS)" "$(memory_kb "$pid" VmHWM)"
done
