---
name: release
description: Use when the user asks to publish a new Veri Fin version (patch, minor, or major) — opens and merges a PR with a real merge commit, deletes merged branches, prepares CHANGELOG and the release-notes file, runs scripts/publish.dart, watches the tag build to green, fixes trivial failures without asking, and reports the pre-release with its assets.
---

# 发版

把「开 PR → 合并 → 清理 → 发版 → 发版构建 → 验收 → 汇报」固化成一条可复现的路径。
这是**用户可见的对外动作**：没有明确授权时，只做到"准备完毕"就停。

## 前提

- 用户明确说了要发版，并给了 `patch` / `minor` / `major`。
- 工作区干净，`main` 与 `origin/main` 同步。
- 提交前已在本地跑过 `dart format .`、`flutter analyze`、`flutter test`：仓库不在 PR / push 上跑 CI，质量门禁不能指望远端。

## 1. 合并到 main（非快进）

功能分支必须经 PR 以合并提交落进 `main`，保证历史里有一个可回退的合并点。
本仓库 PR 仅限协作者创建，外部贡献走 Issue。

```bash
git push -u origin <branch>
gh pr create --fill --base main
gh pr merge --merge --delete-branch        # 不要 squash、不要 rebase
git checkout main && git pull --ff-only
```

## 2. 清理已合并的分支

```bash
git branch --merged main | grep -v '^\*' | xargs -r git branch -d
git fetch --prune
```

只删**已合并**的分支；`main` 与正在评审的分支不动。

## 3. 写两份材料

`scripts/publish.dart` 会先检查发布说明，缺文件时在改版本号之前退出；
发版构建还会在构建前再校验一次。

| 文件 | 要求 |
|---|---|
| `CHANGELOG.md` | 新增 `## [X.Y.Z] - YYYY-MM-DD` 段，只写用户可见变化 |
| `docs/release-notes/vX.Y.Z.md` | **Release 正文的唯一来源**，按 `docs/release-notes/_template.md` 写 |

发布说明就是 Release 正文，预发布提示与安装说明都写在文件里（模板已带），工作流不再拼接。

设计取舍与被否决的方案写进 `.agents/notes/`，不要塞进 `docs/`。

## 4. 跑发版脚本

```bash
dart run scripts/doctor.dart              # 先确认环境
dart run scripts/publish.dart patch       # 或 minor / major / X.Y.Z
```

脚本会：切出 `release/vX.Y.Z` 分支 → 递增版本 → 写 `pubspec.yaml` 与
`lib/app/app_version.dart` → `dart format` → `flutter analyze` → `flutter test` →
提交 `chore: release vX.Y.Z` → 推送分支 → 开 PR → 合并（merge commit）→
回到 `main` → 打 tag → 推送 tag。

`main` 是受保护分支（要求 PR + merge commit，不要求状态检查），脚本不再直接推 `main`。
中途失败时分支与 PR 都会留着：修好重跑，或手动合并后在本地补 tag。

## 5. 盯着 CI 到绿

```bash
gh run list --limit 3
gh run watch <run-id> --exit-status
```

`.github/workflows/flutter.yml` 是仓库唯一的 CI：先校验发布说明，再构建 github flavor 的
arm64 APK 与 AAB、校验 ABI 与 versionCode，最后创建**预发布**。它不跑测试——
格式、analyze 与测试已经在本地完成。

### 失败怎么处置

| 情况 | 处置 |
|---|---|
| 依赖下载 5xx、runner 抖动 | 重跑同一 job；连续两次同因失败才升级 |
| 本地测试 / analyze 失败 | 修好并重新提交，不要推标签 |
| 缺发布说明 / CHANGELOG 段 | 补文件后重新发下一个 `patch`（不要移动 tag） |
| versionCode 校验失败 | 停下，检查 `pubspec.yaml` 的 build number |
| 需要改产品行为、数据格式或签名 | **停下来汇报** |
| 同一个错误修了两次还在 | **停下来汇报**，给日志和已试过的方案 |

## 6. 验收预发布

```bash
gh release view vX.Y.Z --json isPrerelease,assets
```

确认预发布、APK 与 AAB 都在。真机上**覆盖安装**（不要卸载旧版本），按
`docs/product/acceptance-checklist.md` 过主链路。

## 7. 提升与清理

验收通过后：

```bash
gh release edit vX.Y.Z --prerelease=false --latest
```

同时把发布说明里仅适用于预发布的那行（`⚠️ 预发布（待验证）…`）删掉并提交，
避免下次复制模板时带上。

### Google Play 同步上架（需要授权）

Google Play 使用同一次 CI 构建的 AAB：

1. 从预发布资产下载 `verifin-vX.Y.Z-*.aab`。
2. 在 Play Console 创建对应版本，按商店要求填写「What's new」，提交审核。
3. 确认版本号与 GitHub 渠道一致；Play 更新由商店负责，应用内不提供「检查更新」入口。

上传、送审与发布都是对外动作，只有用户明确授权后才能执行。

未提升的旧预发布：

```bash
dart run scripts/prune_prereleases.dart
```

### 公告同步到 Telegram

提升为正式版会触发 `.github/workflows/telegram-release.yml`，把
`📢 Veri Fin vX.Y.Z is out.` 与 Release 链接发到社区群的 `📢 Announcements` 话题。
它不是发版的前置条件，但每次都要核对：

```bash
gh run list --workflow telegram-release.yml --limit 1
```

| 结果 | 处置 |
|---|---|
| 成功 | 群里能看到公告，汇报里写明 |
| **没有 run** | GitHub 的 `released` 事件有时不触发，手动补发：`gh workflow run telegram-release.yml -f tag=vX.Y.Z` |
| `TOPIC_CLOSED` | bot 缺少该话题的 **Manage Topics** 管理员权限（关闭话题要求 `can_manage_topics`，普通管理员不够） |
| `401 Unauthorized` | `TELEGRAM_BOT_TOKEN` 失效，需要维护者更新 secret 后补发 |

## 8. 汇报

1. 版本与 tag，PR 号与合并方式。
2. Release 链接、资产名。
3. CI 结论；修过什么。
4. 验收清单执行情况。
5. Telegram 公告状态（成功 / 手动补发 / 失败原因）。
6. Google Play 上传/审核状态（如本次同步上架）。
7. 遗留风险 / 需要用户决定的事。

## Never

- Never 未经授权打 tag 或发 release。
- Never `git push --force` 到 `main`；Never 移动、删除、复用已推送的 tag。
- Never squash 或 rebase 合并到 `main`。
- Never 替换已上传的 APK/AAB；验收不通过就用下一个 `patch` 重发。
- Never 在 Release 说明里写内部重构、测试或文档整理。
