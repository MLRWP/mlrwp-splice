# Plotting functions for the website: actuals against forecasts by accident, development and
# calendar period, in one consistent style. Copied from the reserving-dataviz skill's
# reference/reserving_plot_functions.R (style, periods, interactive plot), with the plot background
# fixed to white so black actuals stay visible under the site's dark theme.
#
# Definitions only. The page's setup loads data.table and plotly and sources this file.


## ---- style ----
# Distinct hues for models, in a fixed order chosen so neighbours contrast. Validated with
# ValidatePalette() on white: every colour >= 3:1 contrast, adjacent pairs >= 15 apart (OKLab x 100)
# under normal vision and >= 8 under protanopia and deuteranopia. Order matters: models take slots
# 1, 2, 3, ... in the order given, never re-ranked.
model_palette = c("#2a78d6", "#d95926", "#199e70", "#c98500", "#d55181", "#008300", "#6250d6", "#e34948")

# Benchmarks: greys, told apart by line type. Named benchmarks get fixed types; others take the
# remaining types in order.
benchmark_dash = c("Chain ladder" = "dot", "Do nothing" = "dash", "Case estimates" = "dash")
benchmark_dash_order = c("dot", "dash", "dashdot", "longdash", "longdashdot")
benchmark_grey = c("#4d4d4d", "#7a7a7a")

# plotly dash names -> ggplot2 linetypes
dash_to_linetype = c(solid = "solid", dot = "dotted", dash = "dashed", dashdot = "dotdash",
                     longdash = "longdash", longdashdot = "twodash")

# One row per series: colour, plotly dash, ggplot linetype, width, role. Build it ONCE from the full
# list of series, so a series keeps its colour however the plot is filtered.
#   series      every series, in display order (actual, then benchmarks, then models reads best)
#   actual      the name of the actuals series: black, solid, thicker, with markers
#   benchmarks  names of benchmark series: greys with dotted / dashed lines
#   palette     "diverging" (the default): distinct, easily told-apart hues. "gradient": one hue from
#               light to dark in model order, for an ordered ladder (M1 -> M9) where the order
#               itself is the message
#   gradient_ends  light and dark ends of the gradient (the light end keeps >= 2:1 on white)
reserving_style = function(series, actual = "Actual", benchmarks = intersect(series, names(benchmark_dash)),
                          palette = c("diverging", "gradient"), gradient_ends = c("#86b6ef", "#0d366b")) {
  palette = match.arg(palette)
  stopifnot(actual %in% series, !anyDuplicated(series))
  models = setdiff(series, c(actual, benchmarks))
  n = length(models)
  if (palette == "diverging") {
    # Never generate a ninth hue. Models 9-16 reuse hues 1-8 with a long-dashed line instead.
    if (n > 2 * length(model_palette)) stop("more than 16 models: plot fewer, or use palette = \"gradient\"")
    if (n > length(model_palette)) warning("more than 8 models: models 9+ reuse the hues with long dashes; consider palette = \"gradient\"")
    model_col = rep_len(model_palette, n)
    model_dash = ifelse(seq_len(n) > length(model_palette), "longdash", "solid")
  } else {
    model_col = if (n == 1) gradient_ends[2] else grDevices::colorRampPalette(gradient_ends, space = "Lab")(n)
    model_dash = rep("solid", n)
  }
  bench_dash = ifelse(benchmarks %in% names(benchmark_dash), benchmark_dash[benchmarks], NA)
  free = setdiff(benchmark_dash_order, bench_dash)
  bench_dash[is.na(bench_dash)] = rep_len(free, sum(is.na(bench_dash)))
  st = rbind(
    data.table(series = actual, role = "actual", colour = "#000000", dash = "solid", width = 3),
    data.table(series = benchmarks, role = rep("benchmark", length(benchmarks)),
               colour = rep_len(benchmark_grey, length(benchmarks)), dash = bench_dash, width = rep(2, length(benchmarks))),
    data.table(series = models, role = rep("model", n), colour = model_col, dash = model_dash, width = rep(2, n))
  )
  st[, linetype := dash_to_linetype[dash]]
  st[match(series, st$series)]
}


## ---- periods ----
# Calendar period from accident and development period. dev_base is the development index of the
# accident period itself: 0 if development counts from 0, 1 if from 1. State which, on the axis.
calendar_period = function(accident, development, dev_base = 1) accident + development - dev_base

# Totals along each axis. `d` is LONG: one row per cell (or claim) and series, with a `value` column,
# a `series` column, an optional `view` column (a dropdown entry: portfolio, data set, ...), and one
# column per axis named in `axes`. Returns axis, period, series, value [, view].
#   axes  named: display title = column, e.g. c("Accident quarter" = "acc", "Development quarter" = "dev",
#         "Calendar quarter" = "cal")
period_totals = function(d, axes) {
  keys = c(intersect("view", names(d)), "series")
  rbindlist(lapply(names(axes), function(a) {
    d[, .(value = sum(value)), by = c(keys, period = axes[[a]])][, axis := a]
  }), use.names = TRUE)[order(match(axis, names(axes)), series, period)]
}

# Actual / expected per period for each non-actual series, with `share`, the period's share of the
# actual dollars on its axis (reserving_plot shows it on hover). Periods holding less than min_share of
# the actual dollars are dropped: a band with 0.1% of the dollars can show any ratio at all. Always
# show the dollar plot beside an A/E plot.
ae_totals = function(pt, actual = "Actual", min_share = 0.005) {
  keys = intersect(c("view", "axis", "period"), names(pt))
  act = pt[series == actual, c(keys, "value"), with = FALSE]
  setnames(act, "value", "actual")
  act[, share := actual / sum(actual), by = c(intersect("view", keys), "axis")]
  out = merge(pt[series != actual], act, by = keys)
  out = out[share >= min_share, .(value = actual / value, share), by = c(keys, "series")]
  out[order(match(axis, unique(pt$axis)), series, period)]
}

