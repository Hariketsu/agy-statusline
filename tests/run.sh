#!/usr/bin/env bash
# Smoke tests for statusline.sh — run: bash tests/run.sh
set -uo pipefail
unset AGY_STATUSLINE_NOW AGY_CLI_AUTO_COMPACT_OVERRIDE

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

# A positive countdown under one minute shows 1m. A zero countdown is omitted.
out=$(render '{"model":{"display_name":"Gemini 4"},"quota":{"gemini-5h":{"remaining_fraction":0.5,"reset_in_seconds":20},"gemini-weekly":{"remaining_fraction":0.5,"reset_in_seconds":0}}}')
expect_has "under 1m shows 1m" "$out" "$CLK 50% 1m"
expect_has "zero countdown keeps weekly percent" "$out" "$CAL 50%"
expect_not "zero countdown omitted" "$out" "$CAL 50% "

out=$(render '{
  "version": "1.5.18",
  "model": {"display_name": "Claude Sonnet 4.6"},
  "quota": {
    "3p-5h": {"remaining_fraction": 1, "reset_time": "1970-01-01T00:00:00Z", "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 1, "reset_time": "1970-01-01T00:00:00Z", "reset_in_seconds": 0}
  }
}')
expect_has "untouched 3p buckets show both percentages" "$out" "$CLK 0%  $CAL 0%"
expect_not "untouched weekly bucket omits countdown" "$out" "$CAL 0% "

out=$(render '{
  "model": {"display_name": "Gemini 4"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.8, "reset_time": "1970-01-01T00:00:00.000+00:00", "reset_in_seconds": 0},
    "gemini-weekly": {"remaining_fraction": 0.6, "reset_time": "0001-01-01T00:00:00Z", "reset_in_seconds": 0}
  }
}')
expect_has "consumed sentinel buckets keep both percentages" "$out" "$CLK 20%  $CAL 40%"
expect_not "Go zero time omits weekly countdown" "$out" "$CAL 40% "

# 2026-11-26 16:00 UTC
reset_now=1795708800
out=$(AGY_STATUSLINE_NOW=$reset_now render '{
  "model": {"display_name": "Gemini 4"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 1, "reset_time": "2026-11-26T17:00:00Z", "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 1, "reset_in_seconds": 90000}
  }
}')
expect_has "unstarted windows omit floating countdowns" "$out" "$CLK 0%  $CAL 0%"
expect_not "unstarted relative countdown omitted" "$out" "$CAL 0% "

for reset in 2026-11-26T17:00:00.125Z 2026-11-26T17:00:00+00:00 \
    2026-11-27T01:00:00.125+08:00 2026-11-26T12:00:00-05:00 2026-11-26T17:00:00z; do
  out=$(AGY_STATUSLINE_NOW=$reset_now render '{
    "model": {"display_name": "Gemini 4"},
    "quota": {"gemini-5h": {"remaining_fraction": 0.5, "reset_time": "'"$reset"'", "reset_in_seconds": 7200}}
  }')
  expect_has "absolute reset $reset overrides relative countdown" "$out" "$CLK 50% 1h0m"
done

out=$(AGY_STATUSLINE_NOW=$reset_now render '{
  "model": {"display_name": "Gemini 4"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.5, "reset_time": "2026-11-26T16:00:00Z", "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 0.75, "reset_time": "2026-11-27T16:00:00Z", "reset_in_seconds": 0}
  }
}')
expect_not "expired bucket hidden at exact reset time" "$out" "$CLK"
expect_has "live sibling uses absolute reset despite zero relative countdown" "$out" "$CAL 25% 1d0h"

out=$(AGY_STATUSLINE_NOW=1.5 render '{
  "model": {"display_name": "Gemini 4"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.5, "reset_time": "1970-01-01T00:00:02Z", "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 0.75, "reset_time": "2026-02-31T00:00:00Z", "reset_in_seconds": 90000}
  }
}')
expect_not "invalid clock override uses current time" "$out" "$CLK"
expect_has "invalid absolute reset falls back to relative countdown" "$out" "$CAL 25% 1d1h"

