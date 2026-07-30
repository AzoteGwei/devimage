# 运行、SSH 与安全

## 运行容器

sshd 只监听 `127.0.0.1:16022`。应使用 host 网络，使该地址对应宿主回环接口：

```sh
podman run --name dev -it \
  --network host \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage_chezmoi:/chezmoi" \
  devimage
```

入口会先创建 detached tmux session。有 TTY 时会自动连接该 session；TTY 或 SSH 断开后，入口继续等待 tmux server，容器、sshd、pane 和其中的进程都会留在后台。使用 `Ctrl-b d` 可主动 detach。

不需要初始终端时可以直接后台启动：

```sh
podman run --name dev --network host \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage_chezmoi:/chezmoi" \
  -d devimage
```

仓库还提供了示例 [compose.yml](../compose.yml)，默认使用 `./src` 和 `${HOME}/.devimage_chezmoi`：

```sh
podman compose up -d
```

之后可以通过 SSH 重连，也可以从本机重新进入共享 session：

```sh
podman exec -it dev fish
```

如果初次使用 `-it` 启动，可以使用 Podman 默认的 `Ctrl-p Ctrl-q` 从容器终端 detach；之后执行 `podman attach dev` 可连接原 tty0。不要使用 `--rm`，即可在客户端断开后保留该容器，直至显式停止或删除。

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

tmux 使用默认前缀 `Ctrl-b`。常用操作：

- `Ctrl-b %`：左右拆分 pane
- `Ctrl-b "`：上下拆分 pane
- `Ctrl-b c`：创建 window
- `Ctrl-b d`：detach，保留 session 在后台
- `logout`：从当前 SSH/tmux client detach 并结束该次登录，不终止 pane

在 tmux 内，推荐使用 `logout` 结束 SSH 登录。`exit` 保留 fish 原始语义，会结束当前 pane；最后一个 pane 退出时，整个 tmux session 也会结束。

需要转发本机 SSH agent 时：

```sh
ssh -A -p 16022 user@127.0.0.1
```

## 安全边界

该镜像仅用于受控的开发环境。它有意采用以下配置：

- 仓库内包含固定的 SSH host 私钥
- PAM 使用 `pam_permit`
- root 和 user 均为空密码、允许 SSH 登录
- user 拥有 `NOPASSWD` sudo 权限
- 禁用了 sshd 的 `StrictModes`

本镜像有意构造了指纹为`//0x`起始的 SSH host 密钥对。

除非明确需要 bridge 访问，否则保持 sshd 只监听回环地址。不要在不可信网络中以 bridge 地址、host 公网地址或其他方式暴露端口。若需要远程或多人使用，应更换 host keys，并恢复正常的 PAM、认证和账户权限策略。参见[定制单层镜像](customize-image.md)。

[返回主 README](../README.md)
