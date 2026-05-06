# frozen_string_literal: true

# Default automatic columns for the user directory. Originally inserted by
# 20210527131318_create_directory_columns.rb; that migration now skips this insert on fresh
# installs and the seed below is the authoritative source.
#
# Runs exactly once per database via the directory_columns_seeded flag (default false, set
# to true by either this seed on first run, or by
# 20260505222400_mark_existing_sites_as_seeded.rb for sites that already had the rows from
# the original migration). Once true subsequent db:seed runs bail before touching the table
# so admin customizations (disabled columns, reordered positions) survive every deploy.
#
# We persist the flag via raw SQL because db:setup chains through db:create with
# GlobalSetting.skip_redis = true, and in that context the SiteSetting provider is
# LocalProcessProvider (in-memory only) — `SiteSetting.directory_columns_seeded =` wouldn't
# survive the process.

return if SiteSetting.directory_columns_seeded

begin
  [
    { name: "likes_received", position: 1, icon: "heart" },
    { name: "likes_given", position: 2, icon: "heart" },
    { name: "topic_count", position: 3, icon: nil },
    { name: "post_count", position: 4, icon: nil },
    { name: "topics_entered", position: 5, icon: nil },
    { name: "posts_read", position: 6, icon: nil },
    { name: "days_visited", position: 7, icon: nil },
  ].each do |column|
    DirectoryColumn.seed(:name) do |c|
      c.name = column[:name]
      c.automatic_position = column[:position]
      c.position = column[:position]
      c.icon = column[:icon]
      c.enabled = true
      c.type = DirectoryColumn.types[:automatic]
    end
  end
ensure
  ActiveRecord::Base.connection.execute(<<~SQL)
    INSERT INTO site_settings (name, data_type, value, created_at, updated_at)
    VALUES ('directory_columns_seeded', 5, 't', NOW(), NOW())
    ON CONFLICT (name) DO UPDATE SET value = 't', updated_at = NOW()
  SQL
end
