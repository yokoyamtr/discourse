# frozen_string_literal: true

if SiteSetting.notification_email == SiteSetting.defaults[:notification_email]
  # don't crash for invalid hostname, which is possible in dev
  begin
    SiteSetting.notification_email = "noreply@#{Discourse.current_hostname}"
  rescue Discourse::InvalidParameters
    if Rails.env.production?
      STDERR.puts "WARNING: Discourse hostname: #{Discourse.current_hostname} is not a valid domain for emails!"
    end
  end
end

# api_key_last_used_epoch was previously inserted by 20191101113230_add_revoked_at_to_api_key.rb;
# that migration now skips this for fresh installs. ApiKey#self.last_used_epoch reads it via
# .presence so any value is fine — we use the install time as a sensible high-water mark.
SiteSetting.api_key_last_used_epoch = Time.now if SiteSetting.api_key_last_used_epoch.blank?

# VAPID keypair for Web Push. Previously bootstrapped by
# config/initializers/100-push-notifications.rb on every Rails boot; that initializer is gone
# now and this seed is the only place keys are generated. Regenerated whenever vapid_base_url
# drifts from Discourse.base_url, which invalidates the old keypair (push subscriptions are
# bound to {URL, public_key}); on regen we drop the now-orphaned subscriptions.
if SiteSetting.vapid_public_key.blank? || SiteSetting.vapid_private_key.blank? ||
     SiteSetting.vapid_public_key_bytes.blank? || SiteSetting.vapid_base_url != Discourse.base_url
  require "web-push"
  vapid_key = WebPush.generate_key

  SiteSetting.vapid_public_key = vapid_key.public_key
  SiteSetting.vapid_private_key = vapid_key.private_key
  SiteSetting.vapid_public_key_bytes =
    Base64.urlsafe_decode64(SiteSetting.vapid_public_key).bytes.join("|")
  SiteSetting.vapid_base_url = Discourse.base_url

  PushSubscription.delete_all if ActiveRecord::Base.connection.table_exists?(:push_subscriptions)
end

# Server secret used to authenticate the push notifications service worker. Previously
# bootstrapped by config/initializers/005-site_settings.rb on every Rails boot; that
# initializer no longer regenerates it. Regenerate if missing or mis-shaped (32 hex chars).
unless String === SiteSetting.push_api_secret_key && SiteSetting.push_api_secret_key.length == 32
  SiteSetting.push_api_secret_key = SecureRandom.hex
end

# "Congratulations, you installed Discourse!" banner shown on the homepage until the first
# human admin signs in. Previously written by config/initializers/006-ensure_login_hint.rb on
# every Rails boot; that initializer is gone now. The hint is only refreshed while no admin
# exists — once one signs in, the banner stays at whatever the seed last wrote (until an
# operator clears it via the admin UI).
if User.limit(20).count < 20 && User.where(admin: true).human_users.count == 0
  notice =
    if GlobalSetting.developer_emails.blank?
      "Congratulations, you installed Discourse! Unfortunately, no administrator emails were defined during setup, so finalizing the configuration <a href='https://meta.discourse.org/t/create-admin-account-from-console/17274'>may be difficult</a>."
    else
      emails = GlobalSetting.developer_emails.split(",")
      emails =
        if emails.length > 1
          emails[0..-2].join(", ") << " or #{emails[-1]} "
        else
          emails[0]
        end
      "Congratulations, you installed Discourse! Register a new admin account with #{emails} to finalize configuration."
    end

  if notice != SiteSetting.global_notice
    SiteSetting.global_notice = notice
    SiteSetting.has_login_hint = true
  end
end
