import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import PersonalDynamicsCard from "discourse/plugins/where-is-my-friends/discourse/components/personal-dynamics-card";
import PersonalDynamicsComposer from "discourse/plugins/where-is-my-friends/discourse/components/personal-dynamics-composer";
import { createClientTelemetry } from "discourse/plugins/where-is-my-friends/discourse/lib/client-telemetry";

export default class PersonalDynamicsPage extends Component {
  @service currentUser;

  @tracked dynamics = [];
  @tracked hasMore = false;
  @tracked beforeId = null;
  @tracked loading = true;
  @tracked loadingMore = false;
  @tracked error = null;
  telemetry = createClientTelemetry({
    surface: "profile",
    recommendationGroup: "dynamics",
  });

  constructor(owner, args) {
    super(owner, args);
    void this.load();
    void this.telemetry.record("dynamics_profile_viewed");
  }

  get isSelf() {
    return this.currentUser?.username === this.args.user?.username;
  }

  @action
  onPublished(dynamic) {
    this.dynamics = [
      dynamic,
      ...this.dynamics.filter((item) => item.id !== dynamic.id),
    ];
  }

  @action
  async loadMore() {
    if (this.loadingMore || !this.hasMore) {
      return;
    }

    this.loadingMore = true;
    await this.load(this.beforeId, true);
    this.loadingMore = false;
  }

  @action
  trackOpen() {
    void this.telemetry.record("dynamic_opened");
  }

  async load(beforeId = null, append = false) {
    if (!append) {
      this.loading = true;
    }
    this.error = null;
    try {
      const data = { username: this.args.user.username };
      if (beforeId) {
        data.before_id = beforeId;
      }
      const result = await ajax("/where-is-my-friends/dynamics.json", {
        data,
      });
      this.dynamics = append
        ? [...this.dynamics, ...(result.dynamics ?? [])]
        : (result.dynamics ?? []);
      this.hasMore = Boolean(result.has_more);
      this.beforeId = result.before_id;
    } catch {
      this.error = i18n("where_is_my_friends.dynamics.load_error");
    } finally {
      if (!append) {
        this.loading = false;
      }
    }
  }

  <template>
    <section class="personal-dynamics" data-test-personal-dynamics>
      <header class="personal-dynamics__header">
        <h2>{{i18n
            "where_is_my_friends.dynamics.title"
            username=@user.username
          }}</h2>
        <p>{{i18n "where_is_my_friends.dynamics.description"}}</p>
      </header>

      {{#if this.isSelf}}
        <PersonalDynamicsComposer @onPublished={{this.onPublished}} />
      {{/if}}

      {{#if this.error}}
        <p
          class="personal-dynamics__error"
          role="alert"
          data-test-personal-dynamics-error
        >{{this.error}}</p>
      {{/if}}

      {{#if this.loading}}
        <p role="status" data-test-personal-dynamics-loading>{{i18n
            "where_is_my_friends.dynamics.loading"
          }}</p>
      {{else if this.dynamics.length}}
        <div class="personal-dynamics__list">
          {{#each this.dynamics as |dynamic|}}
            <PersonalDynamicsCard
              @dynamic={{dynamic}}
              @onOpen={{this.trackOpen}}
            />
          {{/each}}
        </div>
        {{#if this.hasMore}}
          <DButton
            @action={{this.loadMore}}
            @label="where_is_my_friends.dynamics.load_older"
            @disabled={{this.loadingMore}}
            class="btn-default personal-dynamics__load-more"
            data-test-personal-dynamics-load-more
          />
        {{/if}}
      {{else}}
        <p class="personal-dynamics__empty" data-test-personal-dynamics-empty>
          {{i18n
            (if
              this.isSelf
              "where_is_my_friends.dynamics.empty_self"
              "where_is_my_friends.dynamics.empty_other"
            )
          }}
        </p>
      {{/if}}
    </section>
  </template>
}
