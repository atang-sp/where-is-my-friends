# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::AvatarFrameHelper do
  fab!(:user)
  fab!(:other_user, :user)

  before { WhereIsMyFriends::CurrentContext.reset }

  def create_role_field!
    field =
      UserField.create!(
        name: "属性",
        description: "Role",
        field_type: "dropdown",
        editable: true,
      )
    field.user_field_options.create!(value: "被动")
    field.user_field_options.create!(value: "主动")
    field
  end

  it "resolves the role from the configured attribute field" do
    field = create_role_field!
    user.custom_fields["user_field_#{field.id}"] = "被动"
    user.save_custom_fields

    expect(described_class.role_key_for(user)).to eq("passive_role")
  end

  it "caches nil role lookups so repeated calls do not re-query" do
    create_role_field!

    expect(described_class.role_key_for(user)).to be_nil

    queries =
      track_sql_queries do
        expect(described_class.role_key_for(user)).to be_nil
      end

    expect(queries.count { |q| q.include?("user_custom_fields") }).to eq(0)
  end

  it "preloads roles in a single batch query and ignores invalid IDs" do
    field = create_role_field!
    user.custom_fields["user_field_#{field.id}"] = "被动"
    user.save_custom_fields

    queries =
      track_sql_queries do
        described_class.preload_for_user_ids(
          [nil, 0, -1, user.id, other_user.id, user.id],
        )
      end

    expect(queries.count { |q| q.include?("user_custom_fields") }).to eq(1)

    lookup_queries =
      track_sql_queries do
        expect(described_class.role_key_for(user)).to eq("passive_role")
        expect(described_class.role_key_for(other_user)).to be_nil
      end

    expect(lookup_queries.count { |q| q.include?("user_custom_fields") }).to eq(
      0,
    )
  end

  it "preloads role_map during TopicList and TopicView creation" do
    field = create_role_field!
    user.custom_fields["user_field_#{field.id}"] = "被动"
    user.save_custom_fields

    topic = Fabricate(:topic, user: user)
    Fabricate(:post, topic: topic, user: user)
    Fabricate(:post, topic: topic, user: other_user)

    topic_list = TopicList.new(:latest, nil, [topic])
    topic_list.topics
    expect(WhereIsMyFriends::CurrentContext.role_map[user.id]).to eq(
      "passive_role",
    )

    WhereIsMyFriends::CurrentContext.reset
    topic_view = TopicView.new(topic.id, other_user)
    topic_view.posts
    expect(WhereIsMyFriends::CurrentContext.role_map[user.id]).to eq(
      "passive_role",
    )
    expect(WhereIsMyFriends::CurrentContext.role_map.key?(other_user.id)).to be(
      true,
    )
  end
end
