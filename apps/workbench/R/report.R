wb_copy <- function(language, zh, en) if (identical(language, "en")) en else zh

wb_number <- function(value) {
  vapply(value, function(number) {
    if (is.finite(number)) format(signif(number, 5L), trim = TRUE, big.mark = ",") else "—"
  }, character(1), USE.NAMES = FALSE)
}

wb_p_value <- function(value) {
  if (!is.finite(value)) return("—")
  if (value < 0.001) return("< 0.001")
  format(signif(value, 3L), trim = TRUE)
}

wb_table <- function(data, label) {
  tags <- htmltools::tags
  tags$div(class = "table-frame",
    tags$table(
      tags$caption(class = "wb-sr-only", label),
      tags$thead(tags$tr(lapply(names(data), function(name) tags$th(scope = "col", name)))),
      tags$tbody(lapply(seq_len(nrow(data)), function(row) {
        tags$tr(lapply(data, function(column) {
          value <- column[row]
          tags$td(if (is.na(value)) "—" else as.character(value))
        }))
      }))
    )
  )
}

wb_summary_table <- function(analysis, language) {
  loc <- function(zh, en) wb_copy(language, zh, en)
  values <- analysis$summary
  data <- data.frame(
    metric = c(loc("有效值", "Valid values"), loc("均值", "Mean"), loc("标准差", "Std. deviation"),
               loc("最小值", "Minimum"), loc("最大值", "Maximum")),
    value = wb_number(c(values$N, values$mean, values$sd, values$min, values$max))
  )
  names(data) <- c(loc("指标", "Statistic"), loc("结果", "Value"))
  data
}

wb_coefficients <- function(analysis, language) {
  loc <- function(zh, en) wb_copy(language, zh, en)
  data <- analysis$coefficients
  data$term[[2L]] <- loc("截距", "Intercept")
  data[-1L] <- lapply(data[-1L], wb_number)
  names(data) <- c(loc("变量", "Term"), loc("估计值", "Estimate"),
                   loc("标准误", "Std. error"), loc("95% 下限", "95% lower"),
                   loc("95% 上限", "95% upper"))
  data
}

wb_group_table <- function(analysis, language) {
  loc <- function(zh, en) wb_copy(language, zh, en)
  groups <- analysis$groups
  data <- data.frame(
    group = groups$label,
    n = as.integer(groups$N),
    mean = wb_number(groups$mean),
    sd = wb_number(groups$sd),
    stringsAsFactors = FALSE
  )
  names(data) <- c(loc("组别", "Group"), loc("有效值", "Valid values"),
                   loc("均值", "Mean"), loc("标准差", "Std. deviation"))
  data
}

wb_test_table <- function(analysis, language) {
  loc <- function(zh, en) wb_copy(language, zh, en)
  test <- analysis$test
  data <- data.frame(
    metric = c(
      paste0(loc("均值差", "Mean difference"), " (", test$group1, " − ", test$group2, ")"),
      loc("95% 置信区间", "95% confidence interval"), "t",
      loc("自由度", "Degrees of freedom"), loc("p 值", "p value")
    ),
    value = c(
      wb_number(test$diff),
      paste0("[", wb_number(test$conf_low), ", ", wb_number(test$conf_high), "]"),
      wb_number(test$statistic), wb_number(test$df), wb_p_value(test$p_value)
    ),
    stringsAsFactors = FALSE
  )
  names(data) <- c(loc("指标", "Statistic"), loc("结果", "Value"))
  data
}

wb_method_note <- function(analysis, language) {
  if (!is.null(analysis$test)) {
    test <- analysis$test
    return(wb_copy(language,
      sprintf(paste("Welch 两组 t 检验比较 %s 与 %s 的均值差（%s − %s），采用双侧检验和 95%% 置信区间。",
                    "使用 %s/%s 条结果有效且组别有值的记录，每组至少两条。该检验不要求两组方差相等，但两组应相互独立。"),
              test$group1, test$group2, test$group1, test$group2, test$n_used, analysis$total),
      sprintf(paste("A Welch two-sample t test compares the mean of %s minus %s using a two-sided test and a 95%% confidence interval.",
                    "It uses %s of %s rows with a valid outcome and group label; each group needs at least two rows.",
                    "The test does not assume equal variances, but groups should be independent."),
              test$group1, test$group2, test$n_used, analysis$total)))
  }
  if (is.null(analysis$estimate)) {
    return(wb_copy(language, "摘要仅使用所选变量中的有限数值。",
                   "The summary uses finite values in the selected variable."))
  }
  n <- analysis$estimate$N
  wb_copy(language,
    sprintf("OLS 使用 %s/%s 条两变量均有效的记录。区间基于常规标准误。拟合线描述关联，不能单独证明因果关系。", n, analysis$total),
    sprintf("OLS uses %s of %s rows with both values present. Intervals use conventional standard errors. The fitted line describes association.", n, analysis$total)
  )
}

