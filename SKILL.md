---
name: devimage-environment
description: 在 azotegwei/devimage Arch Linux 开发容器中准备和维护开发环境。用于 Agent 需要检查或安装依赖、使用 uv 管理 Python 项目、规避 Arch Linux 包管理陷阱、通过 /chezmoi 持久化配置，或准备 Git 身份与 SSH Agent 转发时。
---

# Devimage 开发环境

## 确认环境

- 将该环境视为 Arch Linux；默认工作目录为 `/coding`，日常开发账户为 `user`。
- 先用 `id`、`pwd`、`command -v <tool>` 和 `pacman -Q <package>` 检查账户、目录、命令和软件包，不要重复安装已有依赖。
- 使用 `user` 开发；仅在系统级操作需要时使用免密码 `sudo`。不要把项目文件改成 root 所有。

## 使用预装依赖

优先复用镜像已有工具：

- 构建工具：`base-devel`、GCC、Clang、LLD、Make、Meson、Ninja、binutils、musl、libc++、Polly、distcc
- 调试与分析：GDB、LLDB、splint
- 语言与汇编：Python、uv、Node.js、pnpm、Yarn、Zig、TCC、SDCC、FASM、NASM、YASM
- 虚拟化：QEMU base 和完整 emulator 集合
- 开发环境：Git、OpenSSH、Bash、fish、tmux、sudo、chezmoi、yay
- Agent 工具：OpenAI Codex、OpenCode、Crush

用 `pacman -Q` 或工具自身的 `--version` 确认实际版本；镜像以 Arch rolling release 构建，不要假设固定版本号。

## 管理 Python 项目

- 新项目优先使用 `uv init` 创建，并用 `uv add`、`uv remove`、`uv sync` 和 `uv run` 管理依赖、环境与命令。提交项目需要的 `pyproject.toml` 和 `uv.lock`，保证环境可复现。
- 老项目先检查 `pyproject.toml`、requirements 文件及现有锁文件。尽量使用 uv，但尊重项目已经固定的 Poetry、PDM、Pipenv 或其他工作流；未经用户要求不要迁移锁文件或大范围改写项目元数据。
- 只想在老项目中本地使用 uv、且不希望提交 uv 的本地文件时，将模式加入当前仓库私有的 exclude，而不是修改共享 `.gitignore`：

```sh
grep -qxF 'uv.*' .git/info/exclude || printf '%s\n' 'uv.*' | tee -a .git/info/exclude > /dev/null
```

- 将项目依赖安装进 uv 管理的虚拟环境。不要对 Arch 的系统 Python 执行 `sudo pip install`、裸 `pip install --user` 或 `pip install --break-system-packages`，也不要直接写入系统 `site-packages`。
- 对操作系统组件需要的 Python 包，优先安装对应的 Arch 包，例如 `sudo pacman -S python-<package>`。对独立 Python CLI 优先使用 `uv tool install <package>`，对项目依赖使用 `uv add <package>`。
- 先用 `uv run python`、`uv run pytest` 等方式执行项目命令，避免意外调用系统解释器。

## 安装缺失依赖

1. 先确认项目清单、锁文件和构建错误实际要求的包，并用 `pacman -Ss <name>` 或 `yay -Ss <name>` 查找准确包名。
2. 对官方仓库包执行 `sudo pacman -S --needed <package...>`。如果软件包数据库过旧或出现版本不一致，执行完整升级 `sudo pacman -Syu --needed <package...>`；不要单独运行 `pacman -Sy`。
3. 仅在官方仓库没有所需包时，使用普通用户执行 `yay -S --needed <package>`；不要用 root 运行 `yay`。
4. 安装后运行版本检查及项目的最小构建或测试，确认依赖可用。
5. 告知用户运行中容器内安装的软件会随该容器保留，但重新创建容器后丢失。只有用户要求永久加入镜像时，才把包加入 `Containerfile` 并重新构建。

不要安装未经项目需求支持的可选工具，也不要关闭签名校验或导入不可信软件源。

## 避免 Arch 与容器陷阱

- 将 Arch 作为整体滚动升级；不要运行只刷新数据库而不升级系统的 `pacman -Sy`，也不要通过降级单个核心库制造部分升级状态。
- 安装 AUR 包前检查来源和 PKGBUILD；使用普通用户运行 `yay`，不要以 root 构建 AUR 包。
- 对 Node.js 项目遵循仓库已有锁文件，只使用对应的 pnpm、Yarn 或 npm；不要混用包管理器或无故重写锁文件。优先安装项目本地 CLI，避免 `sudo npm -g`。
- 不要使用 `systemctl` 或假设 systemd 存在。该容器由入口脚本直接管理 sshd 和 tmux；需要后台服务时使用项目自己的前台进程、tmux pane 或容器级编排。
- 记住 `/coding` 是项目挂载目录，`/chezmoi` 是配置 source。不要把构建产物、虚拟环境或依赖缓存写入 `/chezmoi`。

## 持久化家目录配置

- 将 `/chezmoi` 视为宿主挂载的 chezmoi source，而不是完整 home。容器启动时会分别为 root 和 user 应用它。
- 先确认 `/chezmoi` 已挂载且内容可信；未挂载时提醒用户按仓库文档配置持久化卷，不要在容器内伪造临时 source。
- 生成或修改目标配置后，以 `user` 身份执行：

```sh
chezmoi --source /chezmoi add "$HOME/<config-path>"
devimage-chezmoi
```

- 若 bind mount 在 rootless Podman 下不可由 `user` 写入，确认容器是否按运行文档同时使用 `--userns keep-id:uid=1000,gid=1000` 和 `--user 0:0`，将当前宿主用户映射为镜像内的 `user`，同时让入口以容器 root 启动。不要要求宿主用户改成 UID/GID `1000:1000`，也不要擅自递归 `chown` 或 `chmod` 挂载目录。
- 需要同时重新应用 root 和 user 配置时执行 `sudo devimage-chezmoi --all`。
- 只持久化适合由 chezmoi 管理的配置。添加 token、私钥或其他 secret 前先征得用户同意，遵循仓库文档使用 age 加密或 secret manager 模板；不要用 `--secrets ignore`、`--force` 或关闭扫描来保存明文 secret，也不要把 age identity 放进 `/chezmoi`。

## 准备 Git 与 SSH

在提交、拉取私有仓库或推送前，先检查：

```sh
git config --global --get user.name
git config --global --get user.email
ssh-add -L
```

- Git 身份缺失时，请用户提供姓名和邮箱；不要猜测。配置后将 `~/.gitconfig` 加入 `/chezmoi`，使其在重建容器后仍然存在。
- 私有仓库需要 SSH 认证而容器内没有可用 key 时，提醒用户从宿主使用 `ssh -A -p 16022 user@127.0.0.1` 重新连接并转发 SSH Agent。不要复制宿主私钥到容器或 `/chezmoi`。
- 使用转发的 Agent 前检查 `ssh-add -L`；认证失败时报告缺少的 key 或远端 host，不要降低 SSH host key 校验。
