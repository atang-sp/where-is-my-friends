# Changelog

## 1.39.0 — 2027-01-02

- Add live browser alerts and Web/PWA push notifications for `liked`, `liked_consolidated`, and `reaction` notifications via `WhereIsMyFriends::LikePushNotifications` hooked into `:notification_created` (controlled by `where_is_my_friends_like_push_notifications_enabled`, default `true`), respecting user `like_notification_frequency`, Do Not Disturb, active/suspended state, category visibility, and reaction un-react refresh guards.
- Enlarge imported custom emojis in posts, composer previews, chat messages, and the emoji picker while keeping official default emojis unchanged via scoped stylesheet `assets/stylesheets/custom-emoji-size.scss` and initializer `custom-emoji-size.js` (controlled by `where_is_my_friends_large_custom_emojis_enabled`, default `true`), with responsive mobile caps and compact quote sizing.
- Add full 9-language i18n translations (`ar`, `de`, `en`, `es`, `fr`, `ja`, `pt`, `ru`, `zh_CN`) for both new site settings and `discourse_push_notifications.popup` / `js.notifications.popup` keys (`liked`, `liked_consolidated`, `reaction`).

## 1.38.0 — 2026-12-31

- Audit the Growth Dashboard content baseline: add `content_coverage` to `GrowthReport`, splitting topics, replies, unique repliers, replies on older topics, and author follow-up posts (e.g. serialized chapters) across `public`, `members` (trust-level/everyone readable), and `group_private` category scopes, plus the public share of community topics and replies.
- Add forum-wide `retention` metrics from core `user_visits`: window active users, WAU, MAU, 30-day average DAU and stickiness, active-member contributor rate, new signups, day 1–7 and day 8–30 new-member return rates, and 7-day first-contribution rate, with fully matured cohorts and privacy-threshold masking for small cohorts; add per-day `active_users` to the daily trend.
- Add privacy-safe `/pub/<slug>` conversion observability (`published_pages` in `GrowthReport`): count public published pages, anonymous vs. member topic views, and aggregate unlock/discussion CTA clicks (`?from_pub=unlock|discussion`) without storing user IDs or IPs.
- Offer an inline interest-onboarding shortcut inside `<PracticeInvitationModal>` when the sender has not completed interest selection yet (`sender_onboarding_incomplete`), reducing invitation setup friction without exposing recipient state.
- Count only real humans (`user_id > 0`) in content supply metrics instead of excluding just the system user, and exclude the personal dynamics category from public content supply and daily response counts.
- Show the new “Engagement & Retention”, “Content Coverage”, and “Published Pages (/pub/)” sections plus a daily active-members column in the admin Growth Dashboard, with full 9-language i18n parity.

## 1.37.0 — 2026-12-23

- Enhance Discourse Page Publishing (`/pub/<slug>`) for serialized topics (Option 2a — privacy-preserving preview + login-to-unlock conversion): render Post #1 plus all subsequent public regular posts by the topic author while strictly withholding `[reply-visible]` chapters server-side inside a grouped locked-chapters card (title, approx char count, `#published-post-N` anchor, and CTA link to the topic).
- Rewrite same-topic TOC links (e.g. `/t/topic/<id>/2`) to `#published-post-2` inside rendered author posts and add scroll margins for the sticky published-page header.
- Keep member comments and usernames private on `/pub/` while showing only the aggregate community reply count in a bottom discussion CTA card.
- Add site settings `where_is_my_friends_published_page_author_posts_enabled` (default `true`) and `where_is_my_friends_published_page_max_author_posts` (default `50`) plus full 9-language server translations.

## 1.36.0 — 2026-12-21

- Prioritize recently active members in local discovery across four tiers (7d, 30d, 90d, inactive), expose a coarse `recently_active` badge on member cards (respecting `hide_presence`), and show a privacy-safe low-activity notice in `<PracticeInvitationModal>` when a recipient has not logged in within 30 days.
- Allow newly received pending practice invitations (created after the latest `first_connection_card_dismissed` event) to bypass the 7-day homepage card cooldown so recipients do not miss invitations, while keeping cooldown active for non-invitation prompts.
- Add an opt-in, privacy-safe email reminder option (`where_is_my_friends_practice_invitation_reminder_email_enabled`, default off, plus user preference `where_is_my_friends_email_practice_invitation_reminders`) that sends a single detail-free reminder email (no sender, interest, note, or location) alongside the 48-hour in-product reminder.
- Add optional `max_age_days` filtering to `dynamics/feed.json`, limit the homepage dynamics feed to 7 days and auto-hide it when empty (stopping cold `recent_dynamics_viewed` noise), and keep `local-friends-callout` hidden for returning users when `new_nearby_count` is 0.
- Complete 9-language i18n parity for all new keys (543 client / 202 server keys each) and record the 2026-12-21 production 30d/90d GrowthReport T0 baseline in `docs/plans/2026-12-21-forum-optimization-roadmap.md`.

