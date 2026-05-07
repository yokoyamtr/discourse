import Component from "@glimmer/component";
import Report from "discourse/admin/models/report";
import { number } from "discourse/lib/formatter";
import { makeArray } from "discourse/lib/helpers";
import Chart from "./chart";

function getCSSColor(varName) {
  return getComputedStyle(document.documentElement)
    .getPropertyValue(varName)
    .trim();
}

function hexToRgba(hex, alpha) {
  const r = parseInt(hex.slice(1, 3), 16);
  const g = parseInt(hex.slice(3, 5), 16);
  const b = parseInt(hex.slice(5, 7), 16);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

const emptyTooltipPlugin = {
  id: "emptyTooltipPlugin",
  beforeDraw(chart) {
    const tooltip = chart.tooltip;
    if (!tooltip || tooltip.opacity === 0) {
      return;
    }
    const allZero = tooltip.dataPoints?.every((dp) => !dp.parsed.y);
    if (allZero) {
      tooltip.opacity = 0;
    }
  },
};

const gradientPlugin = {
  id: "gradientPlugin",
  beforeDatasetsDraw(chart) {
    const { ctx } = chart;
    chart.data.datasets.forEach((dataset, datasetIndex) => {
      if (!dataset._baseColor) {
        return;
      }
      const meta = chart.getDatasetMeta(datasetIndex);
      if (!meta.data.length) {
        return;
      }

      const gradients = meta.data.map((bar) => {
        const { x, y, width, base } = bar.getProps(
          ["x", "y", "width", "base"],
          true
        );
        if (!x || !y || !width || !base) {
          return;
        }
        const gradient = ctx.createLinearGradient(
          x - width / 2,
          y,
          x + width / 2,
          base
        );
        gradient.addColorStop(0, dataset._baseColor);
        gradient.addColorStop(1, hexToRgba(dataset._baseColor, 0.7));
        return gradient;
      });

      dataset.backgroundColor = gradients;
    });
  },
};

export default class AdminReportStackedChart extends Component {
  get chartConfig() {
    const { model, options } = this.args;

    const chartOptions = options || {};
    chartOptions.hiddenLabels ??= [];

    const chartData = makeArray(model.chartData || model.data).map(
      (series) => ({
        label: series.label,
        color: series.color,
        data: Report.collapse(model, series.data, chartOptions.chartGrouping),
        req: series.req,
      })
    );

    const data = {
      labels: chartData[0].data.map((point) => point.x),
      datasets: chartData.map((series) => ({
        label: series.label,
        stack: "pageviews-stack",
        data: series.data,
        backgroundColor: series.color,
        _baseColor: series.color, // Store for gradient plugin
        hidden: chartOptions.hiddenLabels.includes(series.req),
        borderRadius: 2,
        maxBarThickness: 30,
        req: series.req,
      })),
    };

    const prefersReducedMotion = window.matchMedia(
      "(prefers-reduced-motion: reduce)"
    ).matches;

    return {
      type: "bar",
      data,
      plugins: [
        gradientPlugin,
        // emptyTooltipPlugin hides the tooltip on bars where every series
        // is zero. Some reports (e.g., site traffic with filled-in
        // missing-data days) want to show "0" on those bars instead, so
        // the plugin is opt-out via chartOptions.showEmptyTooltip.
        ...(chartOptions.showEmptyTooltip ? [] : [emptyTooltipPlugin]),
      ],
      options: {
        responsive: true,
        maintainAspectRatio: false,
        hover: { mode: "index" },
        animation: {
          duration: prefersReducedMotion ? 0 : 300,
        },
        plugins: {
          legend: {
            display: chartOptions.showLegend ?? true,
            position: "bottom",
            onClick: (e, legendItem, legend) => {
              const index = legendItem.datasetIndex;
              const ci = legend.chart;
              const req = chartData[index].req;

              if (ci.isDatasetVisible(index)) {
                ci.hide(index);
                if (!chartOptions.hiddenLabels.includes(req)) {
                  chartOptions.hiddenLabels.push(req);
                }
              } else {
                ci.show(index);
                chartOptions.hiddenLabels = chartOptions.hiddenLabels.filter(
                  (l) => l !== req
                );
              }
            },
            labels: {
              usePointStyle: true,
              pointStyle: "rectRounded",
              padding: 25,
              boxWidth: 10,
              boxHeight: 10,
              generateLabels: (chart) => {
                const textColor = getCSSColor("--primary-high");
                return chart.data.datasets.map((dataset, i) => {
                  const isVisible = chart.isDatasetVisible(i);
                  return {
                    text: dataset.label,
                    fontColor: textColor,
                    fillStyle: isVisible ? dataset._baseColor : "transparent",
                    strokeStyle: dataset._baseColor,
                    lineWidth: 2,
                    hidden: false,
                    datasetIndex: i,
                    pointStyle: "rectRounded",
                  };
                });
              },
            },
          },
          tooltip: chartOptions.tooltipExternal
            ? {
                enabled: false,
                external: chartOptions.tooltipExternal,
                mode: "index",
                intersect: false,
              }
            : {
                mode: "index",
                intersect: false,
                backgroundColor: getCSSColor("--primary"),
                titleColor: getCSSColor("--secondary"),
                bodyColor: getCSSColor("--secondary"),
                footerColor: getCSSColor("--secondary"),
                titleMarginBottom: 16,
                footerMarginTop: 16,
                padding: {
                  left: 20,
                  right: 20,
                  top: 12,
                  bottom: 12,
                },
                bodySpacing: 8,
                cornerRadius: 8,
                boxPadding: 4,
                callbacks: {
                  beforeFooter: (tooltipItem) => {
                    const total = tooltipItem.reduce(
                      (sum, item) => sum + parseInt(item.parsed.y || 0, 10),
                      0
                    );
                    return `Total: ${total.toLocaleString()}`;
                  },
                  title:
                    chartOptions.tooltipTitleCallback ||
                    ((tooltipItem) =>
                      moment(tooltipItem[0].parsed.x).format("LL")),
                },
              },
        },

        layout: {
          padding: {
            left: 0,
            top: 0,
            right: 0,
            bottom: 0,
          },
        },
        scales: {
          y: {
            stacked: true,
            display: true,
            beginAtZero: true,
            grid: {
              color: getCSSColor("--primary-very-low"),
            },
            ticks: {
              color: getCSSColor("--primary-medium"),
              font: { size: 11 },
              callback: (label) => number(label),
              sampleSize: 5,
              maxRotation: chartOptions.yMaxRotation ?? 25,
              minRotation: 0,
              ...(chartOptions.yStepSize !== undefined &&
              chartOptions.yStepSize !== null
                ? { stepSize: chartOptions.yStepSize }
                : chartOptions.yStepSize === undefined
                  ? { stepSize: 1 }
                  : {}),
              ...(chartOptions.yMaxTicksLimit !== undefined
                ? { maxTicksLimit: chartOptions.yMaxTicksLimit }
                : {}),
            },
          },
          x: {
            stacked: true,
            display: true,

            grid: { display: false },
            type: "time",
            time: {
              unit: chartOptions.chartGrouping
                ? Report.unitForGrouping(chartOptions.chartGrouping)
                : Report.unitForDatapoints(data.labels.length),
              // Align week ticks to ISO week (Monday → Sunday) so weekly
              // bar labels sit under each bar's center.
              isoWeekday: 1,
            },
            // Extend the visible x-range past the last bucket when xMax is
            // provided. Without this, Chart.js fits the axis tight to the
            // last data point and the rightmost bar can render with 0
            // visible width. `bounds: "ticks"` further ensures the axis
            // extends to the nearest tick boundary on each side.
            ...(chartOptions.xMax
              ? { max: chartOptions.xMax, bounds: "ticks" }
              : {}),
            // afterBuildTicks: ensure the first and last data-position
            // ticks are always present even after autoSkip thinning. Only
            // applied when xPinFirstLast is set so other reports keep
            // Chart.js's default tick behavior.
            ...(chartOptions.xPinFirstLast
              ? {
                  afterBuildTicks: (axis) => {
                    const firstX = data.labels[0];
                    const lastX = data.labels[data.labels.length - 1];
                    const firstMs = +new Date(firstX);
                    const lastMs = +new Date(lastX);
                    const has = (v) => axis.ticks.some((t) => t.value === v);
                    if (!has(firstMs)) {
                      axis.ticks.unshift({ value: firstMs, label: "" });
                    }
                    if (!has(lastMs)) {
                      axis.ticks.push({ value: lastMs, label: "" });
                    }
                  },
                }
              : {}),
            ticks: {
              color: getCSSColor("--primary-medium"),
              font: { size: 11 },
              sampleSize: 5,
              maxRotation: 50,
              minRotation: 0,
              autoSkip: chartOptions.xAutoSkip ?? false,
              ...(chartOptions.xPinFirstLast ? { source: "data" } : {}),
              ...(chartOptions.xMaxTicksLimit !== undefined
                ? { maxTicksLimit: chartOptions.xMaxTicksLimit }
                : {}),
              ...(chartOptions.xTicksCallback
                ? { callback: chartOptions.xTicksCallback }
                : {}),
              ...(chartOptions.xTickColorCallback
                ? { color: chartOptions.xTickColorCallback }
                : {}),
            },
          },
        },
      },
    };
  }

  <template>
    <Chart
      @chartConfig={{this.chartConfig}}
      class="admin-report-chart admin-report-stacked-chart"
    />
  </template>
}
