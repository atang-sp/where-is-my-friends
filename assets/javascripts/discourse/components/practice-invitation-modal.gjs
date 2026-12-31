import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";
import { DEFAULT_SAFETY_ITEMS } from "discourse/plugins/where-is-my-friends/discourse/lib/invitation-inbox";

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

export default class PracticeInvitationModal extends Component {
  @service dialog;
  @service router;

  @tracked loading = true;
  @tracked submitting = false;
  @tracked confirming = false;
  @tracked available = false;
  @tracked senderOnboardingIncomplete = false;
  @tracked recipientId = null;
  @tracked channelMode = "chat";
  @tracked recipientLowActivity = false;
  @tracked interests = [];
  @tracked starterTopics = [];
  @tracked selectedOption = "";
  @tracked proposedAt = "";
  @tracked note = "";
  @tracked safetyItems = [...DEFAULT_SAFETY_ITEMS];
  @tracked error = null;
  @tracked sent = false;

  safetyOptions = SAFETY_OPTIONS;

  get username() {
    return this.args.model?.username;
  }

  get topicOptions() {
    const tagOptions = this.interests.map((interest) => ({
      value: `tag:${interest.id}`,
      label: interest.name,
    }));
    const starterOptions = this.starterTopics.map((starter) => ({
      value: `starter:${starter.key}`,
      label: starter.name,
    }));
    return [...tagOptions, ...starterOptions];
  }

  get canSend() {
    return (
      !this.loading &&
      !this.submitting &&
      this.available &&
      Boolean(this.recipientId) &&
      Boolean(this.selectedOption)
    );
  }

  get channelNoticeKey() {
    return this.channelMode === "chat"
      ? "where_is_my_friends.practice_invitations.chat_dm_notice"
      : "where_is_my_friends.practice_invitations.one_to_one_notice";
  }

  @action
  async loadAvailability() {
    if (!this.username) {
      this.loading = false;
      this.available = false;
      this.recipientLowActivity = false;
      return;
    }

    this.loading = true;
    this.error = null;
    try {
      const response = await ajax(
        "/where-is-my-friends/practice-invitations/availability.json",
        { data: { username: this.username } }
      );
      this.available = Boolean(response.available);
      this.senderOnboardingIncomplete = Boolean(
        response.sender_onboarding_incomplete
      );
      this.recipientId = response.recipient_id ?? null;
      this.channelMode = response.channel_mode ?? "pm";
      this.recipientLowActivity = Boolean(response.recipient_low_activity);
      this.interests = response.interests ?? [];
      this.starterTopics = response.starter_topics ?? [];
      const first = this.topicOptions[0];
      this.selectedOption = first ? first.value : "";
    } catch {
      this.available = false;
      this.senderOnboardingIncomplete = false;
      this.recipientLowActivity = false;
      this.error = i18n("where_is_my_friends.interests.generic_error");
    } finally {
      this.loading = false;
    }
  }

  @action
  updateSelectedOption(event) {
    this.selectedOption = event.target.value;
  }

  @action
  updateProposedAt(event) {
    this.proposedAt = event.target.value;
  }

  @action
  updateNote(event) {
    this.note = event.target.value;
  }

  @action
  isSafetyChecked(key) {
    return this.safetyItems.includes(key);
  }

  @action
  toggleSafetyItem(key, event) {
    if (event.target.checked) {
      this.safetyItems = [...new Set([...this.safetyItems, key])];
    } else {
      this.safetyItems = this.safetyItems.filter((item) => item !== key);
    }
  }

  @action
  async confirmSend() {
    if (!this.canSend || this.confirming) {
      return;
    }

    this.confirming = true;
    try {
      const confirmKey = this.recipientLowActivity
        ? "where_is_my_friends.practice_invitations.send_confirm_low_activity"
        : "where_is_my_friends.practice_invitations.send_confirm";
      const confirmed = await this.dialog.confirm({
        message: i18n(confirmKey, {
          username: this.username,
        }),
        confirmButtonLabel:
          "where_is_my_friends.practice_invitations.confirm_send",
        cancelButtonLabel: "where_is_my_friends.practice_invitations.cancel",
      });
      if (confirmed) {
        await this.submit();
      }
    } finally {
      this.confirming = false;
    }
  }

  @action
  async submit() {
    if (!this.canSend) {
      return;
    }

    this.submitting = true;
    this.error = null;
    const data = {
      recipient_id: this.recipientId,
      proposed_at: this.proposedAt
        ? new Date(this.proposedAt).toISOString()
        : null,
      note: this.note,
      safety_items: this.safetyItems,
    };

    if (this.selectedOption.startsWith("tag:")) {
      data.tag_id = Number(this.selectedOption.slice(4));
    } else if (this.selectedOption.startsWith("starter:")) {
      data.starter_key = this.selectedOption.slice(8);
    }

    try {
      const response = await ajax(
        "/where-is-my-friends/practice-invitations.json",
        {
          type: "POST",
          data,
        }
      );
      this.sent = true;
      this.args.model?.onSent?.(response.invitation);
    } catch (error) {
      const responseJson = error?.jqXHR?.responseJSON ?? error?.responseJSON;
      this.error =
        responseJson?.errors?.[0] ??
        i18n("where_is_my_friends.interests.generic_error");
    } finally {
      this.submitting = false;
    }
  }

