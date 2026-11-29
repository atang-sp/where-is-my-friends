# frozen_string_literal: true

require_relative "support/production_closure_helpers"

RSpec.describe WhereIsMyFriends::NextAction,
               time: WhereIsMyFriendsProductionClosureHelpers::AS_OF do
  fab!(:viewer) do
    Fabricate(
      :user,
      last_seen_at: WhereIsMyFriendsProductionClosureHelpers::AS_OF - 1.hour
    )
  end
  fab!(:candidate) do
    Fabricate(
      :user,
      last_seen_at: WhereIsMyFriendsProductionClosureHelpers::AS_OF - 2.hours
    )
  end

  before do
    configure_production_closure_features
    SiteSetting.where_is_my_friends_first_connection_enabled = true
    @network =
      prepare_recommendation_network(viewer: viewer, candidate: candidate)
  end

  it "yields the homepage to community discovery for non-exclusive recommendations" do
    sign_in(viewer)
    visit "/latest"

    expect(page).to have_no_css("[data-test-first-connection-card]")
    expect(page).to have_css("[data-test-community-discovery]")
  end

  it "shows a compact incoming-invitation todo bar without occluding community discovery" do
    WhereIsMyFriendsPracticeInvitation.create!(
      sender: candidate,
      recipient: viewer,
      tag: @network.fetch(:tag),
      status: "pending"
    )

    sign_in(viewer)
    visit "/latest"

    card =
      find(
        "[data-test-first-connection-card][data-state='incoming_invitation']"
      )
    expect(card).to have_text("You received a connection invitation")
    expect(page).to have_css("[data-test-community-discovery]")

    card.find("[data-test-first-connection-primary]").click

    expect(page).to have_current_path("/where-is-my-friends/interests")
  end
end
