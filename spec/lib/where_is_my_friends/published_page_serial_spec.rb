# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::PublishedPageSerial do
  fab!(:author) { Fabricate(:user, trust_level: TrustLevel[2]) }
  fab!(:reader, :user)
  fab!(:topic) { Fabricate(:topic, user: author, title: "《小贝乐园》 职场连载小说合集 五章公开试读") }

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = true
    SiteSetting.where_is_my_friends_published_page_max_author_posts = 50
  end

  it "renders public author posts, groups consecutive [reply-visible] posts, rewrites TOC links, and excludes reader prose" do
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "作品简介与阅读目录导览，请点击下方章节跳转阅读。\n\n[第一章](/t/topic/#{topic.id}/2)\n[第二章](/t/topic/#{topic.id}/3)\n[第三章](#{Discourse.base_url}/t/slug/#{topic.id}/4)\n[外部链接](https://other.example/t/topic/#{topic.id}/2)",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "# 第1章 封培第一夜\n\n这是公开可见的第一章正文试读内容，欢迎读者浏览。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "[reply-visible]\n# 第2章 姐姐的规矩\n\n这是需要回复解锁的第二章正文 secret_ch2_body_hidden。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "[REPLY-VISIBLE]\n第二段章节标题\n\n这是需要回复解锁的第三章正文 secret_ch3_body_hidden。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是番外公开内容，这一楼没有设置回复可见标记，应该完整公开展示。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: reader,
      raw: "这是一条普通读者的第一条评论 secret_reader_comment_one，不应出现在公开页。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: reader,
      raw: "这是一条普通读者的第二条评论 second_reader_comment_two，不应出现在公开页。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是一条已经被作者删除的楼层内容，不应出现在公开页面中。",
      deleted_at: Time.zone.now,
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是一条已经被系统隐藏的楼层内容，不应出现在公开页面中。",
      hidden: true,
    )

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:enabled]).to eq(true)
    expect(result[:first_post_html]).to include('href="#published-post-2"')
    expect(result[:first_post_html]).to include('href="#published-post-3"')
    expect(result[:first_post_html]).to include('href="#published-post-4"')
    expect(result[:first_post_html]).to include(
      "https://other.example/t/topic/#{topic.id}/2",
    )

    expect(result[:blocks].map { |b| b[:type] }).to eq(
      %i[post locked_group post],
    )
    expect(result[:blocks][0][:post_number]).to eq(2)
    expect(result[:blocks][0][:cooked]).to include("公开可见的第一章正文试读内容")

    locked_chapters = result[:blocks][1][:chapters]
    expect(locked_chapters.length).to eq(2)
    expect(locked_chapters[0][:post_number]).to eq(3)
    expect(locked_chapters[0][:title]).to eq("第2章 姐姐的规矩")
    expect(locked_chapters[0][:approx_chars]).to be > 0
    expect(locked_chapters[1][:post_number]).to eq(4)
    expect(locked_chapters[1][:title]).to eq("第二段章节标题")
    expect(locked_chapters.to_s).not_to include("secret_ch2_body_hidden")
    expect(locked_chapters.to_s).not_to include("secret_ch3_body_hidden")
    expect(result[:blocks].to_s).not_to include("secret_reader_comment_one")

    expect(result[:blocks][2][:post_number]).to eq(5)
    expect(result[:blocks][2][:cooked]).to include("这是番外公开内容")
    expect(result[:locked_count]).to eq(2)
    expect(result[:community_reply_count]).to eq(2)
  end

  it "never leaks content after [reply-visible] inside the first post" do
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是主楼公开前言，介绍连载背景与阅读说明。\n\n[reply-visible]\n# 隐藏正文标题\n\n这是主楼折叠后的正文 top_secret_first_post_body_hidden。",
    )

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:first_post_html]).to include("这是主楼公开前言")
    expect(result[:first_post_html]).not_to include(
      "top_secret_first_post_body_hidden",
    )
    expect(result[:blocks].first[:type]).to eq(:locked_group)
    expect(result[:blocks].first[:chapters].first[:title]).to eq(
      "隐藏正文标题",
    )
    expect(result[:locked_count]).to eq(1)
  end

  it "caps follow-up author posts using where_is_my_friends_published_page_max_author_posts" do
    SiteSetting.where_is_my_friends_published_page_max_author_posts = 2
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是主楼公开介绍内容，用于测试最大楼层限制配置。",
    )
    3.times do |i|
      Fabricate(
        :post,
        topic: topic,
        user: author,
        raw: "这是作者发布的第 #{i + 2} 楼公开连载正文内容，用于验证截断逻辑。",
      )
    end

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:blocks].length).to eq(2)
  end

  it "returns disabled state when the site setting is turned off" do
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = false
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是主楼公开介绍内容，用于测试关闭功能开关时的回退行为。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "这是作者的续写楼层正文，开关关闭时不应被额外返回。",
    )

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:enabled]).to eq(false)
    expect(result[:blocks]).to eq([])
    expect(result[:first_post_html]).to include("这是主楼公开介绍内容")
  end
end
