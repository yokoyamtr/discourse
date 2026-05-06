# frozen_string_literal: true

require "seed_data/categories"

# Historically the Uncategorized category was created by 20131022045114_add_uncategorized_category.rb
# in every environment, and this seed only filled in the rest of the default category set
# (Meta, Staff, General) for non-test installs. Now that the migration's data insert is
# gated, test specs that fabricate topics via SiteSetting.uncategorized_category_id no longer
# have a category to point at — so we always seed Uncategorized, and continue to skip the
# remaining defaults under test to keep specs operating on the same minimal category surface
# they always have.
seed = SeedData::Categories.with_default_locale
if Rails.env.test?
  seed.create(site_setting_names: ["uncategorized_category_id"])
else
  seed.create
end