## 1.35.0 — 2026-12-21

- Preload community levels and role badges in bulk via `TopicList.on_preload` and `TopicView.on_preload`, and cache `nil` lookups in `WhereIsMyFriends::CurrentContext` to eliminate per-user serialization N+1 queries across topic lists and topic views.
- Support Discourse core's `allowed_user_locales` allowlist (with legacy `allow_user_locale` fallback) inside `UserLoginLocaleSync` so guest-to-user locale sync respects restricted locale lists on newer cores.
- Connect the practice-completion → impression-tag flywheel: once both participants mark an accepted practice invitation as completed (`mutually_completed`), offer a one-click “Suggest a tag” shortcut in `<PracticeCompletionControl>` and the invitation inbox when `where_is_my_friends_user_tags_enabled` is enabled.
- Achieve full 9-language i18n key and placeholder parity across `ja`, `ar`, `de`, `es`, `fr`, `pt`, and `ru` (539 client keys and 199 server keys each, matching `en` and `zh_CN`).
- Sync `README.md` with v1.31–v1.35 behavior (default min trust level `0`, Chat DM, completion loop, Growth Dashboard, API endpoints) and add the 2026-12-21 forum optimization roadmap.

## 1.34.1 — 2026-12-21

- Exclude personal dynamics from topic tracking state reports and realtime new/unread/latest broadcasts so the global New and Replies counts match the filtered topic lists.

## 1.34.0 — 2026-12-21

- Add community search-term aliases and keywords (`男贝`, `女贝`, `找贝`, `男主`, `女主`, `女主人`, `屁股`, `sp`, `spank`, `游戏`, `打屁股`) across curated interests, and serialize curated topic keywords so onboarding search matches names, aliases, and keywords.
- Build category- and area-scoped local topic search URLs from `LocalTopics.search_url`, expose them in nearby and city preview responses, and prefer them in the discovery results panel with the city-search fallback.
- Resolve province-level location labels directly against configured area tags so `辽宁`, `吉林`, and similar labels map to local-topic tags and composers.

## 1.33.1 — 2026-12-13

- Require an explicit confirmation dialog before sending a one-to-one practice invitation, naming the recipient and offering explicit “确认发送 / 取消” actions to prevent accidental sends.

## 1.33.0 — 2026-12-13

- Add a one-time in-product reminder for practice invitations that remain pending after 48 hours (configurable via `where_is_my_friends_practice_invitation_reminder_hours`, default 48, 0 disables). Reminders batch multiple pending invitations per recipient, skip opted-out/blocked/staged/suspended members and records older than 14 days, never send email, and omit sender, interest, note, and location details from the notification preview.
- Mark invitation reminders read when the recipient opens the invitation inbox or responds to an invitation, and report `practice_invitation_reminder_sent` in funnel metrics.

## 1.32.5 — 2026-12-10

- Make practice invitation acceptance idempotent with a short claim window, resumable conversation creation, duplicate-safe repeated accepts, and persisted Chat message IDs.
- Exclude muted and ignored relationships in both directions across member discovery, member-joined notifications, and tag visibility, while reusing bulk blocked IDs to avoid N+1 queries.
- Cache invitation eligibility per viewer/member pair within a request and resolve role badges from the configured `属性` user field instead of hardcoded `user_field_1`.

## 1.32.4 — 2026-12-05

- Filter `latitude`, `longitude`, and `location_accuracy` from Rails parameter logs and add regression coverage.
- Harden user tags with visible-target checks for endorsement, locked state transitions, pending-first ordering, re-proposal after rejection, duplicate-race handling, and a pending-only uniqueness index.
- Rate-limit analytics events per user and add a `(created_at, event_name)` index for pruning and funnel queries.
- Improve discovery reliability: stale-response guards, member-search empty state, city-preview failure fallback, Enter-to-submit, empty-city validation, ARIA selection states, and login/feature route guards.

## 1.32.3 — 2026-12-05

