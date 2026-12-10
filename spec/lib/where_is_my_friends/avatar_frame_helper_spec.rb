# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::AvatarFrameHelper do
  fab!(:user)

  before { WhereIsMyFriends::CurrentContext.reset }

  it "resolves the role from the configured attribute field" do
    field =
      UserField.create!(
        name: "属性",
        description: "Role",
        field_type: "dropdown",
        editable: true
      )
    field.user_field_options.create!(value: "被动")
    user.custom_fields["user_field_#{field.id}"] = "被动"
    user.save_custom_fields

    expect(described_class.role_key_for(user)).to eq("passive_role")
  end
end
