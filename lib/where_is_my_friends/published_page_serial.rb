# frozen_string_literal: true

module WhereIsMyFriends
  module PublishedPageSerial
    REPLY_VISIBLE_RE = /\[reply-visible\]/i
    REPLY_VISIBLE_TAGS_RE = %r{\[/?reply-visible\]}i
    HEADING_LINE_RE = /\A\#{1,6}\s+(.+?)\s*\#*\z/
    EMPHASIS_WRAP_RE = /\A(?:\*\*|__|[*_`])(.+?)(?:\*\*|__|[*_`])\z/
    MAX_TITLE_LENGTH = 80

    def self.build(topic, guardian: nil)
      enabled =
        SiteSetting.where_is_my_friends_enabled &&
          SiteSetting.where_is_my_friends_published_page_author_posts_enabled

      return disabled_result(topic, guardian: guardian) unless enabled

      max_posts =
        SiteSetting.where_is_my_friends_published_page_max_author_posts.to_i
      max_posts = 50 if max_posts <= 0

      author_posts =
        Post
          .where(
            topic_id: topic.id,
            user_id: topic.user_id,
            post_type: Post.types[:regular],
            deleted_at: nil,
            hidden: false,
          )
          .where("post_number > 1")
          .order(:post_number)
          .limit(max_posts)
          .to_a

      anchor_post_numbers = Set.new([1, *author_posts.map(&:post_number)])
      first_post = topic.first_post
      first_post_hidden =
        first_post.present? && first_post.hidden? &&
          !guardian&.can_see_hidden_post?(first_post)

      first_post_html = nil
      first_post_locked_chapter = nil

      if first_post.present? && !first_post_hidden
        if reply_visible?(first_post)
          prefix, suffix = split_first_post_reply_visible(first_post.raw.to_s)
          first_post_html =
            if prefix.present?
              rewrite_topic_links(
                PrettyText.cook(prefix),
                topic.id,
                anchor_post_numbers,
              )
            else
              ""
            end
          first_post_locked_chapter = {
            post_number: 1,
            title: extract_title_from_text(suffix.presence || prefix),
            approx_chars: approx_char_count(suffix),
          }
        else
          first_post_html =
            rewrite_topic_links(
              first_post.cooked.to_s,
              topic.id,
              anchor_post_numbers,
            )
        end
      end

      blocks = []
      locked_count = 0

      if first_post_locked_chapter
        blocks << { type: :locked_group, chapters: [first_post_locked_chapter] }
        locked_count += 1
      end

      author_posts.each do |post|
        if reply_visible?(post)
          chapter = {
            post_number: post.post_number,
            title: extract_title(post),
            approx_chars: approx_char_count(post.raw.to_s),
          }
          if blocks.last && blocks.last[:type] == :locked_group
            blocks.last[:chapters] << chapter
          else
            blocks << { type: :locked_group, chapters: [chapter] }
          end
          locked_count += 1
        else
          blocks << {
            type: :post,
            post_number: post.post_number,
            cooked:
              rewrite_topic_links(
                post.cooked.to_s,
                topic.id,
                anchor_post_numbers,
              ),
          }
        end
      end

      community_reply_count =
        Post
          .where(
            topic_id: topic.id,
            post_type: Post.types[:regular],
            deleted_at: nil,
            hidden: false,
          )
          .where.not(user_id: topic.user_id)
          .count

      {
        enabled: true,
        first_post_html: first_post_html,
        first_post_hidden: first_post_hidden,
        blocks: blocks,
        locked_count: locked_count,
        community_reply_count: community_reply_count,
      }
    end

    def self.disabled_result(topic, guardian: nil)
      first_post = topic.first_post
      first_post_hidden =
        first_post.present? && first_post.hidden? &&
          !guardian&.can_see_hidden_post?(first_post)

      {
        enabled: false,
        first_post_html:
          first_post.present? && !first_post_hidden ? first_post.cooked.to_s : nil,
        first_post_hidden: first_post_hidden,
        blocks: [],
        locked_count: 0,
        community_reply_count: 0,
      }
    end

    def self.reply_visible?(post)
      post.raw.to_s.match?(REPLY_VISIBLE_RE)
    end

    def self.split_first_post_reply_visible(raw)
      index = raw.index(REPLY_VISIBLE_RE)
      return [raw, ""] unless index

      prefix = raw[0...index].strip
      suffix = raw[index..].gsub(REPLY_VISIBLE_TAGS_RE, "").strip
      [prefix, suffix]
    end

    def self.extract_title(post)
      extract_title_from_text(post.raw.to_s)
    end

    def self.extract_title_from_text(raw)
      cleaned = raw.to_s.gsub(REPLY_VISIBLE_TAGS_RE, "")
      first_line = cleaned.each_line.map(&:strip).find(&:present?)
      return nil if first_line.blank?

      if (match = first_line.match(HEADING_LINE_RE))
        heading = match[1].strip
        return heading.truncate(MAX_TITLE_LENGTH) if heading.present?
      end

      stripped = strip_emphasis(first_line)
      return nil if stripped.blank? || stripped.length > MAX_TITLE_LENGTH

      stripped
    end

    def self.strip_emphasis(line)
      text = line.strip
      3.times do
        match = text.match(EMPHASIS_WRAP_RE)
        break unless match

        text = match[1].strip
      end
      text
    end

    def self.approx_char_count(raw)
      raw.to_s.gsub(REPLY_VISIBLE_TAGS_RE, "").gsub(/\s+/, "").length
    end

    def self.rewrite_topic_links(cooked_html, topic_id, anchor_post_numbers)
      return "" if cooked_html.blank?
      return cooked_html if anchor_post_numbers.blank?

      fragment = Nokogiri::HTML::DocumentFragment.parse(cooked_html)
      modified = false

      fragment.css("a[href]").each do |link|
        post_number = extract_same_topic_post_number(link["href"].to_s, topic_id)
        next unless post_number
        next if anchor_post_numbers.exclude?(post_number)

        link["href"] = "#published-post-#{post_number}"
        modified = true
      end

      modified ? fragment.to_html : cooked_html
    end

    def self.extract_same_topic_post_number(href, topic_id)
      return nil if href.blank?

      uri =
        begin
          URI.parse(href)
        rescue URI::InvalidURIError
          return nil
        end

      current_host = Discourse.current_hostname.downcase
      if uri.scheme.present?
        return nil if %w[http https].exclude?(uri.scheme.downcase)
        return nil unless uri.host&.downcase == current_host
      elsif uri.host.present?
        return nil unless uri.host.downcase == current_host
      end

      path = uri.path.to_s
      base_path = Discourse.base_path.to_s
      if base_path.present? && path.start_with?(base_path)
        path = path.delete_prefix(base_path)
      end

      link_re = %r{\A/t/(?:[^/]+/)?#{Regexp.escape(topic_id.to_s)}/(\d+)/?\z}i
      match = path.match(link_re)
      match ? match[1].to_i : nil
    end
  end
end
