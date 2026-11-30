import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

export default class PracticeCompletionControl extends Component {
  @service dialog;

  @tracked invitation = null;
  @tracked submitting = false;
  loadedLookupKey = null;

  get lookupKey() {
    if (this.args.chatChannelId) {
      return `chat:${this.args.chatChannelId}`;
    }
    if (this.args.pmTopicId) {
      return `pm:${this.args.pmTopicId}`;
    }
    return null;
  }

  get completionLabelKey() {
    if (this.invitation?.mutually_completed) {
      return "where_is_my_friends.practice_invitations.mutually_completed";
    }
    return "where_is_my_friends.practice_invitations.completed_by_me";
  }

  get buttonClass() {
    return `${this.args.buttonClass ?? "btn-flat btn-small"} where-is-my-friends-chat-completion__btn`;
  }

  @action
  async loadInvitation() {
    const key = this.lookupKey;
    if (!key || this.loadedLookupKey === key) {
      return;
    }

    this.loadedLookupKey = key;
    this.invitation = null;
    const data = this.args.chatChannelId
      ? { chat_channel_id: this.args.chatChannelId }
      : { pm_topic_id: this.args.pmTopicId };

    try {
      const response = await ajax(
        "/where-is-my-friends/practice-invitations/by-channel.json",
        { data }
      );
      if (this.lookupKey === key) {
        this.invitation = response?.invitation ?? null;
      }
    } catch {
      // Silently ignore lookup errors so chat/topic UI remains unobstructed.
    }
  }

  @action
  confirmComplete() {
    const invitation = this.invitation;
    if (!invitation || invitation.completed_by_me || this.submitting) {
      return;
    }

    this.dialog.yesNoConfirm({
      message: i18n(
        "where_is_my_friends.practice_invitations.complete_confirm"
      ),
      didConfirm: () => this.submitComplete(invitation),
    });
  }

  async submitComplete(invitation) {
    this.submitting = true;
    try {
      const response = await ajax(
        `/where-is-my-friends/practice-invitations/${invitation.id}/complete.json`,
        { type: "PUT" }
      );
      this.invitation = response?.invitation ?? this.invitation;
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.submitting = false;
    }
  }

  <template>
    <span
      class="where-is-my-friends-chat-completion"
      {{didInsert this.loadInvitation}}
      {{didUpdate this.loadInvitation this.lookupKey}}
    >
      {{#if this.invitation}}
        {{#if this.invitation.completed_by_me}}
          <span
            class="where-is-my-friends-chat-completion__badge"
            data-test-chat-practice-completed={{this.invitation.id}}
          >
            {{i18n this.completionLabelKey}}
          </span>
        {{else}}
          <DButton
            @action={{this.confirmComplete}}
            @icon="circle-check"
            @label="where_is_my_friends.practice_invitations.complete_action"
            @title="where_is_my_friends.practice_invitations.complete_action_title"
            @disabled={{this.submitting}}
            @isLoading={{this.submitting}}
            class={{this.buttonClass}}
            data-test-chat-complete-practice={{this.invitation.id}}
          />
        {{/if}}
      {{/if}}
    </span>
  </template>
}
