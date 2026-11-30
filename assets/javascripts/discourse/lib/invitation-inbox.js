import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";

export const DEFAULT_SAFETY_ITEMS = Object.freeze([
  "ssc_consensus",
  "pure_practice",
  "safeword_mechanism",
  "body_safety",
  "aftercare",
  "public_first_meet",
]);

export default class InvitationInbox {
  @tracked success = null;
  @tracked incomingInvitations = [];
  @tracked outgoingInvitations = [];
  @tracked legacyPracticeBookmarks = [];
  @tracked invitationTarget = null;
  @tracked invitationInterestId = null;
  @tracked invitationStarterKey = null;
  @tracked invitationProposedAt = "";
  @tracked invitationNote = "";
  @tracked invitationSafetyItems = [...DEFAULT_SAFETY_ITEMS];
  @tracked loading = false;
  @tracked error = null;

  constructor({ transport = ajax, inviteTo = null } = {}) {
    this.transport = transport;
    this.inviteTo = inviteTo;
    this.intents = Object.freeze({
      initialize: this.initialize,
      open: this.openInvitation,
      close: this.closeInvitation,
      changeDraft: this.changeDraft,
      send: this.sendInvitation,
      respond: this.respond,
    });
  }

  get view() {
    return {
      loading: this.loading,
      error: this.error,
      success: this.success,
      state: {
        busy: this.loading,
        legacy: {
          bookmarks: this.legacyPracticeBookmarks,
        },
        composer: {
          target: this.invitationTarget,
          interestId: this.invitationInterestId,
          interests: this.invitationInterests,
          proposedAt: this.invitationProposedAt,
          note: this.invitationNote,
          safetyItems: this.invitationSafetyItems,
          preview: this.invitationPreview,
        },
        inbox: {
          incoming: this.incomingInvitations,
          outgoing: this.outgoingInvitations,
        },
      },
    };
  }

  get invitationInterests() {
    const interests = this.invitationTarget?.invitation_interests ?? [];
    if (interests.length > 0) {
      return interests;
    }

    return (this.invitationTarget?.starter_topics ?? []).map((starter) => ({
      id: `starter:${starter.key}`,
      name: starter.name,
      starterKey: starter.key,
    }));
  }

  get selectedInvitationInterest() {
    return this.invitationInterests.find(
      (interest) =>
        String(interest.id) === String(this.invitationInterestId) ||
        (this.invitationStarterKey &&
          interest.starterKey === this.invitationStarterKey)
    );
  }

  get invitationPreview() {
    if (!this.invitationTarget || !this.selectedInvitationInterest) {
      return "";
    }

    return i18n("where_is_my_friends.practice_invitations.preset_message", {
      username: this.invitationTarget.username,
      interest: this.selectedInvitationInterest.name,
    });
  }

  @action
  async initialize() {
    this.loading = true;
    this.error = null;
    try {
      await this.loadInvitations();
    } catch (error) {
      this.error = this.errorMessage(error);
    }

    await this.loadLegacyPracticeBookmarks();
    await this.openInvitationFromQuery();
    this.loading = false;
  }

  @action
  openInvitation(user) {
    const interests = user.invitation_interests ?? [];
    const starters = user.starter_topics ?? [];
    if (interests.length === 0 && starters.length === 0) {
      return;
    }

    this.invitationTarget = user;
    if (interests.length > 0) {
      this.invitationInterestId = interests[0].id;
      this.invitationStarterKey = null;
    } else {
      this.invitationInterestId = `starter:${starters[0].key}`;
      this.invitationStarterKey = starters[0].key;
    }
    this.invitationProposedAt = "";
    this.invitationNote = "";
    this.invitationSafetyItems = [...DEFAULT_SAFETY_ITEMS];
    this.success = null;
    this.error = null;
  }

  @action
  closeInvitation() {
    this.invitationTarget = null;
    this.invitationInterestId = null;
    this.invitationStarterKey = null;
    this.invitationProposedAt = "";
    this.invitationNote = "";
    this.invitationSafetyItems = [...DEFAULT_SAFETY_ITEMS];
  }

  @action
  changeDraft(patch) {
    if (Object.hasOwn(patch, "interestId")) {
      const value = String(patch.interestId);
      if (value.startsWith("starter:")) {
        this.invitationInterestId = value;
        this.invitationStarterKey = value.slice(8);
      } else {
        this.invitationInterestId = Number(value);
        this.invitationStarterKey = null;
      }
    }
    if (Object.hasOwn(patch, "proposedAt")) {
      this.invitationProposedAt = patch.proposedAt;
    }
    if (Object.hasOwn(patch, "note")) {
      this.invitationNote = patch.note;
    }
    if (Object.hasOwn(patch, "safetyItems")) {
      this.invitationSafetyItems = patch.safetyItems;
    }
  }

