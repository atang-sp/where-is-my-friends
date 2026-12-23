# frozen_string_literal: true

RSpec.describe "Published page serial preview" do
  fab!(:author, :user)
  fab!(:reader) { Fabricate(:user, username: "private_reader_99") }
  fab!(:topic) { Fabricate(:topic, user: author, title: "《小贝乐园》") }

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = true
    SiteSetting.login_required = true
    SiteSetting.enable_page_publishing = true
    SiteSetting.show_published_pages_login_required = true
    SiteSetting.secure_uploads = false
    I18n.locale = :zh_CN
  end

  it "renders public author posts, locks [reply-visible] chapters, hides reader comments, and keeps aggregate count" do
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "作品简介。\n\n[阅读第1章](/t/topic/#{topic.id}/2)",
    )
    Fabricate(:post, topic: topic, user: author, raw: "# 第1章 公开试读\n\n试读正文片段。")
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "[reply-visible]\n# 第2章 需要回复解锁\n\nSUPER_SECRET_CHAPTER_TEXT",
    )
    Fabricate(:post, topic: topic, user: reader, raw: "PRIVATE_READER_REPLY_BODY")

    PublishedPage.create!(topic: topic, slug: "serial-preview-test", public: true)

    get "/pub/serial-preview-test"

    expect(response.status).to eq(200)
    expect(response.body).to include("作品简介")
    expect(response.body).to include('href="#published-post-2"')
    expect(response.body).to include("第1章 公开试读")
    expect(response.body).to include("试读正文片段")
    expect(response.body).to include("第2章 需要回复解锁")
    expect(response.body).not_to include("SUPER_SECRET_CHAPTER_TEXT")
    expect(response.body).not_to include("PRIVATE_READER_REPLY_BODY")
    expect(response.body).not_to include("private_reader_99")
    expect(response.body).to include("已有 1 条读者回复与讨论")
    expect(response.body).to include(topic.relative_url)
  end

  it "falls back to first post only when the setting is disabled" do
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = false
    Fabricate(:post, topic: topic, user: author, raw: "仅主楼内容")
    Fabricate(:post, topic: topic, user: author, raw: "不应出现的二楼")
    PublishedPage.create!(topic: topic, slug: "serial-disabled-test", public: true)

    get "/pub/serial-disabled-test"

    expect(response.status).to eq(200)
    expect(response.body).to include("仅主楼内容")
    expect(response.body).not_to include("不应出现的二楼")
  end

  it "preserves private published page access control for anonymous guests" do
    Fabricate(:post, topic: topic, user: author, raw: "私密内容")
    PublishedPage.create!(topic: topic, slug: "serial-private-test", public: false)

    get "/pub/serial-private-test"

    expect(response.status).to eq(403)
    expect(response.body).not_to include("私密内容")
  end
end
