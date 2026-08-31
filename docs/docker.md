# Docker 用户指南

本指南适用于 Linux Docker Engine 和 Docker Desktop。镜像入口需要以容器 root 启动，但日常 SSH 工作区使用 UID/GID `1000:1000` 的 `user`。

> [!WARNING]
> 镜像使用空密码、固定 SSH host key 和免密码 sudo。端口只能绑定到本机回环地址，不要暴露到局域网或公网。

## Linux Docker Engine

Linux 上推荐 host network，因为镜像内 sshd 默认只监听 `127.0.0.1:16022`：

```sh
mkdir -p "$HOME/.devimage"
docker pull azotegwei/devimage:latest
docker run --name dev -d \
  --network host \
  --user 0:0 \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage:/chezmoi" \
  azotegwei/devimage:latest
```

登录方式与 Podman 相同：

```sh
ssh -A -p 16022 user@127.0.0.1
```

## Docker Desktop 或 Bridge 网络

Docker Desktop 的 host networking 需要在设置中显式启用，并受版本和平台限制。不能使用 host network 时，先把端口只发布到宿主回环地址：

```sh
docker run --name dev -d \
  --user 0:0 \
  -p 127.0.0.1:16022:16022 \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage:/chezmoi" \
  azotegwei/devimage:latest
docker exec dev ssh_public
```

`ssh_public` 会让 sshd 监听容器所有接口，并只接受预设的本机、Podman 和 Docker 默认 bridge 网段。若 Docker Desktop 使用其他内部网段，先查询 bridge subnet，再把它作为额外可信 CIDR 传入：

```sh
docker network inspect bridge
docker exec dev ssh_public 192.168.65.0/24
```

以实际 inspection 结果替换示例 CIDR。即使宿主端口只绑定 `127.0.0.1`，同一 bridge 中的其他容器仍可能直接访问容器地址，因此不要在不可信容器共享的网络中使用空密码 SSH。

## Bind Mount 权限

rootful Docker 不会像 rootless Podman 的 `keep-id` 那样自动转换数字 UID/GID。宿主用户为常见的 `1000:1000` 时，容器内 `user` 通常可直接写入挂载目录：

```sh
id -u
id -g
docker exec dev id user
```

宿主 UID/GID 不匹配时，优先为容器 UID 1000 增加 ACL，而不是改变宿主所有权：

```sh
setfacl -Rm u:1000:rwX "$PWD" "$HOME/.devimage"
find "$PWD" "$HOME/.devimage" -type d \
  -exec setfacl -m d:u:1000:rwX {} +
```

这要求宿主文件系统支持 POSIX ACL。先在测试目录验证团队权限策略；UID 1000 可能对应宿主上的另一个账户时，不应使用该方案。

必须让镜像用户采用宿主 UID/GID 时，可以叠加一个派生 layer：

```Dockerfile
FROM azotegwei/devimage:latest
ARG DEV_UID=1000
ARG DEV_GID=1000
RUN groupmod --non-unique --gid "$DEV_GID" user \
 && usermod --non-unique --uid "$DEV_UID" --gid "$DEV_GID" user \
 && chown -R user:user /home/user /coding
```

```sh
docker build \
  --build-arg DEV_UID="$(id -u)" \
  --build-arg DEV_GID="$(id -g)" \
  -t devimage-local -f Containerfile.uid .
```

这个 layer 会因 home 内文件的所有权变化产生 copy-up，也可能让同 GID 的组变成非唯一组，所以只作为 ACL 不适用时的 fallback。运行时仍保留 `--user 0:0`，入口会自行以名称切换到修改后的 `user`。

## 加密配置和 Secret

Docker 使用与[构建与 chezmoi 配置](build-and-config.md)相同的 age 方案。在 `docker run` 中追加：

```sh
-v "$HOME/.config/chezmoi/devimage-age.txt:/run/secrets/devimage-age.txt:ro" \
-v "$HOME/.config/chezmoi/devimage.toml:/run/secrets/devimage-chezmoi.toml:ro" \
-e DEVIMAGE_CHEZMOI_CONFIG=/run/secrets/devimage-chezmoi.toml
```

不要用 Dockerfile `COPY`、`ARG` 或 `ENV` 写入 API Key；这些值可能进入镜像层、构建记录或容器 metadata。适合运行时环境变量而非配置文件的 secret，也可使用 Docker Compose secrets，但应用本身必须支持从挂载文件读取。

## 管理容器

需要 paseo 服务时，将镜像替换为 `azotegwei/devimage:paseo-full`（或较轻的 `paseo-base`）。除现有 SSH/tmux 端口 `16022` 外，paseo Web/API 监听 `6767`：

```sh
docker run --name dev -d \
  --user 0:0 \
  -p 127.0.0.1:16022:16022 \
  -p 127.0.0.1:6767:6767 \
  -v "$PWD:/coding" \
  -v "$HOME/.devimage:/chezmoi" \
  azotegwei/devimage:paseo-full
```

```sh
docker logs dev
docker stop dev
docker start dev
docker exec -it dev fish
```

更多 SSH、tmux 和安全说明见[运行、SSH 与安全](runtime-and-security.md)。

[返回主 README](../README.md)