- Show member card custom attributes as labeled chips (field name plus value) instead of a slash-joined string, and highlight the `想认识` preference field so self gender/role and desired attributes are unambiguous.
- Support Discourse core's `allowed_user_locales` setting while retaining the legacy `allow_user_locale` fallback, keeping the plugin bootable on newer `tests-passed` cores.

## 1.32.2 — 2026-11-30

- Update partial index schema annotations in `WhereIsMyFriendsLicensedImport` to match PostgreSQL / `annotaterb` CI output.

## 1.32.1 — 2026-11-30

- Eliminate per-recipient `UserCommScreener` and group membership queries inside `PracticeInvitationEligibility::BulkContext` for both PM and Chat DM availability checks on newer Discourse core (`tests-passed` / `latest`).

## 1.32.0 — 2026-11-30

- Add practice session completion credentials (`WhereIsMyFriendsPracticeCompletion`, `GET /where-is-my-friends/practice-invitations/by-channel.json`, `PUT /where-is-my-friends/practice-invitations/:id/complete.json`) via shared `<PracticeCompletionControl />`, supporting Chat DM inline composer buttons (`chat-composer-inline-buttons`), PM topic footer buttons (`topic-footer-main-buttons-before-create`), invitation inbox controls, partner completion notifications, privacy-guarded `completion_metrics`, and Growth Dashboard conversion tracking.
- Add `mutual_intent_fallback` in `LocationDiscovery` and the results panel so `mutual_only` searches with no matches fall back to unconstrained results with an info banner instead of an empty state.
- Persist homepage `FirstConnectionCard` dismissal cooldown (`next-action.json` returning `state: "dismissed"`) and `LocalFriendsCallout` dismissal state (`callout.json` returning `dismissed`) server-side via `WhereIsMyFriendsEvent`, reporting dismissal rate in `FunnelMetrics` and keeping `callout.json` query budget low via `CityNetwork#directory_with_totals`.
- Add `practice_invitation_pm_fallback` allowlist telemetry, `channel_delivery` fallback metrics, and a Growth Dashboard degradation warning when Chat DM is unavailable or falls back to PM.
- Refactor `LocationDiscovery` into `Filters`, `RadiusExpander`, `CityGrouper`, and `Serializer`; extract `results-presenter.js` and `setup-helpers.js` from `location-discovery-workflow.js`; and consolidate `PracticeInvitationEligibility` bulk preloading (including batched `UserCommScreener` communication checks) into a `BulkContext` value object.

## 1.31.0 — 2026-11-29

- Prefer Discourse Chat 1-on-1 direct message channels (`Chat::CreateDirectMessageChannel` + `Chat::CreateMessage`) for accepted practice invitations (with PM fallback when Chat DM is unavailable), lower `where_is_my_friends_practice_invitation_min_trust_level` default to `0`, and allow starter topics when no shared interest tags exist.
- Unblock homepage `CommunityDiscoveryPanel` and `PersonalDynamicsHomepageFeed` from `FirstConnectionCard` mutual exclusion, keeping `FirstConnectionCard` as a compact todo bar for actionable personal states.
- Expose `<UserTagChips />` and in-place `<PracticeInvitationModal>` on user profiles and user cards, keep Flying Chess entry visible on own profile before completions, and add the admin growth dashboard at `/admin/plugins/where-is-my-friends/growth` backed by `/where-is-my-friends/debug-stats.json`.
- Add `想认识` (`multiselect`) filtering and `mutual_intent_match` filtering/badges to local discovery, suggest cities from the `地区` user field in `LocationOverview`, fix dynamic card reactivity, and scope same-city join notifications to active recipients.

## 1.30.2 — 2026-09-28

- Automatically synchronize authenticated user profile language (`user.locale`) with guest's selected locale on login when differing.
- Enforce strict locale compatibility matching via `HttpAcceptLanguage::Parser` to avoid unwanted default locale fallbacks when an unparseable cookie or parameter is present.
- Support locale extraction across ActionController private cookie jars and Rack request cookies.

## 1.30.1 — 2026-09-27

- Relocate guest locale switcher from login and registration modal bodies to a sleek, compact capsule pill fixed at the top-right corner of the viewport (`above-site-header`).
- Polish locale switcher styling with subtle capsule elevation, hover highlights, dark/light theme native CSS properties, and RTL chevron alignment.

## 1.30.0 — 2026-09-27

