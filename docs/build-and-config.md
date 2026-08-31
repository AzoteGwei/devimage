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

所有变体都保留 `user` UID/GID 1000、`/coding`、`/chezmoi` 和 SSH `16022`。只有 paseo 变体会把 `/usr/local/bin/paseo-entry` 设为入口，并同时启动现有开发入口和 paseo server。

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

## Chezmoi 配置

容器把 `/chezmoi` 当作标准 chezmoi source。启动时会分别为 root 和 user 执行一次 apply；API key、skills、agents 和其他配置的目标路径均由 chezmoi source 自身决定。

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

## 加密 API Key 等 Secret

不要使用 `--secrets ignore`、`--force` 或关闭扫描来把明文 API Key 加入 source。chezmoi 的 secret scanner 拒绝或警告，说明目标文件应加密或改为从密码管理器模板读取。最直接的本地方案是使用内置 age 加密。

先在宿主生成 age identity。该文件就是解密私钥，只保存在宿主，不能放进 `/chezmoi`、Git 仓库或容器镜像：

```sh
mkdir -p "$HOME/.config/chezmoi"
chezmoi age-keygen -o "$HOME/.config/chezmoi/devimage-age.txt"
chmod 600 "$HOME/.config/chezmoi/devimage-age.txt"
AGE_RECIPIENT=$(chezmoi age-keygen -y "$HOME/.config/chezmoi/devimage-age.txt")
```

创建两个不含私钥内容的 chezmoi 配置。宿主配置用于添加和编辑加密文件，容器配置用于启动时解密；它们只记录 identity 路径和公开的 recipient：

```sh
printf 'encryption = "age"\n[age]\n    identity = "%s"\n    recipient = "%s"\n' \
  "$HOME/.config/chezmoi/devimage-age.txt" \
  "$AGE_RECIPIENT" > "$HOME/.config/chezmoi/devimage-host.toml"
printf 'encryption = "age"\n[age]\n    identity = "/run/secrets/devimage-age.txt"\n    recipient = "%s"\n' \
  "$AGE_RECIPIENT" > "$HOME/.config/chezmoi/devimage.toml"
```

添加包含 API Key 的完整配置文件时显式使用 `--encrypt`。source 中生成的是 `encrypted_*.age`，不是明文：

```sh
chezmoi --source "$HOME/.devimage" \
  --config "$HOME/.config/chezmoi/devimage-host.toml" \
  add --encrypt "$HOME/.config/opencode/opencode.json"
```

后续查看或编辑加密文件也使用宿主配置，例如：

```sh
chezmoi --source "$HOME/.devimage" \
  --config "$HOME/.config/chezmoi/devimage-host.toml" \
  edit --apply "$HOME/.config/opencode/opencode.json"
```

检查 source 后再提交或同步：

```sh
chezmoi --source "$HOME/.devimage" managed
rg 'sk-|api[_-]?key|token' "$HOME/.devimage"
```

扫描命令只能作为额外检查，不能证明 source 中完全没有 secret。`devimage-host.toml` 和 `devimage.toml` 不包含 secret，但通常也无需提交。绝对不要提交 `devimage-age.txt`；丢失它也意味着无法恢复已加密配置，应在安全位置备份。

启动容器时额外挂载 identity 和配置，并告诉入口使用它：

```sh
-v "$HOME/.config/chezmoi/devimage-age.txt:/run/secrets/devimage-age.txt:ro" \
-v "$HOME/.config/chezmoi/devimage.toml:/run/secrets/devimage-chezmoi.toml:ro" \
-e DEVIMAGE_CHEZMOI_CONFIG=/run/secrets/devimage-chezmoi.toml
```

`devimage-chezmoi` 会把这个配置传给 root 和 user 两次 apply。也可使用 1Password、Bitwarden 等 chezmoi secret manager 模板，但相应 CLI 和登录会话必须在容器启动 apply 前可用；无人值守启动时，age 文件通常更直接。

可用 `DEVIMAGE_CHEZMOI_DIR=/other/source` 覆盖默认 source，`DEVIMAGE_CHEZMOI_CONFIG=/other/chezmoi.toml` 指定额外配置。chezmoi source 可能包含可执行脚本，并会分别以 root 和 user 身份运行，因此只能挂载可信内容。

[返回主 README](../README.md)
