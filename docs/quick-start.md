# 快速上手

本指南面向第一次使用 Dev Image 的用户。完成后，你会得到一个运行在本机的 Arch Linux 开发容器，通过 SSH 进入持久 tmux 工作区，并可直接访问宿主项目和 SSH Agent。

> [!WARNING]
> 镜像使用空密码、固定 SSH host key 和免密码 sudo，仅适合单用户、本机、受控的开发环境。不要把 SSH 端口暴露到局域网或公网。

## 准备

宿主机需要：

- Linux x86-64
- Podman
- OpenSSH 客户端

镜像内的开发账户固定为 `user`（UID/GID `1000:1000`）。启动命令会使用 Podman `keep-id:uid=1000,gid=1000`，把当前宿主用户映射成容器内的 `1000:1000`。宿主用户本身不需要使用这组数字，挂载目录仍会保持宿主上的原始所有权。

## 启动

进入需要开发的宿主项目，然后执行：

```sh
mkdir -p "$HOME/.devimage"
podman pull azotegwei/devimage:latest
podman run --name dev -d \
  --network host \
  --userns keep-id:uid=1000,gid=1000 \
  --user 0:0 \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage:/chezmoi" \
  azotegwei/devimage:latest
```

项目会出现在容器的 `/coding`，配置 source 会出现在 `/chezmoi`。入口在后台启动 sshd 和一个属于 `user` 的 tmux session，不会占用当前终端。

如果已经 clone 本仓库，也可以先创建挂载目录，再使用示例 Compose：

```sh
mkdir -p src "$HOME/.devimage"
podman compose up -d
```

## 登录

普通登录：

```sh
ssh -p 16022 user@127.0.0.1
```

账户密码为空；客户端提示输入密码时直接按 Enter。首次连接还会要求确认仓库内固定 host key 的指纹。

需要在容器中访问 GitHub 等 SSH 远端时，转发宿主 SSH Agent：

```sh
ssh-add -L
ssh -A -p 16022 user@127.0.0.1
```

登录后验证转发：

```sh
ssh-add -L
```

不要把宿主私钥复制进容器。镜像会把每次登录的临时 agent socket 更新到稳定路径，已经运行的 tmux pane 也会使用最近一次 `-A` 连接。

SSH 不可用时，可从宿主直接进入同一 tmux session：

```sh
podman exec -it dev fish
```

## 使用 tmux

登录 `user` 后会自动进入共享 tmux session。SSH 断开不会结束 session，其中的编辑器、Agent 和构建任务会继续运行。

默认前缀是 `Ctrl-b`：

- `Ctrl-b c`：新建 window
- `Ctrl-b %`：左右拆分 pane
- `Ctrl-b "`：上下拆分 pane
- `Ctrl-b d`：断开当前客户端，保留 session
- `logout`：断开 tmux 并结束本次 SSH 登录

如果宿主也运行 tmux，可修改容器内前缀：

```sh
tmux_prefix C-a
```

修改立即生效，并在当前容器内保留。恢复默认值：

```sh
tmux_prefix default
```

需要在重建容器后保留自定义前缀时，将生成的配置加入 `/chezmoi`：

```sh
chezmoi --source /chezmoi add ~/.config/devimage/tmux.conf
```

## 保存个人配置

`/chezmoi` 是宿主上的 chezmoi source，不是容器 home 的直接挂载。启动时，镜像会将其中的配置分别应用给 `root` 和 `user`。

容器内置 `devimage-backup`，以编号菜单交互式地把常见 Agent 与开发配置（opencode、codex、cc-switch、claude、fish、git、ssh 公钥等，只列出实际存在的项）批量加入 `/chezmoi`，并自动剔除 `.claude`、`.cc-switch` 下的缓存与日志目录：

```sh
devimage-backup                # 交互式选择
devimage-backup --all --yes    # 非交互添加全部已存在条目
```

也可以手动逐项加入。例如，在容器内修改 Git 或工具配置后，以 `user` 身份执行：

```sh
chezmoi --source /chezmoi add ~/.gitconfig
chezmoi --source /chezmoi add ~/.config/devimage/tmux.conf
devimage-chezmoi
```

Docker 用户参见[Docker 用户指南](docker.md)。

## 管理容器

需要同时提供 paseo 客户端访问服务时，使用专用的 [paseo-compose.yml](../paseo-compose.yml)；镜像选择、监听地址、数据持久化和环境变量见[构建与 chezmoi 配置中的 Paseo 配置](build-and-config.md#paseo-配置)。该变体仍保留 SSH/tmux 的 `16022` 端口。

```sh
podman stop dev          # 停止
podman start dev         # 重新启动
podman logs dev          # 查看入口和 sshd 日志
```

更新镜像需要重建容器；`/coding` 和 `/chezmoi` 都来自宿主，不会随容器删除：

```sh
podman pull azotegwei/devimage:latest
podman stop dev
podman rm dev
```

然后重新执行“启动”中的 `podman run` 命令。

## 常见问题

### `missing or unsuitable terminal: xterm-kitty`

当前镜像已包含 `kitty-terminfo`。出现该错误通常说明仍在使用旧容器；拉取最新镜像并重建容器。临时绕过可从宿主执行：

```sh
TERM=xterm-256color ssh -A -p 16022 user@127.0.0.1
```

### `/coding` 或 `/chezmoi` 不可写

确认启动命令同时包含 `--userns keep-id:uid=1000,gid=1000` 和 `--user 0:0`，Compose 配置包含对应的 `userns_mode` 与 `user: "0:0"`。这个映射适用于宿主上的任意 UID/GID；`--user 0:0` 让需要启动 sshd 的入口保持容器 root，而登录后的日常开发仍使用 `user`。不要简化成不带参数的 `keep-id`，也不要在容器内递归 `chown` bind mount，否则入口可能无法启动、非 `1000:1000` 的宿主用户仍可能无法写入，或宿主文件所有权会被改变。

如果 Podman 报告不支持带 `uid`、`gid` 参数的 `keep-id`，应升级 Podman。无需为 UID/GID 重新构建镜像；派生 layer 中执行 `usermod` 和递归 `chown` 会复制 home 内容，并可能与镜像内已有 GID 冲突。

### `ssh-add -L` 看不到密钥

先在宿主执行 `ssh-add -L`。宿主可见密钥后，使用带 `-A` 的 SSH 命令重新连接；容器内再次执行 `ssh-add -L`。普通 `podman exec` 不会转发宿主 Agent。

### 无法连接 16022 端口

检查容器和日志：

```sh
podman ps --filter name=dev
podman logs dev
```

默认 sshd 只监听宿主回环地址，并依赖 `--network host`。普通的 `-p 16022:16022` 无法替代该配置。需要 bridge 或远程访问时，先阅读[运行、SSH 与安全](runtime-and-security.md)，并理解空密码带来的风险。

[返回主 README](../README.md)