out=$(render '{
  "model": {"display_name": "Gemini 4"},
  "quota": {"gemini-5h": {"remaining_fraction": 1e999}, "gemini-weekly": {"remaining_fraction": "0.5"}}
}')
expect_not "infinite remaining fraction hides bucket" "$out" "$CLK"
expect_not "string remaining fraction hides bucket" "$out" "$CAL"

# --- 12. Context: used_percentage takes precedence over current_usage; fallback works ---
out=$(render '{
  "context_window": {
    "context_window_size": 1048576,
    "used_percentage": 14.24,
    "current_usage": {"input_tokens": 63382, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 20857}
  }
}')
expect_has "used_percentage preferred over current_usage" "$out" "$GAUGE_EMPTY 14%/1M"

out=$(render '{
  "context_window": {
    "context_window_size": 1048576,
    "current_usage": {"input_tokens": 63382, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 20857}
  }
}')
expect_has "current_usage fallback when used_percentage absent" "$out" "$GAUGE_EMPTY 8%/1M"

out=$(render '{
  "model": {"display_name": "Gemini 4 Neon"},
  "context_window": {
    "context_window_size": 0,
    "used_percentage": 0,
    "remaining_percentage": 0,
    "total_input_tokens": 125840,
    "current_usage": {"input_tokens": 2801, "cache_read_input_tokens": 131336}
  }
}')
expect_has "startup still renders the model" "$out" "Gemini 4 Neon"
expect_not "startup omits uninitialized context" "$out" "$GAUGE_EMPTY"

out=$(render '{"context_window":{"context_window_size":0,"used_percentage":0}}')
expect_has "zero percentage without startup indicators remains visible" "$out" "$GAUGE_EMPTY 0%"

out=$(render '{
  "context_window": {
    "context_window_size": 1000000,
    "total_input_tokens": 120000,
    "current_usage": {"input_tokens": 2000, "cache_creation_input_tokens": 3000, "cache_read_input_tokens": 45000}
  }
}')
expect_has "total input takes precedence over current usage" "$out" "$GAUGE_EMPTY 12%/1M"

out=$(render '{
  "context_window": {
    "context_window_size": 1000000,
    "total_input_tokens": 0,
    "current_usage": {"input_tokens": 2000, "cache_creation_input_tokens": 3000, "cache_read_input_tokens": 45000}
  }
}')
expect_has "current usage counts each input category once" "$out" "$GAUGE_EMPTY 5%/1M"

ctx_override_json='{"context_window":{"context_window_size":1000000,"used_percentage":10,"total_input_tokens":240000}}'
out=$(AGY_CLI_AUTO_COMPACT_OVERRIDE=320K render "$ctx_override_json")
expect_has "320K override uses total input with effective limit" "$out" "$GAUGE_MID 75%/320k"
for override in 0.5M 50% 500000; do
  out=$(AGY_CLI_AUTO_COMPACT_OVERRIDE=$override render "$ctx_override_json")
  expect_has "$override override uses effective limit" "$out" "$GAUGE_LOW 48%/500k"
done
for override in invalid 101% 0 1.2M; do
  out=$(AGY_CLI_AUTO_COMPACT_OVERRIDE=$override render "$ctx_override_json")
  expect_has "$override leaves nominal limit and reported usage" "$out" "$GAUGE_EMPTY 10%/1M"
done

raw=$(AGY_CLI_AUTO_COMPACT_OVERRIDE=300K render_raw '{
  "context_window": {"context_window_size": 1000000, "used_percentage": 10, "total_input_tokens": 465000, "max_context_tokens": 500000}
}')
expect_has "max_context_tokens overrides env and drives danger thresholds" "$raw" $'\033[38;2;204;36;29m'"$GAUGE_FULL 93%/500k"

out=$(render '{"context_window":{"context_window_size":1000000,"used_percentage":12.34,"auto_compact_limit":300000}}')
expect_has "auto_compact_limit falls back to unrounded nominal percentage" "$out" "$GAUGE_LOW 41%/300k"

