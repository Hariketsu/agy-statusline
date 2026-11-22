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

```sh
mkdir -p ~/.gemini/antigravity-cli
cp statusline.sh ~/.gemini/antigravity-cli/statusline.sh
chmod +x ~/.gemini/antigravity-cli/statusline.sh
```

Or symlink it from your cloned repo so updates apply automatically:

```sh
ln -sf "$(pwd)/statusline.sh" ~/.gemini/antigravity-cli/statusline.sh
```

### 3. Enable in Antigravity CLI

Run inside `agy`:

```text
/statusline ~/.gemini/antigravity-cli/statusline.sh
```

If `~` does not expand in your build, pass the absolute path instead. To restore the built-in status line, run `/statusline reset`.

## Segments

| Segment | Example | Source |
|---------|---------|--------|
| Model | `Gemini 4 Neon` | `.model.display_name` with trailing `(Medium)`-style effort stripped |
| Effort | `󰧑 med` | `.model.effort`, hidden when absent |
| Mode | `auto` | `.cycle_mode` (yellow) |
| Directory | `my-project` | Basename of `.workspace.current_dir` (fallback `.cwd`) |
| Git | ` main ↑1 +12 −3` | Branch or detached SHA, upstream `↑ahead ↓behind`, real working-tree diff |
| Context | `󰡳 9%/1M` | 4-step gauge icon; turns yellow/red by remaining token budget |
| Quota | `󰅐 36% 3h33m  󰃭 10% 6d22h` | Auto-selects `gemini-*` or `3p-*` buckets; used percentage + reset countdown (`≥70%` yellow, `≥90%` red) |

Segments with missing data are omitted silently.

## Tests

```sh
bash -n statusline.sh
bash tests/run.sh
```

## Troubleshooting

| Symptom | Likely cause |
|---------|--------------|
| Blank status line | Missing `chmod +x`, `/statusline on` not enabled, or `~` not expanded (use an absolute path) |
| Box / tofu icons | Terminal font is not a Nerd Font |
| `jq: command not found` | `jq` is not installed or not in `PATH` |
| No Git segment | Working directory is not a Git repository, or `git` failed |

## License

[MIT](./LICENSE)
