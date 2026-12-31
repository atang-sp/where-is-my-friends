# frozen_string_literal: true

RSpec.describe "Published page serial preview" do
  fab!(:author) { Fabricate(:user, trust_level: TrustLevel[2]) }
  fab!(:reader) { Fabricate(:user, username: "private_reader_99") }
  fab!(:topic) { Fabricate(:topic, user: author, title: "《小贝乐园》 职场连载小说合集 五章公开试读") }

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = true
    SiteSetting.login_required = true
    SiteSetting.enable_page_publishing = true
    SiteSetting.show_published_pages_login_required = true
    SiteSetting.secure_uploads = false
    SiteSetting.default_locale = "zh_CN"
  end

  it "renders public author posts, locks [reply-visible] chapters, hides reader comments, and keeps aggregate count" do
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "作品简介与连载导读，匿名访客可直接试读第一章。\n\n[阅读第1章](/t/topic/#{topic.id}/2)",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "# 第1章 公开试读\n\n这是公开可见的第一章试读正文片段，匿名访客可直接阅读。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "[reply-visible]\n# 第2章 需要回复解锁\n\n这是回复后才能看到的第二章正文 super_secret_chapter_text_hidden。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: reader,
      raw: "这是一条读者评论 private_reader_reply_body_hidden，公开页绝不能泄露。",
    )

    PublishedPage.create!(topic: topic, slug: "serial-preview-test", public: true)

    get "/pub/serial-preview-test"

    expect(response.status).to eq(200)
    expect(response.body).to include("作品简介与连载导读")
    expect(response.body).to include('href="#published-post-2"')
    expect(response.body).to include("第1章 公开试读")
    expect(response.body).to include("公开可见的第一章试读正文片段")
    expect(response.body).to include("第2章 需要回复解锁")
    expect(response.body).not_to include("super_secret_chapter_text_hidden")
    expect(response.body).not_to include("private_reader_reply_body_hidden")
    expect(response.body).not_to include("private_reader_99")
    expect(response.body).to include("已有 1 条读者回复与讨论")
    expect(response.body).to include("#{topic.relative_url}?from_pub=unlock")
    expect(response.body).to include(
      "#{topic.relative_url}?from_pub=discussion",
    )

    expect do
      get "#{topic.relative_url}?from_pub=unlock"
    end.to change {
      WhereIsMyFriends::PublishedPageMetrics
        .new(since: 1.day.ago, as_of: Time.current)
        .call[:unlock_cta_clicks]
    }.by(1)
  end

  it "falls back to first post only when the setting is disabled" do
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = false
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是仅主楼公开展示的正文内容，用于验证开关关闭时的回退行为。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是开关关闭后不应出现在公开页面中的二楼作者续写内容。",
    )
    PublishedPage.create!(topic: topic, slug: "serial-disabled-test", public: true)

    get "/pub/serial-disabled-test"

    expect(response.status).to eq(200)
    expect(response.body).to include("这是仅主楼公开展示的正文内容")
    expect(response.body).not_to include("这是开关关闭后不应出现在公开页面中的二楼作者续写内容")
  end

  it "preserves private published page access control for anonymous guests" do
    group = Fabricate(:group)
    private_category = Fabricate(:private_category, group: group)
    private_topic =
      Fabricate(
        :topic,
        user: author,
        category: private_category,
        title: "《私密连载测试》 仅限特定分组可见的私密测试主题",
      )
    Fabricate(
      :post,
      topic: private_topic,
      user: author,
      raw: "这是未设为公开的私密页面正文内容，匿名访客访问应返回无权查看。",
    )
    PublishedPage.create!(
      topic: private_topic,
      slug: "serial-private-test",
      public: false,
    )

    get "/pub/serial-private-test"

    expect(response.status).to eq(403)
    expect(response.body).not_to include("这是未设为公开的私密页面正文内容")
  end
end
