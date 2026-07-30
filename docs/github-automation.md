# GitHub 自动化

仓库提供两个只能手动触发的 GitHub Actions 工作流：发布 Docker Hub 镜像，以及清理旧的时间戳标签。

## 配置 Docker Hub PAT

1. 登录 Docker Hub，在账户设置的 Personal access tokens 页面创建 PAT。
2. 为 PAT 授予 Read、Write、Delete 权限。发布需要读写权限，清理旧标签需要删除权限。
3. 打开 GitHub 仓库的 `Settings > Secrets and variables > Actions`。
4. 新建 Repository secret，名称填写 `DOCKERHUB_TOKEN`，值填写刚创建的 PAT。

工作流固定使用 Docker Hub 用户名 `azotegwei`，不要把 PAT 写入仓库文件或工作流输入。

## 发布镜像

在 GitHub 仓库的 Actions 页面选择 `Publish image`，点击 `Run workflow`。

工作流使用根目录的 `Containerfile` 构建 `linux/amd64` 镜像，并同时推送以下两个标签：

- `azotegwei/devimage:YYYYMMDDTHHMM`：工作流开始构建时生成的 UTC 时间
- `azotegwei/devimage:latest`：始终指向本次发布的镜像

例如，UTC 时间为 2026 年 7 月 30 日 09:15 时，版本标签为 `azotegwei/devimage:20260730T0915`。同一分钟内重复发布会覆盖同名时间戳标签。

GitHub 发布构建使用美国 Arch Linux mirrorlist，并将 archlinuxcn 指向官方入口 `https://repo.archlinuxcn.org/$arch`。这些参数仅覆盖发布工作流的构建过程，不改变本地构建的默认值。

## 清理旧标签

在 Actions 页面选择 `Prune old images`。该工作流仅管理名称严格匹配 `YYYYMMDDTHHMM` 的标签，保留最新三个时间戳标签；`latest` 和其他命名方式的标签不会被删除。

`confirm` 默认为 `false`，运行后只列出准备删除的标签。检查预演结果无误后，再以 `confirm=true` 运行以执行删除。

删除标签只会移除对应的镜像引用。多个标签可能共享镜像层，Docker Hub 对无引用数据的实际空间回收也可能异步完成，因此存储用量不一定立即下降。

[返回主 README](../README.md)
