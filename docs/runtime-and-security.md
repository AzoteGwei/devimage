# 运行、SSH 与安全

## 运行容器

sshd 只监听 `127.0.0.1:16022`。应使用 host 网络，使该地址对应宿主回环接口：

```sh
podman run --name dev -d \
  --network host \
  --userns keep-id:uid=1000,gid=1000 \
  --user 0:0 \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage:/chezmoi" \
  devimage
```

入口会创建 detached tmux session，但不会把容器控制台直接 attach 到 session。SSH 或 `podman exec` 启动 `user` 的交互式 fish 后才会自动连接；客户端断开后，入口继续等待 tmux server，容器、sshd、pane 和其中的进程都会留在后台。使用 `Ctrl-b d` 可主动 detach。

仓库还提供了示例 [compose.yml](../compose.yml)，默认使用 `./src` 和 `${HOME}/.devimage`，通过 `userns_mode: "keep-id:uid=1000,gid=1000"` 把当前宿主用户映射为容器内的 `user`，并用 `user: "0:0"` 保持入口所需的容器 root 身份：

```sh
podman compose up -d
```

之后可以通过 SSH 重连，也可以从本机重新进入共享 session：

```sh
podman exec -it dev fish
```

入口不提供交互式控制台，因此通常应后台启动容器，再通过 SSH 或 `podman exec -it dev fish` 进入。不要使用 `--rm`，即可在客户端断开后保留该容器，直至显式停止或删除。

普通的 `-p 16022:16022` 不适用于当前配置：sshd 在容器网络命名空间中只绑定回环地址，端口转发流量无法到达该监听地址。

## 允许 Bridge 网络访问

需要通过 Podman 或 Docker bridge 网络访问 SSH 时，在容器内执行：

```sh
ssh_public
```

该命令会把 sshd 的 `ListenAddress` 改为 `0.0.0.0`，默认只允许以下来源，然后重新加载 sshd：

- `127.0.0.1`：host 网络下的宿主回环地址
- `10.88.0.0/16`：Podman 默认 bridge 网络
- `172.17.0.0/16`：Docker 默认 bridge 网络

可以追加一个或多个可信 IPv4 CIDR：

```sh
ssh_public 192.168.50.0/24 100.64.0.0/10
```

脚本可重复执行；每次运行都会恢复上述三个默认来源，并使用本次参数重建附加来源列表。它实际生成 `Match Address *,!<允许来源>...` 和 `DenyUsers *`。OpenSSH 的 Address pattern-list 需要先用 `*` 产生正匹配，只有否定模式时不会匹配任何连接。

执行前确认这些网段内只有可信主机。该镜像允许空密码登录，bridge 网络中的其他容器也可能访问开放的 SSH 端口。不要加入公网、办公网或其他不受控网段。

## SSH 与 tmux

可以选择 `root` 或 `user` 登录：

```sh
ssh -p 16022 root@127.0.0.1
ssh -p 16022 user@127.0.0.1
```

两个账户均使用 fish，交互登录后默认位于 `/coding`。`user` 会自动连接入口创建的 `user` tmux session，因此容器终端和多个 SSH 登录可以共享同一工作区；root 保持独立的普通 fish。`user` 可无密码执行 sudo：

```sh
sudo command
```

容器内 tmux 默认使用标准的 `Ctrl-b` 前缀。与宿主 tmux 冲突时，可一条命令修改当前 server 并保存到 `~/.config/devimage/tmux.conf`：

```sh
tmux_prefix C-a
tmux_prefix default  # 恢复 Ctrl-b
```

不默认使用 `Ctrl-Space`，因为它经常被输入法或桌面环境截获；`Ctrl-j` 在终端中通常等同换行，也不适合作为通用默认值。常用操作：

- `Ctrl-b %`：左右拆分 pane
- `Ctrl-b "`：上下拆分 pane
- `Ctrl-b c`：创建 window
- `Ctrl-b d`：detach，保留 session 在后台
- `Ctrl-b Ctrl-b`：向嵌套的内层 tmux 发送前缀
- `logout`：从当前 SSH/tmux client detach 并结束该次登录，不终止 pane

在 tmux 内，推荐使用 `logout` 结束 SSH 登录。`exit` 保留 fish 原始语义，会结束当前 pane；最后一个 pane 退出时，整个 tmux session 也会结束。

需要转发本机 SSH agent 时：

```sh
ssh -A -p 16022 user@127.0.0.1
```

镜像会把每次 SSH 登录的临时 agent socket 更新到固定路径，因此已经运行的 tmux pane 也能使用最近一次 `-A` 连接。可用 `ssh-add -L` 验证。Kitty 使用的 `xterm-kitty` terminfo 已预装；其他较少见的终端若报告 `missing or unsuitable terminal`，需在镜像中安装对应 terminfo，或临时使用服务端已有的 `TERM`。

`/coding` 和 `/chezmoi` 是宿主 bind mount 时，其权限来自宿主而非镜像层。`keep-id:uid=1000,gid=1000` 会把当前宿主用户映射成镜像内的 `user`，因此宿主 UID/GID 不必恰好是 `1000:1000`，两个目录仍可由 `user` 直接修改。Podman 的 `keep-id` 默认还会改变 init 用户，因此必须保留 `--user 0:0`，让入口能启动 sshd；这只是 user namespace 内的 root，不是宿主 root。不要省略这些参数，也不要通过递归 `chown` 修复 bind mount，以免改变宿主项目的所有权。

## 安全边界

`paseo-base` 和 `paseo-full` 会额外启动 paseo server，并监听 `6767`。如需 bridge 网络访问，应像 SSH 一样只绑定到受控回环地址或可信网络，不要直接暴露到公网。镜像参数、回环监听和数据持久化见[Paseo 配置](build-and-config.md#paseo-配置)。

该镜像仅用于受控的开发环境。它有意采用以下配置：

- 仓库内包含固定的 SSH host 私钥
- PAM 使用 `pam_permit`
- root 和 user 均为空密码、允许 SSH 登录
- user 拥有 `NOPASSWD` sudo 权限
- 禁用了 sshd 的 `StrictModes`

本镜像有意构造了指纹为`//0x`起始的 SSH host 密钥对。

除非明确需要 bridge 访问，否则保持 sshd 只监听回环地址。不要在不可信网络中以 bridge 地址、host 公网地址或其他方式暴露端口。若需要远程或多人使用，应更换 host keys，并恢复正常的 PAM、认证和账户权限策略。参见[定制单层镜像](customize-image.md)。

[返回主 README](../README.md)
