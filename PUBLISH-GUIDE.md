# notera-sqlcipher 发布指南

## 前置条件

### 1. npm 账号与 Token

- 注册 [npmjs.com](https://www.npmjs.com) 账号
- 生成 Access Token：头像 → Access Tokens → Generate New Token
  - 类型：Classic Token（Automation）或 Granular Access Token（Read and write）
  - 复制 Token（仅显示一次）

### 2. GitHub 仓库配置 Secret

- 仓库 → Settings → Secrets and variables → Actions → New repository secret
- Name：`NPM_TOKEN`
- Value：粘贴 npm Access Token

### 3. 包名

- 当前包名：`notera-sqlcipher`（非 scoped，无需创建 npm 组织）
- 版本号定义在 `config/versions.json` 的 `packageVersion` 字段

---

## 发布流程

### 第 1 步：更新版本号

编辑 `config/versions.json`，修改 `packageVersion`：

```json
{
  "packageName": "notera-sqlcipher",
  "packageVersion": "1.0.0",
  ...
}
```

### 第 2 步：提交改动

```bash
git add -A
git commit -m "release: v1.0.0"
```

### 第 3 步：推送到 master

```bash
git push origin master
```

> 此步骤触发普通编译（不发布），可验证编译流程正常。

### 第 4 步：打 tag 并推送

```bash
git tag v1.0.0
git push origin v1.0.0
```

> tag 必须与 `packageVersion` 一致，格式为 `v` + 版本号。
> workflow 会校验 tag 是否匹配，不匹配则失败。

### 第 5 步：等待 GitHub Actions 完成

在仓库 Actions 页面观察执行流程：

```
Build notera-sqlcipher for Electron
  ├── Build win32-x64        ─┐
  ├── Build darwin-x64        │ 5 个并行编译任务
  ├── Build darwin-arm64      │
  ├── Build linux-x64         │
  ├── Build linux-arm64      ─┘
  └── Assemble five-platform npm package
       ├── Validate release tag      ← 校验 tag 与版本号一致
       ├── Assemble package          ← 收集 .node 文件 + JS 代码
       ├── Configure npm auth        ← 写入 ~/.npmrc
       ├── Publish to npm            ← 发布到 npmjs.com
       ├── Create GitHub Release     ← 创建 Release + 附件
       └── Upload artifacts          ← 上传构建产物
```

### 第 6 步：验证发布成功

```bash
npm view notera-sqlcipher
npm install notera-sqlcipher
```

---

## 后续版本发布

以发布 `1.1.0` 为例：

```bash
# 1. 修改 config/versions.json 中 packageVersion 为 "1.1.0"
# 2. 提交并推送
git add config/versions.json
git commit -m "release: v1.1.0"
git push origin master
# 3. 打 tag 并推送
git tag v1.1.0
git push origin v1.1.0
```

---

## 流程图

```
git push origin v1.0.0
        │
        ▼
GitHub Actions 触发（tag 匹配 v*）
        │
        ▼
5 平台并行编译（win32-x64, darwin-x64, darwin-arm64, linux-x64, linux-arm64）
        │  ≈30-60 min
        ▼
Assemble：收集所有 .node 文件 → 打包为 .tgz
        │
        ▼
┌──────────────────────────────┐
│ npm publish → npmjs.com      │  notera-sqlcipher@1.0.0
└──────────────────────────────┘
        │
        ▼
创建 GitHub Release（附带 .tgz + SHA256SUMS）
```

---

## 注意事项

| 事项 | 说明 |
|------|------|
| tag 校验 | workflow 会验证推送的 tag 与 `packageVersion` 一致，不一致则失败 |
| 首次发布 | 确保包名 `notera-sqlcipher` 在 npm 上未被占用 |
| 安装方式 | `npm install notera-sqlcipher` |
| Electron 兼容 | 当前编译目标为 Electron 42.9.3，不兼容其他版本 |
| LFS 依赖 | CI 自动拉取所需 LFS 文件，无需手动操作 |
| 回滚 | 若发布出错，可 `npm unpublish notera-sqlcipher@1.0.0`（24 小时内） |

---

## 相关文件

| 文件 | 作用 |
|------|------|
| `config/versions.json` | 版本号、依赖版本、编译目标配置 |
| `.github/workflows/build-multiplatform.yml` | CI 编译与发布 workflow |
| `scripts/Assemble-Package.ps1` | 组装 npm 包脚本 |
| `overlays/better-sqlite3/lib/binding.js` | native binding 加载逻辑 |