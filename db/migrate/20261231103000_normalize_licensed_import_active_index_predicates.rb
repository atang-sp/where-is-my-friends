# frozen_string_literal: true

class NormalizeLicensedImportActiveIndexPredicates < ActiveRecord::Migration[7.0]
  ACTIVE_OR_PREDICATE =
    "status = 'processing' OR status = 'preview' OR status = 'published'"
  LEGACY_IN_PREDICATE = "status IN ('processing', 'preview', 'published')"

  def up
    replace_partial_indexes(ACTIVE_OR_PREDICATE)
  end

  def down
    replace_partial_indexes(LEGACY_IN_PREDICATE)
  end

  private

  def replace_partial_indexes(predicate)
    remove_index :where_is_my_friends_licensed_imports,
                 name: "idx_wimf_licensed_import_daily_active",
                 if_exists: true
    add_index :where_is_my_friends_licensed_imports,
              :scheduled_for_date,
              unique: true,
              where: predicate,
              name: "idx_wimf_licensed_import_daily_active"

    remove_index :where_is_my_friends_licensed_imports,
                 name: "idx_wimf_licensed_import_source_active",
                 if_exists: true
    add_index :where_is_my_friends_licensed_imports,
              %i[source_type source_question_id],
              unique: true,
              where: predicate,
              name: "idx_wimf_licensed_import_source_active"
  end
end
