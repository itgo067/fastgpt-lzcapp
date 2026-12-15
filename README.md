# fastgpt-lzcapp

FastGPT 的**懒猫微服打包仓**。这里只放打包相关文件，源码与移植补丁在 fork 里：

- 源码 fork（含移植补丁）：https://github.com/itgo067/FastGPT （分支 `lazycat`）
- 镜像来源：`ghcr.io/itgo067/fastgpt`，由 fork 的 CI 在推 `v*` tag 时构建
- 主应用镜像包含懒猫 OIDC 登录补丁；其余 7 个依赖镜像（pgvector/mongo/redis/minio/code-sandbox/plugin/aiproxy）固定在 `lzc-manifest.yml` 的懒猫仓摘要地址中

## 这个仓里有什么

| 文件 | 作用 |
|---|---|
| `package.yml` | 包名、版本、多语言、权限、平台支持 |
| `lzc-manifest.yml` | 8 个服务、路由、OIDC 回调、环境变量、数据卷 |
| `lzc-build.yml` | 打包配置（manifest、content、icon、输出目录） |
| `lzc-deploy-params.yml` | 部署参数（FastGPT 已无首启密码参数，留空） |
| `content/mongo-replica-entrypoint.sh` | Mongo 单节点副本集启动脚本 |
| `scripts/sync-official-images.sh` | 上游依赖镜像 tag 变化时，本地同步到懒猫仓并更新 manifest |
| `.github/lazycat-action.yml` | 版本源、镜像来源、商店提交元数据 |
| `.github/workflows/lazycat.yml` | 调用 `ca-x/lazycat-github-action@v1` |

## 工作流

```
上游 labring/FastGPT 发新版 v4.17.7
        ↓  fork 的 Auto update from upstream 自动 merge（冲突则开 issue）
itgo067/FastGPT 分支 lazycat
        ↓  打 tag v4.17.7 并 push
fork CI 构建镜像 → ghcr.io/itgo067/fastgpt:4.17.7
        ↓  本仓 Action 按 image 版本源发现新 tag
自动 bump package.yml.version → 打包 → 复制镜像到懒猫仓 → 提交审核
```

触发方式：

- **手动**：`gh workflow run lazycat.yml -R itgo067/fastgpt-lzcapp -f operation=publish-official`
- **手动检查/构建**：`gh workflow run lazycat.yml -R itgo067/fastgpt-lzcapp -f operation=check`（镜像版本源流水线，会复制镜像、更新 manifest、提交并发布）
- **tag**：在本仓推 `v*` tag 也会触发
- **定时**：当前已注释；手动 `publish-official` 跑通后，取消注释 `schedule` 并把默认 `operation` 改成 `auto`

当前状态（初次迁移）：

- 4.17.6 已完整走通：fork 构建 ghcr 镜像 → Action 复制到懒猫仓并更新 manifest（`# upstream: ghcr.io/itgo067/fastgpt:4.17.6`）→ 构建 LPK + GitHub Release。商店发布因 4.17.6 已在线被 `skip_if_version_exists` 正常跳过
- 上游 `deploy/version/main/args.json` 里的依赖镜像 tag 变化时，fork 的自动跟版会开 issue；需人工本地执行 `scripts/sync-official-images.sh` 并更新 manifest 后重新验证

## 必需 Secret

| Secret | 用途 |
|---|---|
| `LZC_API_TOKEN` | 开发者中心 PAT，用于自动复制镜像、上传 LPK、提交审核 |

## 本地打包（不发布）

```bash
lzc-cli project build      # 产出 dist/fastgpt.lpk（镜像地址需手动同步）
```

> 正式发版不要用本地构建：镜像地址与版本号由 Action 统一处理，避免 manifest 与镜像不一致。

## 踩过的坑（复制模板时注意）

1. **`secrets: inherit` 不会把 Secret 传给跨仓库的 reusable workflow** —— 必须在 `jobs.<id>.secrets` 里显式映射 `LZC_API_TOKEN`，否则 Action 里拿到空值，报 `STORE_AUTH_FAILED ... UNAUTHENTICATED`。
2. **`stores.official.application` 里写 `support_pc: true` 必须同时给至少 2 张截图**，否则配置校验直接失败（`CONFIG_INVALID`）。应用已在商店审核通过时，**整个 `application` 块可以省略**。
3. **`operation: auto` 才会按镜像版本源自动 bump**；`publish-official` 是显式操作，用当前 `package.yml.version` 直接提交，若该版本已存在会被商店拒绝。
4. **主应用镜像必须建在官方源上**：fork 的 `lazycat/Dockerfile.lzc` 已把基础镜像改成可覆盖的 `ARG NODE_IMAGE`，默认 `docker.io`；不要在 Dockerfile 里写死国内镜像源，GitHub runner 会卡死。
5. **fork 上禁用了上游自带的 21 个 workflow**（发版/预览/测试），只保留 `build-image.yml` 和 `auto-update.yml`；上游新增 workflow 时需要再禁用。
6. **ghcr 包需设为公开**：否则懒猫平台无法拉取 `ghcr.io/itgo067/fastgpt`，Action 复制镜像会失败。
