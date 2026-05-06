# frozen_string_literal: true
class AddRevokedAtToApiKey < ActiveRecord::Migration[5.2]
  def up
    add_column :api_keys, :revoked_at, :datetime
    add_column :api_keys, :description, :text

    # api_key_last_used_epoch is populated by db/fixtures/990_settings.rb on every db:seed.
    # The fixture is a no-op on existing sites that already have the row (.blank? check).

    remove_index :api_keys, :user_id # Remove unique index
    add_index :api_keys, :user_id
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
