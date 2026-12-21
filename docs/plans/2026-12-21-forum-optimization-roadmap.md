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

## 生产基线记录（T0：`2026-12-21T14:35:28Z`，脱敏聚合）

来源：`WhereIsMyFriends::GrowthReport`（`v1.35.0` 上线后采集，无用户级数据、无密钥）。

| 指标 | 30 天 | 90 天 / 总量 | 诊断 |
| --- | --- | --- | --- |
| 活跃成员 / 同城可见 / 兴趣引导完成 | 736 人 | 1,110 人 / 415 人 | 需求与冷启动基数健康 |
| `first_connection` 首页卡曝光 / 打开 | 585 人 / 168 人（28.7%） | — | 入口转化良好 |
| 推荐面板曝光 / 总打开率 | 122 人 / 62.3% | 253 人 / 68.8% | 话题 46.7%，成员 17.4% |
| 同城发现页访客 / 资料页点击转化 | 228 人 / 46.8% | 533 人 / 49.6% | 设置完成率 100% |
| 实践邀请发出 / 待处理 / 7日响应率 | 44 条 / 42 pending / **7.4%**（2/27 成熟） | 接受率 **100%**（2/2），完成 0 | **P0 最大断层：发出去没人看到 / 沉睡收件人** |
| 个人动态供给 / 首页打开率 / 7日回复率 | 4 条 / **1.25%**（561 曝光） | 10 条 / 1.41% / **0%** | **P1 首屏噪音：未达门槛，需冷清自动隐身** |
| 公开内容供给（真实主题 / 独立回复者） | 11 篇（7 作者）/ 4 人 | 32 篇 / 6 人 / 7日回复率 34.5% | 高潜水，需运营/内容试点 |
| 首页 `local_callout` 关闭率 / 内联保存城市 | **35.9%** / **0 人** | — | 需减少返回态打扰并尽快收拢 |
| `user_tags` 累计提议 | 0 条 | 总计 0 条 | 待邀请链路跑通后再观察 |

## Phase 2（已在 `v1.36.0` 实现）

围绕上述最大断层做单主线突破：**提升实践邀请 7 日响应率（目标：7.4% → 30%+）+ 首页降噪**：

- **活跃优先排序与沉睡防踩坑**：同城发现按 7d / 30d / 90d / 非活跃 4 档排序；成员卡新增粗粒度 `recently_active`（近 7 天活跃）徽章；邀请弹窗对 30 天未登录收件人给出隐私安全慢回复提示（尊重 `hide_presence`）。
- **新待处理邀请穿透首页冷却**：`NextAction` 在 7 天关闭冷却期内，若收到 `created_at > dismissed_at` 的新 pending 邀请，立即在首页唤醒待办卡片。
- **隐私安全的可选提醒邮件**：新增 `where_is_my_friends_practice_invitation_reminder_email_enabled`（默认 `false`）与用户通知偏好 `where_is_my_friends_email_practice_invitation_reminders`，正文不含发送者、兴趣、备注或位置。
- **首页减法**：首页动态流请求 `max_age_days=7`，无近期动态时完全隐藏（0 px 且不记无效曝光）；`local-friends-callout` 在老成员 `new_nearby_count == 0` 时不再展示提醒条（首次展示仍保留完整城市卡片，二次访问收拢为单行）。

## 下一阶段候选高杠杆方向（待 `v1.36.0` 观察 14 天后复盘）

1. **首页信息架构降噪与请求聚合**：评估 `above-main-container` 上 4 个首页入口（`first-connection-card`、`interest-onboarding-callout`、`local-friends-callout`、`personal-dynamics-homepage-feed`）在移动端的首屏高度占用，考虑收拢布局或合并 bootstrap 请求以降低 CLS 和并发请求数。
2. **成员资料完整度冷启动引导**：同城互选（`属性` / `想认识` / `地区`）和邀请门槛（共同兴趣）高度依赖资料完整度。提供低摩擦的一步完善引导，并在遵循隐私阈值前提下展示预计可匹配的更多成员/话题范围。
3. **内容供给与搜索缺口治理**：配合 v1.22 / v1.34 的词表与同城搜索优化，规范核心分区发帖标签，并结合真实发帖量评估是否启动有限规模的 `licensed_import` dry-run 试点。
4. **低打扰留存召回**：基于高确定性信号（同城/同好新动态、待处理印象标签提议、未回应邀请）做克制的站内提醒，不滥发邮件、尊重静音与免打扰边界。
5. **功能开关与大文件持续收拢**：盘点 `config/settings.yml` 中 30+ 项设置（转正验证有效项、归档闲置项），并按需拆分 `where-is-my-friends.scss`（3200+ 行）、`location-discovery-workflow.js` 和 `practice_invitations_controller.rb`。
