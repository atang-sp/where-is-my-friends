# frozen_string_literal: true

module WhereIsMyFriends
  class ViewerAwareMemberSelection
    DEFAULT_SCAN_MULTIPLIER = 3
    Result = Struct.new(:items, :limited, keyword_init: true)

    def self.eligible_users(scope = User.all)
      scope.activated.not_staged.not_suspended.not_silenced
    end

    def initialize(viewer:, guardian: nil, blocked_user_ids: nil)
      @viewer = viewer
      @guardian = guardian || viewer.guardian
      @blocked_user_ids = blocked_user_ids if blocked_user_ids
    end

    def account_eligible?(member)
      member.active? && !member.staged? && !member.suspended? &&
        !member.silenced?
    end

    def visible?(member)
      account_eligible?(member) && @guardian.can_see_profile?(member) &&
        !blocked_relationship?(member)
    end

    def select(scope:, limit:, scan_limit: limit, &member_for)
      member_for ||= ->(item) { item }
      selected = []
      offset = 0
      limited = false

      while offset < scan_limit
        batch_limit = [limit, scan_limit - offset].min
        batch = scope.offset(offset).limit(batch_limit).to_a
        break if batch.empty?

        selected.concat(batch.select { |item| visible?(member_for.call(item)) })
        break if selected.length >= limit || batch.length < batch_limit

        offset += batch.length
        if offset >= scan_limit
          limited = scope.offset(offset).exists?
          break
        end
      end

      Result.new(items: selected.first(limit), limited: limited)
    end

    private

    def blocked_relationship?(member)
      return false if @viewer.blank? || member.blank?

      blocked_user_ids.include?(member.id)
    end

    def blocked_user_ids
      return @blocked_user_ids if defined?(@blocked_user_ids)

      @blocked_user_ids = begin
        viewer_id = @viewer.id
        muted =
          MutedUser
            .where(
              "user_id = :id OR muted_user_id = :id",
              id: viewer_id
            )
            .pluck(:user_id, :muted_user_id)
            .flatten
        ignored =
          IgnoredUser
            .where(expiring_at: Time.current..)
            .where(
              "user_id = :id OR ignored_user_id = :id",
              id: viewer_id
            )
            .pluck(:user_id, :ignored_user_id)
            .flatten

        (muted + ignored).to_set - [viewer_id]
      end
    end
  end
end
