#!/usr/bin/env bash
# Antigravity CLI Statusline — Gruvbox single-line status bar
# Reads status JSON from stdin, outputs a colored single line to stdout.
# Dependencies: bash, jq, git (optional)
# Works on macOS / Linux / Windows (Git Bash / MSYS2).

set -uo pipefail

# ============================================================================
# Gruvbox Dark palette (truecolor ANSI)
# Literal ESC so final printf '%s' renders colors cleanly.
# ============================================================================
C_RST=$'\033[0m'
C_DIM=$'\033[2m'
C_YELLOW=$'\033[38;2;215;153;33m'
C_AQUA=$'\033[38;2;104;157;106m'
C_BLUE=$'\033[38;2;69;133;136m'
C_PURPLE=$'\033[38;2;177;98;134m'
C_GREEN=$'\033[38;2;152;151;26m'
C_RED=$'\033[38;2;204;36;29m'

is_uint() {
  case "${1:-}" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

# Format token window size: 1048576 → 1M, 1500000 → 1.5M, 200000 → 200k
fmt_tokens() {
  local n="${1:-0}"
  if ! is_uint "$n"; then
    REPLY='?'
    return
  fi
  if [ "$n" -ge 1000000 ]; then
    if [ $(( n % 1048576 )) -eq 0 ]; then
      REPLY="$(( n / 1048576 ))M"
    else
      local tenths=$(( (n * 10 + 500000) / 1000000 ))
      local whole=$(( tenths / 10 ))
      local frac=$(( tenths % 10 ))
      if [ "$frac" -eq 0 ]; then
        REPLY="${whole}M"
      else
        REPLY="${whole}.${frac}M"
      fi
    fi
  elif [ "$n" -ge 1000 ]; then
    REPLY="$(( (n + 500) / 1000 ))k"
  else
    REPLY="$n"
  fi
}

# Parse git --shortstat text → sets lines_added and lines_removed
parse_shortstat() {
  local stat="${1:-}"
  stat="${stat//$'\r'/}"
  lines_added=0
  lines_removed=0
  if [[ "$stat" =~ ([0-9]+)[[:space:]]+insertion ]]; then
    lines_added="${BASH_REMATCH[1]}"
  fi
  if [[ "$stat" =~ ([0-9]+)[[:space:]]+deletion ]]; then
    lines_removed="${BASH_REMATCH[1]}"
  fi
}

normalize_path() {
  local p="${1:-}"
  p="${p//$'\r'/}"
  p="${p//\\//}"
  case "$p" in
    [A-Za-z]:/) ;;
    */) p="${p%/}" ;;
  esac
  REPLY="$p"
}

path_basename() {
  normalize_path "${1:-}"
  local p="$REPLY"
  if [ -z "$p" ]; then
    REPLY=""
    return
  fi
  case "$p" in
    */*) REPLY="${p##*/}" ;;
    *)   REPLY="$p" ;;
  esac
}

# --- Read JSON from stdin ---
JSON=""
IFS= read -r -d '' JSON 2>/dev/null || true
JSON="${JSON//$'\r'/}"
if [ -z "$JSON" ]; then
  printf '%s\n' "${C_DIM}no data${C_RST}"
  exit 0
fi

