#!/usr/bin/env bash
# Smoke tests for statusline.sh — run: bash tests/run.sh
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SL="$ROOT/statusline.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

# Run statusline with JSON on stdin, strip ANSI colors
render() {
  printf '%s' "$1" | "$BASH" "$SL" | sed $'s/\033\\[[0-9;]*m//g'
}

render_raw() {
  printf '%s' "$1" | "$BASH" "$SL"
}

expect_has() {
  local name="$1" out="$2" want="$3"
  case "$out" in
    *"$want"*) pass=$((pass + 1)) ;;
    *) fail=$((fail + 1)); printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$name" "$want" "$out" ;;
  esac
}

expect_not() {
  local name="$1" out="$2" bad="$3"
  case "$out" in
    *"$bad"*) fail=$((fail + 1)); printf 'FAIL %s\n  unexpected: %s\n  got:  %s\n' "$name" "$bad" "$out" ;;
    *) pass=$((pass + 1)) ;;
  esac
}

new_repo() {
  local d="$TMP/$1"
  mkdir -p "$d"
  git -C "$d" init -q -b main
  git -C "$d" config user.name t
  git -C "$d" config user.email t@t
  printf '%s' "$d"
}

EFF=$(printf '\363\260\247\221')
GIT=$(printf '\357\220\230')
CLK=$(printf '\363\260\205\220')
CAL=$(printf '\363\260\203\255')
GAUGE_EMPTY=$(printf '\363\260\241\263')
GAUGE_LOW=$(printf '\363\260\241\265')
GAUGE_MID=$(printf '\363\260\212\232')
GAUGE_FULL=$(printf '\363\260\241\264')

# --- 1. Full Antigravity CLI 1.5.14 payload ---
R=$(new_repo demo)
echo a > "$R/f"; git -C "$R" add f; git -C "$R" commit -qm init
full_json='{
  "cwd": "'"$R"'",
  "model": {"id": "Gemini 4 Neon (Medium)", "display_name": "Gemini 4 Neon (Medium)", "effort": "medium"},
  "workspace": {"current_dir": "'"$R"'"},
  "context_window": {
    "context_window_size": 1048576,
    "used_percentage": 7.11,
    "current_usage": {"input_tokens": 2355, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 73886}
  },
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.6459896, "reset_in_seconds": 13165},
    "gemini-weekly": {"remaining_fraction": 0.89548653, "reset_in_seconds": 599965},
    "3p-5h": {"remaining_fraction": 1, "reset_in_seconds": 17865},
    "3p-weekly": {"remaining_fraction": 1, "reset_in_seconds": 604665}
  },
  "cycle_mode": "auto"
}'
out=$(render "$full_json")
expect_has "cycle_mode shown" "$out" "auto"
expect_has "model · effort · mode order" "$out" "Gemini 4 Neon · $EFF med · auto · demo"
expect_not "no duplicate (Medium)" "$out" "(Medium)"
expect_has "dir basename" "$out" "demo"
expect_has "git branch" "$out" "$GIT main"
expect_has "context 1M format" "$out" "$GAUGE_EMPTY 7%/1M"
expect_has "gemini 5h used pct + left" "$out" "$CLK 35% 3h39m"
expect_has "gemini weekly used pct + left" "$out" "$CAL 10% 6d22h"

raw=$(render_raw "$full_json")
expect_has "cycle_mode yellow" "$raw" $'\033[38;2;215;153;33mauto'

# --- 2. cycle_mode & effort omission ---
out=$(render '{"model":{"display_name":"Gemini 3 Flash"}}')
expect_not "missing cycle_mode hidden" "$out" "auto"
expect_not "missing effort hidden" "$out" "$EFF"
expect_has "plain model shown" "$out" "Gemini 3 Flash"

# --- 3. cwd fallback when workspace.current_dir missing ---
mkdir -p "$TMP/fallback-dir"
out=$(render '{"cwd":"'"$TMP/fallback-dir"'","model":{"display_name":"M"}}')
expect_has "cwd fallback" "$out" "fallback-dir"

# --- 4. Git diff: staged + unstaged on same line counted once ---
R=$(new_repo same-line)
echo a > "$R/f"; git -C "$R" add f; git -C "$R" commit -qm init
echo b > "$R/f"; git -C "$R" add f; echo c > "$R/f"
out=$(render '{"workspace":{"current_dir":"'"$R"'"}}')
expect_has "same-line diff counted once" "$out" "+1 −1"

# --- 5. Git diff: staged-only + unstaged-only summed ---
R=$(new_repo mixed)
printf '1\n2\n' > "$R/a"; printf 'x\n' > "$R/b"; git -C "$R" add .; git -C "$R" commit -qm init
printf '1\n2\n3\n' > "$R/a"; git -C "$R" add a
printf '' > "$R/b"
out=$(render '{"workspace":{"current_dir":"'"$R"'"}}')
expect_has "staged + unstaged summed" "$out" "+1 −1"

