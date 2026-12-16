# agy-statusline

English | [中文](./README.zh-CN.md)

Single-file status line script for Antigravity CLI (`agy`), with Gruvbox Dark colors and Nerd Font icons.

![statusline preview](assets/preview.png)

```text
Gemini 4 Neon · 󰧑 med · auto · my-project ·  main ↑1 +12 −3 · 󰡳 9%/1M · 󰅐 36% 3h33m  󰃭 10% 6d22h
```

## Quick start

**Requirements:** Antigravity CLI (`agy`), `bash`, [`jq`](https://jqlang.github.io/jq/), and a [Nerd Font](https://www.nerdfonts.com/) in your terminal. `git` is optional.

### 1. Install jq

```sh
# macOS
brew install jq

# Ubuntu / Debian
sudo apt-get install jq

# Windows (Git Bash)
winget install jqlang.jq
```

### 2. Install the script

On Windows, install [Git for Windows](https://gitforwindows.org/) and run these commands in Git Bash. Keep both files in the same directory.

```sh
git clone https://github.com/Hariketsu/agy-statusline.git
cd agy-statusline
mkdir -p ~/.gemini/antigravity-cli
cp statusline.sh ~/.gemini/antigravity-cli/statusline.sh
chmod +x ~/.gemini/antigravity-cli/statusline.sh
# Windows only
cp statusline.cmd ~/.gemini/antigravity-cli/
```

On macOS and Linux, you can also symlink the script to pick up updates automatically:

```sh
ln -sf "$(pwd)/statusline.sh" ~/.gemini/antigravity-cli/statusline.sh
```

### 3. Enable in Antigravity CLI

On macOS and Linux, run this inside `agy`:

```text
/statusline ~/.gemini/antigravity-cli/statusline.sh
```

If `~` does not expand, use the absolute path.

On Windows, use the absolute path to the wrapper, replacing `Alex` with your username.

```text
/statusline C:\Users\Alex\.gemini\antigravity-cli\statusline.cmd
```

**Do not put double quotes in `statusLine.command`.** Antigravity CLI through 1.5.31 escapes `"` as `\"` when invoking `cmd /c`, which breaks quoted commands. If the path contains spaces or special characters, run `for %i in ("%USERPROFILE%\.gemini\antigravity-cli\statusline.cmd") do @echo %~si` in Command Prompt and use the unquoted 8.3 path. If short names are unavailable, move both files to a simple path such as `C:\agy`.

To restore the built-in status line, run `/statusline reset`.

## Segments

| Segment | Example | Source |
|---------|---------|--------|
| Model | `Gemini 4 Neon` | `.model.display_name` with trailing `(Medium)`-style effort stripped |
| Effort | `󰧑 med` | `.model.effort`, hidden when absent |
| Mode | `auto` | `.cycle_mode` (yellow) |
| Directory | `my-project` | Basename of `.workspace.current_dir` (fallback `.cwd`) |
| Git | ` main ↑1 +12 −3` | Branch or detached SHA, upstream `↑ahead ↓behind`, net diff lines against `HEAD` for tracked/staged files (untracked files excluded) |
| Context | `󰡳 9%/1M` | Uses `.context_window.used_percentage` (falls back to `current_usage`); 4-step gauge icon, turns yellow/red by remaining token budget |
| Quota | `󰅐 36% 3h33m  󰃭 10% 6d22h` | Auto-selects `gemini-*` or `3p-*` buckets; used percentage + reset countdown (`≥70%` yellow, `≥90%` red) |

Segments with missing data are omitted silently. On narrower terminals (`terminal_width < 100` / `< 75`), secondary details (diff lines, reset countdown, then effort/mode/directory) are progressively hidden.

## Data sources & limitations

- **Compatibility:** Built and tested against Antigravity CLI `1.5.14` status JSON. Other versions may add or rename fields.
- **Context window size:** Displays `context_window_size` as reported by `agy` (e.g. `1M`), which reflects the reported model window and does **not** guarantee the effective conversation length or auto-compaction threshold.
- **Quota:** Reflects the latest client-side quota snapshot reported by `agy`, not an authoritative billing ledger. Unknown models hide quota instead of guessing a bucket.
- **Git diff:** Counts net insertions/deletions relative to `HEAD` across tracked and staged files; untracked files are intentionally excluded to keep refreshes fast.

## Tests

```sh
bash -n statusline.sh tests/run.sh
shellcheck statusline.sh tests/run.sh
bash tests/run.sh
```

## Troubleshooting

| Symptom | Likely cause |
|---------|--------------|
| Blank status line | Missing `chmod +x`, `/statusline on` not enabled, or `~` not expanded (use an absolute path) |
| Windows `exit status 1` or blank line | Use the unquoted `statusline.cmd` path, keep `statusline.sh` beside it, and install Git Bash or set `AGY_STATUSLINE_BASH` to its full `bash.exe` path |
| Box / tofu icons | Terminal font is not a Nerd Font |
| `jq: command not found` | `jq` is not installed or not in `PATH` |
| No Git segment | Working directory is not a Git repository, or `git` failed |

## License

[MIT](./LICENSE)
