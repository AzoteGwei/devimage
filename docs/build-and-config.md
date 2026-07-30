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
chezmoi --source "$HOME/.devimage" add "$HOME/.config/opencode/opencode.json"
chezmoi --source "$HOME/.devimage" add "$HOME/.config/crush/crush.json"
```

也可以让 source 跟随某个项目：

```sh
mkdir -p .devimage/chezmoi
chezmoi --source "$PWD/.devimage/chezmoi" add "$HOME/.config/opencode/opencode.json"
```

对应挂载分别为：

```yaml
volumes:
  - ${HOME}/.devimage:/chezmoi
```

挂载默认可写，便于编辑 source 并持久化到宿主。rootless Podman 下 bind mount 可能显示为容器 root 所有；此时应直接在宿主编辑，或在容器内使用 `sudoedit /chezmoi/...`。

修改后可手动重新应用：

```sh
podman exec dev devimage-chezmoi --all
podman exec --user user dev devimage-chezmoi
```

可用 `DEVIMAGE_CHEZMOI_DIR=/other/source` 覆盖默认 source。chezmoi source 可能包含可执行脚本，并会分别以 root 和 user 身份运行，因此只能挂载可信内容。

[返回主 README](../README.md)
