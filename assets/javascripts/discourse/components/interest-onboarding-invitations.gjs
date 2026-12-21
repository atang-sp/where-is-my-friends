import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { concat, fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { eq, or } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import UserTagProposeDialog from "./user-tag-propose-dialog";

const SAFETY_OPTIONS = Object.freeze([
  {
    key: "ssc_consensus",
    labelKey:
      "where_is_my_friends.practice_invitations.safety_items.ssc_consensus",
  },
  {
    key: "pure_practice",
    labelKey:
      "where_is_my_friends.practice_invitations.safety_items.pure_practice",
  },
  {
    key: "safeword_mechanism",
    labelKey:
      "where_is_my_friends.practice_invitations.safety_items.safeword_mechanism",
  },
  {
    key: "body_safety",
    labelKey:
      "where_is_my_friends.practice_invitations.safety_items.body_safety",
  },
  {
    key: "aftercare",
    labelKey: "where_is_my_friends.practice_invitations.safety_items.aftercare",
  },
  {
    key: "public_first_meet",
    labelKey:
      "where_is_my_friends.practice_invitations.safety_items.public_first_meet",
  },
]);

export default class InterestOnboardingInvitations extends Component {
  @service modal;
  @service siteSettings;

  @tracked proposedTagInvitationIds = [];

  safetyOptions = SAFETY_OPTIONS;

  hasProposedTag = (invitationId) => {
    return this.proposedTagInvitationIds.includes(invitationId);
  };

  get userTagsEnabled() {
    return Boolean(
      this.siteSettings.where_is_my_friends_enabled &&
      this.siteSettings.where_is_my_friends_user_tags_enabled
    );
  }

  @action
  openProposePartnerTag(invitation, username) {
    if (!this.userTagsEnabled || !username) {
      return;
    }

    this.modal.show(UserTagProposeDialog, {
      model: {
        username,
        onProposed: () => {
          this.proposedTagInvitationIds = [
            ...this.proposedTagInvitationIds,
            invitation.id,
          ];
        },
      },
    });
  }

  @action
  updateInterest(event) {
    this.args.on.changeDraft({ interestId: event.target.value });
  }

  @action
  updateProposedAt(event) {
    this.args.on.changeDraft({ proposedAt: event.target.value });
  }

  @action
  updateNote(event) {
    this.args.on.changeDraft({ note: event.target.value });
  }

  @action
  isSafetyChecked(key) {
    return (this.args.state.composer.safetyItems || []).includes(key);
  }

  @action
  toggleSafetyItem(key, event) {
    const current = this.args.state.composer.safetyItems || [];
    let updated;
    if (event.target.checked) {
      updated = [...new Set([...current, key])];
    } else {
      updated = current.filter((item) => item !== key);
    }
    this.args.on.changeDraft({ safetyItems: updated });
  }

  <template>
    {{#if @state.legacy.bookmarks.length}}
      <section class="interest-onboarding__legacy-bookmarks">
        <div>
          <p class="interest-onboarding__eyebrow">{{i18n
              "where_is_my_friends.legacy_practice_bookmarks.eyebrow"
            }}</p>
          <h2>{{i18n
              "where_is_my_friends.legacy_practice_bookmarks.title"
            }}</h2>
          <p>{{i18n
              "where_is_my_friends.legacy_practice_bookmarks.description"
            }}</p>
        </div>
        <div class="interest-onboarding__legacy-bookmark-list">
          {{#each @state.legacy.bookmarks as |bookmark|}}
            <article data-test-legacy-practice-bookmark={{bookmark.id}}>
              <div>
                <h3>@{{bookmark.target.username}}</h3>
                {{#if bookmark.mutual_history}}
                  <span>{{i18n
                      "where_is_my_friends.legacy_practice_bookmarks.mutual_history"
                    }}</span>
                {{/if}}
              </div>
              {{#if (eq bookmark.state "needs_reconfirmation")}}
                <p>{{i18n
                    "where_is_my_friends.legacy_practice_bookmarks.no_auto_invite"
                  }}</p>
                <div class="interest-onboarding__invitation-actions">
                  <DButton
                    @action={{fn @on.respond "legacy" bookmark "reconfirm"}}
                    @label="where_is_my_friends.legacy_practice_bookmarks.reconfirm"
                    @icon="check"
                    @disabled={{@state.busy}}
                    class="btn-primary"
                    data-test-reconfirm-legacy-practice={{bookmark.id}}
                  />
                  <DButton
                    @action={{fn @on.respond "legacy" bookmark "dismiss"}}
                    @label="where_is_my_friends.legacy_practice_bookmarks.dismiss"
                    @disabled={{@state.busy}}
                    class="btn-flat"
                    data-test-dismiss-legacy-practice={{bookmark.id}}
                  />
                </div>
              {{else}}
                <span class="interest-onboarding__invitation-status">
                  {{i18n
                    (concat
                      "where_is_my_friends.legacy_practice_bookmarks.status."
                      bookmark.state
                    )
                  }}
                </span>
              {{/if}}
            </article>
          {{/each}}
        </div>
      </section>
    {{/if}}

    {{#if @state.composer.target}}
      <section
        class="interest-onboarding__invitation-form"
        data-test-practice-invitation-form
      >
        <div>
          <p class="interest-onboarding__eyebrow">{{i18n
              "where_is_my_friends.practice_invitations.eyebrow"
            }}</p>
          <h2>{{i18n
              "where_is_my_friends.practice_invitations.form_title"
              username=@state.composer.target.username
            }}</h2>
          <p>{{i18n
              "where_is_my_friends.practice_invitations.one_to_one_notice"
            }}</p>
        </div>

        <label>
          <span>{{i18n
              "where_is_my_friends.practice_invitations.interest"
            }}</span>
          <select
            value={{@state.composer.interestId}}
            data-test-practice-invitation-interest
            {{on "change" this.updateInterest}}
          >
            {{#each @state.composer.interests as |interest|}}
              <option value={{interest.id}}>{{interest.name}}</option>
            {{/each}}
          </select>
        </label>

        <label>
          <span>{{i18n
              "where_is_my_friends.practice_invitations.proposed_time"
            }}</span>
          <input
            type="datetime-local"
            value={{@state.composer.proposedAt}}
            data-test-practice-invitation-time
            {{on "input" this.updateProposedAt}}
          />
        </label>

        <label>
          <span>{{i18n "where_is_my_friends.practice_invitations.note"}}</span>
          <textarea
            maxlength="500"
            value={{@state.composer.note}}
            data-test-practice-invitation-note
            {{on "input" this.updateNote}}
          ></textarea>
        </label>

        <div
          class="interest-onboarding__safety-section"
          data-test-practice-invitation-safety-section
        >
          <div class="interest-onboarding__safety-header">
            <strong>{{i18n
                "where_is_my_friends.practice_invitations.safety_section_title"
              }}</strong>
            <p>{{i18n
                "where_is_my_friends.practice_invitations.safety_section_desc"
              }}</p>
          </div>
          <div class="interest-onboarding__safety-items">
            {{#each this.safetyOptions as |option|}}
              <label class="interest-onboarding__safety-item">
                <input
                  type="checkbox"
                  checked={{this.isSafetyChecked option.key}}
                  data-test-safety-item={{option.key}}
                  {{on "change" (fn this.toggleSafetyItem option.key)}}
                />
                <span>{{i18n option.labelKey}}</span>
              </label>
            {{/each}}
          </div>
        </div>

        <p
          class="interest-onboarding__invitation-preview"
          data-test-practice-invitation-preview
        >
          {{@state.composer.preview}}
        </p>

        <div class="interest-onboarding__form-actions">
          <DButton
            @action={{@on.send}}
            @label="where_is_my_friends.practice_invitations.send"
            @icon="paper-plane"
            @disabled={{@state.busy}}
            class="btn-primary"
            data-test-send-practice-invitation
          />
          <DButton
            @action={{@on.close}}
            @label="where_is_my_friends.practice_invitations.cancel"
            @disabled={{@state.busy}}
            class="btn-flat"
            data-test-cancel-practice-invitation
          />
        </div>
      </section>
    {{/if}}

    {{#if @state.inbox.incoming.length}}
      <section class="interest-onboarding__invitations">
        <h2>{{i18n "where_is_my_friends.practice_invitations.incoming"}}</h2>
        <div class="interest-onboarding__invitation-list">
          {{#each @state.inbox.incoming as |invitation|}}
            <article data-test-incoming-invitation={{invitation.id}}>
              <h3>@{{invitation.sender.username}}</h3>
              <p>{{invitation.preset_message}}</p>
              {{#if invitation.safety_items.length}}
                <div
                  class="interest-onboarding__safety-badges"
                  data-test-incoming-safety-badges={{invitation.id}}
                >
                  <span class="interest-onboarding__safety-badges-title">{{i18n
                      "where_is_my_friends.practice_invitations.safety_badges_title"
                    }}</span>
                  <div class="interest-onboarding__safety-badges-list">
                    {{#each invitation.safety_items as |itemKey|}}
                      <span
                        class="interest-onboarding__safety-badge"
                        data-test-safety-badge={{itemKey}}
                      >
                        🛡️
                        {{i18n
                          (concat
                            "where_is_my_friends.practice_invitations.safety_items_short."
                            itemKey
                          )
                        }}
                      </span>
                    {{/each}}
                  </div>
                </div>
              {{/if}}
              {{#if invitation.proposed_at}}
                <p>{{i18n
                    "where_is_my_friends.practice_invitations.proposed_time_value"
                    time=invitation.proposed_at
                  }}</p>
              {{/if}}
              {{#if invitation.note}}
                <blockquote>{{invitation.note}}</blockquote>
              {{/if}}
              {{#if (eq invitation.status "pending")}}
                <div class="interest-onboarding__invitation-actions">
                  <DButton
                    @action={{fn @on.respond "invitation" invitation "accept"}}
                    @label="where_is_my_friends.practice_invitations.accept"
                    @icon="check"
                    @disabled={{@state.busy}}
                    class="btn-primary"
                    data-test-accept-practice-invitation={{invitation.id}}
                  />
                  <DButton
                    @action={{fn @on.respond "invitation" invitation "decline"}}
                    @label="where_is_my_friends.practice_invitations.decline"
                    @disabled={{@state.busy}}
                    class="btn-default"
                    data-test-decline-practice-invitation={{invitation.id}}
                  />
                  <DButton
                    @action={{fn @on.respond "invitation" invitation "ignore"}}
                    @label="where_is_my_friends.practice_invitations.ignore"
                    @disabled={{@state.busy}}
                    class="btn-flat"
                    data-test-ignore-practice-invitation={{invitation.id}}
                  />
                </div>
              {{else if (or invitation.conversation_url invitation.pm_url)}}
                <div class="interest-onboarding__invitation-actions">
                  <a
                    href={{or invitation.conversation_url invitation.pm_url}}
                    data-test-open-invitation-conversation={{invitation.id}}
                  >{{i18n
                      (if
                        invitation.chat_channel_id
                        "where_is_my_friends.practice_invitations.open_chat"
                        "where_is_my_friends.practice_invitations.open_pm"
                      )
                    }}</a>
                  {{#if invitation.completed_by_me}}
                    <span
                      class="interest-onboarding__invitation-status"
                      data-test-practice-completed={{invitation.id}}
                    >
                      {{i18n
                        (if
                          invitation.mutually_completed
                          "where_is_my_friends.practice_invitations.mutually_completed"
                          "where_is_my_friends.practice_invitations.completed_by_me"
                        )
                      }}
                    </span>
                    {{#if this.userTagsEnabled}}
                      {{#if invitation.mutually_completed}}
                        {{#if (this.hasProposedTag invitation.id)}}
                          <span
                            class="interest-onboarding__invitation-status"
                            data-test-invitation-partner-tag-proposed={{invitation.id}}
                          >
                            {{i18n
                              "where_is_my_friends.practice_invitations.partner_tag_proposed"
                            }}
                          </span>
                        {{else}}
                          <DButton
                            @action={{fn
                              this.openProposePartnerTag
                              invitation
                              invitation.sender.username
                            }}
                            @icon="tag"
                            @label="where_is_my_friends.practice_invitations.propose_partner_tag"
                            class="btn-flat btn-small"
                            data-test-invitation-propose-partner-tag={{invitation.id}}
                          />
                        {{/if}}
                      {{/if}}
                    {{/if}}
                  {{else}}
                    <DButton
                      @action={{fn
                        @on.respond
                        "invitation"
                        invitation
                        "complete"
                      }}
                      @label="where_is_my_friends.practice_invitations.complete_action"
                      @icon="circle-check"
                      @disabled={{@state.busy}}
                      class="btn-default btn-small"
                      data-test-complete-practice-invitation={{invitation.id}}
                    />
                  {{/if}}
                </div>
              {{else}}
                <span class="interest-onboarding__invitation-status">
                  {{i18n
                    (concat
                      "where_is_my_friends.practice_invitations.status."
                      invitation.status
                    )
                  }}
                </span>
              {{/if}}
            </article>
          {{/each}}
        </div>
      </section>
    {{/if}}

    {{#if @state.inbox.outgoing.length}}
      <details class="interest-onboarding__outgoing-invitations">
        <summary>{{i18n
            "where_is_my_friends.practice_invitations.outgoing"
          }}</summary>
        {{#each @state.inbox.outgoing as |invitation|}}
          <p data-test-outgoing-invitation={{invitation.id}}>
            @{{invitation.recipient.username}}
            ·
            {{invitation.interest.name}}
            ·
            {{i18n
              (concat
                "where_is_my_friends.practice_invitations.status."
                invitation.status
              )
            }}
            {{#if (eq invitation.status "pending")}}
              <DButton
                @action={{fn @on.respond "invitation" invitation "cancel"}}
                @label="where_is_my_friends.practice_invitations.withdraw"
                @disabled={{@state.busy}}
                class="btn-flat btn-small"
                data-test-cancel-practice-invitation={{invitation.id}}
              />
            {{else if (or invitation.conversation_url invitation.pm_url)}}
              <a
                href={{or invitation.conversation_url invitation.pm_url}}
              >{{i18n
                  (if
                    invitation.chat_channel_id
                    "where_is_my_friends.practice_invitations.open_chat"
                    "where_is_my_friends.practice_invitations.open_pm"
                  )
                }}</a>
              {{#if invitation.completed_by_me}}
                <span
                  class="interest-onboarding__invitation-status"
                  data-test-practice-completed={{invitation.id}}
                >
                  {{i18n
                    (if
                      invitation.mutually_completed
                      "where_is_my_friends.practice_invitations.mutually_completed"
                      "where_is_my_friends.practice_invitations.completed_by_me"
                    )
                  }}
                </span>
                {{#if this.userTagsEnabled}}
                  {{#if invitation.mutually_completed}}
                    {{#if (this.hasProposedTag invitation.id)}}
                      <span
                        class="interest-onboarding__invitation-status"
                        data-test-invitation-partner-tag-proposed={{invitation.id}}
                      >
                        {{i18n
                          "where_is_my_friends.practice_invitations.partner_tag_proposed"
                        }}
                      </span>
                    {{else}}
                      <DButton
                        @action={{fn
                          this.openProposePartnerTag
                          invitation
                          invitation.recipient.username
                        }}
                        @icon="tag"
                        @label="where_is_my_friends.practice_invitations.propose_partner_tag"
                        class="btn-flat btn-small"
                        data-test-invitation-propose-partner-tag={{invitation.id}}
                      />
                    {{/if}}
                  {{/if}}
                {{/if}}
              {{else}}
                <DButton
                  @action={{fn @on.respond "invitation" invitation "complete"}}
                  @label="where_is_my_friends.practice_invitations.complete_action"
                  @icon="circle-check"
                  @disabled={{@state.busy}}
                  class="btn-flat btn-small"
                  data-test-complete-practice-invitation={{invitation.id}}
                />
              {{/if}}
            {{/if}}
          </p>
        {{/each}}
      </details>
    {{/if}}
  </template>
}