wb_history_table <- function(history, language) {
  loc <- function(zh, en) wb_copy(language, zh, en)
  rows <- lapply(seq_along(history), function(index) {
    item <- history[[index]]
    setup <- item$options
    filters <- c(
      if (setup$deduplicate) loc("去重", "Deduplicate"),
      if (setup$complete) loc("删除含缺失值的行", "Drop incomplete rows"),
      if (nzchar(setup$column)) sprintf("%s ∈ [%s, %s]", setup$column,
        if (nzchar(setup$lower)) setup$lower else "−∞",
        if (nzchar(setup$upper)) setup$upper else "∞")
    )
    data.frame(step = index, settings = paste(filters, collapse = " · "),
               before = item$counts[["before"]], after = item$counts[["after"]])
  })
  data <- do.call(rbind, rows)
  names(data) <- c(loc("步", "Step"), loc("清洗设置", "Cleaning settings"),
                   loc("处理前", "Rows before"), loc("处理后", "Rows after"))
  data
}

wb_save_report <- function(file, source, data, analysis, history, language = "zh") {
  loc <- function(zh, en) wb_copy(language, zh, en)
  tags <- htmltools::tags
  chart <- tempfile(fileext = ".png")
  on.exit(unlink(chart))
  grDevices::png(chart, width = 1080, height = 630, res = 125)
  tryCatch(workbench_draw(analysis, language), finally = grDevices::dev.off())
  report <- tags$html(lang = loc("zh-CN", "en"),
    tags$head(
      tags$meta(charset = "utf-8"),
      tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
      tags$title(loc("S2R+ 分析报告", "S2R+ analysis report")),
      tags$style(htmltools::HTML(paste(
        "body{font:16px system-ui,sans-serif;color:#1b2c49;margin:0;background:#f0f4fa}",
        "main{box-sizing:border-box;max-width:850px;margin:auto;padding:2rem;background:#fff}",
        "header{border-bottom:3px solid #127968;margin-bottom:1.5rem}",
        "table{border-collapse:collapse;width:100%;text-align:left}",
        "th,td{padding:.65rem;border-bottom:1px solid #dce5f1}",
        "img{max-width:100%;height:auto}.table-frame{overflow:auto}",
        ".wb-sr-only{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)}",
        "@media print{body,main{background:white}main{max-width:none;padding:0}}"
      )))
    ),
    tags$body(tags$main(
      tags$header(
        tags$h1(loc("S2R+ 分析报告", "S2R+ analysis report")),
        tags$p(loc("数据来源", "Data source"), " · ", source),
        tags$p(loc("最终数据", "Final dataset"), sprintf(" · %s × %s", nrow(data), ncol(data)))
      ),
      tags$section(
        tags$h2(loc("清洗历史", "Cleaning history")),
        if (length(history)) wb_table(wb_history_table(history, language), loc("清洗历史", "Cleaning history"))
        else tags$p(loc("未应用清洗操作。", "No cleaning operations were applied."))
      ),
      tags$section(
        tags$h2(loc("描述统计", "Descriptive statistics"), " · ", analysis$outcome),
        wb_table(wb_summary_table(analysis, language), loc("摘要", "Summary")),
        tags$img(src = base64enc::dataURI(file = chart, mime = "image/png"),
                 alt = if (!is.null(analysis$test)) loc("比较两组的箱线图", "Boxplot comparing the two groups")
                       else loc("所选数据的统计图", "Chart of the selected data"))
      ),
      if (!is.null(analysis$test)) tags$section(
        tags$h2(loc("两组比较", "Two-group comparison"), " · ", analysis$outcome, " × ", analysis$predictor),
        tags$h3(loc("分组统计", "Group statistics")),
        wb_table(wb_group_table(analysis, language), loc("分组统计", "Group statistics")),
        tags$h3(loc("Welch t 检验", "Welch t test")),
        wb_table(wb_test_table(analysis, language), loc("Welch t 检验", "Welch t test"))
      ),
      if (!is.null(analysis$estimate)) tags$section(
        tags$h2(loc("线性回归", "Linear regression")),
        tags$p("R² · ", wb_number(analysis$estimate$r2)),
        wb_table(wb_coefficients(analysis, language), loc("回归系数", "Regression coefficients"))
      ),
      tags$p(wb_method_note(analysis, language)),
      tags$footer(tags$p("R ", as.character(getRversion()), " · S2R+ ",
                         as.character(utils::packageVersion("s2r"))))
    ))
  )
  writeLines(enc2utf8(c("<!doctype html>", as.character(report))), file, useBytes = TRUE)
}
