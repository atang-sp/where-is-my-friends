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
import UserTagProposeDialog from "./user-tag-propose-dialog";

export default class PracticeCompletionControl extends Component {
  @service currentUser;
  @service dialog;
  @service modal;
  @service siteSettings;

  @tracked invitation = null;
  @tracked submitting = false;
  @tracked tagProposed = false;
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

  get partnerUsername() {
    const currentUserId = this.currentUser?.id;
    if (!currentUserId || !this.invitation) {
      return null;
    }

    if (this.invitation.sender?.id === currentUserId) {
      return this.invitation.recipient?.username ?? null;
    }
    if (this.invitation.recipient?.id === currentUserId) {
      return this.invitation.sender?.username ?? null;
    }
    return null;
  }

  get canProposePartnerTag() {
    return Boolean(
      this.siteSettings.where_is_my_friends_enabled &&
      this.siteSettings.where_is_my_friends_user_tags_enabled &&
      this.invitation?.mutually_completed &&
      this.partnerUsername &&
      !this.tagProposed
    );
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
    this.tagProposed = false;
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

  @action
  openProposeTag() {
    if (!this.canProposePartnerTag) {
      return;
    }

    this.modal.show(UserTagProposeDialog, {
      model: {
        username: this.partnerUsername,
        onProposed: () => {
          this.tagProposed = true;
        },
      },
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
          {{#if this.canProposePartnerTag}}
            <DButton
              @action={{this.openProposeTag}}
              @icon="tag"
              @label="where_is_my_friends.practice_invitations.propose_partner_tag"
              class="btn-flat btn-small where-is-my-friends-chat-completion__tag-btn"
              data-test-chat-propose-partner-tag={{this.invitation.id}}
            />
          {{else if this.tagProposed}}
            <span
              class="where-is-my-friends-chat-completion__tag-sent"
              data-test-chat-partner-tag-proposed={{this.invitation.id}}
            >
              {{i18n
                "where_is_my_friends.practice_invitations.partner_tag_proposed"
              }}
            </span>
          {{/if}}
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
