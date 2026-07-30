# Dev Image

基于 Arch Linux 的本机开发容器，包含 C/C++、Zig、Python、QEMU、调试工具、OpenCode 和 Crush。镜像不依赖 systemd，容器入口会启动 sshd，并在 `/coding` 中提供可持续运行的 `user` tmux 会话。

> [!WARNING]
> 本项目仅面向受控的本机开发环境。镜像使用空密码、固定 SSH host 私钥和免密码 sudo，切勿将其 SSH 服务暴露到不可信网络。

## 快速开始

需要预先安装 Podman；如需使用示例编排文件，还需安装 Podman Compose。

```sh
podman build -t devimage .

podman run --name dev -it \
  --network host \
  -v "$PWD:/coding" \
  devimage
```

容器启动后会自动连接共享 tmux 会话。使用 `Ctrl-b d` 可断开当前客户端，同时保留容器及其中的进程。

另开终端后，可以通过 SSH 或 Podman 重新进入：

```sh
ssh -p 16022 user@127.0.0.1
podman exec -it dev fish
```

如需加载 OpenCode、Crush、API key、skills、agents 等个人配置，可将 chezmoi source 挂载到 `/chezmoi`。完整配置方法见下方文档。

## 推荐安装开发 Skill

容器内建议安装仓库提供的 `devimage-environment` skill，让 Agent 了解镜像已有工具、依赖安装方式、chezmoi 持久化规则，以及 Git 和 SSH Agent 的配置要求：

```text
请在容器内将 https://github.com/azotegwei/devimage clone 到 /tmp 下的临时目录，
然后按照当前 Agent 平台支持的方式安装仓库根目录中的 devimage-environment skill。
安装完成后可删除临时 clone；如需跨容器持久化，请将安装结果纳入 /chezmoi。
```

## 文档

- [构建与 chezmoi 配置](docs/build-and-config.md)：代理、构建参数、共享配置及手动应用方式
- [定制单层镜像](docs/customize-image.md)：覆盖 rootfs、迁移 SSH host keys 和验证 layer
- [运行、SSH 与安全](docs/runtime-and-security.md)：前后台运行、Compose、tmux、SSH 登录和安全边界
- [GitHub 自动化](docs/github-automation.md)：发布 Docker Hub 镜像、配置 PAT 和清理旧标签

示例编排配置见 [compose.yml](compose.yml)。

## 免责声明

本开发容器按“原样”提供，仅用于内部测试、评估和开发目的。它并非为生产环境设计，不以生产环境为预期用途，也不保证适用于生产环境。任何在生产、商业或面向客户的场景中使用本容器所产生的风险，均由使用者自行承担。提供者不对本容器的性能、安全性或特定用途适用性作出任何明示或默示的保证。

## 许可

除第三方内容及另有说明的内容外，本项目仓库中由项目维护者提供的静态内容采用 [CC0 1.0 通用协议](LICENSE)授权。

**该授权声明仅适用于仓库中的原创静态内容，不适用于使用这些内容构建出的成品容器镜像；本项目不对成品镜像整体作任何许可授权声明。成品镜像中包含的软件、依赖、数据及其他第三方内容仍分别受其各自许可证和使用条款约束。**