# --- 6. Git: initial repo without commits ---
R=$(new_repo initial)
printf '1\n2\n' > "$R/a"; git -C "$R" add a
out=$(render '{"workspace":{"current_dir":"'"$R"'"}}')
expect_has "initial repo branch" "$out" "$GIT main"
expect_has "initial repo staged lines" "$out" "+2"

# --- 7. Git: detached HEAD shows short sha ---
R=$(new_repo detached)
echo a > "$R/f"; git -C "$R" add f; git -C "$R" commit -qm init
sha=$(git -C "$R" rev-parse --short HEAD)
git -C "$R" checkout -q --detach
out=$(render '{"workspace":{"current_dir":"'"$R"'"}}')
expect_has "detached sha" "$out" "$GIT $sha"

# --- 8. Git: ahead / behind upstream ---
REM="$TMP/remote.git"
git init -q --bare -b main "$REM"
R=$(new_repo ab-a)
echo 1 > "$R/f"; git -C "$R" add f; git -C "$R" commit -qm init
git -C "$R" remote add origin "$REM"
git -C "$R" push -q -u origin main
R2="$TMP/ab-b"
git clone -q "$REM" "$R2"
git -C "$R2" config user.name t; git -C "$R2" config user.email t@t
echo 2 > "$R2/g"; git -C "$R2" add g; git -C "$R2" commit -qm b1; git -C "$R2" push -q
echo 3 > "$R/h"; git -C "$R" add h; git -C "$R" commit -qm a1
echo 4 > "$R/i"; git -C "$R" add i; git -C "$R" commit -qm a2
git -C "$R" fetch -q
out=$(render '{"workspace":{"current_dir":"'"$R"'"}}')
expect_has "git ahead 2" "$out" "↑2"
expect_has "git behind 1" "$out" "↓1"

# --- 9. Non-git dir hides git segment ---
mkdir -p "$TMP/plain"
out=$(render '{"workspace":{"current_dir":"'"$TMP/plain"'"}}')
expect_has "non-repo dir" "$out" "plain"
expect_not "non-repo no branch" "$out" "$GIT"

# --- 10. Context window formatting, icons, locale, colors ---
out=$(printf '%s' '{"context_window":{"context_window_size":200000,"used_percentage":12.5}}' | LC_ALL=de_DE.UTF-8 LC_NUMERIC=de_DE.UTF-8 "$BASH" "$SL" | sed $'s/\033\\[[0-9;]*m//g')
expect_has "200k + de_DE locale" "$out" "$GAUGE_EMPTY 13%/200k"

out=$(render '{"context_window":{"context_window_size":1500000,"used_percentage":40}}')
expect_has "1.5M + low gauge" "$out" "$GAUGE_LOW 40%/1.5M"

out=$(render '{"context_window":{"context_window_size":500000,"used_percentage":60}}')
expect_has "mid gauge" "$out" "$GAUGE_MID 60%/500k"

raw=$(render_raw '{"context_window":{"context_window_size":200000,"used_percentage":86}}')
expect_has "warning yellow" "$raw" $'\033[38;2;215;153;33m'"$GAUGE_FULL 86%/200k"

raw=$(render_raw '{"context_window":{"context_window_size":200000,"used_percentage":95}}')
expect_has "danger red" "$raw" $'\033[38;2;204;36;29m'"$GAUGE_FULL 95%/200k"

out=$(render '{"model":{"display_name":"M"}}')
expect_not "no context hidden" "$out" "$GAUGE_EMPTY"

# --- 11. Quota bucket selection (gemini vs 3p) & thresholds ---
q_3p='{
  "model": {"id": "Claude Sonnet 4.6", "display_name": "Claude Sonnet 4.6"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.9, "reset_in_seconds": 3600},
    "gemini-weekly": {"remaining_fraction": 0.9, "reset_in_seconds": 86400},
    "3p-5h": {"remaining_fraction": 0.25, "reset_in_seconds": 2520},
    "3p-weekly": {"remaining_fraction": 0.08, "reset_in_seconds": 90000}
  }
}'
out=$(render "$q_3p")
expect_has "3p model selects 3p-5h" "$out" "$CLK 75% 42m"
expect_has "3p model selects 3p-weekly" "$out" "$CAL 92% 1d1h"

raw=$(render_raw "$q_3p")
expect_has "quota >=70% yellow" "$raw" $'\033[38;2;215;153;33m'"$CLK 75%"
expect_has "quota >=90% red" "$raw" $'\033[38;2;204;36;29m'"$CAL 92%"

# under 1 minute shows 1m; expired (<=0) hidden
out=$(render '{"model":{"display_name":"Gemini 4"},"quota":{"gemini-5h":{"remaining_fraction":0.5,"reset_in_seconds":20},"gemini-weekly":{"remaining_fraction":0.5,"reset_in_seconds":0}}}')
expect_has "under 1m shows 1m" "$out" "$CLK 50% 1m"
expect_not "expired weekly hidden" "$out" "$CAL"

# --- 12. Empty stdin ---
out=$(render '')
expect_has "empty input" "$out" "no data"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
