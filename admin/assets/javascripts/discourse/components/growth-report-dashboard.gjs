import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import { i18n } from "discourse-i18n";

const WINDOW_OPTIONS = [7, 30, 90];

function formatCount(value) {
  return typeof value === "number" && !Number.isNaN(value) ? value : 0;
}

function formatPercent(rate) {
  if (typeof rate !== "number" || Number.isNaN(rate)) {
    return "—";
  }
  return `${(rate * 100).toFixed(1)}%`;
}

function maskedPercent(block, key) {
  if (block?.limited) {
    return i18n("where_is_my_friends.admin.growth.limited_value");
  }
  return formatPercent(block?.[key]);
}

function metric(key, value) {
  return {
    label: i18n(`where_is_my_friends.admin.growth.metrics.${key}`),
    value,
  };
}

export default class GrowthReportDashboard extends Component {
  @tracked loadedStats = null;
  @tracked loadingDays = null;

  windowOptions = WINDOW_OPTIONS;

  get stats() {
    return this.loadedStats ?? this.args.initialStats ?? {};
  }

  get selectedDays() {
    return this.stats.window_days ?? 30;
  }

  get privacyThreshold() {
    return this.stats.connections?.privacy_threshold ?? 3;
  }

  get nativeConnections() {
    return this.stats.connections?.by_source?.native ?? {};
  }

  get nativeLimited() {
    const native = this.nativeConnections;
    return Boolean(
      native.limited ||
      native.window?.state_breakdown?.limited ||
      native.response_cohort_7d?.limited ||
      native.reciprocal_conversation_7d?.limited ||
      native.completion_metrics?.limited ||
      native.channel_delivery?.limited
    );
  }

  get chatDmDegraded() {
    return (
      this.stats.chat_dm_enabled === false ||
      (this.stats.funnel?.practice_invitation_pm_fallback_events ?? 0) > 0
    );
  }

  get pmFallbackEventsCount() {
    return formatCount(
      this.stats.funnel?.practice_invitation_pm_fallback_events
    );
  }

  get dailyRows() {
    return [...(this.stats.daily ?? [])].reverse();
  }

