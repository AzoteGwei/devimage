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

工作流构建 `linux/amd64` 的完整镜像、基础镜像和 paseo 镜像，并为每个公开变体同时推送稳定标签和版本标签：

- `azotegwei/devimage:YYYYMMDDTHHMM`：历史兼容的 full 时间戳标签
- `azotegwei/devimage:<variant>-YYYYMMDDTHHMM`：base、base-zh 和 paseo 变体的版本标签，例如 `base-20260901T1200`、`paseo-full-20260901T1200`
- `azotegwei/devimage:full`：完整开发镜像的稳定标签
- `azotegwei/devimage:latest`：始终指向本次发布的镜像
- `azotegwei/devimage:base`
- `azotegwei/devimage:base-zh`
- `azotegwei/devimage:paseo-base`
- `azotegwei/devimage:paseo-base-zh`
- `azotegwei/devimage:paseo-full`

例如，UTC 时间为 2026 年 7 月 30 日 09:15 时，版本标签为 `azotegwei/devimage:20260730T0915`。同一分钟内重复发布会覆盖同名时间戳标签。

GitHub 发布构建使用美国 Arch Linux mirrorlist；base 使用 `https://repo.archlinuxcn.org/$arch`，full 层沿用发布环境的 `https://mirrors.xtom.us/archlinuxcn/$arch`。这些参数仅覆盖发布工作流的构建过程，不改变本地构建的默认值。

## 清理旧标签

在 Actions 页面选择 `Prune old images`。该工作流按 `base`、`base-zh`、`full`、`paseo-base`、`paseo-base-zh`、`paseo-full` 分组，分别保留每组最新三个时间戳标签；历史的裸 `YYYYMMDDTHHMM` 标签归入 `full`。`base`、`latest`、`paseo-full` 等稳定标签不会被删除。

`confirm` 默认为 `false`，运行后只列出准备删除的标签。检查预演结果无误后，再以 `confirm=true` 运行以执行删除。

该工作流删除的是 Docker Hub 的标签引用，不会删除仍被稳定标签（如 `latest`、`base`、`paseo-full`）引用的当前镜像。旧版本标签删除后，如果对应 manifest 已没有其他标签引用，Docker Hub 的无引用数据回收可能异步完成，因此存储用量不一定立即下降。

[返回主 README](../README.md)
