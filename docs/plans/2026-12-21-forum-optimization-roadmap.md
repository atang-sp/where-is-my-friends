# 2026-12-21 论坛优化路线图与生产基线清单

## 阶段判断

从 `v1.20` 到 `v1.34.1`，插件的核心产品链路已经基本成型：

> 兴趣冷启动 / 城市定位 → 推荐 / 同城互选 / 动态发现 → 安全协议一对一邀请 / 48h 提醒 / Chat DM → 双方实践完成确认 → 印象标签 / 头像等级 / 飞行棋成就 → 增长看板观测

因此项目已从“功能建设期”进入**“稳定性加固、数据验证、闭环飞轮与首页降噪”**阶段。

## Phase 1（已在 `v1.35.0` 完成）

- **合并 `v1.34.1` 并同步文档**：合入动态未读数对齐修复，更新 [README.md](../../README.md) 中 `min_trust_level` 默认值（`0`）及 v1.31–v1.35 能力说明。
- **消除全站序列化 N+1 查询**：为 `TopicList.on_preload` / `TopicView.on_preload` 注册 `AvatarFrameHelper.preload_for_user_ids`，并修复 `CurrentContext` 中 `nil` 结果不命中缓存的问题。
- **兼容新核心 `allowed_user_locales`**：`UserLoginLocaleSync` 支持 `allowed_user_locales` 白名单检查，并保留旧版 `allow_user_locale` 回退。
- **实践完成 → 印象标签飞轮**：双方均标记实践完成后（`mutually_completed`），在 Chat DM / PM 按钮与邀请收件箱提供一键“提议印象标签”入口（遵循 `where_is_my_friends_user_tags_enabled`）。
- **9 语言 i18n 完整对齐**：补齐 `ja/ar/de/es/fr/pt/ru` 缺失的 88 个前端 key 和 12 个后端 key，所有语言与 `en` / `zh_CN` 严格保持一致（539 client / 199 server）。

## 生产基线采集清单（T0 必做）

在启动下一轮产品改动前，先通过管理员看板 `/admin/plugins/where-is-my-friends/growth` 或接口采集脱敏聚合快照（不记录用户 ID、用户名、坐标、私信内容或密钥）：

- [ ] `/where-is-my-friends/debug-stats.json?days=30` 快照
- [ ] `/where-is-my-friends/debug-stats.json?days=90` 快照
- [ ] 核对 `chat_dm_enabled` 与 `practice_invitation_pm_fallback_events`（Chat DM 降级率）
- [ ] 核对关键漏斗断层：`view → location_saved`、`invitations_sent → response_rate_7d`、`accepted → reciprocal_rate_7d`、`accepted → completion_rate`
- [ ] 核对内容供给与动态指标：`human_topics_created`、`topic_reply_rate_7d`、`unique_dynamic_authors`、`dynamic_reply_rate_7d`
- [ ] 核对线上 `where_is_my_friends_user_tags_enabled`、`where_is_my_friends_flying_chess_achievements_enabled`、`licensed_import_enabled` 开关状态

## 下一阶段候选高杠杆方向（按生产数据单变量推进）

1. **首页信息架构降噪与请求聚合**：评估 `above-main-container` 上 4 个首页入口（`first-connection-card`、`interest-onboarding-callout`、`local-friends-callout`、`personal-dynamics-homepage-feed`）在移动端的首屏高度占用，考虑收拢布局或合并 bootstrap 请求以降低 CLS 和并发请求数。
2. **成员资料完整度冷启动引导**：同城互选（`属性` / `想认识` / `地区`）和邀请门槛（共同兴趣）高度依赖资料完整度。提供低摩擦的一步完善引导，并在遵循隐私阈值前提下展示预计可匹配的更多成员/话题范围。
3. **内容供给与搜索缺口治理**：配合 v1.22 / v1.34 的词表与同城搜索优化，规范核心分区发帖标签，并结合真实发帖量评估是否启动有限规模的 `licensed_import` dry-run 试点。
4. **低打扰留存召回**：基于高确定性信号（同城/同好新动态、待处理印象标签提议、未回应邀请）做克制的站内提醒，不滥发邮件、尊重静音与免打扰边界。
5. **功能开关与大文件持续收拢**：盘点 `config/settings.yml` 中 30+ 项设置（转正验证有效项、归档闲置项），并按需拆分 `where-is-my-friends.scss`（3200+ 行）、`location-discovery-workflow.js` 和 `practice_invitations_controller.rb`。