# --- Extract fields in a single jq pass ---
extract() {
  { printf '%s\n' "$JSON" | jq -r --arg now_override "${AGY_STATUSLINE_NOW:-}" \
    --arg compact_override "${AGY_CLI_AUTO_COMPACT_OVERRIDE:-}" '
    def finite_number:
      type == "number" and (isnan | not) and (isinfinite | not);
    def uint:
      (if type == "string" and test("^[0-9]+\\z") then tonumber else . end)
      | if finite_number and . >= 0 and . == floor then floor else null end;
    def percent:
      round | if . < 0 then 0 elif . > 100 then 100 else . end;

    def is_sentinel_reset(s):
      (s | type) == "string"
      and (s | test("^(1970|0001)-01-01T00:00:00(\\.0+)?([Zz]|[+-]00:00)\\z"));
    def parse_rfc3339(s):
      if (s | type) != "string" or is_sentinel_reset(s) then null
      else
        (try (
          s | capture("^(?<stamp>[0-9]{4}-[0-9]{2}-[0-9]{2}[Tt][0-9]{2}:[0-9]{2}:[0-9]{2})(\\.[0-9]+)?([Zz]|(?<sign>[+-])(?<hours>[01][0-9]|2[0-3]):(?<minutes>[0-5][0-9]))\\z")
          | ((.stamp | ascii_upcase) + "Z") as $utc
          | ($utc | fromdateiso8601) as $epoch
          # Some platforms normalize impossible calendar dates.
          | if ($epoch | todateiso8601) != $utc then null
            elif .sign == null then $epoch
            else $epoch - (if .sign == "-" then -1 else 1 end)
                          * ((.hours | tonumber) * 3600 + (.minutes | tonumber) * 60)
            end
          | if type == "number" and . > 0 then . else null end
        ) catch null) // null
      end;
    def q_expired(w; now_ts):
      parse_rfc3339(w.reset_time) | . != null and . <= now_ts;
    def q_live(w; now_ts):
      (w | type) == "object"
      and (w.disabled != true)
      and (w.remaining_fraction | finite_number)
      and (q_expired(w; now_ts) | not);
    def q_used_pct(w; now_ts):
      if q_live(w; now_ts) then ((1 - w.remaining_fraction) * 100 | percent)
      else null
      end;
    def q_left(w; now_ts):
      if (q_live(w; now_ts) | not) or w.remaining_fraction >= 1 then null
      else
        parse_rfc3339(w.reset_time) as $reset
        | if $reset != null then ($reset - now_ts | floor | if . > 0 then . else null end)
          elif (w.reset_in_seconds | finite_number) and w.reset_in_seconds > 0 then
            (w.reset_in_seconds | floor)
          else null
          end
      end;
    def model_text:
      (((.model.id // "") + " " + (.model.display_name // "")) | ascii_downcase);
    def quota_windows:
      model_text as $model
      | if (.quota | type) != "object" then [null, null]
        elif ($model | test("orchestrator\\s*\\(")) then
          [.quota["gemini-5h"], .quota["gemini-weekly"]]
        elif ($model | test("claude|sonnet|opus|haiku|gpt|openai|o[134]-|oss")) then
          [.quota["3p-5h"], .quota["3p-weekly"]]
        elif ($model | contains("argon") and (contains("orchestrator") | not)) then
          if (.quota["gemini-argon-wtu-weekly"] | type) == "object" then
            [null, .quota["gemini-argon-wtu-weekly"]]
          else [.quota["gemini-5h"], .quota["gemini-weekly"]]
          end
        elif ($model | contains("gemini")) then
          [.quota["gemini-5h"], .quota["gemini-weekly"]]
        else [null, null]
        end;

    def compact_override(nominal):
      $compact_override
      | if test("^[0-9]+\\z") then tonumber
        elif test("^[0-9]+(\\.[0-9]+)?[kKmM]\\z") then
          (.[0:-1] | tonumber) * (if test("[kK]$") then 1000 else 1000000 end)
        elif nominal > 0 and test("^[0-9]+%\\z") then
          (.[0:-1] | tonumber) as $pct
          | if $pct >= 1 and $pct <= 100 then nominal * $pct / 100 else null end
        else null
        end
      | if finite_number and . >= 1 then round else null end;

    def abs:
      if . < 0 then -. else . end;
    def inferred_limit(nominal; total; pct):
      if nominal > 0 and total > 0 and pct != null and pct > 0 then
        (total * 100 / nominal) as $nominal_pct
        | (if pct == (pct | floor) then 0.500001
           elif (((pct * 10) - (pct * 10 | round)) | abs) < 1e-6 then 0.050001
           elif (((pct * 100) - (pct * 100 | round)) | abs) < 1e-6 then 0.005001
           else 0.0001
           end) as $tol
        | if ((pct - $nominal_pct) | abs) > $tol then
            (total * 100 / pct | round) as $inferred
            | if $inferred >= 1 and $inferred < nominal then $inferred else null end
          else null
          end
      else null
      end;

    def context_fields:
      (.context_window_size | uint // 0) as $nominal
      | (.used_percentage | if finite_number then . else null end) as $reported_pct
      | (.total_input_tokens | uint // 0) as $total
      | ([.current_usage.input_tokens, .current_usage.cache_creation_input_tokens,
          .current_usage.cache_read_input_tokens] | map(uint | select(. != null)) | add) as $current
      | if $nominal == 0 and $reported_pct == 0
           and ($total > 0 or $current > 0 or .remaining_percentage == 0)
        then null, null, null
        else
          (([.max_context_tokens, .auto_compact_limit] | map(uint | select(. != null and . > 0)) | first)
            // compact_override($nominal)
            // inferred_limit($nominal; $total; $reported_pct)
            // $nominal) as $limit
          | (if $nominal > 0 then [$nominal, $limit] | min else $limit end) as $effective
          | (if $total > 0 then $total else $current end) as $count
          | (if $effective == $nominal and $reported_pct != null then
               ($reported_pct | percent) as $pct | [$pct, ($effective * $pct / 100 | round)]
             elif $effective > 0 then
               (if $count > 0 then $count
                elif $nominal > 0 and $reported_pct != null then
                  [0, ($nominal * ($reported_pct / 100) | round)] | max
                else $count
                end) as $used
               | if $used != null then [($used * 100 / $effective | percent), $used]
                 else [null, null]
                 end
             else [null, null]
             end) as [$pct, $used]
          | (if $effective > 0 then $effective else null end), $pct, $used
        end;
    def strip_effort(s):
      s | sub(" \\((minimal|low|medium|high|xhigh|max)\\)$"; ""; "i");

    (($now_override | uint | select(. > 0)) // now) as $now_ts
    | quota_windows as [$q5, $q7]
    | (.cycle_mode // ""),
    (strip_effort(.model.display_name // "")),
    (.model.id // ""),
    ((.model.effort // .effort.level // "") | ascii_downcase),
    (.workspace.current_dir // .cwd // ""),
    (.context_window | context_fields),
    q_used_pct($q5; $now_ts),
    q_left($q5; $now_ts),
    q_used_pct($q7; $now_ts),
    q_left($q7; $now_ts),
    (
      if (.terminal_width | type) == "number"
      then (.terminal_width | floor | tostring)
      else "null"
      end
    )
  ' 2>/dev/null; } || printf '%s\n' '' '' '' '' '' 'null' 'null' 'null' 'null' 'null' 'null' 'null' 'null'
}

cycle_mode="" model_name="" model_id="" effort_level="" current_dir=""
context_limit="" pct_int="" used="" q5_pct="" q5_left="" q7_pct="" q7_left="" term_width=""
{
  read -r cycle_mode
  read -r model_name
  read -r model_id
  read -r effort_level
  read -r current_dir
  read -r context_limit
  read -r pct_int
  read -r used
  read -r q5_pct
  read -r q5_left
  read -r q7_pct
  read -r q7_left
  read -r term_width
} < <(extract)

cycle_mode="${cycle_mode//$'\r'/}"
model_name="${model_name//$'\r'/}"
model_id="${model_id//$'\r'/}"
effort_level="${effort_level//$'\r'/}"
normalize_path "$current_dir"; current_dir="$REPLY"
context_limit="${context_limit//$'\r'/}"
pct_int="${pct_int//$'\r'/}"
used="${used//$'\r'/}"
q5_pct="${q5_pct//$'\r'/}"
q5_left="${q5_left//$'\r'/}"
q7_pct="${q7_pct//$'\r'/}"
q7_left="${q7_left//$'\r'/}"
term_width="${term_width//$'\r'/}"

# Layout tier based on terminal_width: full (>=100 or unset), medium (75..99), narrow (<75)
layout_tier="full"
if is_uint "$term_width" && [ "$term_width" -gt 0 ]; then
  if [ "$term_width" -lt 75 ]; then
    layout_tier="narrow"
  elif [ "$term_width" -lt 100 ]; then
    layout_tier="medium"
  fi
fi

# ============================================================================
# Icons (Nerd Font PUA via octal UTF-8 for Bash 3.2 compatibility)
# ============================================================================
DSEP="${C_DIM}·${C_RST}"
MINUS='−' # U+2212

printf -v EFFORT_ICON '\363\260\247\221'    # U+F09D1 nf-md-brain
printf -v GIT_ICON '\357\220\230'           # U+F418  nf-oct-git_branch
printf -v CTX_ICON_EMPTY '\363\260\241\263' # U+F0873 nf-md-gauge_empty
printf -v CTX_ICON_LOW '\363\260\241\265'   # U+F0875 nf-md-gauge_low
printf -v CTX_ICON_MID '\363\260\212\232'   # U+F029A nf-md-gauge
printf -v CTX_ICON_FULL '\363\260\241\264'  # U+F0874 nf-md-gauge_full
printf -v Q5_ICON '\363\260\205\220'        # U+F0150 nf-md-clock_outline
printf -v Q7_ICON '\363\260\203\255'        # U+F00ED nf-md-calendar

# ============================================================================
# 1. Cycle mode (auto / plan / ask / ...)
# ============================================================================
seg_mode=""
if [ -n "$cycle_mode" ]; then
  seg_mode="${C_YELLOW}${cycle_mode}${C_RST}"
fi

# ============================================================================
# 2. Model
# ============================================================================
seg_model=""
model_short=""
if [ -n "$model_name" ] && [ "$model_name" != "null" ]; then
  model_short="$model_name"
elif [ -n "$model_id" ] && [ "$model_id" != "null" ]; then
  model_short="$model_id"
fi
[ -n "$model_short" ] && seg_model="${C_BLUE}${model_short}${C_RST}"

# ============================================================================
# 3. Effort level
# ============================================================================
seg_effort=""
case "$effort_level" in
  minimal) seg_effort="${C_DIM}${EFFORT_ICON} min${C_RST}" ;;
  low)     seg_effort="${C_DIM}${EFFORT_ICON} low${C_RST}" ;;
  medium)  seg_effort="${C_DIM}${EFFORT_ICON} med${C_RST}" ;;
  high)    seg_effort="${C_DIM}${EFFORT_ICON} high${C_RST}" ;;
  xhigh)   seg_effort="${C_DIM}${EFFORT_ICON} xhigh${C_RST}" ;;
  max)     seg_effort="${C_DIM}${EFFORT_ICON} max${C_RST}" ;;
esac

# ============================================================================
# 4. Directory basename
# ============================================================================
seg_dir=""
path_basename "$current_dir"; dir_base="$REPLY"
[ -n "$dir_base" ] && seg_dir="${C_AQUA}${dir_base}${C_RST}"

# ============================================================================
# 5. Git branch + upstream ahead/behind + working-tree diff lines
# ============================================================================
seg_git_lines=""
if [ -n "$current_dir" ]; then
  if git_status=$(GIT_OPTIONAL_LOCKS=0 git -C "$current_dir" status --porcelain=v2 --branch --untracked-files=no 2>/dev/null); then
    branch="" oid="" ahead=0 behind=0 dirty=0
    while IFS= read -r line; do
      line="${line%$'\r'}"
      case "$line" in
        '# branch.oid '*)  oid="${line#\# branch.oid }" ;;
        '# branch.head '*) branch="${line#\# branch.head }" ;;
        '# branch.ab '*)
          ab="${line#\# branch.ab }"
          ab_a="${ab%% *}"
          ab_b="${ab#* }"
          ab_a="${ab_a#+}"
          ab_b="${ab_b#-}"
          is_uint "${ab_a:-}" && ahead="$ab_a"
          is_uint "${ab_b:-}" && behind="$ab_b"
          ;;
        '#'*|'') ;;
        *) dirty=1 ;;
      esac
    done <<EOF
$git_status
EOF

    seg_git=""
    if [ -n "$branch" ] && [ "$branch" != "(detached)" ]; then
      seg_git="${C_PURPLE}${GIT_ICON} ${branch}${C_RST}"
    elif [ -n "$oid" ] && [ "$oid" != "(initial)" ]; then
      seg_git="${C_PURPLE}${GIT_ICON} ${oid:0:7}${C_RST}"
    fi

    if [ -n "$seg_git" ] && [ "$layout_tier" != "narrow" ]; then
      [ "$ahead" -gt 0 ]  && seg_git+=" ${C_DIM}↑${ahead}${C_RST}"
      [ "$behind" -gt 0 ] && seg_git+=" ${C_DIM}↓${behind}${C_RST}"
    fi

    lines_added=0
    lines_removed=0
    if [ "$dirty" -eq 1 ] && [ "$layout_tier" = "full" ]; then
      if [ "$oid" = "(initial)" ]; then
        diff_base=$(git -C "$current_dir" hash-object -t tree /dev/null 2>/dev/null || true)
        diff_base="${diff_base//$'\r'/}"
      else
        diff_base=HEAD
      fi

      if [ -n "$diff_base" ]; then
        diff_stat=$(GIT_OPTIONAL_LOCKS=0 git -C "$current_dir" diff --no-ext-diff "$diff_base" --shortstat 2>/dev/null || true)
        parse_shortstat "$diff_stat"
      fi
    fi

    seg_lines=""
    if [ "$lines_added" -gt 0 ]; then
      seg_lines+="${C_GREEN}+${lines_added}${C_RST}"
    fi
    if [ "$lines_removed" -gt 0 ]; then
      [ -n "$seg_lines" ] && seg_lines+=" "
      seg_lines+="${C_RED}${MINUS}${lines_removed}${C_RST}"
    fi

    if [ -n "$seg_git" ] && [ -n "$seg_lines" ]; then
      seg_git_lines="$seg_git $seg_lines"
    elif [ -n "$seg_git" ]; then
      seg_git_lines="$seg_git"
    fi
  fi
fi

# ============================================================================
# 6. Context window usage
# ============================================================================
seg_ctx=""

ctx_icon_for_pct() {
  local p="$1"
  if ! is_uint "$p"; then
    REPLY="$CTX_ICON_EMPTY"
  elif [ "$p" -lt 30 ]; then
    REPLY="$CTX_ICON_EMPTY"
  elif [ "$p" -lt 55 ]; then
    REPLY="$CTX_ICON_LOW"
  elif [ "$p" -lt 85 ]; then
    REPLY="$CTX_ICON_MID"
  else
    REPLY="$CTX_ICON_FULL"
  fi
}

if is_uint "$pct_int" && is_uint "$context_limit" && is_uint "$used"; then
  remaining=$(( context_limit - used ))
  [ "$remaining" -lt 0 ] && remaining=0

  warn_thr=$(( context_limit * 15 / 100 ))
  [ "$warn_thr" -lt 30000 ] && warn_thr=30000
  danger_thr=$(( context_limit * 8 / 100 ))
  [ "$danger_thr" -lt 15000 ] && danger_thr=15000

  ctx_icon_for_pct "$pct_int"; ctx_icon="$REPLY"
  fmt_tokens "$context_limit"; ctx_limit_fmt="$REPLY"
  ctx_label="${ctx_icon} ${pct_int}%/${ctx_limit_fmt}"
  if [ "$remaining" -lt "$danger_thr" ]; then
    seg_ctx="${C_RED}${ctx_label}${C_RST}"
  elif [ "$remaining" -lt "$warn_thr" ]; then
    seg_ctx="${C_YELLOW}${ctx_label}${C_RST}"
  else
    seg_ctx="${C_DIM}${ctx_label}${C_RST}"
  fi
elif is_uint "$pct_int"; then
  ctx_icon_for_pct "$pct_int"; ctx_icon="$REPLY"
  seg_ctx="${C_DIM}${ctx_icon} ${pct_int}%${C_RST}"
fi

# ============================================================================
# 7. Quota windows (5h / weekly, used percentage + countdown)
# ============================================================================
fmt_left() {
  local s="$1"
  if [ "$s" -lt 3600 ]; then
    local m=$(( s / 60 ))
    [ "$m" -lt 1 ] && m=1
    REPLY="${m}m"
  elif [ "$s" -lt 86400 ]; then
    REPLY="$(( s / 3600 ))h$(( (s % 3600) / 60 ))m"
  else
    REPLY="$(( s / 86400 ))d$(( (s % 86400) / 3600 ))h"
  fi
}

quota_window() {
  local icon="$1" pct="$2" left="$3" label
  REPLY=""
  is_uint "$pct" || return 0
  label="${icon} ${pct}%"
  if [ "$pct" -ge 90 ]; then
    label="${C_RED}${label}${C_RST}"
  elif [ "$pct" -ge 70 ]; then
    label="${C_YELLOW}${label}${C_RST}"
  else
    label="${C_DIM}${label}${C_RST}"
  fi
  if [ "$layout_tier" = "full" ] && is_uint "$left" && [ "$left" -gt 0 ]; then
    fmt_left "$left"
    label+=" ${C_DIM}${REPLY}${C_RST}"
  fi
  REPLY="$label"
}

quota_window "$Q5_ICON" "$q5_pct" "$q5_left"; seg_quota="$REPLY"
quota_window "$Q7_ICON" "$q7_pct" "$q7_left"; seg_q7="$REPLY"
if [ -n "$seg_q7" ]; then
  seg_quota="${seg_quota:+$seg_quota  }$seg_q7"
fi

# ============================================================================
# Assemble single line
# model · effort · mode · dir ·  branch ↑a ↓b +N −M · 󰡳 7%/1M · 󰅐 35% 3h39m  󰃭 10% 6d22h
# ============================================================================
out=""
append_seg() {
  local s="$1"
  [ -z "$s" ] && return
  if [ -z "$out" ]; then
    out="$s"
  else
    out+=" $DSEP $s"
  fi
}

append_seg "$seg_model"
if [ "$layout_tier" != "narrow" ]; then
  append_seg "$seg_effort"
  append_seg "$seg_mode"
  append_seg "$seg_dir"
fi
append_seg "$seg_git_lines"
append_seg "$seg_ctx"
append_seg "$seg_quota"

printf '%s\n' "$out"