- Add guest locale switcher component for login modal, signup modal, and static login pages with 9 supported languages (zh_CN, en, ja, de, es, fr, pt, ru, ar).
- Enable `SiteSetting.set_locale_from_cookie`, `SiteSetting.set_locale_from_param`, and `SiteSetting.allow_user_locale` with `AnonymousLocaleSupport` to allow guests to select language before logging in.
- Complete domain extraction of `Recommendations::Serializer` with nil-safe interest entrance resolution.
- Enforce practice invitation acceptance preference checks in bulk invitation eligibility resolution.
- Standardize database model index schema annotations and fix RuboCop offenses across dynamic feed and recommendation evaluators.

## 1.29.0 — 2026-09-27

- Complete Playwright E2E test suites for user tags, interest onboarding, and flying chess achievements.
- Extract `<CommunityMemberCard>` component from `where-is-my-friends-results-panel.gjs` to decouple avatar framing, role flair badges, and level styling from result filtering.
- Refactor `DynamicFeed` God Object into cohesive domain modules (`DynamicFeed::Queries`, `DynamicFeed::Publisher`, `DynamicFeed::Reactor`, `DynamicFeed::Serializer`).
- Refactor `NextAction` stage evaluator into dedicated evaluators under `NextAction::Evaluators::*` namespace (`IncomingInvitation`, `AcceptedConversation`, `Onboarding`, `Recommendation`, `Dynamic`).

## 1.28.0 — 2026-09-27

- Refactor `RecommendationEngine` God Object into smaller, cohesive domain engines (`TopicEngine`, `UserEngine`, `InterestEngine`, `Serializer`).
- Fix N+1 queries during user candidate evaluation by implementing bulk preloading (`UserTagVisibility.bulk_public_tags_for` and `PracticeInvitationEligibility.bulk_common_interests`).

## 1.27.0 — 2026-09-27

- Refactor `community-discovery-panel.gjs` into dedicated subcomponents for topics, dynamics, people, and interests to reduce complexity.
- Add Playwright E2E test skeletons for user tags, interest onboarding, and flying chess achievements.

## 1.26.4 — 2026-09-06

- Refactor avatar frame geometry with center-point transformation (`top: 50%; left: 50%; transform: translate(-50%, -50%)`) and strict 1:1 `aspect-ratio` to eliminate oval stretching and eccentric offset across viewports.
- Explicitly enforce dimensions and flex-center alignment on `.post-avatar`, `.user-card-avatar`, and `.user-profile-avatar`.
- Add subtle 1px inner vignette/delimiter ring on `&__ring::after` for natural physical depth and boundary contrast on any avatar background.
- Soften and converge glow radii and ambient diffusion for Lv 5~8 frames to prevent visual glare and text obstruction.

## 1.26.1 — 2026-09-06

- Refine avatar role flair badges to core trinity: 主 (Active), 被 (Passive), 双 (Switch).
- Remove ambiguous 管 (Brat) badge from avatar displays to prevent confusion with forum administration.

## 1.26.0 — 2026-09-06

- Integrate community level avatar frames and SP role flair badges on member discovery cards.
- Add batched score and role preloading in `LocationDiscovery` to prevent N+1 queries.
- Support Lv 1~8 tier styling with zero frame on Lv 1, level mini-pills, and 3D role seals (active, passive, switch, brat).

## 1.25.0 — 2026-09-06

- Add role-complementary matching scoring in InterestCatalogue: complementary
  roles (active ↔ passive, active ↔ brat) score 6, switch roles score 5, while
  identical active or passive roles are deprioritized to 1 point to prioritize
  partner compatibility over peer discussion.
- Add structured practice invitation safety and consent protocol: database
  migration `safety_items :jsonb`, whitelist validation, accepted PM markdown
  protocol formatting, and frontend checklist in composer and badges in
  incoming inbox.
- Add preset tag chips in UserTagProposeDialog: categorized by practice style,
  personality, and community strengths for quick 1-click selection and reduced
  friction.

## 1.24.0 — 2026-08-27

- Keep the homepage dynamics preview to two author-diverse updates and route
  deeper browsing through the dedicated dynamics page instead of appending
  cards indefinitely on the homepage.
- Add four retractable lightweight responses to dynamics. Each member can keep
  one private response state per dynamic; authors receive an in-app
  notification, while response identities and totals remain absent from feeds
  and never affect ranking.

## 1.23.1 — 2026-08-12

- Add the impression-tag propose/endorse chips to the interest-recommendation
  member cards, so adding tags is available wherever members are surfaced and
  is not tied to city discovery.

## 1.23.0 — 2026-08-11

- Add consent-gated member impression tags: any eligible member can propose a
  free-text tag about another member, but it stays private to the proposer and
  the tagged member until the tagged member approves it, after which it appears
  on member cards and other members can publicly endorse it.
