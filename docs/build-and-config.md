# 构建与 chezmoi 配置

## 构建镜像

默认构建完整开发镜像：

```sh
scripts/build.sh full
```

也可以在已经存在 `devimage:base`（或远程同名镜像）时直接运行 `podman build -t devimage .`。

仓库提供了分层构建脚本。它会先构建 `base`，再构建语言层、`full` 和 paseo 变体：

```sh
scripts/build.sh all
scripts/build.sh python
CONTAINER_ENGINE=docker IMAGE_PREFIX=my-devimage scripts/build.sh full
```

可用变体包括 `base`、`python`、`c`、`systems`、`full`、`base-zh`、`paseo-base`、`paseo-base-zh` 和 `paseo-full`。Node.js、npm、pnpm、Yarn 已包含在 `base`，不需要单独的 JS/TS 镜像。

### 变体对照

| 变体 | 继承 | 额外内容 | 适用场景 |
| --- | --- | --- | --- |
| `base` | Arch Linux | Shell、SSH/tmux、Git、chezmoi、Node.js/npm/pnpm/Yarn、Agent 客户端 | 日常脚本、Node/TS Agent 和轻量开发 |
| `base-zh` | `base` | 只替换 Arch、archlinuxcn 和 npm 镜像为中国源 | 中国大陆网络环境；不增加软件包 |
| `python` | `base` | Python、`python-uv` | Python 项目 |
| `c` | `base` | GCC/Clang、调试器、汇编器、构建工具、QEMU | C/C++、汇编、交叉/虚拟机测试 |
| `systems` | `base` | Rust/Cargo、Zig、Go | Rust、Zig、Go 项目 |
| `full` | `base` | 合并 `python`、`c`、`systems` 的工具 | 与现有 `latest` 等价的完整镜像 |
| `paseo-base` | `base` | paseo CLI/server，额外监听 `6767` | Node/Agent + paseo 服务 |
| `paseo-base-zh` | `paseo-base` | 只替换为中国镜像 | 中国大陆的 paseo 基础镜像 |
| `paseo-full` | `full` | paseo CLI/server，额外监听 `6767` | 完整工具链 + paseo 服务 |

所有变体都保留 `user` UID/GID 1000、`/coding`、`/chezmoi` 和 SSH `16022`。只有 paseo 变体会把 `/paseo-entry.sh` 设为入口，并同时启动现有开发入口和 paseo server。

如果宿主代理监听 `127.0.0.1:7890`，不能把该地址原样传入构建容器，因为容器中的 `127.0.0.1` 指向容器自身。Podman 可通过宿主别名访问代理：

```sh
podman build \
  --build-arg http_proxy=http://host.containers.internal:7890 \
  --build-arg https_proxy=http://host.containers.internal:7890 \
  -t devimage .
```

可用构建参数：

- `BASE_IMAGE`：基础镜像；`Containerfile.base` 默认 `archlinux:latest`，其他层默认继承 `devimage:base`
- `GEO_MIRROR`：Arch mirrorlist 国家代码，普通层默认 `US`，`-zh` 层固定为 `CN`
- `ARCHLINUXCN_SERVER`：archlinuxcn 地址；普通层默认官方入口，`-zh` 层默认 USTC
- `NPM_MIRROR`：paseo 安装和 npm 全局配置使用的 registry，普通层默认 npm 官方，`-zh` 层默认 npmmirror
- `PASEO_VERSION`：可选的 paseo npm 包版本；不传时安装最新发布版本

需要临时切换源时，可以直接构建通用镜像配置层：

```sh
podman build -f Containerfile.mirror \
  --build-arg BASE_IMAGE=devimage:base \
  --build-arg GEO_MIRROR=JP \
  --build-arg ARCHLINUXCN_SERVER=https://repo.archlinuxcn.org/\$arch \
  -t devimage-jp .
```

镜像内的配置命令位于 `configs/usr/local/bin/devimage-configure-mirrors`，安装后可在容器内以 root 重复执行；它会原地更新 `/etc/pacman.d/mirrorlist`、`/etc/pacman.conf` 和 `/etc/npmrc`。宿主机不应直接执行这个命令，因为它修改的是容器文件系统；宿主侧请使用 `Containerfile.mirror` 或向 `scripts/build.sh` 传递构建参数。

构建脚本也会透传这些环境变量：

```sh
GEO_MIRROR=JP ARCHLINUXCN_SERVER='https://repo.archlinuxcn.org/$arch' \
  IMAGE_PREFIX=devimage-jp scripts/build.sh base
```

## Paseo 配置

`paseo-base`、`paseo-base-zh` 和 `paseo-full` 会同时启动 paseo server、SSH 和 tmux。server 默认监听 `0.0.0.0:6767`；本机使用时建议改为 `127.0.0.1:6767`，避免服务被局域网或其他容器访问。可直接使用仓库提供的 [paseo-compose.yml](../paseo-compose.yml)：

```sh
mkdir -p src "$HOME/.devimage" "$HOME/.paseo"
podman compose -f paseo-compose.yml up -d
```

