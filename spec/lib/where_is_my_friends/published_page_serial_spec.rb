# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::PublishedPageSerial do
  fab!(:author, :user)
  fab!(:reader, :user)
  fab!(:topic) { Fabricate(:topic, user: author, title: "小贝乐园") }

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
      raw: "简介\n\n[第一章](/t/topic/#{topic.id}/2)\n[第二章](/t/topic/#{topic.id}/3)\n[第三章](https://example.com/t/slug/#{topic.id}/4)\n[外部链接](https://other.example/t/topic/#{topic.id}/2)",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "# 第1章 封培第一夜\n\n公开正文内容。",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "[reply-visible]\n# 第2章 姐姐的规矩\n\nSECRET_CH2_BODY",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "[REPLY-VISIBLE]\n第二段章节标题\n\nSECRET_CH3_BODY",
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "番外公开内容。",
    )
    Fabricate(:post, topic: topic, user: reader, raw: "SECRET_READER_COMMENT")
    Fabricate(:post, topic: topic, user: reader, raw: "SECOND_READER_COMMENT")
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "已删除内容",
      deleted_at: Time.zone.now,
    )
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "已隐藏内容",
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
    expect(result[:blocks][0][:cooked]).to include("公开正文内容")

    locked_chapters = result[:blocks][1][:chapters]
    expect(locked_chapters.length).to eq(2)
    expect(locked_chapters[0][:post_number]).to eq(3)
    expect(locked_chapters[0][:title]).to eq("第2章 姐姐的规矩")
    expect(locked_chapters[0][:approx_chars]).to be > 0
    expect(locked_chapters[1][:post_number]).to eq(4)
    expect(locked_chapters[1][:title]).to eq("第二段章节标题")
    expect(locked_chapters.to_s).not_to include("SECRET_CH2_BODY")
    expect(locked_chapters.to_s).not_to include("SECRET_CH3_BODY")

    expect(result[:blocks][2][:post_number]).to eq(5)
    expect(result[:blocks][2][:cooked]).to include("番外公开内容")
    expect(result[:locked_count]).to eq(2)
    expect(result[:community_reply_count]).to eq(2)
  end

  it "never leaks content after [reply-visible] inside the first post" do
    Fabricate(
      :post,
      topic: topic,
      user: author,
      raw: "公开前言\n\n[reply-visible]\n# 隐藏正文标题\n\nTOP_SECRET_FIRST_POST_BODY",
    )

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:first_post_html]).to include("公开前言")
    expect(result[:first_post_html]).not_to include("TOP_SECRET_FIRST_POST_BODY")
    expect(result[:blocks].first[:type]).to eq(:locked_group)
    expect(result[:blocks].first[:chapters].first[:title]).to eq(
      "隐藏正文标题",
    )
    expect(result[:locked_count]).to eq(1)
  end

  it "caps follow-up author posts using where_is_my_friends_published_page_max_author_posts" do
    SiteSetting.where_is_my_friends_published_page_max_author_posts = 2
    Fabricate(:post, topic: topic, user: author, raw: "主楼")
    3.times { |i| Fabricate(:post, topic: topic, user: author, raw: "第 #{i + 2} 楼") }

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:blocks].length).to eq(2)
  end

  it "returns disabled state when the site setting is turned off" do
    SiteSetting.where_is_my_friends_published_page_author_posts_enabled = false
    Fabricate(:post, topic: topic, user: author, raw: "主楼")
    Fabricate(:post, topic: topic, user: author, raw: "续写楼层")

    result = described_class.build(topic, guardian: Guardian.new)

    expect(result[:enabled]).to eq(false)
    expect(result[:blocks]).to eq([])
    expect(result[:first_post_html]).to include("主楼")
  end
end