- Keep the proposer anonymous on public cards, surface pending tags only in the
  tagged member's inbox, and let the tagged member remove any tag or turn off
  incoming tags entirely; endorsements are restricted to non-participants.
- Add a `/where-is-my-friends/tags` inbox page, tag chips with endorse controls
  on the nearby and community-discovery member cards, a propose dialog, a
  custom notification on proposal, and six privacy-safe allowlisted events that
  carry no tag text, target identifiers, or location values.
- The feature ships behind `where_is_my_friends_user_tags_enabled` (default
  off); proposals, approvals, endorsements, and visibility all respect the
  existing profile-visibility, block/mute, and opt-in boundaries.

## 1.22.0 — 2026-08-09

- Add `打屁股` keyword and alias coverage for pure-practice and discipline
  interests, `妈妈` keywords for family scenes, and a new `女神崇拜` scene so
  the interest catalogue recognizes the community's most-searched terms.
- Surface curated interest aliases to the onboarding picker search so terms
  like `打屁股` and `为女神` find their catalogue interests.
- Let an empty or privacy-limited city state lead with starting a local topic
  when a compose target is available, keeping topic browsing as a secondary
  action instead of routing members to a guaranteed-empty search.

## 1.21.0 — 2026-08-08

- Add one stage-aware “What can you do today?” homepage action that prioritizes
  incoming invitations, accepted-conversation follow-up, onboarding, and safe
  topic or member recommendations before dynamic and city-first fallbacks.
- Reuse the existing recommendation, invitation, Guardian, member-selection,
  and dynamic-feed policies without returning private interests, invitation
  notes, PM content, target identifiers, or target content in analytics.
- Add a compact responsive card, lazy and silent loading states, a local
  seven-day dismissal cooldown, target-free telemetry, and an independent
  feature switch while preserving the full recommendation page and restoring
  legacy homepage discovery after empty, error, or dismissal states.
- Bound accepted-invitation follow-up checks to ten candidates with one batched
  post query; serialize only the first ranked member for the people action; and
  cover stage priority, privacy, feature fallbacks, query count, browser
  behavior, and a vertical homepage-to-topic flow.

## 1.20.0 — 2026-08-08

- Add privacy-suppressed native and legacy invitation snapshots, mature
  seven-day response cohorts, and an accepted-to-sender-follow-up proxy to the
  administrator growth report without returning invitation, user, topic, or
  interest identifiers.
- Model licensed imports as a finite five-item pilot, pause after five mature
  no-reply publications, and fail closed at the 30-day review when fewer than
  five mature samples are available.
- Add four real Rails/Ember plugin system-test workflows for city discovery,
  lazy recommendations, practice invitations, personal dynamics, and aggregate
  privacy so the official Discourse workflow discovers a system-test job.
- Add a v1.20 production observation protocol that keeps deployment and mature
  production outcomes separate from implementation, local validation, and CI.

## 1.19.0 — 2026-08-07

- Deepen local discovery, interest preferences, recommendations, and practice
  invitations into independent workflow modules with compact rendering seams
  and isolated loading and error states.
- Compute and cache only the requested homepage recommendation group, and use
  narrow page, callout, and composer location projections instead of building
  data those surfaces do not consume.
- Centralize client telemetry event allowlists, context mapping, transport, and
  best-effort failures behind one reusable module.
- Apply one viewer-aware account eligibility, Guardian visibility, and bounded
  scanning policy to discovery, recommendations, invitations, and member-joined
  notifications, including hidden-profile regression coverage.

## 1.18.0 — 2026-08-07

- Apply one aggregate-privacy policy to discovery counts, previews, digests,
  invitations, and operator tasks without fabricating zero-member activity.
- Exclude ineligible accounts and Guardian-hidden profiles from discovery,
  bound visibility scans, and report an explicit limited state instead of a
  misleading empty result when the scan budget is exhausted.
- Gate both Flying Chess write endpoints behind the achievement setting and
  synchronize public first-takeoff badges when either feature switch changes.
- Isolate growth-report specs from shared database state and test both the
  immutable minimum Discourse snapshot and the latest core in CI.

## 1.17.0 — 2026-08-05

- Add the native Discourse emoji picker to the personal-dynamics publisher while
  keeping images and attachments disabled.
- Add a member-only, recent and author-diverse homepage dynamics feed with a
  paginated browse-all page and a community navigation entry.

## 1.16.0 — 2026-08-05

