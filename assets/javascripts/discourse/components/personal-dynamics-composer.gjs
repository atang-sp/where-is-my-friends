import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import EmojiPicker from "discourse/components/emoji-picker";
import { ajax } from "discourse/lib/ajax";
import { cook } from "discourse/lib/text";
import { not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

const graphemeSegmenter =
  typeof Intl.Segmenter === "function"
    ? new Intl.Segmenter(undefined, { granularity: "grapheme" })
    : null;

function graphemeLength(value) {
  const text = value;
  return graphemeSegmenter
    ? Array.from(graphemeSegmenter.segment(text)).length
    : Array.from(text).length;
}

function cookedVisibleText(cooked) {
  const fragment = document.createElement("div");
  fragment.innerHTML = cooked;
  fragment.querySelectorAll("img.emoji").forEach((emoji) => {
    emoji.replaceWith(emoji.title || emoji.alt || "");
  });
  return fragment.textContent.replace(/\s+/g, " ").trim();
}

export default class PersonalDynamicsComposer extends Component {
  @service siteSettings;

  @tracked raw = "";
  @tracked visibleLength = 0;
  @tracked publishing = false;
  @tracked error = null;
  @tracked publishNotice = null;
  lengthRequest = 0;
  inputElement = null;

  get canPublish() {
    return (
      !this.publishing && this.visibleLength >= 8 && this.visibleLength <= 500
    );
  }

  get emojiEnabled() {
    return Boolean(this.siteSettings.enable_emoji);
  }

  @action
  captureInput(element) {
    this.inputElement = element;
  }

  async updateLength(raw) {
    const request = ++this.lengthRequest;
    try {
      const cooked = await cook(raw);
      if (this.lengthRequest === request) {
        this.visibleLength = graphemeLength(cookedVisibleText(cooked));
      }
    } catch {
      if (this.lengthRequest === request) {
        this.visibleLength = graphemeLength(raw.replace(/\s+/g, " ").trim());
      }
    }
  }

  @action
  async updateRaw(event) {
    this.raw = event.target.value;
    this.inputElement = event.target;
    await this.updateLength(this.raw);
    this.error = null;
    this.publishNotice = null;
  }

  @action
  emojiSelected(emoji) {
    if (!emoji) {
      return;
    }

    const input = this.inputElement;
    const start = input?.selectionStart ?? this.raw.length;
    const end = input?.selectionEnd ?? start;
    const token = `:${emoji}:`;
    this.raw = `${this.raw.slice(0, start)}${token}${this.raw.slice(end)}`;
    this.error = null;
    this.publishNotice = null;
    void this.updateLength(this.raw);

    if (input) {
      requestAnimationFrame(() => {
        input.focus();
        const caret = start + token.length;
        input.setSelectionRange(caret, caret);
      });
    }
  }

  @action
  async publish() {
    if (!this.canPublish) {
      return;
    }

    this.publishing = true;
    this.error = null;
    this.publishNotice = null;
    try {
      const result = await ajax("/where-is-my-friends/dynamics.json", {
        type: "POST",
        data: { raw: this.raw },
      });
      this.raw = "";
      this.visibleLength = 0;
      if (result.queued) {
        this.publishNotice = i18n("where_is_my_friends.dynamics.queued_notice");
      } else if (result.dynamic) {
        this.publishNotice = i18n(
          "where_is_my_friends.dynamics.published_notice"
        );
        this.args.onPublished?.(result.dynamic);
      }
    } catch (error) {
      this.error =
        error?.jqXHR?.responseJSON?.errors?.[0] ??
        i18n("where_is_my_friends.dynamics.publish_error");
    } finally {
      this.publishing = false;
    }
  }

  <template>
    <section
      class="personal-dynamics__publisher"
      aria-labelledby="personal-dynamics-publisher-title"
      data-test-personal-dynamics-publisher
    >
      <h3 id="personal-dynamics-publisher-title">{{i18n
          "where_is_my_friends.dynamics.publisher_title"
        }}</h3>
      <label for="personal-dynamics-raw">{{i18n
          "where_is_my_friends.dynamics.publisher_label"
        }}</label>
      <textarea
        id="personal-dynamics-raw"
        rows={{if @compact 3 5}}
        value={{this.raw}}
        placeholder={{i18n
          "where_is_my_friends.dynamics.publisher_placeholder"
        }}
        aria-describedby="personal-dynamics-guidance personal-dynamics-count"
        data-test-personal-dynamics-input
        {{didInsert this.captureInput}}
        {{on "input" this.updateRaw}}
      ></textarea>
      <div class="personal-dynamics__publisher-meta">
        <p id="personal-dynamics-guidance">{{i18n
            "where_is_my_friends.dynamics.publisher_guidance"
          }}</p>
        <div class="personal-dynamics__publisher-tools">
          {{#if this.emojiEnabled}}
            <EmojiPicker
              @didSelectEmoji={{this.emojiSelected}}
              @label={{i18n "where_is_my_friends.dynamics.emoji_picker"}}
              @btnClass="btn-default personal-dynamics__emoji-picker"
              @context="topic"
              @modalForMobile={{true}}
            />
          {{/if}}
          <span
            id="personal-dynamics-count"
            data-test-personal-dynamics-count
          >{{i18n
              "where_is_my_friends.dynamics.character_count"
              count=this.visibleLength
            }}</span>
        </div>
      </div>
      <div class="personal-dynamics__publisher-actions">
        <DButton
          @action={{this.publish}}
          @label="where_is_my_friends.dynamics.publish"
          @icon="paper-plane"
          @disabled={{not this.canPublish}}
          class="btn-primary"
          data-test-personal-dynamics-publish
        />
        {{#if @onCancel}}
          <DButton
            @action={{@onCancel}}
            @label="where_is_my_friends.practice_invitations.cancel"
            class="btn-flat"
          />
        {{/if}}
      </div>
      {{#if this.publishNotice}}
        <p
          class="personal-dynamics__notice"
          role="status"
          data-test-personal-dynamics-notice
        >{{this.publishNotice}}</p>
      {{/if}}
      {{#if this.error}}
        <p
          class="personal-dynamics__error"
          role="alert"
          data-test-personal-dynamics-error
        >{{this.error}}</p>
      {{/if}}
    </section>
  </template>
}