该示例使用 host network，SSH 位于 `127.0.0.1:16022`，paseo Web/API 位于 `http://127.0.0.1:6767`，并将 paseo 数据保存到宿主的 `$HOME/.paseo`。`PASEO_HOME` 不只是静态配置目录，还包含 `agents/` 等运行状态，因此不应直接放进 `/chezmoi` source；其中的 `~/.paseo/config.json` 仍可由 chezmoi 管理，并在容器启动时应用到这个持久化目录。进入开发 shell 仍使用：

```sh
ssh -A -p 16022 user@127.0.0.1
```

启动后可检查容器健康状态和 paseo health endpoint：

```sh
podman inspect --format '{{.State.Health.Status}}' paseo
curl http://127.0.0.1:6767/api/health
```

可通过环境变量覆盖镜像内的默认值：

- `PASEO_HOME`：paseo 数据目录，默认 `/home/user/.paseo`
- `PASEO_LISTEN`：监听地址，默认 `0.0.0.0:6767`
- `PASEO_WEB_UI_ENABLED`：是否启用 Web UI，默认 `true`
- `PASEO_LOG_FORMAT`：日志格式，默认 `json`
- `PASEO_LOG_LEVEL`：日志级别，默认 `info`

覆盖 `PASEO_HOME` 时，应同步修改 `paseo-compose.yml` 中对应的容器挂载路径，否则数据不会写入预期的持久化目录。

构建 paseo 镜像时可用 `PASEO_VERSION` 固定 npm 包版本；不设置时安装最新版本：

```sh
PASEO_VERSION='<published-version>' scripts/build.sh paseo-full
```

停止或查看日志：

```sh
podman compose -f paseo-compose.yml stop
podman compose -f paseo-compose.yml logs -f
```

## Chezmoi 配置

容器把 `/chezmoi` 当作标准 chezmoi source。启动时会分别为 root 和 user 执行一次 apply；skills、agents 和其他配置的目标路径均由 chezmoi source 自身决定。

镜像预置的 `/root/.config/chezmoi/chezmoi.toml` 和 `/home/user/.config/chezmoi/chezmoi.toml` 都将 `sourceDir` 固定为 `/chezmoi`，并将 `add.secrets` 设为 `ignore`，因此两个账户直接运行 chezmoi 时使用同一 source 且不会输出扫描警告。

在宿主 home 下维护一份共享 source：

```sh
mkdir -p "$HOME/.devimage"
chezmoi --source "$HOME/.devimage" add "$HOME/.gitconfig"
chezmoi --source "$HOME/.devimage" add "$HOME/.config/devimage/tmux.conf"
```

也可以让 source 跟随某个项目：

```sh
mkdir -p .devimage/chezmoi
chezmoi --source "$PWD/.devimage/chezmoi" add "$HOME/.gitconfig"
```

对应挂载分别为：

```yaml
volumes:
  - ${HOME}/.devimage:/chezmoi
```

挂载默认可写，便于编辑 source 并持久化到宿主。rootless Podman 应按运行文档同时使用 `--userns keep-id:uid=1000,gid=1000` 和 `--user 0:0`（Compose 使用对应的 `userns_mode` 与 `user`），将任意宿主用户映射为镜像内的 `user`，同时让入口以容器 root 启动。无需按宿主 UID/GID 重新构建镜像，也不要递归修改 bind mount 的所有权。

修改后可手动重新应用：

```sh
podman exec dev devimage-chezmoi --all
podman exec --user user dev devimage-chezmoi
```

可用 `DEVIMAGE_CHEZMOI_DIR=/other/source` 覆盖默认 source，`DEVIMAGE_CHEZMOI_CONFIG=/other/chezmoi.toml` 指定额外配置。chezmoi source 可能包含可执行脚本，并会分别以 root 和 user 身份运行，因此只能挂载可信内容。

### devimage-backup

`devimage-backup` 以编号菜单交互式地运行 `chezmoi add`，快速备份常见 Agent 与开发配置：opencode、codex、cc-switch、claude、pi、`~/.agents` 以及 git、fish、tmux、ssh 公钥等。菜单只列出当前家目录中实际存在的条目，含凭证的条目（如 `~/.codex/auth.json`）标注 `[secret]`，需显式选择或以 `s` 一并选中。`.claude`、`.cc-switch` 等目录整体添加后会自动 `chezmoi forget` 掉缓存、日志和会话记录。

```sh
devimage-backup                      # 交互式：空格分隔编号，a = 全部（不含 [secret]），s = 含 [secret]
devimage-backup --all --yes          # 非交互添加全部已存在条目
devimage-backup --all --sensitive    # 同时包含 [secret] 条目
```

脚本始终通过 `chezmoi -S` 显式指定 source（默认 `/chezmoi`，可用 `DEVIMAGE_CHEZMOI_DIR` 覆盖），source 目录不存在时直接退出，不会回退到 chezmoi 默认 source。已备份的文件之后可用 `chezmoi -S /chezmoi re-add` 增量刷新。

[返回主 README](../README.md)
