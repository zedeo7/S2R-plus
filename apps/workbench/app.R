library(shiny)

options(shiny.maxRequestSize = workbench_max_bytes)

workbench_server <- function(input, output, session) {
  state <- reactiveValues(data = NULL, source = NULL, previous = NULL, history = list(),
                          analysis = NULL, import_notice = NULL, clean_notice = NULL,
                          analysis_notice = NULL)
  language <- reactive(if (identical(input$language, "en")) "en" else "zh")
  localize <- function(zh, en) wb_copy(language(), zh, en)

  note <- function(key, error = FALSE) list(key = key, error = error)
  show_notice <- function(value) {
    if (is.null(value)) return(NULL)
    text <- switch(value$key,
      loaded = wb_text("已载入数据，可以开始清洗。", "Data loaded. You can start cleaning."),
      file_type = wb_text("请选择 CSV 或 DTA 文件。", "Choose a CSV or DTA file."),
      file_size = wb_text("请使用不超过 20 MB 的文件。", "Use a file no larger than 20 MB."),
      import_failed = wb_text("无法读取此文件。请检查文件是否损坏，CSV 须为 UTF-8 格式。",
                              "The file could not be read. Check the file and use UTF-8 for CSV."),
      empty_dataset = wb_text("数据至少需要一行和一列。", "The dataset needs at least one row and one column."),
      invalid_headers = wb_text("列名必须唯一且非空。", "Column names must be unique and nonempty."),
      no_data = wb_text("请先载入数据。", "Load a dataset first."),
      invalid_bound = wb_text("筛选边界必须是有限数值。", "Filter bounds must be finite numbers."),
      invalid_filter = wb_text("请选择数值列，且最小值不能大于最大值。",
                               "Choose a numeric column and enter a minimum no greater than the maximum."),
      no_change = wb_text("当前设置没有删除任何记录。", "These settings would remove no rows."),
      no_rows = wb_text("这些设置会删除所有记录。请调整设置。",
                         "These settings would remove all rows. Adjust them and preview again."),
      applied = wb_text("已应用清洗。请在分析页重新运行统计。",
                        "Cleaning applied. Run the statistics again on the Analyze page."),
      undone = wb_text("已恢复清洗前的数据。", "The data before the last cleaning step was restored."),
      no_undo = wb_text("没有可以撤销的清洗操作。", "There is no cleaning change to undo."),
      invalid_variables = wb_text("请选择数值结果变量，并选择与结果变量不同的有效解释或分组变量。",
                                  "Choose a numeric outcome and a distinct valid predictor or grouping variable."),
      no_numeric_values = wb_text("所选变量没有可分析的数值。", "The selected variable has no values to analyze."),
      two_groups = wb_text("两组比较需要分组变量恰好包含两组非空数据。",
                           "The comparison needs exactly two non-empty groups."),
      insufficient_groups = wb_text("每组至少需要两条有效结果记录。",
                                    "Each group needs at least two valid outcome values."),
      constant_groups = wb_text("两组内部都没有变异，无法计算 t 检验。",
                                "Both groups have no variation, so the t test is undefined."),
      test_failed = wb_text("无法完成两组比较，请检查数据。", "The comparison could not be completed. Check the data."),
      no_observations = wb_text("两变量没有共同有效的记录。", "No rows have valid values for both variables."),
      insufficient_observations = wb_text("线性回归至少需要三条两变量均有效的记录。",
                                          "Regression needs at least three rows with both values present."),
      rank_deficient_model = wb_text("解释变量没有足够变化，无法估计斜率。",
                                     "The predictor has insufficient variation to estimate a slope."),
      analyzed = wb_text("分析已完成，可以查看和下载报告。",
                         "Analysis complete. The report is ready to view and download."),
      wb_text("操作未完成，请检查数据或当前设置。", "The operation could not finish. Check the data and settings.")
    )
    tags$div(class = if (value$error) "notice error" else "notice",
             role = if (value$error) "alert" else "status", text)
  }

  observe({
    session$sendCustomMessage("workbench-language", language())
    stage <- input$stage
    if (is.null(stage)) stage <- "import"
    session$sendCustomMessage("workbench-stage", stage)
  })

  navigate <- function(stage) updateTabsetPanel(session, "stage", selected = stage)
  for (stage in c("import", "clean", "analyze", "report")) {
    local({
      destination <- stage
      observeEvent(input[[paste0("go_", destination)]], navigate(destination))
    })
  }
  observeEvent(input$next_clean, navigate("clean"))
  observeEvent(input$next_analyze, navigate("analyze"))
  observeEvent(input$next_report, navigate("report"))

  set_data <- function(data, source) {
    state$data <- data
    state$source <- source
    state$previous <- NULL
    state$history <- list()
    state$analysis <- NULL
    state$clean_notice <- NULL
    state$analysis_notice <- NULL
    state$import_notice <- note("loaded")
    columns <- workbench_columns(data)
    options <- c("—" = "", stats::setNames(columns, columns))
    outcome <- if ("score" %in% columns) "score" else head(columns, 1L)
    predictor <- workbench_default_predictor(data, outcome, compare = FALSE)
    updateSelectInput(session, "filter_column", choices = options, selected = "")
    updateSelectInput(session, "outcome", choices = columns, selected = outcome)
    updateSelectInput(session, "predictor", choices = workbench_predictor_choices(data, FALSE),
                      selected = predictor)
    updateCheckboxInput(session, "compare_groups", value = FALSE)
    updateCheckboxInput(session, "deduplicate", value = FALSE)
    updateCheckboxInput(session, "complete", value = FALSE)
    updateTextInput(session, "lower", value = "")
    updateTextInput(session, "upper", value = "")
  }

  observeEvent(input$load_demo, set_data(workbench_demo(), "study-demo.csv"))
  observeEvent(input$compare_groups, {
    compare <- isTRUE(input$compare_groups)
    data <- state$data
    choices <- if (is.null(data)) c("—" = "") else workbench_predictor_choices(data, compare)
    outcome <- if (is.null(input$outcome)) "" else input$outcome
    predictor <- if (is.null(data)) "" else workbench_default_predictor(data, outcome, compare)
    updateSelectInput(session, "predictor", choices = choices, selected = predictor)
  }, ignoreInit = TRUE)
  observeEvent(input$upload, {
    upload <- input$upload
    filename <- basename(gsub("\\", "/", upload$name[[1L]], fixed = TRUE))
    tryCatch(
      set_data(as.data.frame(workbench_import(upload$datapath[[1L]], filename)), filename),
      error = function(error) state$import_notice <- note(conditionMessage(error), TRUE)
    )
  })

  metrics <- function(values, labels) {
    tags$div(class = "metrics-strip", Map(function(value, label) {
      tags$div(class = "metric", tags$strong(value), tags$span(label))
    }, values, labels))
  }

  snapshot_table <- function(data, label) {
    if (!nrow(data)) return(wb_empty("没有记录可预览", "No rows to preview"))
    preview <- head(data[, seq_len(min(ncol(data), 12L)), drop = FALSE], 8L)
    tagList(wb_table(preview, label),
            tags$p(class = "caption-note", wb_text("预览最多 8 行、12 列。", "Preview shows up to 8 rows and 12 columns.")))
  }

  output$import_notice <- renderUI(show_notice(state$import_notice))
  output$source_name <- renderText({
    if (is.null(state$source)) localize("新分析", "New analysis") else state$source
  })
  output$clean_notice <- renderUI(show_notice(state$clean_notice))
  output$analysis_notice <- renderUI({
    if (identical(state$analysis_notice$key, "analyzed") && is.null(current_analysis())) return(NULL)
    show_notice(state$analysis_notice)
  })
  output$dataset_metrics <- renderUI({
    data <- req(state$data)
    metrics(list(nrow(data), ncol(data), sum(is.na(data))),
            list(wb_text("记录", "Rows"), wb_text("变量", "Columns"), wb_text("缺失值", "Missing cells")))
  })
  output$data_preview <- renderUI({
    data <- state$data
    if (is.null(data)) {
      return(wb_empty("还没有载入数据", "No dataset loaded", "选择文件或载入练习数据。",
                      "Choose a file or load the practice dataset."))
    }
    tagList(tags$p(class = "caption-note", state$source), snapshot_table(data, localize("数据预览", "Data preview")))
  })
  output$column_schema <- renderUI({
    data <- req(state$data)
    columns <- workbench_schema(data)
    if (!identical(language(), "en")) {
      types <- c(numeric = "数值", text = "文本", date = "日期", datetime = "日期时间",
                 time = "时间", logical = "逻辑")
      columns$type <- unname(types[columns$type])
    }
    names(columns) <- localize(c("变量", "类型", "缺失值", "标签"),
                              c("Column", "Type", "Missing", "Label"))
    wb_table(columns, localize("变量概览", "Variable overview"))
  })

  preview_clean <- reactive({
    if (is.null(state$data)) return(list(error = "no_data"))
    value <- function(x) if (is.null(x)) "" else x
    tryCatch(workbench_clean(state$data, isTRUE(input$deduplicate), isTRUE(input$complete),
                             value(input$filter_column), value(input$lower), value(input$upper)),
             error = function(error) list(error = conditionMessage(error)))
  })
  output$clean_preview <- renderUI({
    result <- preview_clean()
    if (!is.null(result$error)) return(show_notice(note(result$error, TRUE)))
    counts <- result$counts
    labels <- list(wb_text("处理前", "Rows before"), wb_text("重复行", "Duplicates"),
                   wb_text("含缺失", "Incomplete"), wb_text("筛除", "Filtered out"),
                   wb_text("处理后", "Rows after"))
    tagList(metrics(as.list(counts), labels),
            snapshot_table(result$data, localize("清洗预览", "Cleaning preview")))
  })
  observeEvent(input$apply_clean, {
    result <- preview_clean()
    if (!is.null(result$error)) {
      state$clean_notice <- note(result$error, TRUE)
    } else if (!nrow(result$data)) {
      state$clean_notice <- note("no_rows", TRUE)
    } else if (result$counts[["after"]] == result$counts[["before"]]) {
      state$clean_notice <- note("no_change")
    } else {
      state$previous <- state$data
      state$data <- result$data
      state$history <- c(state$history, list(result[c("counts", "options")]))
      state$analysis <- NULL
      state$analysis_notice <- NULL
      state$clean_notice <- note("applied")
      updateCheckboxInput(session, "deduplicate", value = FALSE)
      updateCheckboxInput(session, "complete", value = FALSE)
      updateSelectInput(session, "filter_column", selected = "")
      updateTextInput(session, "lower", value = "")
      updateTextInput(session, "upper", value = "")
    }
  })
  observeEvent(input$undo_clean, {
    if (is.null(state$previous)) {
      state$clean_notice <- note("no_undo")
    } else {
      state$data <- state$previous
      state$previous <- NULL
      state$history <- head(state$history, -1L)
      state$analysis <- NULL
      state$analysis_notice <- NULL
      state$clean_notice <- note("undone")
    }
  })

  selection <- reactive(list(
    outcome = if (is.null(input$outcome)) "" else input$outcome,
    predictor = if (is.null(input$predictor)) "" else input$predictor,
    compare = isTRUE(input$compare_groups)
  ))
  current_analysis <- reactive({
    result <- state$analysis
    selected <- selection()
    if (is.null(result) || !identical(result$outcome, selected$outcome) ||
        !identical(result$predictor, selected$predictor) ||
        !identical(result$compare, selected$compare)) return(NULL)
    result
  })
  observeEvent(input$run_analysis, {
    state$analysis <- NULL
    if (is.null(state$data)) {
      state$analysis_notice <- note("no_data", TRUE)
    } else {
      selected <- selection()
      tryCatch({
        state$analysis <- workbench_analyze(state$data, selected$outcome, selected$predictor,
                                            compare = selected$compare)
        state$analysis_notice <- note("analyzed")
      }, error = function(error) state$analysis_notice <- note(conditionMessage(error), TRUE))
    }
  })

  output$chart <- renderPlot(workbench_draw(req(current_analysis()), language()), res = 100,
                             alt = function() {
                               result <- current_analysis()
                               if (!is.null(result$test)) localize("比较两组的箱线图", "Boxplot comparing the two groups")
                               else localize("分布或回归拟合图形", "Distribution or regression fit")
                             })
  output$plot_panel <- renderUI({
    if (is.null(current_analysis())) return(wb_empty("运行分析后显示图形", "Run analysis to see the chart"))
    plotOutput("chart", height = "300px")
  })
  output$analysis_tables <- renderUI({
    result <- current_analysis()
    if (is.null(result)) return(wb_empty("还没有统计结果", "No analysis results yet"))
    tagList(
      tags$h3(localize("描述统计", "Descriptive statistics"), " · ", result$outcome),
      wb_table(wb_summary_table(result, language()), localize("描述统计", "Descriptive statistics")),
      if (!is.null(result$test)) tagList(
        tags$h3(wb_text("两组比较", "Two-group comparison"), " · ", result$outcome, " × ", result$predictor),
        wb_table(wb_group_table(result, language()), localize("分组统计", "Group statistics")),
        wb_table(wb_test_table(result, language()), localize("Welch t 检验", "Welch t test"))
      ),
      if (!is.null(result$estimate)) tagList(
        tags$h3(wb_text("线性回归", "Linear regression")),
        metrics(list(result$estimate$N, wb_number(result$estimate$r2)),
                list(wb_text("模型样本", "Model rows"), "R²")),
        wb_table(wb_coefficients(result, language()), localize("回归系数", "Regression coefficients"))
      ),
      tags$p(class = "caption-note", wb_method_note(result, language()))
    )
  })

  output$export_panel <- renderUI({
    result <- current_analysis()
    if (is.null(result)) {
      return(wb_card(wb_empty("先运行统计分析", "Run an analysis first",
                              "分析完成后即可下载报告。", "Downloads appear when an analysis is complete.")))
    }
    wb_card(
      tags$h2(wb_text("分析报告与数据", "Analysis report and data")),
      tags$p(wb_text("HTML 报告包含数据来源、清洗记录、方法说明、图形与统计结果。",
                     "The HTML report includes the data source, cleaning history, method, chart, and statistics.")),
      tags$div(class = "action-row",
        downloadButton("report", wb_text("下载 HTML 报告", "Download HTML report"), class = "wb-primary"),
        downloadButton("csv", wb_text("下载清洗后 CSV", "Download cleaned CSV"), class = "wb-secondary"))
    )
  })
  write_report <- function(file) {
    wb_save_report(file, state$source, state$data, req(current_analysis()), state$history, language())
  }
  write_csv <- function(file) {
    req(current_analysis())
    utils::write.csv(state$data, file = file, row.names = FALSE, fileEncoding = "UTF-8", na = "")
  }
  output$report <- downloadHandler(filename = "s2r-analysis.html", content = write_report,
                                   contentType = "text/html")
  output$csv <- downloadHandler(filename = "s2r-cleaned.csv", content = write_csv,
                                contentType = "text/csv")
}

shinyApp(workbench_ui(), workbench_server)
