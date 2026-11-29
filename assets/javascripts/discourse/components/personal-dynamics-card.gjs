import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import { not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DDecoratedHtml from "discourse/ui-kit/d-decorated-html";
import DRelativeDate from "discourse/ui-kit/d-relative-date";
import { i18n } from "discourse-i18n";

export default class PersonalDynamicsCard extends Component {
  @service currentUser;
  @service siteSettings;

  @tracked reactionOverride = null;
  @tracked reactionSource = null;
  @tracked reactionSaving = false;
  @tracked reactionError = null;
  @tracked replyCountOverride = null;
  @tracked replyCountSource = null;
  @tracked replying = false;
  @tracked replyRaw = "";
  @tracked replySaving = false;
  @tracked replyError = null;
  @tracked replySentNotice = null;

  get reaction() {
    if (this.reactionSource === this.args.dynamic) {
      return this.reactionOverride;
    }

    return this.args.dynamic.reaction ?? null;
  }

  get cooked() {
    return trustHTML(this.args.dynamic.cooked ?? "");
  }

  get authorName() {
    return (
      this.args.dynamic.author?.name ?? this.args.dynamic.author?.username ?? ""
    );
  }

  get canReact() {
    return Boolean(this.args.dynamic.can_react);
  }

  get isSelf() {
    return (
      this.currentUser?.username &&
      this.currentUser.username === this.args.dynamic.author?.username
    );
  }

  get replyCount() {
    if (
      this.replyCountSource === this.args.dynamic &&
      this.replyCountOverride !== null
    ) {
      return this.replyCountOverride;
    }

    return this.args.dynamic.reply_count ?? 0;
  }

  get canQuickReply() {
    return Boolean(this.currentUser);
  }

  get canSendReply() {
    return !this.replySaving && this.replyRaw.trim().length >= 2;
  }

  get chatActionUrl() {
    const username = this.args.dynamic.author?.username;
    if (!username || this.isSelf) {
      return null;
    }

    if (
      this.siteSettings.chat_enabled &&
      this.currentUser?.has_chat_enabled &&
      this.currentUser?.can_direct_message !== false
    ) {
      return `/chat/new-message?recipients=${encodeURIComponent(username)}`;
    }

    return `/new-message?username=${encodeURIComponent(username)}`;
  }

  get relateSelected() {
    return this.reaction === "relate";
  }

  get curiousSelected() {
    return this.reaction === "curious";
  }

  get openToChatSelected() {
    return this.reaction === "open_to_chat";
  }

  get supportSelected() {
    return this.reaction === "support";
  }

  @action
  async toggleReaction(kind) {
    if (this.reactionSaving) {
      return;
    }

    this.reactionSaving = true;
    this.reactionError = null;
    const removing = this.reaction === kind;
    try {
      const result = await ajax(
        `/where-is-my-friends/dynamics/${this.args.dynamic.id}/reaction.json`,
        removing ? { type: "DELETE" } : { type: "POST", data: { kind } }
      );
      this.reactionSource = this.args.dynamic;
      this.reactionOverride = result.reaction ?? null;
    } catch (error) {
      this.reactionError =
        error?.jqXHR?.responseJSON?.errors?.[0] ??
        i18n("where_is_my_friends.dynamics.reaction_error");
    } finally {
      this.reactionSaving = false;
    }
  }

  @action
  toggleReply() {
    this.replying = !this.replying;
    this.replyError = null;
    this.replySentNotice = null;
  }

  @action
  updateReplyRaw(event) {
    this.replyRaw = event.target.value;
    this.replyError = null;
    this.replySentNotice = null;
  }

  @action
  async submitQuickReply(event) {
    event?.preventDefault?.();
    if (!this.canSendReply) {
      return;
    }

    this.replySaving = true;
    this.replyError = null;
    try {
      await ajax("/posts.json", {
        type: "POST",
        data: {
          topic_id: this.args.dynamic.id,
          raw: this.replyRaw.trim(),
        },
      });
      this.replyCountSource = this.args.dynamic;
      this.replyCountOverride = this.replyCount + 1;
      this.replyRaw = "";
      this.replying = false;
      this.replySentNotice = i18n(
        "where_is_my_friends.dynamics.quick_reply_sent"
      );
    } catch (error) {
      this.replyError =
        error?.jqXHR?.responseJSON?.errors?.[0] ??
        i18n("where_is_my_friends.dynamics.quick_reply_error");
    } finally {
      this.replySaving = false;
    }
  }

  <template>
    <article
      class="personal-dynamics__card"
      data-test-personal-dynamic={{@dynamic.id}}
    >
      {{#if @showAuthor}}
        <header class="personal-dynamics__author">
          <a
            href={{@dynamic.author.dynamics_url}}
            data-test-personal-dynamic-author
          >{{this.authorName}}</a>
          <span>@{{@dynamic.author.username}}</span>
        </header>
      {{/if}}
      <DDecoratedHtml
        @html={{this.cooked}}
        @className={{if
          @compact
          "personal-dynamics__cooked personal-dynamics__cooked--compact"
          "personal-dynamics__cooked"
        }}
      />
      {{#if this.canReact}}
        <div
          class="personal-dynamics__reactions"
          role="group"
          aria-label={{i18n "where_is_my_friends.dynamics.reactions_label"}}
          data-test-personal-dynamic-reactions
        >
          <DButton
            @action={{fn this.toggleReaction "relate"}}
            @label="where_is_my_friends.dynamics.reactions.relate"
            @disabled={{this.reactionSaving}}
            class={{if
              this.relateSelected
              "btn-flat personal-dynamics__reaction is-active"
              "btn-flat personal-dynamics__reaction"
            }}
            aria-pressed={{if this.relateSelected "true" "false"}}
            data-test-dynamic-reaction="relate"
          />
          <DButton
            @action={{fn this.toggleReaction "curious"}}
            @label="where_is_my_friends.dynamics.reactions.curious"
            @disabled={{this.reactionSaving}}
            class={{if
              this.curiousSelected
              "btn-flat personal-dynamics__reaction is-active"
              "btn-flat personal-dynamics__reaction"
            }}
            aria-pressed={{if this.curiousSelected "true" "false"}}
            data-test-dynamic-reaction="curious"
          />
          <DButton
            @action={{fn this.toggleReaction "open_to_chat"}}
            @label="where_is_my_friends.dynamics.reactions.open_to_chat"
            @disabled={{this.reactionSaving}}
            class={{if
              this.openToChatSelected
              "btn-flat personal-dynamics__reaction is-active"
              "btn-flat personal-dynamics__reaction"
            }}
            aria-pressed={{if this.openToChatSelected "true" "false"}}
            data-test-dynamic-reaction="open_to_chat"
          />
          <DButton
            @action={{fn this.toggleReaction "support"}}
            @label="where_is_my_friends.dynamics.reactions.support"
            @disabled={{this.reactionSaving}}
            class={{if
              this.supportSelected
              "btn-flat personal-dynamics__reaction is-active"
              "btn-flat personal-dynamics__reaction"
            }}
            aria-pressed={{if this.supportSelected "true" "false"}}
            data-test-dynamic-reaction="support"
          />
        </div>
        {{#if this.reactionError}}
          <p
            class="personal-dynamics__reaction-error"
            role="alert"
            data-test-dynamic-reaction-error
          >{{this.reactionError}}</p>
        {{/if}}
        {{#if this.openToChatSelected}}
          {{#if this.chatActionUrl}}
            <div class="personal-dynamics__chat-nudge">
              <a
                class="btn btn-flat btn-small"
                href={{this.chatActionUrl}}
                data-test-dynamic-chat-nudge
              >{{i18n "where_is_my_friends.dynamics.open_chat_nudge"}}</a>
            </div>
          {{/if}}
        {{/if}}
      {{else if @dynamic.own_reaction_count}}
        <p class="personal-dynamics__self-feedback">
          {{i18n
            "where_is_my_friends.dynamics.own_reaction_summary"
            count=@dynamic.own_reaction_count
          }}
        </p>
      {{/if}}

      {{#if this.replying}}
        <form
          class="personal-dynamics__quick-reply"
          data-test-dynamic-quick-reply-form
          {{on "submit" this.submitQuickReply}}
        >
          <input
            type="text"
            value={{this.replyRaw}}
            placeholder={{i18n
              "where_is_my_friends.dynamics.quick_reply_placeholder"
            }}
            aria-label={{i18n
              "where_is_my_friends.dynamics.quick_reply_placeholder"
            }}
            data-test-dynamic-quick-reply-input
            {{on "input" this.updateReplyRaw}}
          />
          <DButton
            @action={{this.submitQuickReply}}
            @label="where_is_my_friends.dynamics.quick_reply_send"
            @disabled={{not this.canSendReply}}
            class="btn-primary btn-small"
            data-test-dynamic-quick-reply-submit
          />
          <DButton
            @action={{this.toggleReply}}
            @label="where_is_my_friends.practice_invitations.cancel"
            class="btn-flat btn-small"
          />
        </form>
        {{#if this.replyError}}
          <p class="personal-dynamics__reaction-error" role="alert">
            {{this.replyError}}
          </p>
        {{/if}}
      {{/if}}

      {{#if this.replySentNotice}}
        <p class="personal-dynamics__notice" role="status">
          {{this.replySentNotice}}
        </p>
      {{/if}}

      <footer class="personal-dynamics__meta">
        <span><DRelativeDate @date={{@dynamic.created_at}} /></span>
        <span>{{i18n
            "where_is_my_friends.dynamics.reply_count"
            count=this.replyCount
          }}</span>
        {{#if this.canQuickReply}}
          <DButton
            @action={{this.toggleReply}}
            @label="where_is_my_friends.dynamics.quick_reply_cta"
            @icon="reply"
            class="btn-flat btn-small"
            data-test-dynamic-quick-reply-toggle
          />
        {{/if}}
        <a
          href={{@dynamic.url}}
          data-test-personal-dynamic-open
          {{on "click" @onOpen}}
        >{{i18n "where_is_my_friends.dynamics.open_and_reply"}}</a>
      </footer>
    </article>
  </template>
}