- Redeem short-lived, server-signed online Flying Chess completion claims after
  login without changing anonymous room entry or requiring a forum account.
- Record one completion per game and account with exact-repeat idempotency and
  reject cross-account, cross-seat, expired, malformed, or tampered claims.
- Add an optional profile achievement and first-takeoff badge with user-owned
  visibility controls, badge revocation while hidden, and no nickname storage.

## 1.15.2 — 2026-08-05

- Add a prominent self-only “Publish dynamic” action to each member's own
  profile, linking directly to the personal dynamics publisher while respecting
  the dynamics feature switch.

## 1.15.1 — 2026-08-04

- Merge the separate recently active member spotlight into the complete local
  member directory so profile, chat, bio, and configured attributes stay
  visible together.
- Show online or relative last-visit status on each member card while
  preserving the privacy note for approximate and hidden presence.
- Put local people before discussions and replace topic previews with one
  compact navigation action; setup still offers the existing topic composer.

## 1.15.0 — 2026-08-04

- Add a signed-in-members-only personal dynamics MVP backed by ordinary
  Discourse topics and replies, with a lightweight Activity tab publisher,
  explicit older-page loading, and fail-closed category validation.
- Enable the profile, homepage, and member-preview dynamics switches by default;
  an absent or unsafe dedicated category still keeps every surface fail closed.
- Add a lazy fourth homepage discovery group and optional member-card dynamic
  previews without changing recommendation ranking, the existing 3-3-2
  contract, or collapsed-panel request and impression behavior.
- Reject media and attachments in dynamics and their replies until secure
  uploads are available; hide dynamics from ordinary topic lists and block the
  normal composer from entering the dedicated category.
- Add privacy-safe dynamic funnels, mature supply and reply cohorts, and
  seven-day site-return comparisons based on Discourse `UserVisit` records.

## 1.14.0 — 2026-08-03

- Keep homepage discovery low-distraction with one state-aware entry, lazy
  recommendation loading, and a persisted local-callout dismissal cooldown.
- Split funnel metrics from the event persistence model and split location
  overview, saving, preview, and nearby discovery into focused service modules.
- Split the large discovery and interest-onboarding templates into behavior
  seams without changing their public actions, analytics, or JSON contracts.
- Verify LocalTopics tag loading at runtime and guard against per-topic
  `topic_tags` queries; keep category-only fallback and existing-tag reuse.
- Make SeedFu fixture loading work from the plugin runtime and correct the
  location-retention documentation to match the disabled TTL behavior.

## 1.13.0 — 2026-08-03

- Reuse the target practice category's existing parent and regional tags for
  local-topic discovery and composer links without creating `local-city-*`
  tags.
- Map Chinese cities to province-level activity areas and supported
  international cities to the category's existing Japanese, European, North
  American, and Oceanian tags, with category-only fallback when no legal tag
  pair exists.
- Restrict nearby topic results and interaction events to visible,
  unambiguous topics in the configured category, and prefer a client-visible
  category ID while retaining the legacy slug fallback.

## 1.12.1 — 2026-08-02

- Anchor setup completions to a preceding setup start inside the report window,
  so direct location updates cannot push the setup conversion rate above 100%.

## 1.12.0 — 2026-08-02

- Add privacy-safe recommendation-group funnels for panel expansion, collapse,
  group selection, refresh, visible impressions, opens, and dismissals without
  storing recommendation target IDs or content.
- Measure the homepage Local Friends entry from view through open, city save,
  and dismissal while keeping category attribution separate.
- Add mature 24-hour and seven-day cohorts, public content-supply metrics, and
  site-time-zone daily trends to the administrator-only growth report so
  incomplete observation windows no longer dilute conversion rates.
- Document the measurement contract, legacy-exposure boundary, plugin-only
  return definition, and the day-7/day-14 observation schedule.

## 1.11.1 — 2026-08-02

- Restore the homepage Local Friends entry alongside the collapsed community
  recommendations panel for members who completed interest onboarding.
- Keep the pending interest prompt as the only homepage discovery module until
  the member completes or skips it.
- Prevent the restored Local Friends banner from overflowing narrow mobile
  viewports.

## 1.11.0 — 2026-08-02

- Replace the always-expanded homepage recommendation cards with a compact,
  accessible entry that loads recommendations only after the member expands it.
- Show discussions, members, and interests as separate 3-3-2 groups, preserving
  loaded data across collapse and recording impressions only for the visible
  group.
- Reduce competing primary actions, prioritize a member's related discussion,
  and add two-column tablet and single-column mobile layouts without horizontal
  overflow.
