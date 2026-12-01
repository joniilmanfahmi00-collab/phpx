#!/usr/bin/env bash
# PHPX soak-SLO checker (RC-track, NOT SLA). Bash twin of check-soak-slo.ps1.
# Usage: bash scripts/check-soak-slo.sh <archive-dir> [max-slope-kb-min] [max-band-kb]
# Exit 0 = all PASS, 1 = any FAIL, 2 = bad archive/usage.
set -u
DIR="${1:-}"; MAXSLOPE="${2:-10}"; MAXBAND="${3:-2048}"
if [ -z "$DIR" ] || [ ! -d "$DIR" ]; then echo "usage: check-soak-slo.sh <archive-dir> [max-slope] [max-band]"; exit 2; fi
CSV="$DIR/phpx-soaklong-rss.csv"; MET="$DIR/phpx-soaklong.out.metrics"
for f in "$CSV" "$MET"; do [ -f "$f" ] || { echo "FAIL: missing $f"; exit 2; }; done

metric() { grep -aE "^$(printf '%s' "$1" | sed 's/\[/\\[/g')(\{| )" "$MET" | head -1 | tr -d '\r' | awk '{print $NF}'; }
FAIL=0
check() { # id ok detail
  if [ "$2" = 0 ]; then echo "PASS  $1 : $3"; else echo "FAIL  $1 : $3"; FAIL=$((FAIL+1)); fi
}
isnum() { printf '%s' "$1" | grep -aqE '^-?[0-9]+(\.[0-9]+)?$'; }

C=$(metric phpx_pool_completed_total); F=$(metric phpx_pool_failed_total)
T=$(metric phpx_pool_timeouts_total); R=$(metric phpx_pool_rejected_overload_total)
CB=$(metric phpx_pool_circuit_breaks_total)
ok=1; isnum "$C" || ok=0; [ "$ok" = 1 ] && [ "$(printf '%.0f' "$C")" -gt 0 ] || ok=0
check "SLO-1a completed>0" $((1-ok)) "completed=$C"
ok=0; [ "$F" = 0 ] && [ "$T" = 0 ] && [ "$R" = 0 ] && [ "$CB" = 0 ] && ok=1
check "SLO-1b no failed/timeout/rejected/circuit" $((1-ok)) "failed=$F timeouts=$T rejected=$R circuit=$CB"

RC=$(metric phpx_pool_recycled_total); RS=$(metric phpx_pool_restarts_total)
AC=$(metric phpx_pool_active); WQ=$(metric phpx_pool_waiting)
ok=0; isnum "$RC" && isnum "$RS" && [ "$RS" = "$RC" ] && ok=1
check "SLO-2a restarts all recycle-budget" $((1-ok)) "restarts=$RS recycled=$RC"
ok=0; [ "$AC" = 0 ] && [ "$WQ" = 0 ] && ok=1
check "SLO-2b drained at end" $((1-ok)) "active=$AC waiting=$WQ"
HCOUNT=$(tr -d '\r' < "$MET" | grep -acE '^phpx_worker_healthy')
HBAD=$(tr -d '\r' < "$MET" | grep -aE '^phpx_worker_healthy' | awk '$NF!=1' | wc -l)
if [ "$HCOUNT" = 0 ]; then echo "SKIP  SLO-2c worker_healthy series absent"
else ok=0; [ "$HBAD" = 0 ] && ok=1; check "SLO-2c all workers healthy" $((1-ok)) "workers=$HCOUNT unhealthy=$HBAD"; fi

# RSS series: first comma splits timestamp; remaining commas are thousands separators.
DATA=$(tr -d '\r' < "$CSV" | awk -F, 'NR>1 && NF>=2 {ts=$1; num=""; for(i=2;i<=NF;i++) num=num $i; if (num ~ /^[0-9]+$/) print ts" "num}')
N=$(printf '%s\n' "$DATA" | grep -c .)
if [ "$N" -lt 2 ]; then echo "FAIL: need >=2 RSS samples, got $N"; exit 2; fi
FIRST_TS=$(printf '%s\n' "$DATA" | head -1 | cut -d' ' -f1)
LAST_TS=$(printf '%s\n' "$DATA" | tail -1 | cut -d' ' -f1)
FIRST_RSS=$(printf '%s\n' "$DATA" | head -1 | cut -d' ' -f2)
LAST_RSS=$(printf '%s\n' "$DATA" | tail -1 | cut -d' ' -f2)
MIN_RSS=$(printf '%s\n' "$DATA" | awk '{print $2}' | sort -n | head -1)
MAX_RSS=$(printf '%s\n' "$DATA" | awk '{print $2}' | sort -n | tail -1)
MINS=$(( ($(date -d "$LAST_TS" +%s 2>/dev/null || echo 0) - $(date -d "$FIRST_TS" +%s 2>/dev/null || echo 0)) / 60 ))
[ "$MINS" -le 0 ] && MINS=$((N-1))
SLOPE=$(awk -v a="$LAST_RSS" -v b="$FIRST_RSS" -v m="$MINS" 'BEGIN{printf "%.2f", (a-b)/m}')
BAND=$((MAX_RSS - MIN_RSS))
ok=$(awk -v s="$SLOPE" -v c="$MAXSLOPE" 'BEGIN{print (s<=c)}')
check "SLO-3 slope<=+${MAXSLOPE}KB/min" $((1-ok)) "slope=${SLOPE}KB/min over ${MINS}min (${FIRST_RSS}->${LAST_RSS}KB)"
ok=0; [ "$BAND" -le "$MAXBAND" ] && ok=1
check "SLO-4 band<=${MAXBAND}KB" $((1-ok)) "band=${BAND}KB over ${N} samples"

if [ "$FAIL" -gt 0 ]; then echo "RESULT: FAIL ($FAIL)"; exit 1; fi
echo "RESULT: PASS (dir=$DIR)"
exit 0
