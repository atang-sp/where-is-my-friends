import Component from "@glimmer/component";
import { action } from "@ember/object";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import PracticeInvitationModal from "discourse/plugins/where-is-my-friends/discourse/components/practice-invitation-modal";
import UserTagChips from "discourse/plugins/where-is-my-friends/discourse/components/user-tag-chips";

export default class LocalFriendsCity extends Component {
  static shouldRender(_args, { siteSettings }) {
    return siteSettings.where_is_my_friends_enabled;
  }

  @service currentUser;
  @service modal;
  @service siteSettings;

  get username() {
    return this.args.outletArgs?.user?.username;
  }

  get city() {
    return this.args.outletArgs?.user?.where_is_my_friends_city;
  }

  get publicInterests() {
    return (
      this.args.outletArgs?.user?.where_is_my_friends_public_interests ?? []
    );
  }

  get invitationInterests() {
    return (
      this.args.outletArgs?.user
        ?.where_is_my_friends_practice_invitation_interests ?? []
    );
  }

  get userTags() {
    return this.args.outletArgs?.user?.where_is_my_friends_user_tags ?? [];
  }

  get userTagsEnabled() {
    return Boolean(
      this.currentUser &&
      this.siteSettings.where_is_my_friends_user_tags_enabled
    );
  }

  get canShowInvite() {
    return Boolean(
      this.siteSettings.where_is_my_friends_practice_invitations_enabled &&
      (this.invitationInterests.length > 0 ||
        this.args.outletArgs?.user?.where_is_my_friends_can_invite)
    );
  }

  get hasContent() {
    return Boolean(
      this.city ||
      this.publicInterests.length ||
      this.userTags.length ||
      this.userTagsEnabled ||
      this.canShowInvite
    );
  }

  @action
  openInviteModal() {
    this.modal.show(PracticeInvitationModal, {
      model: { username: this.username },
    });
  }

  <template>
    {{#if this.hasContent}}
      <div class="local-friends-city-badge">
        {{#if this.city}}
          <LinkTo
            @route="where-is-my-friends"
            class="local-friends-city-badge__link"
            title={{i18n
              "where_is_my_friends.user_card_city_title"
              city=this.city
            }}
          >
            {{this.city}}
          </LinkTo>
        {{/if}}
        {{#if this.publicInterests.length}}
          <div class="local-friends-public-interests">
            <span>{{i18n
                "where_is_my_friends.interests.public_profile_title"
              }}</span>
            {{#each this.publicInterests as |interest|}}
              <span class="local-friends-public-interests__tag">
                {{interest.name}}
              </span>
            {{/each}}
          </div>
        {{/if}}
        <UserTagChips @username={{this.username}} @tags={{this.userTags}} />
        {{#if this.canShowInvite}}
          <DButton
            @action={{this.openInviteModal}}
            @label="where_is_my_friends.practice_invitations.invite"
            @icon="user-plus"
            class="btn-primary btn-small local-friends-practice-invite"
            data-test-card-practice-invite
          />
        {{/if}}
      </div>
    {{/if}}
  </template>
}
