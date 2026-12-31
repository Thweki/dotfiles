# dotfiles

这是我的个人桌面与开发环境配置仓库，主要用于在新机器上快速恢复一致的使用体验。

## 包含内容

- `i3`、`kitty`、`rofi`、`dunst`
- `fcitx5` 以及本地 Everforest 主题
- `gtk-3.0`、`gtk-4.0`、`qt5ct`、`qt6ct`、`Kvantum`
- Firefox 样式模板
- AstroNvim 配置
- `.xprofile`、`.gtkrc-2.0`

## 使用方式

```bash
git clone <你的仓库地址> ~/dotfiles
cd ~/dotfiles
./install.sh
```

演练模式：

```bash
./install.sh --dry-run
```

如果是 Arch Linux 新机器，建议直接执行：

```bash
git clone <你的仓库地址> ~/dotfiles
cd ~/dotfiles
./bootstrap-arch.sh
```

如果你想先演练部署动作：

```bash
./bootstrap-arch.sh --dry-run
```

## 为不同机器选择配置

只想同步终端和编辑器时，可以先预览范围，再执行同一份清单。默认不带选择参数时仍安装全部配置。

```bash
./install.sh --list
./install.sh --only kitty,nvim --dry-run
./install.sh --only kitty,nvim
./install.sh --profile profiles/desktop.txt --only nvim --dry-run
```

- 用 `--only` 指定逗号分隔的模块名，用 `--profile` 指定相对于当前工作目录的纯文本清单。每行一个模块名，可用空行或以 `#` 开头的注释。不会执行清单中的命令或展开变量。
- 可以重复传入两个选项，取并集，始终按 `--list` 的顺序安装一次。与 `--list` 合用时只显示选中的模块。拼写错误、空清单和无效参数会在安装前中止。
- `gtk` 包括 GTK 2/3/4，`qt` 包括 Qt5/6 和 Kvantum，`fcitx5` 同时安装 Everforest 主题。只有选择 `firefox` 才会查找浏览器配置。桌面示例不接管 Firefox 和编辑器。
- 选择只影响 `install.sh` 复制的配置，不安装软件或自动补选依赖。目标目录仍为整目录替换，建议先用 `--dry-run` 检查路径。

## `install.sh` 会做什么

- 写入前检查选中模块的所有复制源的类型（文件或目录）；缺失或类型错误时立即停止，不修改 `$HOME`，演练模式也会执行此检查
- 创建缺失目录
- 将已有配置备份到 `~/.dotfiles-backup/<时间戳>-<随机后缀>/`
- 将仓库中的配置复制到 `$HOME`
- 自动检测 Firefox 默认 profile，并安装 `user.js`、`userChrome.css`、`userContent.css`

支持参数：

- `--dry-run`：只打印将要执行的动作
- `--no-backup`：覆盖已有文件时不创建备份

## `bootstrap-arch.sh` 会做什么

- 检查当前系统是否为 Arch Linux
- 使用 `pacman` 安装 [packages-arch.txt](packages-arch.txt) 中列出的依赖
- 安装完成后自动执行 `install.sh`

支持将 `--dry-run` 和 `--no-backup` 透传给 `install.sh`。

## Arch Linux 依赖

依赖列表见：

- [packages-arch.txt](packages-arch.txt)：必须包
- [packages-arch-aur.txt](packages-arch-aur.txt)：可选包与 AUR 包
- [post-install.md](post-install.md)：安装后手工步骤

## 安装完成后

安装后的详细检查项见 [post-install.md](post-install.md)。

## CI

仓库内置了 GitHub Actions 检查：

- 按 shebang 使用 `bash -n` 或 `sh -n` 检查所有 `.sh`，并显式检查 `.xprofile`
- 检查所有安装源目录、关键配置、Firefox 模板文件和启动脚本的可执行权限
- 安装 ShellCheck，按对应 shell 方言检查 warning/error；本地未安装时明确输出 `SKIP`
- 运行 Python 标准库隔离回归测试：临时 HOME、仓库副本和命令桩，不调用真实包管理器或桌面会话

本地运行与 CI 相同的检查（需要 Bash、POSIX sh 和 Python 3）：

```bash
bash scripts/check.sh
```

也可以分别运行 `syntax`、`payload`、`lint`、`tests`。CI 会尝试通过 apt 安装 ShellCheck；
如果工具仍不可用，将显示警告和跳过原因。现有行为测试不包含其他修复分支尚未合入的回归用例。
