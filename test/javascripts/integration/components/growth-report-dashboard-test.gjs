import { render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import GrowthReportDashboard from "discourse/plugins/where-is-my-friends/discourse/components/growth-report-dashboard";

module("Integration | Component | growth-report-dashboard", function (hooks) {
  setupRenderingTest(hooks);

  test("renders summary sections, privacy mask notice, and daily trends", async function (assert) {
    const initialStats = {
      window_days: 30,
      chat_dm_enabled: false,
      locations: { active: { total: 42 } },
      funnel: {
        unique_page_visitors: 18,
        setup_completion_rate: 0.5,
        profile_conversion_rate: 0.35,
        message_conversion_rate: 0.15,
        first_connection: { dismissal_rate: 0.25 },
        practice_invitation_pm_fallback_events: 2,
        interest_onboarding_completion_rate: 0.4,
        recommendation_open_rate: 0.25,
        recommendation_actions: { expanded_users: 6 },
      },
      connections: {
        privacy_threshold: 3,
        by_source: {
          native: {
            limited: true,
            window: { state_breakdown: { limited: true } },
            response_cohort_7d: { limited: true },
            reciprocal_conversation_7d: { limited: true },
            completion_metrics: { limited: true },
            channel_delivery: { limited: true },
          },
        },
      },
      dynamics: {
        supply: { dynamics_created: 5, unique_non_staff_authors: 4 },
        replies: { seven_day_reply_rate: 0.4 },
        homepage: { open_rate: 0.2 },
        seven_day_return: { publishers: { return_rate: 0.5 } },
      },
      content_supply: {
        human_topics_created: 7,
        seven_day_human_response_rate: 0.7143,
      },
      retention: {
        active_users: { wau: 120, mau: 736, stickiness: 0.1234 },
        contributors: { contributor_rate: 0.0543 },
        new_users: {
          signups_in_window: 88,
          d7: { limited: false, return_rate: 0.375 },
          d30: { limited: true, return_rate: null },
          first_contribution_7d: { limited: false, contribution_rate: 0.125 },
        },
      },
      content_coverage: {
        scopes: {
          public: { topics_created: 11 },
          members: { topics_created: 29 },
        },
        community: {
          replies: 412,
          unique_repliers: 57,
          replies_on_older_topics: 300,
          author_follow_up_posts: 64,
        },
        public_share: { topics: 0.275 },
      },
      published_pages: {
        public_pages_total: 2,
        anonymous_views: 145,
        member_views: 31,
        unlock_cta_clicks: 19,
        discussion_cta_clicks: 7,
      },
      daily: [
        {
          date: "2026-11-28",
          active_users: 97,
          recommendation_panel_expanded_users: 2,
          recommendation_exposed_users: 10,
          recommendation_openers: 3,
          local_callout_viewers: 12,
          local_callout_openers: 4,
          local_callout_location_savers: 1,
          public_topics_created: 2,
          topics_receiving_human_response: 1,
        },
      ],
    };

    await render(
      <template>
        <GrowthReportDashboard @initialStats={{initialStats}} />
      </template>
    );

    assert.dom("[data-test-growth-report]").exists();
    assert.dom("[data-test-growth-window='30']").hasClass("btn-primary");
    assert.dom(".growth-report-dashboard__privacy-note").includesText("3");
    assert.dom("[data-test-chat-dm-degraded-notice]").includesText("2");
    assert
      .dom("[data-test-growth-section='local']")
      .includesText("42")
      .includesText("50.0%")
      .includesText("25.0%");
    assert
      .dom("[data-test-growth-section='invitations']")
      .includesText("Masked (< threshold)");
    assert.dom("[data-test-growth-section='dynamics']").includesText("40.0%");
    assert
      .dom("[data-test-growth-section='recommendations']")
      .includesText("71.4%");
    assert
      .dom("[data-test-growth-section='retention']")
      .includesText("736")
      .includesText("12.3%")
      .includesText("37.5%")
      .includesText("12.5%")
      .includesText("Masked (< threshold)");
    assert
      .dom("[data-test-growth-section='coverage']")
      .includesText("29")
      .includesText("27.5%")
      .includesText("412")
      .includesText("64");
    assert
      .dom("[data-test-growth-section='published_pages']")
      .includesText("145")
      .includesText("19")
      .includesText("7");
    assert
      .dom(".growth-report-dashboard__table tbody tr")
      .includesText("2026-11-28")
      .includesText("97");
  });

  test("shows an explicit empty state when daily rows are absent", async function (assert) {
    const initialStats = {
      window_days: 7,
      daily: [],
    };

    await render(
      <template>
        <GrowthReportDashboard @initialStats={{initialStats}} />
      </template>
    );

    assert.dom("[data-test-growth-window='7']").hasClass("btn-primary");
    assert.dom(".growth-report-dashboard__empty").exists();
  });

  test("renders unmasked session completion rate and PM fallback rate without degraded warning when healthy", async function (assert) {
    const initialStats = {
      window_days: 30,
      chat_dm_enabled: true,
      funnel: {
        practice_invitation_pm_fallback_events: 0,
      },
      connections: {
        privacy_threshold: 3,
        by_source: {
          native: {
            limited: false,
            window: {
              invitations_sent: 10,
              unique_senders: 6,
              state_breakdown: { limited: false, accepted: 5 },
            },
            response_cohort_7d: { limited: false, response_rate_7d: 0.8 },
            reciprocal_conversation_7d: {
              limited: false,
              reciprocal_conversation_rate_7d: 0.6,
            },
            completion_metrics: { limited: false, completion_rate: 0.4 },
            channel_delivery: { limited: false, pm_fallback_rate: 0.2 },
          },
        },
      },
      daily: [],
    };

    await render(
      <template>
        <GrowthReportDashboard @initialStats={{initialStats}} />
      </template>
    );

    assert.dom("[data-test-chat-dm-degraded-notice]").doesNotExist();
    assert
      .dom("[data-test-growth-section='invitations']")
      .includesText("40.0%")
      .includesText("20.0%");
  });
});