- Keep homepage interest onboarding, personalized recommendations, and local
  discovery mutually exclusive while preserving local discovery on category
  routes and for members who skip or disable personalization.

## 1.10.0 — 2026-08-01

- Add five fixed Spanking Art Wiki excerpts about safewords, spanko community,
  the history of _Janus_, BDSM terminology, and adult spanking clubs.
- Fetch immutable Internet Archive snapshots because the original site blocks
  automated access, and fail closed if the page ID, revision ID, or page-level
  GFDL notice differs from the reviewed source.
- Remove images, navigation, contact details, exact addresses, unselected
  sections, and paragraphs involving minors, ageplay, non-consent, pornography,
  or explicit sex before any model call.
- Publish each translation as a GFDL 1.3 Modified Version with a distinct title,
  original contributors and history, source and archive locations, modification
  history and copyright notice, publisher details, and the complete unaltered
  GFDL 1.3 text embedded in the topic.
- Limit new publication candidates to the five reviewed Spanking Art entries;
  legacy Wikimedia and Stack Exchange clients remain available only to verify
  records imported by earlier releases.

## 1.9.0 — 2026-08-01

- Add curated CC BY-SA 4.0 Wikipedia excerpts for adult consensual aftercare,
  erotic spanking, discipline, and implement-related education, with live
  site-license verification and permanent revision attribution.
- Keep explicit minors, unclear consent, coercion, explicit erotic stories,
  injury or medical instructions, and other existing hard-risk families out of
  the import pipeline while allowing adult educational BDSM material.
- Format articles separately from Q&A, namespace source identities across
  providers, and synchronize or halt incidents against the exact source type.
- Publish to an administrator-selected public category and add the `sp知识` tag
  to approved spanking, discipline, aftercare, and tools themes.
- Add an idempotent operator task that promotes one validated preview without
  bypassing live source and license revalidation, source identity, record
  state, category checks, theme rotation, or the publication interval.

## 1.8.2 — 2026-08-01

- Retry transient model-gateway failures up to three attempts, honoring short
  `Retry-After` delays for rate limits and using bounded exponential delays for
  HTTP 408, HTTP 5xx, timeouts, and connection failures.
- Continue to fail immediately for authentication, request-shape, endpoint
  policy, and other permanent errors.

## 1.8.1 — 2026-08-01

- Run licensed imports with one administrator-managed model gateway instead of
  requiring a separate OpenAI Moderation profile.
- Retain deterministic content rules, model scope and safety classification,
  strict translation validation, and the independent fidelity review.
- Simplify the provider page to the single configuration the pipeline uses.

## 1.8.0 — 2026-08-01

- Add an administrator AI-provider page for generation and moderation
  credentials, connection tests, and explicit activation without redeploying.
- Support strict structured output through either the Responses API or an
  OpenAI-compatible Chat Completions endpoint with configurable Base URL and
  model.
- Keep OpenAI moderation on a separate fixed official endpoint while allowing
  its credential to be rotated from the same administrator page.
- Store API keys in the plugin database like Discourse AI secrets, while masking
  them from every API response, filtering credential parameters from logs, and
  rejecting non-HTTPS or non-public endpoints.
- Remove legacy provider-key environment fallbacks. Configuration changes pause
  imports and require a fresh successful test before activation; failures never
  trigger automatic provider fallback.

## 1.7.0 — 2026-07-31

- Add a fail-closed, licensed English Q&A translation pipeline using the Stack
  Exchange API, DeepSeek V4 Flash for structured generation, and free OpenAI
  moderation, with deterministic preprocessing and an independent fidelity
  review. Administrators can switch generation back to GPT-5.6 Terra without
  redeploying.
- Add safe-by-default dry-run previews, daily scheduling, theme rotation,
  monthly token limits, source revision monitoring, attribution, duplicate and
  retry protection, and administrator notifications.
- Keep automated posts out of human contribution metrics and cap translated
  topics at two of the five discussion recommendations.
- Pause automatically after three previews await review, seven mature posts
  receive no human reply, or the 30-day reply/original-content gates fail.
- Add an emergency halt task that disables imports and hides affected topics
  after copyright, serious safety, or attribution incidents.

## 1.6.0 — 2026-07-31

- Expand the interest catalogue from 56 to 84 curated tags with finer SP
  psychology, scene, position, tool, aftercare, and practice-intent groups.
- Add per-group selection modes: single-select for intensity, role, and
  practice frequency; multi-select with per-group caps for the remaining
  groups.
