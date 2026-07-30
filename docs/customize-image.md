# 定制单层镜像

`Containerfile.customize` 用于在已经包含完整开发环境的镜像上覆盖少量配置。整个定制过程只产生一个新 layer，适合迁移内网 sshd 配置和 SSH host keys，无需重新构建基础工具链。

## 准备 rootfs

`customize/rootfs/` 直接对应容器根目录。例如：

```text
customize/rootfs/
└── etc/
    └── ssh/
        ├── sshd_config
        ├── ssh_host_ed25519_key
        └── ssh_host_rsa_key
```

仓库预置了当前的 `sshd_config` 模板，但不在定制目录中提供私钥。若要保留原开发环境的 SSH 主机身份，可把原环境中的 host keys 复制到上述位置。标准 host 私钥会被 Git 忽略，但仍会进入本地构建上下文。

也可以按相同规则加入其他文件。例如，`customize/rootfs/etc/example.conf` 会覆盖镜像中的 `/etc/example.conf`。该机制只能新增或覆盖文件，不能删除基础镜像中的文件。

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

构建期脚本会覆盖 rootfs、把标准 SSH host 私钥修正为 root 所有和 `0600`、验证每把私钥，并执行 `sshd -t`。无效配置或损坏的私钥会直接导致构建失败。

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
