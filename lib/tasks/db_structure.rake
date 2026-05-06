# frozen_string_literal: true

# Tasks for maintaining db/structure.sql — the canonical schema dump that lets a fresh
# install run `db:setup` instead of replaying every migration. db.rake owns the runtime
# migrate/seed/rollback flow; this file owns the dump-and-verify flow.

# Tables that hold Rails bookkeeping rather than application data. These will always be
# non-empty after a migrate.
SCHEMA_BOOKKEEPING_TABLES = %w[
  schema_migrations
  schema_migration_details
  ar_internal_metadata
].freeze

def ensure_no_extra_plugins!
  bundled =
    `script/list_bundled_plugins`.split("\n")
      .map(&:strip)
      .reject(&:empty?)
      .map { |path| File.expand_path(path) }
  installed = Dir["plugins/*"].select { |p| File.directory?(p) }.map { |p| File.expand_path(p) }
  extras = installed - bundled
  return if extras.empty?

  abort <<~MSG.strip
    Refusing to run: found #{extras.length} non-core plugin(s) under plugins/:
      - #{extras.map { |p| Pathname.new(p).relative_path_from(Rails.root).to_s }.join("\n  - ")}

    These tasks operate on the bundled core plugin set only (see script/list_bundled_plugins).
    Move or uninstall the extra plugins, then try again.
  MSG
end

# Runs the supplied block inside a freshly-initialised TemporaryDb. Blocks against the parent
# Rails process's connection by switching ENV vars; the block is expected to shell out via
# `system` so the subprocess picks them up.
def with_temp_db_for_structure_dump
  require "temporary_db"

  db = TemporaryDb.new
  db.start
  begin
    db.with_env { yield db }
  ensure
    db.stop
    db.remove
  end
end

# Common env shared by db:dump_structure and db:check_structure_dump's subprocesses. We pass
# RAILS_ENV=test so the run never touches a real dev/prod DB; LOAD_PLUGINS=1 ensures core
# plugin migrations are applied; SKIP_SEED_FU=1 keeps the dump migration-only; and
# SKIP_OPTIMIZE_ICONS=1 stops SiteIconManager from inserting an optimized_images row at the
# end of execute_db_migration.
TEMP_DB_DUMP_ENV = "RAILS_ENV=test LOAD_PLUGINS=1 SKIP_SEED_FU=1 SKIP_OPTIMIZE_ICONS=1"

desc "Migrate a clean disposable database and dump its schema to db/structure.sql"
task "db:dump_structure" => :environment do
  ensure_no_extra_plugins!

  with_temp_db_for_structure_dump do |_db|
    system("#{TEMP_DB_DUMP_ENV} bin/rails db:migrate db:schema:dump", exception: true)
  end

  STDERR.puts "Wrote db/structure.sql"
end

desc "CI guard: db/structure.sql is up-to-date and migrations leave no unexpected rows"
task "db:check_structure_dump" => :environment do
  require "open3"
  require "tmpdir"

  ensure_no_extra_plugins!

  failures = []

  with_temp_db_for_structure_dump do |_db|
    # 1. Migrate the clean DB (no seeds), then assert the only rows present are Rails
    #    bookkeeping or one of the boot-time site_settings rows above.
    system(
      "#{TEMP_DB_DUMP_ENV} bin/rails db:migrate db:_assert_no_unexpected_rows",
      exception: true,
    )

    # 2. Dump the migrated schema to a temp file and diff it against the committed file.
    Dir.mktmpdir("discourse-structure-check") do |dir|
      candidate = File.join(dir, "structure.sql")
      system(
        { "SCHEMA" => candidate },
        "#{TEMP_DB_DUMP_ENV} bin/rails db:schema:dump",
        exception: true,
      )

      diff, status = Open3.capture2("diff", "-u", "db/structure.sql", candidate)
      failures << <<~MSG unless status.success?
          db/structure.sql is out of date. Run:

            bin/rake db:dump_structure

          and commit the regenerated file. Diff:

          #{diff}
        MSG
    end
  end

  abort(failures.join("\n\n")) if failures.any?
  STDERR.puts "db/structure.sql is up-to-date and migrations leave no unexpected rows."
end

# Subprocess helper used by db:check_structure_dump. Connects to the *current* DB (which
# inside the TemporaryDb subprocess is the temp one), inventories every public table, and
# fails if anything outside SCHEMA_BOOKKEEPING_TABLES + ALLOWED_BOOT_SITE_SETTINGS holds rows.
task "db:_assert_no_unexpected_rows" => :environment do
  unexpected = []

  table_names = DB.query_single(<<~SQL)
      SELECT relname FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE c.relkind = 'r' AND n.nspname = 'public'
      ORDER BY relname
    SQL

  table_names.each do |table|
    next if SCHEMA_BOOKKEEPING_TABLES.include?(table)

    quoted = ActiveRecord::Base.connection.quote_table_name(table)
    count = DB.query_single("SELECT count(*) FROM #{quoted}").first
    next if count == 0

    unexpected << "#{table} (#{count} rows)"
  end

  abort <<~MSG.strip if unexpected.any?
      A fresh `db:migrate` (no seeds) left rows in application tables. The data should be
      moved to a seed fixture in db/fixtures/ (or a plugin's db/fixtures/), with any
      remaining migration body gated on `Migration::Helpers.existing_site?` so it only fires
      for upgrade paths.

      Unexpected rows:
        - #{unexpected.join("\n  - ")}
    MSG
end
