import Component from "@glimmer/component";
import { action } from "@ember/object";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import PracticeInvitationModal from "discourse/plugins/where-is-my-friends/discourse/components/practice-invitation-modal";
import UserTagChips from "discourse/plugins/where-is-my-friends/discourse/components/user-tag-chips";

export default class LocalFriendsProfile extends Component {
  static shouldRender(_args, { siteSettings }) {
    return siteSettings.where_is_my_friends_enabled;
  }

  @service currentUser;
  @service modal;
  @service siteSettings;

  get profileUsername() {
    return this.args.outletArgs?.model?.username;
  }

  get canPublishDynamic() {
    return (
      this.siteSettings.where_is_my_friends_dynamics_enabled &&
      this.currentUser?.username?.toLowerCase() ===
        this.profileUsername?.toLowerCase()
    );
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
        this.args.outletArgs?.model?.where_is_my_friends_can_invite)
    );
  }

  get hasContent() {
    return Boolean(
      this.city ||
      this.publicInterests.length ||
      this.canPublishDynamic ||
      this.canShowInvite ||
      this.userTags.length ||
      this.userTagsEnabled
    );
  }

  get dynamicsHref() {
    return `/u/${encodeURIComponent(this.profileUsername)}/activity/dynamics`;
  }

  get city() {
    return this.args.outletArgs?.model?.where_is_my_friends_city;
  }

  get publicInterests() {
    return (
      this.args.outletArgs?.model?.where_is_my_friends_public_interests ?? []
    );
  }

  get invitationInterests() {
    return (
      this.args.outletArgs?.model
        ?.where_is_my_friends_practice_invitation_interests ?? []
    );
  }

  get userTags() {
    return this.args.outletArgs?.model?.where_is_my_friends_user_tags ?? [];
  }

  @action
  openInviteModal() {
    this.modal.show(PracticeInvitationModal, {
      model: { username: this.profileUsername },
    });
  }

  <template>
    {{#if this.hasContent}}
      <div class="local-friends-profile-city">
        {{#if this.city}}
          <LinkTo
            @route="where-is-my-friends"
            class="local-friends-profile-city__link"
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
        <UserTagChips
          @username={{this.profileUsername}}
          @tags={{this.userTags}}
        />
        {{#if this.canPublishDynamic}}
          <div class="local-friends-profile-actions">
            <a
              href={{this.dynamicsHref}}
              class="btn btn-primary btn-small"
              data-test-profile-publish-dynamic
            >
              {{i18n "where_is_my_friends.dynamics.publish"}}
            </a>
          </div>
        {{/if}}
        {{#if this.canShowInvite}}
          <DButton
            @action={{this.openInviteModal}}
            @label="where_is_my_friends.practice_invitations.invite"
            @icon="user-plus"
            class="btn-primary btn-small local-friends-practice-invite"
            data-test-profile-practice-invite
          />
        {{/if}}
      </div>
    {{/if}}
  </template>
}
