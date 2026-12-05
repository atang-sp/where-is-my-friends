import Component from "@glimmer/component";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import CommunityMemberCard from "./community-member-card";
import LocalTopicsPanel from "./local-topics-panel";

const AttributeFilters = <template>
  <div
    class="where-is-my-friends__attribute-filters"
    data-test-attribute-filters
  >
    {{#each @discovery.filterGroups as |group|}}
      <div
        class="where-is-my-friends__filter-group"
        data-test-filter-group={{group.key}}
      >
        <span class="where-is-my-friends__filter-label">{{group.name}}</span>
        <div
          class="where-is-my-friends__filter-options"
          role="group"
          aria-label={{group.name}}
        >
          {{#each group.buttons as |btn|}}
            <DButton
              @action={{fn @onChangeFilter group.key btn.value}}
              @translatedLabel={{btn.label}}
              @disabled={{@loading}}
              aria-pressed={{if btn.selected "true" "false"}}
              class={{if btn.selected "btn-primary" "btn-flat"}}
              data-test-filter-option={{if btn.value btn.value "all"}}
            />
          {{/each}}
        </div>
      </div>
    {{/each}}
    {{#if @discovery.hasMutualIntentCandidates}}
      <div class="where-is-my-friends__filter-group">
        <span class="where-is-my-friends__filter-label">{{i18n
            "where_is_my_friends.mutual_intent_filter"
          }}</span>
        <div class="where-is-my-friends__filter-options">
          <DButton
            @action={{fn
              @onChangeFilter
              "__mutual_only"
              (not @discovery.mutualOnly)
            }}
            @label="where_is_my_friends.mutual_intent_only"
            @icon="sparkles"
            @disabled={{@loading}}
            aria-pressed={{if @discovery.mutualOnly "true" "false"}}
            class={{if @discovery.mutualOnly "btn-primary" "btn-flat"}}
            data-test-mutual-intent-filter
          />
        </div>
      </div>
    {{/if}}
  </div>
</template>;

export default class WhereIsMyFriendsResultsPanel extends Component {
  @action
  updateMemberFilter(event) {
    this.args.on.setMemberFilter(event.target.value);
  }

  @action
  clearMemberFilter() {
    this.args.on.setMemberFilter("");
  }

  <template>
    <section
      class="where-is-my-friends__location-summary"
      data-test-location-mode={{@state.location.value.discovery_mode}}
    >
      <div>
        <span>{{i18n "where_is_my_friends.your_city"}}</span>
        <strong>{{@state.location.value.city}}</strong>
      </div>
      <div
        class="where-is-my-friends__radius"
        role="group"
        aria-label={{i18n "where_is_my_friends.discovery_radius"}}
        data-test-discovery-radius
      >
        <span>{{i18n "where_is_my_friends.discovery_radius"}}</span>
        {{#each @state.location.radiusButtons as |option|}}
          <DButton
            @action={{fn @on.changeRadius option.radius}}
            @translatedLabel={{option.label}}
            @disabled={{@state.status.loading}}
            aria-pressed={{if option.selected "true" "false"}}
            class={{if option.selected "btn-primary" "btn-flat"}}
            data-test-discovery-radius-option={{option.radius}}
          />
        {{/each}}
      </div>
      <details
        class="where-is-my-friends__location-settings"
        data-test-location-settings
      >
        <summary class="btn btn-flat" data-test-location-settings-toggle>{{i18n
            "where_is_my_friends.location_settings"
          }}</summary>
        <div class="where-is-my-friends__location-actions">
          {{#if @state.location.virtualEnabled}}
            <DButton
              @action={{fn @on.manageLocation "advanced"}}
              @label="where_is_my_friends.advanced_location"
              @icon="map-location-dot"
              @disabled={{@state.status.loading}}
              class="btn-flat"
              data-test-advanced-location
            />
          {{/if}}
          <DButton
            @action={{fn @on.manageLocation "edit"}}
            @label="where_is_my_friends.update_city"
            @icon="pencil"
            @disabled={{@state.status.loading}}
            class="btn-flat"
            data-test-update-location
          />
          <DButton
            @action={{fn @on.manageLocation "remove"}}
            @label="where_is_my_friends.remove_location"
            @icon="trash-can"
            @disabled={{@state.status.loading}}
            class="btn-danger"
            data-test-remove-location
          />
        </div>
      </details>
    </section>

    {{#if @state.location.gpsFallback}}
      <p class="alert alert-info" data-test-gps-fallback>{{i18n
          "where_is_my_friends.gps_city_fallback"
        }}</p>
    {{/if}}

    {{#if @state.status.loading}}
      <div class="where-is-my-friends__loading" role="status">
        {{i18n "where_is_my_friends.loading_results"}}
      </div>
      <div class="where-is-my-friends__skeleton-grid" aria-hidden="true">
        <article data-test-result-skeleton></article>
        <article data-test-result-skeleton></article>
        <article data-test-result-skeleton></article>
      </div>
    {{else if @state.status.hasUsers}}
      {{#if @state.status.resultsLimited}}
        <p class="alert alert-info" data-test-results-limited>{{i18n
            "where_is_my_friends.results_limited"
          }}</p>
      {{/if}}
      <section class="where-is-my-friends__results">
        {{#if @state.status.expandedRadius}}
          <p class="alert alert-info" data-test-expanded-radius>
            {{i18n
              "where_is_my_friends.expanded_radius_notice"
              original_radius=@state.status.originalRadiusKm
              expanded_radius=@state.status.expandedRadiusKm
            }}
          </p>
        {{/if}}
        {{#if @state.status.mutualIntentFallback}}
          <p class="alert alert-info" data-test-mutual-intent-fallback>
            {{i18n "where_is_my_friends.mutual_intent_fallback_notice"}}
          </p>
        {{/if}}
        <div class="where-is-my-friends__results-heading">
          <h2 data-test-results-summary>{{@state.status.summary}}</h2>
        </div>
        {{#if @state.discovery.hasFilterableFields}}
          <AttributeFilters
            @discovery={{@state.discovery}}
            @loading={{@state.status.loading}}
            @onChangeFilter={{@on.changeFilter}}
          />
        {{/if}}
        {{#if @state.discovery.showMemberFilter}}
          <label class="where-is-my-friends__filter">
            <span>{{i18n "where_is_my_friends.filter_members"}}</span>
            <input
              type="search"
              value={{@state.discovery.memberFilter}}
              aria-label={{i18n "where_is_my_friends.filter_members"}}
              placeholder={{i18n
                "where_is_my_friends.filter_members_placeholder"
              }}
              data-test-member-filter
              {{on "input" this.updateMemberFilter}}
            />
          </label>
        {{/if}}
        {{#if @state.discovery.memberFilter}}
          {{#unless @state.status.hasVisibleUsers}}
            <section
              class="where-is-my-friends__empty"
              data-test-member-filter-empty
            >
              <p>{{i18n "where_is_my_friends.no_results_with_filters"}}</p>
              <DButton
                @action={{this.clearMemberFilter}}
                @label="where_is_my_friends.clear_filters"
                data-test-clear-member-filter
              />
            </section>
          {{/unless}}
        {{/if}}
        {{#each @state.discovery.cityGroups as |group|}}
          <section
            class="where-is-my-friends__city-group"
            data-test-city-group={{group.city_key}}
          >
            {{#unless group.synthetic}}
              <div class="where-is-my-friends__city-group-heading">
                <h3>{{group.heading_label}}</h3>
                <span>{{group.counts_label}}</span>
              </div>
            {{/unless}}
            <div class="where-is-my-friends__user-grid">
              {{#each group.users as |user|}}
                <CommunityMemberCard
                  @user={{user}}
                  @onConnect={{@on.connect}}
                  @chatEnabled={{@state.discovery.chatEnabled}}
                />
              {{/each}}
            </div>
          </section>
        {{/each}}
        <p
          class="where-is-my-friends__presence-note"
          data-test-presence-note
        >{{i18n "where_is_my_friends.presence_privacy_note"}}</p>
      </section>
    {{else if @state.status.isLimited}}
      <section class="where-is-my-friends__empty" data-test-limited-state>
        <h2>{{i18n "where_is_my_friends.results_limited_title"}}</h2>
        <p>{{i18n "where_is_my_friends.results_limited"}}</p>
      </section>
    {{else if @state.status.isEmpty}}
      {{#if @state.discovery.hasFilterableFields}}
        {{#if @state.discovery.hasActiveFilters}}
          <AttributeFilters
            @discovery={{@state.discovery}}
            @loading={{@state.status.loading}}
            @onChangeFilter={{@on.changeFilter}}
          />
        {{/if}}
      {{/if}}
      <section class="where-is-my-friends__empty" data-test-empty-state>
        {{#if @state.discovery.hasActiveFilters}}
          <div class="alert alert-info" data-test-filter-empty-hint>
            <span>{{i18n "where_is_my_friends.no_results_with_filters"}}</span>
            <DButton
              @action={{fn @on.changeFilter "__reset" null}}
              @label="where_is_my_friends.clear_filters"
              class="btn-default btn-small"
              data-test-clear-filters
            />
          </div>
        {{/if}}
        <h2>{{i18n
            "where_is_my_friends.empty_title"
            city=@state.location.value.city
          }}</h2>
        <p>{{@state.empty.participantProof}}</p>
        <p>{{i18n
            "where_is_my_friends.global_stats_pioneer"
            city=@state.location.value.city
          }}</p>
        {{#if @state.empty.nearbyCityCountSuppressed}}
          <p
            class="where-is-my-friends__nearby-count"
            data-test-nearby-city-count
          >{{i18n "where_is_my_friends.empty_nearby_count_suppressed"}}</p>
        {{else if @state.empty.nearbyCityCount}}
          <p
            class="where-is-my-friends__nearby-count"
            data-test-nearby-city-count
          >{{i18n
              "where_is_my_friends.empty_nearby_count"
              count=@state.empty.nearbyCityCount
            }}</p>
        {{/if}}
        <label
          class="where-is-my-friends__notify-toggle"
          data-test-notify-toggle
        >
          <input
            type="checkbox"
            checked={{@state.empty.notifyCity}}
            {{on "change" @on.toggleCityNotifications}}
          />
          {{i18n
            "where_is_my_friends.empty_notify_prompt"
            city=@state.location.value.city
          }}
        </label>
        <DButton
          @action={{@on.copyInvite}}
          @label="where_is_my_friends.copy_invite"
          @icon="link"
          class="btn"
          data-test-copy-invite
        />
        {{#if @state.empty.inviteFeedback}}
          <p
            role="status"
            data-test-invite-feedback
          >{{@state.empty.inviteFeedback}}</p>
        {{/if}}
        <p data-test-empty-invitation>{{i18n
            "where_is_my_friends.empty_invitation"
          }}</p>
      </section>
    {{/if}}
    <aside class="where-is-my-friends__safety" data-test-safety-tip>
      <strong>{{i18n "where_is_my_friends.safety_title"}}</strong>
      <span>{{i18n "where_is_my_friends.safety_copy"}}</span>
    </aside>
    <LocalTopicsPanel
      @actionUrl={{@state.localTopic.actionUrl}}
      @city={{@state.localTopic.city}}
      @compose={{@state.localTopic.compose}}
      @onAction={{if
        @state.localTopic.compose
        @on.composeLocalTopic
        @on.openLocalTopic
      }}
    />
    {{#if @state.localTopic.compose}}
      <a
        class="btn btn-default"
        href={{@state.localTopic.searchUrl}}
        data-test-browse-local-topics
        {{on "click" @on.openLocalTopic}}
      >{{i18n "where_is_my_friends.browse_local_topics"}}</a>
    {{/if}}
  </template>
}