  @action
  openInbox() {
    this.args.closeModal();
    this.router.transitionTo("where-is-my-friends-interests");
  }

  <template>
    <DModal
      @title={{i18n
        "where_is_my_friends.practice_invitations.form_title"
        username=this.username
      }}
      @closeModal={{@closeModal}}
      class="where-is-my-friends-invitation-modal"
    >
      <:body>
        <div
          class="where-is-my-friends-invitation-modal__body"
          data-test-practice-invitation-modal
          {{didInsert this.loadAvailability}}
        >
          {{#if this.loading}}
            <p role="status">{{i18n
                "where_is_my_friends.interests.loading"
              }}</p>
          {{else if this.sent}}
            <div
              class="alert alert-success"
              role="status"
              data-test-practice-invitation-modal-sent
            >
              {{i18n "where_is_my_friends.practice_invitations.sent"}}
            </div>
            <p>{{i18n this.channelNoticeKey}}</p>
          {{else if this.available}}
            <p>{{i18n this.channelNoticeKey}}</p>
            {{#if this.senderOnboardingIncomplete}}
              <div
                class="alert alert-info where-is-my-friends-invitation-modal__onboarding-hint"
                data-test-sender-onboarding-hint
              >
                <p>{{i18n
                    "where_is_my_friends.practice_invitations.onboarding_hint"
                  }}</p>
                <DButton
                  @action={{this.openInbox}}
                  @label="where_is_my_friends.practice_invitations.onboarding_cta"
                  class="btn-small btn-default"
                  data-test-sender-onboarding-cta
                />
              </div>
            {{/if}}
            {{#if this.recipientLowActivity}}
              <p
                class="where-is-my-friends-invitation-modal__activity-hint"
                data-test-recipient-low-activity-notice
              >{{i18n
                  "where_is_my_friends.practice_invitations.low_activity_notice"
                }}</p>
            {{/if}}

            {{#if this.error}}
              <div class="alert alert-error" role="alert">{{this.error}}</div>
            {{/if}}

            <label class="where-is-my-friends-invitation-modal__field">
              <span>{{i18n
                  "where_is_my_friends.practice_invitations.topic_label"
                }}</span>
              <select
                value={{this.selectedOption}}
                data-test-practice-invitation-modal-topic
                {{on "change" this.updateSelectedOption}}
              >
                {{#each this.topicOptions as |starter|}}
                  <option
                    value={{starter.value}}
                    selected={{eq this.selectedOption starter.value}}
                  >{{starter.label}}</option>
                {{/each}}
              </select>
            </label>

            <label class="where-is-my-friends-invitation-modal__field">
              <span>{{i18n
                  "where_is_my_friends.practice_invitations.proposed_time"
                }}</span>
              <input
                type="datetime-local"
                value={{this.proposedAt}}
                {{on "input" this.updateProposedAt}}
              />
            </label>

            <label class="where-is-my-friends-invitation-modal__field">
              <span>{{i18n
                  "where_is_my_friends.practice_invitations.note"
                }}</span>
              <textarea
                maxlength="500"
                rows="3"
                value={{this.note}}
                placeholder={{i18n
                  "where_is_my_friends.practice_invitations.note_placeholder"
                }}
                data-test-practice-invitation-modal-note
                {{on "input" this.updateNote}}
              ></textarea>
            </label>

            <div class="interest-onboarding__safety-section">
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
                      {{on "change" (fn this.toggleSafetyItem option.key)}}
                    />
                    <span>{{i18n option.labelKey}}</span>
                  </label>
                {{/each}}
              </div>
            </div>
          {{else}}
            <p class="alert alert-info">
              {{i18n
                "where_is_my_friends.practice_invitations.errors.unavailable"
              }}
            </p>
            {{#if this.senderOnboardingIncomplete}}
              <div
                class="where-is-my-friends-invitation-modal__onboarding-hint"
                data-test-sender-onboarding-hint
              >
                <p>{{i18n
                    "where_is_my_friends.practice_invitations.onboarding_hint"
                  }}</p>
                <DButton
                  @action={{this.openInbox}}
                  @label="where_is_my_friends.practice_invitations.onboarding_cta"
                  class="btn-small btn-primary"
                  data-test-sender-onboarding-cta
                />
              </div>
            {{/if}}
          {{/if}}
        </div>
      </:body>
      <:footer>
        {{#if this.sent}}
          <DButton
            @action={{this.openInbox}}
            @label="where_is_my_friends.practice_invitations.manage_sent"
            class="btn-default"
          />
          <DButton
            @action={{@closeModal}}
            @label="where_is_my_friends.practice_invitations.done"
            class="btn-primary"
          />
        {{else}}
          {{#if this.available}}
            <DButton
              @action={{this.confirmSend}}
              @label="where_is_my_friends.practice_invitations.send"
              @icon="paper-plane"
              @disabled={{this.submitting}}
              class="btn-primary"
              data-test-practice-invitation-modal-send
            />
          {{/if}}
          <DButton
            @action={{@closeModal}}
            @label="where_is_my_friends.practice_invitations.cancel"
            class="btn-flat"
          />
        {{/if}}
      </:footer>
    </DModal>
  </template>
}