out=$(render '{"context_window":{"context_window_size":1000000,"used_percentage":-5,"auto_compact_limit":300000}}')
expect_has "negative reported usage clamps to zero with effective limit" "$out" "$GAUGE_EMPTY 0%/300k"

out=$(render '{"context_window":{"context_window_size":1000000,"used_percentage":10,"total_input_tokens":240000,"max_context_tokens":1200000}}')
expect_has "payload limit capped at nominal" "$out" "$GAUGE_EMPTY 10%/1M"

out=$(AGY_CLI_AUTO_COMPACT_OVERRIDE=50K render '{
  "context_window": {
    "context_window_size": 1000000,
    "used_percentage": 2,
    "current_usage": {"input_tokens": 1000, "cache_creation_input_tokens": 3000, "cache_read_input_tokens": 49000}
  }
}')
expect_has "effective limit uses current input sum and clamps overage" "$out" "$GAUGE_FULL 100%/50k"

# agy 1.5.30+ computes used_percentage against the active compaction ceiling (e.g. 512k)
# while keeping context_window_size at nominal capacity (1M) without emitting max_context_tokens.
out=$(render '{
  "context_window": {
    "context_window_size": 1048576,
    "total_input_tokens": 101347,
    "used_percentage": 19.7943359375,
    "remaining_percentage": 80.2056640625
  }
}')
expect_has "infers 512k effective limit from agy 1.5.30+ payload" "$out" "$GAUGE_EMPTY 20%/512k"

raw=$(render_raw '{
  "context_window": {
    "context_window_size": 1048576,
    "total_input_tokens": 475000,
    "used_percentage": 92.7734375,
    "remaining_percentage": 7.2265625
  }
}')
expect_has "inferred 512k limit drives danger color" "$raw" $'\033[38;2;204;36;29m'"$GAUGE_FULL 93%/512k"

out=$(render '{
  "context_window": {
    "context_window_size": 1048576,
    "total_input_tokens": 530000,
    "used_percentage": 103.515625,
    "remaining_percentage": -3.515625
  }
}')
expect_has "inferred 512k limit clamps over-100% usage" "$out" "$GAUGE_FULL 100%/512k"

out=$(render '{
  "context_window": {
    "context_window_size": 1048576,
    "total_input_tokens": 127018,
    "used_percentage": 12.113380432128906,
    "remaining_percentage": 87.8866195678711
  }
}')
expect_has "pre-1.5.30 nominal percentage keeps 1M denominator" "$out" "$GAUGE_EMPTY 12%/1M"

out=$(render '{
  "context_window": {
    "context_window_size": 1000000,
    "total_input_tokens": 125000,
    "used_percentage": 13
  }
}')
expect_has "rounded integer nominal percentage does not shrink 1M limit" "$out" "$GAUGE_EMPTY 13%/1M"

out=$(render '{
  "context_window": {
    "context_window_size": 1000000,
    "total_input_tokens": 122500,
    "used_percentage": 12.3
  }
}')
expect_has "rounded 1-decimal nominal percentage does not shrink 1M limit" "$out" "$GAUGE_EMPTY 12%/1M"

# --- 13. Quota edge cases: unknown/Orchestrator, empty model.id, disabled ---
out=$(render '{
  "model": {"id": "Orchestrator", "display_name": "Orchestrator"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.5, "reset_in_seconds": 3600},
    "3p-5h": {"remaining_fraction": 0.2, "reset_in_seconds": 3600}
  }
}')
expect_not "unknown model hides quota" "$out" "$CLK"

out=$(render '{
  "model": {"id": "", "display_name": "Gemini 4 Neon"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.6, "reset_in_seconds": 3600},
    "3p-5h": {"remaining_fraction": 0.1, "reset_in_seconds": 3600}
  }
}')
expect_has "empty model.id falls back to display_name for gemini bucket" "$out" "$CLK 40%"

