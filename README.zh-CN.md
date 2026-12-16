# agy-statusline

[English](./README.md) | 中文

Antigravity CLI (`agy`) 单文件状态栏脚本，Gruvbox Dark 配色，Nerd Font 图标。

![statusline 预览](assets/preview.png)

```text
Gemini 4 Neon · 󰧑 med · auto · my-project ·  main ↑1 +12 −3 · 󰡳 9%/1M · 󰅐 36% 3h33m  󰃭 10% 6d22h
```

## 快速开始

**前置要求：** Antigravity CLI (`agy`)、`bash`、[`jq`](https://jqlang.github.io/jq/)，终端需使用 [Nerd Font](https://www.nerdfonts.com/)。`git` 可选——有则显示分支、上游偏差和改动行数。

### 1. 安装 jq

```sh
# macOS
brew install jq

# Ubuntu / Debian
sudo apt-get install jq

# Windows (Git Bash)
winget install jqlang.jq
```

### 2. 安装脚本

Windows 用户请先安装 [Git for Windows](https://gitforwindows.org/)，再在 Git Bash 中运行以下命令。两个文件需放在同一目录下。

```sh
git clone https://github.com/Hariketsu/agy-statusline.git
cd agy-statusline
mkdir -p ~/.gemini/antigravity-cli
cp statusline.sh ~/.gemini/antigravity-cli/statusline.sh
chmod +x ~/.gemini/antigravity-cli/statusline.sh
# 仅 Windows
cp statusline.cmd ~/.gemini/antigravity-cli/
```

macOS 和 Linux 用户也可以用软链接指向克隆下来的仓库，方便随仓库更新：

```sh
ln -sf "$(pwd)/statusline.sh" ~/.gemini/antigravity-cli/statusline.sh
```

### 3. 在 Antigravity CLI 中启用

macOS 和 Linux 用户在 `agy` 里执行：

```text
/statusline ~/.gemini/antigravity-cli/statusline.sh
```

如果 `~` 未展开，改用绝对路径。

Windows 用户请使用 `statusline.cmd` 的绝对路径，将 `Alex` 换成自己的用户名。

```text
/statusline C:\Users\Alex\.gemini\antigravity-cli\statusline.cmd
```

**Windows 下请勿在 `statusLine.command` 中加双引号。** Antigravity CLI 1.5.31 及更早版本调用 `cmd /c` 时会把 `"` 转义成 `\"`，导致带引号的命令执行失败。如果路径含空格或特殊字符，请在命令提示符中运行 `for %i in ("%USERPROFILE%\.gemini\antigravity-cli\statusline.cmd") do @echo %~si`，使用输出的 8.3 短路径，不加引号。若系统未生成短路径，可将两个文件移至 `C:\agy` 等简单目录。

需要恢复默认状态栏时运行 `/statusline reset`。

## 显示内容

| 段 | 示例 | 说明 |
|----|------|------|
| 模型 | `Gemini 4 Neon` | `.model.display_name`（自动去掉末尾 `(Medium)` 等括号） |
| 思考强度 | `󰧑 med` | `.model.effort`，缺失则隐藏 |
| 模式 | `auto` | `.cycle_mode`，黄色 |
| 目录 | `my-project` | `.workspace.current_dir`（回退 `.cwd`）的 basename |
| Git | ` main ↑1 +12 −3` | 分支或 detached SHA、`↑ahead ↓behind`、相对于 `HEAD` 的已跟踪/已暂存净变更行数（不含未跟踪文件） |
| 上下文 | `󰡳 9%/1M` | 优先使用 `.context_window.used_percentage`（缺失时回退 `current_usage`）；4 档仪表图标，按剩余 token 量动态变黄/红 |
| 额度 | `󰅐 36% 3h33m  󰃭 10% 6d22h` | 按当前模型自动选 `gemini-*` 或 `3p-*` 桶，显示已用百分比与重置倒计时（`≥70%` 黄，`≥90%` 红） |

没有数据的段安静隐藏，不输出占位符。终端较窄时（`terminal_width < 100` / `< 75`）会自动分级隐藏次要信息（先隐藏 diff 行数与重置倒计时，再隐藏思考强度、模式和目录名）。

## 数据来源与限制

- **版本兼容：** 基于 Antigravity CLI `1.5.14` 的状态 JSON 开发与验证，其他版本的字段兼容性以实测为准。
- **上下文窗口：** 显示的是 `agy` 上报的 `context_window_size`（如 `1M`），不代表 Antigravity 保证的有效会话长度或自动压缩阈值。
- **额度：** 来自客户端当前拿到的额度快照，并非精确账单；未识别的模型族会隐藏额度段，避免误显示错误额度桶。
- **Git 统计：** 仅统计相对于 `HEAD` 的已跟踪及已暂存文件净变更行数，不包含未跟踪文件，以保证刷新速度。

## 测试

```sh
bash -n statusline.sh tests/run.sh
shellcheck statusline.sh tests/run.sh
bash tests/run.sh
```

## 排错

| 现象 | 可能原因 |
|------|----------|
| 状态栏空白 | 未执行 `chmod +x`、未运行 `/statusline on`，或路径中的 `~` 未展开（改用绝对路径） |
| Windows 报 `exit status 1` 或状态栏空白 | 使用不带引号的 `statusline.cmd` 路径，确认同目录下有 `statusline.sh`，并安装 Git Bash 或将 `AGY_STATUSLINE_BASH` 设为其 `bash.exe` 的完整路径 |
| 图标显示为方框 | 终端未启用 Nerd Font |
| `jq: command not found` | `jq` 未安装或不在 `PATH` 中 |
| 无 Git 段 | 当前目录不在 Git 仓库中，或 `git` 执行失败 |

## License

[MIT](./LICENSE)
