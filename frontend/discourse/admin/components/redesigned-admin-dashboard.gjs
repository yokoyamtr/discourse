import Component from "@glimmer/component";
import { service } from "@ember/service";
import AdminDashboardSiteTraffic from "discourse/admin/components/admin-dashboard-site-traffic";
import DashboardDateRange from "discourse/admin/components/dashboard/date-range";
import DashboardEngagement from "discourse/admin/components/dashboard/engagement";
import DashboardHighlights from "discourse/admin/components/dashboard/highlights";
import DashboardReports from "discourse/admin/components/dashboard/reports";
import DashboardTraffic from "discourse/admin/components/dashboard/traffic";
import DToggleSwitch from "discourse/components/d-toggle-switch";
import DMenu from "discourse/float-kit/components/d-menu";
import icon from "discourse/helpers/d-icon";
import { i18n } from "discourse-i18n";

const sections = [
  {
    id: "highlights",
    label: "admin.dashboard.sections.highlights.title",
    visible: true,
  },
  {
    id: "reports",
    label: "admin.dashboard.sections.reports.title",
    visible: true,
  },
  {
    id: "traffic",
    label: "admin.dashboard.sections.traffic.title",
    visible: true,
  },
  {
    id: "engagement",
    label: "admin.dashboard.sections.engagement.title",
    visible: true,
  },
];

export default class RedesignedAdminDashboard extends Component {
  @service siteSettings;

  get useExperimentalSiteTraffic() {
    return this.siteSettings.experimental_dashboard_improvements_site_traffic;
  }

  <template>
    <div class="db-toolbar">
      <h1>Dashboard</h1>

      <div class="db-toolbar__actions">
        <DashboardDateRange
          @period={{@period}}
          @startDate={{@startDate}}
          @endDate={{@endDate}}
          @setPeriod={{@setPeriod}}
          @setCustomDateRange={{@setCustomDateRange}}
        />

        <DMenu
          @identifier="db-customise"
          @icon="gear"
          @label="Customise"
          @triggerClass="btn-default"
          @modalForMobile={{true}}
        >
          <:content>
            <div class="db-customise">
              <ul class="db-customise__list">
                {{#each sections as |s|}}
                  <li class="db-customise__row">
                    <span class="db-customise__drag-handle">{{icon
                        "grip-vertical"
                      }}</span>
                    <span class="db-customise__section-name">{{i18n
                        s.label
                      }}</span>
                    <DToggleSwitch @state={{s.visible}} />
                  </li>
                {{/each}}
              </ul>
            </div>
          </:content>
        </DMenu>
      </div>
    </div>

    <div class="db-main">
      <DashboardHighlights @startDate={{@startDate}} @endDate={{@endDate}} />
      <DashboardReports @startDate={{@startDate}} @endDate={{@endDate}} />
      {{!
        Site traffic: under the experimental flag we render the working
        prototype (which manages its own period selector and section chrome
        via Dashboard::Section); otherwise the placeholder Dashboard::Traffic
        from #39841 stays in for the broader dashboard layout.
      }}
      {{#if this.useExperimentalSiteTraffic}}
        <AdminDashboardSiteTraffic />
      {{else}}
        <DashboardTraffic @startDate={{@startDate}} @endDate={{@endDate}} />
      {{/if}}
      <DashboardEngagement @startDate={{@startDate}} @endDate={{@endDate}} />
    </div>
  </template>
}