out=$(render '{
  "model": {"display_name": "Gemini 4 Neon"},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.5, "reset_in_seconds": 3600, "disabled": true}
  }
}')
expect_not "disabled quota bucket hidden" "$out" "$CLK"

gemini_quota='"gemini-5h":{"remaining_fraction":0.8},"gemini-weekly":{"remaining_fraction":0.7}'
argon_quota='"gemini-argon-wtu-weekly":{"remaining_fraction":0.4}'

out=$(render '{"model":{"display_name":"Gemini 4 Argon"},"quota":{'"$gemini_quota,$argon_quota"'}}')
expect_not "separate Argon quota has no 5h bucket" "$out" "$CLK"
expect_has "separate Argon weekly bucket shown" "$out" "$CAL 60%"
expect_not "separate Argon quota ignores shared weekly bucket" "$out" "$CAL 30%"

out=$(render '{"model":{"display_name":"Gemini 4 Argon"},"quota":{'"$gemini_quota"'}}')
expect_has "Argon without separate bucket uses shared pool" "$out" "$CLK 20%  $CAL 30%"

for planner in Argon Neon Carbon; do
  out=$(render '{"model":{"display_name":"Orchestrator ('"$planner"')"},"quota":{'"$gemini_quota,$argon_quota"'}}')
  expect_has "Orchestrator ($planner) uses shared pool" "$out" "$CLK 20%  $CAL 30%"
  expect_not "Orchestrator ($planner) ignores Argon weekly bucket" "$out" "$CAL 60%"
done

out=$(render '{"model":{"display_name":"Orchestrator"},"quota":{'"$gemini_quota,$argon_quota"'}}')
expect_not "bare Orchestrator hides weekly quota" "$out" "$CAL"

# --- 14. Paths with spaces, Unicode, and Windows backslashes ---
mkdir -p "$TMP/my project 日本語"
out=$(render '{"workspace":{"current_dir":"'"$TMP/my project 日本語"'"}}')
expect_has "path with spaces and unicode" "$out" "my project 日本語"

out=$(render '{"workspace":{"current_dir":"C:\\Users\\demo\\my-app"}}')
expect_has "windows backslash path basename" "$out" "my-app"

# --- 15. Terminal width tiered layouts ---
R=$(new_repo width-demo)
echo a > "$R/f"; git -C "$R" add f; git -C "$R" commit -qm init
echo b >> "$R/f"
width_base() {
  printf '%s' '{
    "model": {"id": "Gemini 4 Neon", "display_name": "Gemini 4 Neon (Medium)", "effort": "medium"},
    "cycle_mode": "auto",
    "workspace": {"current_dir": "'"$R"'"},
    "context_window": {"context_window_size": 1048576, "used_percentage": 14.2},
    "quota": {
      "gemini-5h": {"remaining_fraction": 0.65, "reset_in_seconds": 13165},
      "gemini-weekly": {"remaining_fraction": 0.90, "reset_in_seconds": 599965}
    },
    "terminal_width": '"$1"'
  }'
}

out=$(render "$(width_base 85)")
expect_has "medium width keeps model and dir" "$out" "Gemini 4 Neon · $EFF med · auto · width-demo"
expect_has "medium width keeps branch and quota pct" "$out" "$CLK 35%"
expect_not "medium width hides diff lines" "$out" "+1"
expect_not "medium width hides quota countdown" "$out" "3h39m"

out=$(render "$(width_base 65)")
expect_has "narrow width keeps model, branch, ctx, quota" "$out" "Gemini 4 Neon · $GIT main · $GAUGE_EMPTY 14%/1M · $CLK 35%"
expect_not "narrow width hides effort" "$out" "$EFF"
expect_not "narrow width hides mode" "$out" "auto"
expect_not "narrow width hides dir" "$out" "width-demo"
expect_not "narrow width hides countdown" "$out" "3h39m"

# --- 16. Empty & invalid stdin ---
out=$(render '')
expect_has "empty input" "$out" "no data"

out=$(render '{not valid json')
if [ -z "$out" ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); printf 'FAIL invalid json\n  want empty, got: %s\n' "$out"
fi

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
