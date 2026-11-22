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

```sh
mkdir -p ~/.gemini/antigravity-cli
cp statusline.sh ~/.gemini/antigravity-cli/statusline.sh
chmod +x ~/.gemini/antigravity-cli/statusline.sh
```

也可以用软链接指向克隆下来的仓库，方便随仓库更新：

```sh
ln -sf "$(pwd)/statusline.sh" ~/.gemini/antigravity-cli/statusline.sh
```

### 3. 在 Antigravity CLI 中启用

在 `agy` 里执行：

```text
/statusline ~/.gemini/antigravity-cli/statusline.sh
```

如果 `~` 未展开，改用绝对路径（如 `/Users/<username>/.gemini/antigravity-cli/statusline.sh`）。需要恢复默认状态栏时运行 `/statusline reset`。

## 显示内容

| 段 | 示例 | 说明 |
|----|------|------|
| 模型 | `Gemini 4 Neon` | `.model.display_name`（自动去掉末尾 `(Medium)` 等括号） |
| 思考强度 | `󰧑 med` | `.model.effort`，缺失则隐藏 |
| 模式 | `auto` | `.cycle_mode`，黄色 |
| 目录 | `my-project` | `.workspace.current_dir`（回退 `.cwd`）的 basename |
| Git | ` main ↑1 +12 −3` | 分支或 detached SHA、`↑ahead ↓behind`、工作区真实 diff 行数 |
| 上下文 | `󰡳 9%/1M` | 4 档仪表图标；按剩余 token 量动态变黄/红 |
| 额度 | `󰅐 36% 3h33m  󰃭 10% 6d22h` | 按当前模型自动选 `gemini-*` 或 `3p-*` 桶，显示已用百分比与重置倒计时（`≥70%` 黄，`≥90%` 红） |

没有数据的段安静隐藏，不输出占位符。

## 测试

```sh
bash -n statusline.sh
bash tests/run.sh
```

## 排错

| 现象 | 可能原因 |
|------|----------|
| 状态栏空白 | 未执行 `chmod +x`、未运行 `/statusline on`，或路径中的 `~` 未展开（改用绝对路径） |
| 图标显示为方框 | 终端未启用 Nerd Font |
| `jq: command not found` | `jq` 未安装或不在 `PATH` 中 |
| 无 Git 段 | 当前目录不在 Git 仓库中，或 `git` 执行失败 |

## License

[MIT](./LICENSE)
