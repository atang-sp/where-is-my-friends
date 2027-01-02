export const LARGE_CUSTOM_EMOJIS_CLASS = "wimf-large-custom-emojis";

export function syncLargeCustomEmojisClass(
  siteSettings,
  root = document.documentElement
) {
  const enabled =
    siteSettings?.where_is_my_friends_enabled !== false &&
    siteSettings?.where_is_my_friends_large_custom_emojis_enabled !== false;

  root?.classList?.toggle(LARGE_CUSTOM_EMOJIS_CLASS, enabled);
  return enabled;
}

export default {
  name: "where-is-my-friends-custom-emoji-size",

  initialize(container) {
    const siteSettings = container.lookup("service:site-settings");
    syncLargeCustomEmojisClass(siteSettings);
  },
};