  get summarySections() {
    const stats = this.stats;
    const funnel = stats.funnel ?? {};
    const dynamics = stats.dynamics ?? {};
    const contentSupply = stats.content_supply ?? {};
    const native = this.nativeConnections;
    const nativeWindow = native.window ?? {};
    const breakdown = nativeWindow.state_breakdown ?? {};
    const cohort = native.response_cohort_7d ?? {};
    const reciprocal = native.reciprocal_conversation_7d ?? {};
    const completion = native.completion_metrics ?? {};
    const channelDelivery = native.channel_delivery ?? {};
    const activeLocations = stats.locations?.active?.total ?? stats.active ?? 0;
    const retention = stats.retention ?? {};
    const activeUsers = retention.active_users ?? {};
    const contributors = retention.contributors ?? {};
    const newUsers = retention.new_users ?? {};
    const coverage = stats.content_coverage ?? {};
    const coverageScopes = coverage.scopes ?? {};
    const community = coverage.community ?? {};
    const publishedPages = stats.published_pages ?? {};

    return [
      {
        key: "retention",
        title: i18n("where_is_my_friends.admin.growth.sections.retention"),
        items: [
          metric("wau", formatCount(activeUsers.wau)),
          metric("mau", formatCount(activeUsers.mau)),
          metric("stickiness", formatPercent(activeUsers.stickiness)),
          metric(
            "contributor_rate",
            formatPercent(contributors.contributor_rate)
          ),
          metric("signups_in_window", formatCount(newUsers.signups_in_window)),
          metric("d7_return_rate", maskedPercent(newUsers.d7, "return_rate")),
          metric("d30_return_rate", maskedPercent(newUsers.d30, "return_rate")),
          metric(
            "first_contribution_rate_7d",
            maskedPercent(newUsers.first_contribution_7d, "contribution_rate")
          ),
        ],
      },
      {
        key: "coverage",
        title: i18n("where_is_my_friends.admin.growth.sections.coverage"),
        items: [
          metric(
            "public_topics_created",
            formatCount(coverageScopes.public?.topics_created)
          ),
          metric(
            "members_topics_created",
            formatCount(coverageScopes.members?.topics_created)
          ),
          metric(
            "public_topic_share",
            formatPercent(coverage.public_share?.topics)
          ),
          metric("community_replies", formatCount(community.replies)),
          metric(
            "community_unique_repliers",
            formatCount(community.unique_repliers)
          ),
          metric(
            "older_topic_replies",
            formatCount(community.replies_on_older_topics)
          ),
          metric(
            "author_follow_up_posts",
            formatCount(community.author_follow_up_posts)
          ),
        ],
      },
      {
        key: "published_pages",
        title: i18n(
          "where_is_my_friends.admin.growth.sections.published_pages"
        ),
        items: [
          metric(
            "published_pages_total",
            formatCount(publishedPages.public_pages_total)
          ),
          metric(
            "published_page_anon_views",
            formatCount(publishedPages.anonymous_views)
          ),
          metric(
            "published_page_member_views",
            formatCount(publishedPages.member_views)
          ),
          metric(
            "published_page_unlock_clicks",
            formatCount(publishedPages.unlock_cta_clicks)
          ),
          metric(
            "published_page_discussion_clicks",
            formatCount(publishedPages.discussion_cta_clicks)
          ),
        ],
      },
      {
        key: "local",
        title: i18n("where_is_my_friends.admin.growth.sections.local"),
        items: [
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.discoverable_users"
            ),
            value: formatCount(activeLocations),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.unique_visitors"
            ),
            value: formatCount(funnel.unique_page_visitors),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.setup_completion_rate"
            ),
            value: formatPercent(funnel.setup_completion_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.profile_conversion_rate"
            ),
            value: formatPercent(funnel.profile_conversion_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.message_conversion_rate"
            ),
            value: formatPercent(funnel.message_conversion_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.first_connection_dismissal_rate"
            ),
            value: formatPercent(funnel.first_connection?.dismissal_rate),
          },
        ],
      },
      {
        key: "invitations",
        title: i18n("where_is_my_friends.admin.growth.sections.invitations"),
        items: [
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.invitations_sent"
            ),
            value: native.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatCount(nativeWindow.invitations_sent),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.unique_senders"
            ),
            value: native.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatCount(nativeWindow.unique_senders),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.accepted_count"
            ),
            value: breakdown.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatCount(breakdown.accepted),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.response_rate_7d"
            ),
            value: cohort.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatPercent(cohort.response_rate_7d),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.reciprocal_rate_7d"
            ),
            value: reciprocal.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatPercent(reciprocal.reciprocal_conversation_rate_7d),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.completion_rate"
            ),
            value: completion.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatPercent(completion.completion_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.pm_fallback_rate"
            ),
            value: channelDelivery.limited
              ? i18n("where_is_my_friends.admin.growth.limited_value")
              : formatPercent(channelDelivery.pm_fallback_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.pm_fallback_events"
            ),
            value: this.pmFallbackEventsCount,
          },
        ],
      },
      {
        key: "dynamics",
        title: i18n("where_is_my_friends.admin.growth.sections.dynamics"),
        items: [
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.dynamics_created"
            ),
            value: formatCount(dynamics.supply?.dynamics_created),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.unique_dynamic_authors"
            ),
            value: formatCount(dynamics.supply?.unique_non_staff_authors),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.dynamic_reply_rate_7d"
            ),
            value: formatPercent(dynamics.replies?.seven_day_reply_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.homepage_dynamic_open_rate"
            ),
            value: formatPercent(dynamics.homepage?.open_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.publisher_return_rate_7d"
            ),
            value: formatPercent(
              dynamics.seven_day_return?.publishers?.return_rate
            ),
          },
        ],
      },
      {
        key: "recommendations",
        title: i18n(
          "where_is_my_friends.admin.growth.sections.recommendations"
        ),
        items: [
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.onboarding_completion_rate"
            ),
            value: formatPercent(funnel.interest_onboarding_completion_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.recommendation_expanded_users"
            ),
            value: formatCount(funnel.recommendation_actions?.expanded_users),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.recommendation_open_rate"
            ),
            value: formatPercent(funnel.recommendation_open_rate),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.human_topics_created"
            ),
            value: formatCount(contentSupply.human_topics_created),
          },
          {
            label: i18n(
              "where_is_my_friends.admin.growth.metrics.topic_reply_rate_7d"
            ),
            value: formatPercent(contentSupply.seven_day_human_response_rate),
          },
        ],
      },
    ];
  }

  @action
  async selectWindow(days) {
    if (this.loadingDays === days) {
      return;
    }

    this.loadingDays = days;
    try {
      this.loadedStats = await ajax(
        `/where-is-my-friends/debug-stats.json?days=${days}`
      );
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.loadingDays = null;
    }
  }

  <template>
    <section
      class="admin-detail growth-report-dashboard"
      data-test-growth-report
    >
      <DPageSubheader
        @titleLabel={{i18n "where_is_my_friends.admin.growth.title"}}
        @descriptionLabel={{i18n
          "where_is_my_friends.admin.growth.description"
        }}
      />

      <div class="growth-report-dashboard__controls">
        <div
          class="growth-report-dashboard__windows"
          role="group"
          aria-label={{i18n "where_is_my_friends.admin.growth.window_label"}}
        >
          {{#each this.windowOptions as |days|}}
            <DButton
              @action={{fn this.selectWindow days}}
              @translatedLabel={{i18n
                "where_is_my_friends.admin.growth.days_option"
                days=days
              }}
              @isLoading={{eq this.loadingDays days}}
              class={{if
                (eq this.selectedDays days)
                "btn-primary"
                "btn-default"
              }}
              data-test-growth-window={{days}}
            />
          {{/each}}
        </div>

        {{#if this.nativeLimited}}
          <p class="growth-report-dashboard__privacy-note">
            {{i18n
              "where_is_my_friends.admin.growth.privacy_notice"
              threshold=this.privacyThreshold
            }}
          </p>
        {{/if}}

        {{#if this.chatDmDegraded}}
          <p
            class="alert alert-warning growth-report-dashboard__chat-warning"
            data-test-chat-dm-degraded-notice
          >
            {{i18n
              "where_is_my_friends.admin.growth.chat_dm_degraded_notice"
              count=this.pmFallbackEventsCount
            }}
          </p>
        {{/if}}
      </div>

      <div class="growth-report-dashboard__grid">
        {{#each this.summarySections as |section|}}
          <article
            class="growth-report-dashboard__card"
            data-test-growth-section={{section.key}}
          >
            <h3>{{section.title}}</h3>
            <dl class="growth-report-dashboard__metrics">
              {{#each section.items as |item|}}
                <div class="growth-report-dashboard__metric-row">
                  <dt>{{item.label}}</dt>
                  <dd>{{item.value}}</dd>
                </div>
              {{/each}}
            </dl>
          </article>
        {{/each}}
      </div>

      <section class="growth-report-dashboard__daily">
        <h3>{{i18n "where_is_my_friends.admin.growth.daily_title"}}</h3>
        {{#if this.dailyRows.length}}
          <div class="growth-report-dashboard__table-wrap">
            <table class="growth-report-dashboard__table">
              <thead>
                <tr>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.date"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.active_users"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.panel_expanded"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.rec_exposed"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.rec_openers"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.callout_viewers"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.callout_openers"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.location_savers"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.public_topics"
                    }}</th>
                  <th>{{i18n
                      "where_is_my_friends.admin.growth.columns.topics_replied"
                    }}</th>
                </tr>
              </thead>
              <tbody>
                {{#each this.dailyRows as |row|}}
                  <tr>
                    <td>{{row.date}}</td>
                    <td>{{row.active_users}}</td>
                    <td>{{row.recommendation_panel_expanded_users}}</td>
                    <td>{{row.recommendation_exposed_users}}</td>
                    <td>{{row.recommendation_openers}}</td>
                    <td>{{row.local_callout_viewers}}</td>
                    <td>{{row.local_callout_openers}}</td>
                    <td>{{row.local_callout_location_savers}}</td>
                    <td>{{row.public_topics_created}}</td>
                    <td>{{row.topics_receiving_human_response}}</td>
                  </tr>
                {{/each}}
              </tbody>
            </table>
          </div>
        {{else}}
          <p class="growth-report-dashboard__empty">
            {{i18n "where_is_my_friends.admin.growth.empty_daily"}}
          </p>
        {{/if}}
      </section>
    </section>
  </template>
}
