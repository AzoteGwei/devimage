# 定制单层镜像

`Containerfile.customize` 用于在已经包含完整开发环境的镜像上覆盖少量配置。整个定制过程只产生一个新 layer，适合迁移内网 sshd 配置和 SSH host keys，无需重新构建基础工具链。

## 准备定制目录

`customize/` 直接对应容器根目录，与基础镜像使用的 `configs/` 平级。例如：

```text
customize/
└── etc/
    └── ssh/
        ├── sshd_config
        ├── ssh_host_ed25519_key
        └── ssh_host_rsa_key
```

仓库预置了当前的 `sshd_config` 模板，但不在定制目录中提供私钥。若要保留原开发环境的 SSH 主机身份，可把原环境中的 host keys 复制到上述位置。标准 host 私钥会被 Git 忽略，但仍会进入本地构建上下文。

也可以按相同规则加入其他文件。例如，`customize/etc/example.conf` 会覆盖镜像中的 `/etc/example.conf`。基础镜像的 `Containerfile` 只复制 `configs/`，不会把 `customize/` 中的内容打包进去。

### 自动设置权限

需要在定制目录中指定目标文件权限时，在真实文件名前加上 `__P<owner><mode>`：

```text
customize/etc/__Pr0644motd
customize/usr/local/bin/__Pu0755tool
```

构建时它们分别变为 `/etc/motd`（`root:root`、`0644`）和 `/usr/local/bin/tool`（`user:user`、`0755`）。`r` 表示 root，`u` 表示 user；mode 必须是四位八进制权限。该标记只支持普通文件，标记格式错误会使构建失败。

默认前缀 `__P` 可在 `customize.sh` 的 `BEGIN CUSTOMIZE SETTINGS` 区域修改，例如 `readonly permission_prefix=__Mode`。前缀只能包含字母、数字、点、下划线和连字符；修改后目录中的标记文件也应使用新前缀。

### 删除文件和运行命令

需要删除基础镜像内容时，编辑 `customize.sh` 中 `BEGIN CUSTOMIZE SETTINGS` 区域的 `delete_paths` 常量，路径必须是绝对路径，例如：

```bash
readonly delete_paths=(/etc/example.conf /usr/local/bin/old-tool)
```

需要执行额外的构建期操作时，在 `BEGIN CUSTOMIZE COMMANDS` 区域的 `run_custom_commands` 函数中加入命令。该函数在覆盖文件、应用 `__P` 权限标记和删除路径之后运行；所有操作都发生在最终镜像层中。不要在这里依赖构建上下文路径或运行时挂载目录。

`customize.sh` 只允许在 Podman（存在 `/run/.containerenv`）或 Docker（存在 `/.dockerenv`）容器内运行，避免以 root 在宿主误执行时覆盖宿主文件。该检测用于防误操作，不是安全边界；人为创建检测文件仍可绕过。

## 构建

使用默认基础镜像 `azotegwei/devimage:latest`：

```sh
podman build -t mydev -f Containerfile.customize .
```

Docker 命令等价：

```sh
docker build -t mydev -f Containerfile.customize .
```

需要固定其他基础版本时：

```sh
podman build \
  --build-arg BASE_IMAGE=azotegwei/devimage:20260730T0915 \
  -t mydev \
  -f Containerfile.customize .
```

构建期脚本会把 `customize/` 的内容覆盖到容器根目录、应用权限标记、执行删除列表和自定义命令，再把标准 SSH host 私钥修正为 root 所有和 `0600`、验证每把私钥，并执行 `sshd -t`。构建日志会逐项列出新增或覆盖的目标文件、权限和所有者修改、删除结果；无效配置、错误标记或损坏的私钥会直接导致构建失败。

## 检查 layer

```sh
podman history mydev
docker history mydev
```

基础镜像记录之上应只有 `customize.sh` 对应的一个新文件系统 layer。`Containerfile.customize` 使用只读 bind mount 访问构建上下文，不会把脚本或整个定制目录复制进最终镜像。

## 安全提示

私钥即使被 Git 忽略，仍然会写入最终镜像 layer。任何能拉取、导出或检查该镜像的人都可以取得私钥。只在可信主机保存定制镜像；如需推送，只能使用访问受控的私有 registry。

定制前确认 sshd 的认证策略和监听地址符合目标网络。沿用本项目的空密码配置时，不要将 SSH 服务暴露到不可信网络。

[返回主 README](../README.md)
