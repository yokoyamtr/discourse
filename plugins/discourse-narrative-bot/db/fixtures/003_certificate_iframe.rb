# frozen_string_literal: true

# The discobot certificate is rendered as an iframe pointing at the local /discobot/certificate.svg
# endpoint, so the host needs to be present in `allowed_iframes`. Previously appended on every
# Rails boot from plugins/discourse-narrative-bot/plugin.rb's after_initialize block; moved
# here so the data lives in seeds rather than in process state. Re-runs at every db:seed pick
# up base_url changes.
return if !SiteSetting.discourse_narrative_bot_enabled

certificate_path = "#{Discourse.base_url}/discobot/certificate.svg"
if SiteSetting.allowed_iframes.exclude?(certificate_path)
  SiteSetting.allowed_iframes =
    SiteSetting.allowed_iframes.split("|").append(certificate_path).join("|")
end