- Raise the global interest selection limit from 12 to 20 and validate
  per-group limits on both client and server.
- Seed the expanded Discourse tags for existing sites via migration.

## 1.5.1 — 2026-07-31

- Fix join-notification checkbox layout: setup input styles no longer leak into
  the notification fieldset, restoring horizontal label alignment.

## 1.5.0 — 2026-07-30

- Add a response-first member lobby that highlights privacy-respecting online
  members and recently active contributors, with direct chat or message
  actions.
- Expand city discovery into a regional network with active and growing city
  directories, radius previews, city groups, and automatic bounded radius
  expansion.
- Add public local-topic recommendations and creation links without exposing
  precise coordinates or unreadable discussions.
- Replace the monthly nearby-member digest with an independent weekly nearby
  notification preference and route those notifications back to Local Friends.
- Add city-join timestamps, nearby notification preferences, regional
  engagement metrics, responsive layouts, and request, job, QUnit, and
  Playwright coverage.
- Preserve the v1.4 community discovery, interest recommendation, and practice
  invitation experiences while integrating the regional and activity-focused
  discovery flow.

## 1.4.0 — 2026-07-30

- Add a persistent homepage Community Discovery panel with three discussions,
  three members, and two interest entrances, plus refresh and per-card
  dismissal controls.
- Rank discussions for participation using explicit interest, recent behavior,
  reply opportunity, freshness, relationship bridge, new-member, and
  exploration signals; penalize already-read/replied, stale, and
  same-author-concentrated results.
- Reserve the five-topic mix for three high-relevance results, a fresh
  discussion awaiting a response, and an adjacent-interest exploration when
  eligible candidates exist.
- Rotate bounded top-ranked candidate pools on refresh and penalize discussions
  with substantial prior reading time without storing target-level exposure
  history.
- Explain the immediate action on every card and link adjacent exploration
  back to the selected interest that caused it.
- Suppress exact active-member counts on interest entrances below the existing
  aggregate privacy threshold.
- Record target-free recommendation impressions and actions by surface,
  candidate source, rank bucket, algorithm version, and result bucket on both
  the homepage and interest page.
- Add aggregate impression-to-open, topic-open-to-24-hour-reply,
  member-to-related-topic, member-to-invite, impression-to-24-hour-reply, and
  seven-day public interaction rates, with the latter as the recommendation
  north-star metric.

## 1.3.0 — 2026-07-29

- Replace the recent-topic-derived interest list with a plugin-owned catalogue
  of 56 grouped SP interests.
- Add catalogue search and raise the selection range from 3–5 to 3–12.
- Recommend opted-in members from exact, aliased, and related private
  selections even when they have not posted in a matching topic.
- Map curated interests to viewer-visible public topics through exact tags,
  legacy tag aliases, and title keywords.
- Preserve each member's legacy selections and support up to 20
  administrator-supplied supplemental tags.
- Keep related-interest discovery separate from practice consent: invitations
  still require an exact shared tag and all existing safety gates.

## 1.2.0 — 2026-07-28

- Add strictly one-to-one practice invitations from recommendations and public-interest profiles.
- Require a currently verifiable shared interest and enforce trust-level, daily-limit, PM-permission, ignore/mute, duplicate-pending, and recipient opt-out gates.
- Let recipients accept, decline, or ignore; accepting creates a PM containing exactly the sender and recipient.
- Add optional proposed time, optional 500-character note, localized preset copy, actionable notifications, inbox, sent history, and notification preference.
- Interpret proposed times in the sender's browser timezone and store the resulting UTC instant.
- Respect Discourse PM allowlists, recheck communication safety on acceptance, and preserve an immutable interest-name snapshot if a tag is later deleted.
- Import the last 90 days of legacy practice intents as private bookmarks requiring explicit reconfirmation without sending invites.
- Preserve every legacy mutual pair as notification-suppressed history, including pairs older than 90 days.

## 1.1.0 — 2026-07-26

- Add skippable interest onboarding for new and existing members.
- Recommend up to five visible topics and three opted-in, recently active contributors.
- Explain every recommendation using visible tags and public representative topics.
- Add private-by-default interests, optional profile display, opt-out, dismissal, editing, and full data clearing.
- Respect current tag permissions, hidden posts, muted categories/tags, and ignore/mute relationships in both directions.
- Add aggregate, privacy-safe onboarding, recommendation-open, seven-day public-interaction, and first-reply metrics.
- Handle catalogue changes safely during editing and provide explicit loading, error, empty, and disabled states.