  @action
  async sendInvitation() {
    if (
      this.loading ||
      !this.invitationTarget ||
      (!this.invitationInterestId && !this.invitationStarterKey)
    ) {
      return;
    }

    this.loading = true;
    this.error = null;
    const data = {
      recipient_id: this.invitationTarget.id,
      proposed_at: this.invitationProposedAt
        ? new Date(this.invitationProposedAt).toISOString()
        : null,
      note: this.invitationNote,
      safety_items: this.invitationSafetyItems,
    };
    if (this.invitationStarterKey) {
      data.starter_key = this.invitationStarterKey;
    } else {
      data.tag_id = this.invitationInterestId;
    }

    try {
      const response = await this.transport(
        "/where-is-my-friends/practice-invitations.json",
        {
          type: "POST",
          data,
        }
      );
      this.outgoingInvitations = [
        response.invitation,
        ...this.outgoingInvitations,
      ];
      this.success = i18n("where_is_my_friends.practice_invitations.sent");
      this.closeInvitation();
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  @action
  async respondToInvitation(invitation, responseName) {
    const canComplete =
      responseName === "complete" &&
      invitation.status === "accepted" &&
      !invitation.completed_by_me;
    const canRespondPending =
      responseName !== "complete" && invitation.status === "pending";

    if (this.loading || (!canComplete && !canRespondPending)) {
      return;
    }

    this.loading = true;
    this.error = null;
    try {
      const response = await this.transport(
        `/where-is-my-friends/practice-invitations/${invitation.id}/${responseName}.json`,
        { type: "PUT" }
      );
      if (responseName === "complete") {
        this.outgoingInvitations = this.outgoingInvitations.map((entry) =>
          entry.id === invitation.id ? response.invitation : entry
        );
        this.incomingInvitations = this.incomingInvitations.map((entry) =>
          entry.id === invitation.id ? response.invitation : entry
        );
      } else if (responseName === "cancel") {
        this.outgoingInvitations = this.outgoingInvitations.map((entry) =>
          entry.id === invitation.id ? response.invitation : entry
        );
      } else {
        this.incomingInvitations = this.incomingInvitations.map((entry) =>
          entry.id === invitation.id ? response.invitation : entry
        );
      }
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  async loadInvitations() {
    const response = await this.transport(
      "/where-is-my-friends/practice-invitations.json"
    );
    this.incomingInvitations = response.incoming ?? [];
    this.outgoingInvitations = response.outgoing ?? [];
  }

  async loadLegacyPracticeBookmarks() {
    try {
      const response = await this.transport(
        "/where-is-my-friends/legacy-practice-bookmarks.json"
      );
      this.legacyPracticeBookmarks = response.bookmarks ?? [];
    } catch {
      // The legacy table may not exist on a fresh installation.
    }
  }

  @action
  async respondToLegacyBookmark(bookmark, responseName) {
    if (this.loading || bookmark.state !== "needs_reconfirmation") {
      return;
    }

    this.loading = true;
    this.error = null;
    try {
      const response = await this.transport(
        `/where-is-my-friends/legacy-practice-bookmarks/${bookmark.id}/${responseName}.json`,
        { type: "PUT" }
      );
      this.legacyPracticeBookmarks = this.legacyPracticeBookmarks.map(
        (entry) => (entry.id === bookmark.id ? response.bookmark : entry)
      );
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  @action
  respond(kind, entry, responseName) {
    return {
      invitation: this.respondToInvitation,
      legacy: this.respondToLegacyBookmark,
    }[kind]?.(entry, responseName);
  }

  async openInvitationFromQuery() {
    if (!this.inviteTo) {
      return;
    }

    try {
      const response = await this.transport(
        "/where-is-my-friends/practice-invitations/availability.json",
        { data: { username: this.inviteTo } }
      );
      if (response.available) {
        this.openInvitation({
          id: response.recipient_id,
          username: response.username,
          name: response.name,
          invitation_interests: response.interests,
          starter_topics: response.starter_topics,
        });
      }
    } catch {
      // The target may no longer be available; keep the main page usable.
    }
  }

  errorMessage(error) {
    const response = error?.jqXHR?.responseJSON ?? error?.responseJSON;
    return (
      response?.errors?.[0] ??
      i18n("where_is_my_friends.interests.generic_error")
    );
  }
}
