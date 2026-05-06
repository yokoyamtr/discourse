# frozen_string_literal: true

# Default Community sidebar section, its URLs, and the links that bind them. Originally
# inserted across the migrations:
#
#   20230411032053_insert_community_to_sidebar_sections.rb (section + 9 base links)
#   20241025045928_add_invites_link_to_sidebar.rb          (Invite)
#   20250626090725_add_my_messages_link_to_sidebar.rb      (My messages)
#   20250721043317_add_filter_link_to_sidebar.rb           (Filter)
#
# Those migrations now skip these inserts on fresh installs and the seeds below are the
# authoritative source. The list comes from SidebarUrl::COMMUNITY_SECTION_LINKS so adding a
# new link in future is a one-line model change plus a re-seed; the migrations above remain
# in place to upgrade existing sites past the point where the link did not yet exist.
#
# Runs exactly once per database via the sidebar_seeded flag (default false, set to true by
# either this seed on first run, or by 20260505222400_mark_existing_sites_as_seeded.rb for
# sites that already had the rows from the original migrations). Once true subsequent db:seed
# runs bail before touching the rows — letting admin customizations (renamed links,
# reordering, even destroying the public Community section from
# app/controllers/sidebar_sections_controller.rb#destroy) survive every deploy.
#
# We persist the flag via raw SQL because db:setup chains through db:create with
# GlobalSetting.skip_redis = true, and in that context the SiteSetting provider is
# LocalProcessProvider (in-memory only) — `SiteSetting.sidebar_seeded =` wouldn't survive
# the process.

return if SiteSetting.sidebar_seeded

begin
  community_section =
    SidebarSection
      .seed(:section_type) do |s|
        s.user_id = Discourse::SYSTEM_USER_ID
        s.title = "Community"
        s.public = true
        s.section_type = SidebarSection.section_types[:community]
      end
      .first

  SidebarUrl::COMMUNITY_SECTION_LINKS.each_with_index do |link, position|
    url =
      SidebarUrl
        .seed(:value, :name) do |u|
          u.name = link[:name]
          u.value = link[:path]
          u.icon = link[:icon]
          u.segment = link[:segment]
          u.external = false
        end
        .first

    SidebarSectionLink.seed(:sidebar_section_id, :linkable_type, :linkable_id) do |l|
      l.user_id = Discourse::SYSTEM_USER_ID
      l.linkable_id = url.id
      l.linkable_type = "SidebarUrl"
      l.sidebar_section_id = community_section.id
      l.position = position
    end
  end
ensure
  ActiveRecord::Base.connection.execute(<<~SQL)
    INSERT INTO site_settings (name, data_type, value, created_at, updated_at)
    VALUES ('sidebar_seeded', 5, 't', NOW(), NOW())
    ON CONFLICT (name) DO UPDATE SET value = 't', updated_at = NOW()
  SQL
end