## ---- interactive ----
# One panel per axis, one line per series. Clicking a legend entry shows or hides that series in
# every panel; double-clicking isolates it. Hover shows every visible series at that period.
#   pt         period_totals() or ae_totals() output (with ae_totals, hover adds each period's share of the
#              actual dollars)
#   style      reserving_style() output, covering every series in pt
#   initial    "all": every series drawn; "actual": only the actuals drawn, the rest listed in the
#              legend to click on (better with many models)
#   scale      divide values by this (1e6 for $m); y_title says so
#   ref        a horizontal reference line (1 for an A/E plot)
#   valuation  a vertical line at this calendar period, on the axis whose title contains "alendar"
#   ncol       panels per row
reserving_plot = function(pt, style, y_title = "Paid ($m)", scale = 1e6, initial = c("all", "actual"),
                         ref = NULL, valuation = NULL, ncol = 2, height = 650, digits = 1) {
  initial = match.arg(initial)
  stopifnot(all(unique(pt$series) %in% style$series))
  if (!"view" %in% names(pt)) pt = copy(pt)[, view := "all"]
  views = unique(pt$view)
  axes = unique(pt$axis)
  actual = style[role == "actual", series]
  hover = paste0("%{fullData.name}: %{y:,.", digits, "f}",
                 if ("share" %in% names(pt)) " (period holds %{customdata:.1%} of actual)" else "", "<extra></extra>")

  meta = list() # one entry per trace, in the order traces are added: the dropdown needs this
  visible_state = function(v, s) {
    if (is.na(v)) TRUE else if (v != 1) FALSE else if (initial == "actual" && s != actual) "legendonly" else TRUE
  }
  plots = lapply(axes, function(a) {
    pl = plot_ly(height = height)
    ylim = range(pt[axis == a, value] / scale)
    draw = c(style[role != "actual", series], actual) # actuals drawn last, on top
    for (v in seq_along(views)) for (s in draw) {
      d = pt[view == views[v] & axis == a & series == s][order(period)]
      if (!nrow(d)) next
      st = style[series == s]
      group = paste(views[v], s)
      first = !group %in% vapply(meta, `[[`, "", "group")
      meta[[length(meta) + 1]] <<- list(view = v, series = s, group = group)
      args = list(pl, x = d$period, y = d$value / scale, type = "scatter", mode = "lines", name = s,
                  legendgroup = group, legendrank = match(s, style$series), showlegend = first,
                  visible = visible_state(v, s), hovertemplate = hover,
                  line = list(color = st$colour, dash = st$dash, width = st$width))
      if ("share" %in% names(d)) args$customdata = d$share
      # Markers only on the actuals; plotly warns about a marker on a lines-only trace
      if (s == actual) {
        args$mode = "lines+markers"
        args$marker = list(color = st$colour, size = 6)
      }
      pl = do.call(add_trace, args)
    }
    # Reference lines are traces, so subplot() carries them into the right panel
    if (!is.null(ref)) {
      meta[[length(meta) + 1]] <<- list(view = NA, series = "", group = "")
      pl = add_trace(pl, x = range(pt[axis == a, period]), y = c(ref, ref), type = "scatter", mode = "lines",
                     showlegend = FALSE, hoverinfo = "skip", line = list(color = "#b0b0b0", width = 1))
    }
    if (!is.null(valuation) && grepl("alendar", a)) {
      meta[[length(meta) + 1]] <<- list(view = NA, series = "", group = "")
      pl = add_trace(pl, x = c(valuation, valuation), y = ylim, type = "scatter", mode = "lines",
                     showlegend = FALSE, hoverinfo = "skip", line = list(color = "#b0b0b0", width = 1, dash = "dash"))
    }
    # The panel title is a paper-referenced annotation, which subplot() moves above its own panel
    layout(pl, xaxis = list(title = ""), yaxis = list(title = y_title, zeroline = FALSE),
           annotations = list(list(text = a, x = 0.5, y = 1, xref = "paper", yref = "paper", xanchor = "center",
                                   yanchor = "bottom", showarrow = FALSE, font = list(size = 15))))
  })

  # The top margin keeps the top row's panel titles clear of plotly's toolbar, which sits in it at the
  # top right; the toolbar loses the logo and the selection tools, which do nothing here.
  p = subplot(plots, nrows = ceiling(length(axes) / ncol), titleY = TRUE, margin = c(0.05, 0.05, 0.08, 0.08)) |>
    layout(hovermode = "x unified", legend = list(tracegroupgap = 0, title = list(text = "Click to show / hide")),
           margin = list(t = 70), paper_bgcolor = "#ffffff", plot_bgcolor = "#ffffff",
           font = list(color = "#222222")) |>
    config(displaylogo = FALSE, modeBarButtonsToRemove = c("select2d", "lasso2d"))
  if (length(views) > 1) {
    buttons = lapply(seq_along(views), function(v) {
      visible = lapply(meta, function(m) if (is.na(m$view)) TRUE else if (m$view != v) FALSE else
        if (initial == "actual" && m$series != actual) "legendonly" else TRUE)
      list(method = "restyle", args = list("visible", visible), label = views[v])
    })
    p = layout(p, updatemenus = list(list(buttons = buttons, x = 0, y = 1.1, xanchor = "left", yanchor = "bottom")))
  }
  p
}
