# 构建与 chezmoi 配置

## 构建镜像

直接构建：

```sh
podman build -t devimage .
```

如果宿主代理监听 `127.0.0.1:7890`，不能把该地址原样传入构建容器，因为容器中的 `127.0.0.1` 指向容器自身。Podman 可通过宿主别名访问代理：

```sh
podman build \
  --build-arg http_proxy=http://host.containers.internal:7890 \
  --build-arg https_proxy=http://host.containers.internal:7890 \
  -t devimage .
```

可用构建参数：

- `BASE_IMAGE`：基础镜像，默认 `archlinux:latest`
- `GEO_MIRROR`：Arch mirrorlist 国家代码，默认 `CN`
- `ARCHLINUXCN_SERVER`：archlinuxcn 地址，默认使用 USTC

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
