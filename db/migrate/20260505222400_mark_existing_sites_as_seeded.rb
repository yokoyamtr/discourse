# frozen_string_literal: true

# Companion to db/fixtures/008_directory_columns.rb and db/fixtures/700_sidebar.rb.
#
# Both fixtures gate on a hidden site setting (`directory_columns_seeded` /
# `sidebar_seeded`, default false in config/site_settings.yml) so they only populate the
# table on first run, then flip the flag to true. That works fine for fresh installs.
#
# For existing sites the table is already populated by the original migrations and may
# contain admin customizations (renamed sidebar links, disabled directory columns, etc.) —
# we never want the new seed's SeedFu upserts to clobber them. This migration sets the flag
# to true on existing sites so the seed bails immediately.

class MarkExistingSitesAsSeeded < ActiveRecord::Migration[8.0]
  def up
    return if Migration::Helpers.new_site?

    execute(<<~SQL)
      INSERT INTO site_settings (name, data_type, value, created_at, updated_at)
      VALUES
        ('sidebar_seeded', 5, 't', NOW(), NOW()),
        ('directory_columns_seeded', 5, 't', NOW(), NOW())
      ON CONFLICT (name) DO UPDATE SET value = 't', updated_at = NOW()
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
