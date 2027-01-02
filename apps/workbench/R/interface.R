wb_text <- function(zh, en) {
  htmltools::tagList(
    htmltools::tags$span(class = "wb-zh", lang = "zh-CN", zh),
    htmltools::tags$span(class = "wb-en", lang = "en", en)
  )
}

wb_step <- function(id, number, zh, en) {
  shiny::actionButton(paste0("go_", id), class = "step-button", `data-stage` = id,
    htmltools::tagList(htmltools::tags$span(class = "step-index", number),
                      htmltools::tags$span(wb_text(zh, en))))
}

wb_header <- function(zh, en, chinese_detail, english_detail, action = NULL) {
  htmltools::tags$header(class = "page-heading",
    htmltools::tags$div(htmltools::tags$h1(wb_text(zh, en)),
                       htmltools::tags$p(wb_text(chinese_detail, english_detail))),
    action
  )
}

wb_card <- function(..., class = "") {
  htmltools::tags$section(class = paste("panel-card", class), ...)
}

wb_empty <- function(zh, en, detail_zh = NULL, detail_en = NULL) {
  htmltools::tags$div(class = "empty-state",
    htmltools::tags$strong(wb_text(zh, en)),
    if (!is.null(detail_zh)) htmltools::tags$p(wb_text(detail_zh, detail_en))
  )
}

wb_pages <- function() {
  tags <- htmltools::tags
  shiny::tabsetPanel(id = "stage", type = "hidden",
    shiny::tabPanel(NULL, value = "import",
      wb_header("导入数据", "Import data", "从一份本地数据开始，先检查内容和字段。",
                "Start with a local dataset and inspect its values and columns.",
                shiny::actionButton("next_clean", wb_text("继续清洗", "Continue to cleaning"), class = "wb-primary")),
      shiny::uiOutput("import_notice"),
      tags$div(class = "import-grid",
        wb_card(
          tags$h2(wb_text("打开本地数据", "Open a local dataset")),
          tags$p(wb_text("选择 UTF-8 CSV 或 DTA 文件，最大 20 MB。",
                         "Choose a UTF-8 CSV or DTA file up to 20 MB.")),
          shiny::fileInput("upload", wb_text("数据文件", "Data file"), accept = c(".csv", ".dta"),
                           buttonLabel = wb_text("浏览", "Browse"), placeholder = "CSV / DTA", width = "100%")
        ),
        wb_card(
          tags$h2(wb_text("练习数据", "Practice dataset")),
          tags$p(wb_text("查看学习时长与分数的关系。数据含一条重复记录和一条缺失记录。",
                         "Explore study hours and scores. The data contains one duplicate and one missing score.")),
          shiny::actionButton("load_demo", wb_text("载入练习数据", "Load practice data"), class = "wb-secondary"),
          class = "practice-card"
        )
      ),
      shiny::uiOutput("dataset_metrics"),
      wb_card(tags$h2(wb_text("数据预览", "Data preview")), shiny::uiOutput("data_preview")),
      wb_card(tags$h2(wb_text("变量概览", "Variable overview")), shiny::uiOutput("column_schema"))
    ),
    shiny::tabPanel(NULL, value = "clean",
      wb_header("清洗数据", "Clean data", "先预览变化，再决定是否应用。", "Preview changes before applying them.",
                shiny::actionButton("next_analyze", wb_text("继续分析", "Continue to analysis"), class = "wb-secondary")),
      shiny::uiOutput("clean_notice"),
      tags$div(class = "workspace-grid",
        wb_card(
          tags$h2(wb_text("清洗设置", "Cleaning settings")),
          shiny::checkboxInput("deduplicate", wb_text("删除完全重复的行", "Remove identical rows")),
          shiny::checkboxInput("complete", wb_text("删除含缺失值的行", "Drop rows with missing values")),
          tags$hr(),
          shiny::selectInput("filter_column", wb_text("按数值列筛选", "Filter a numeric column"),
                             choices = c("—" = ""), selectize = FALSE, width = "100%"),
          tags$div(class = "field-pair",
            shiny::textInput("lower", wb_text("最小值", "Minimum"), placeholder = "—"),
            shiny::textInput("upper", wb_text("最大值", "Maximum"), placeholder = "—")
          ),
          tags$p(class = "field-note", wb_text("边界值保留。两个边界均可留空。",
                                              "Bounds are inclusive. Either can be left blank.")),
          tags$div(class = "action-row",
            shiny::actionButton("apply_clean", wb_text("应用清洗", "Apply cleaning"), class = "wb-primary"),
            shiny::actionButton("undo_clean", wb_text("撤销上一步", "Undo last change"), class = "wb-secondary"))
        ),
        wb_card(tags$h2(wb_text("清洗预览", "Cleaning preview")), shiny::uiOutput("clean_preview"))
      )
    ),
    shiny::tabPanel(NULL, value = "analyze",
      wb_header("统计分析", "Analyze", "查看单个数值变量的分布，拟合线性回归，或比较两组均值。",
                "Summarize one numeric variable, fit a linear regression, or compare two group means.",
                shiny::actionButton("next_report", wb_text("查看报告", "View report"), class = "wb-secondary")),
      shiny::uiOutput("analysis_notice"),
      tags$div(class = "workspace-grid",
        wb_card(
          tags$h2(wb_text("变量设置", "Variables")),
          shiny::selectInput("outcome", wb_text("要分析的变量", "Outcome"), choices = NULL,
                             selectize = FALSE, width = "100%"),
          shiny::selectInput("predictor", wb_text("解释变量或分组变量（可选）", "Predictor or grouping variable (optional)"),
                             choices = c("—" = ""), selectize = FALSE, width = "100%"),
          shiny::checkboxInput("compare_groups",
            wb_text("比较两组均值（Welch t 检验）", "Compare two group means (Welch t test)")),
          tags$p(class = "field-note", wb_text("留空解释变量生成摘要和直方图；选择数值解释变量拟合线性回归；勾选比较后选择恰有两组的分组变量。",
                                              "Leave the predictor blank for a summary and histogram; choose a numeric predictor for regression; tick comparison and choose a grouping variable with exactly two groups.")),
          shiny::actionButton("run_analysis", wb_text("运行分析", "Run analysis"), class = "wb-primary")
        ),
        tags$div(class = "result-stack",
          wb_card(tags$h2(wb_text("分布、拟合与比较", "Distribution, fit, and comparison")), shiny::uiOutput("plot_panel")),
          wb_card(tags$h2(wb_text("统计结果", "Statistics")), shiny::uiOutput("analysis_tables"))
        )
      )
    ),
    shiny::tabPanel(NULL, value = "report",
      wb_header("导出报告", "Export report", "保存可离线查看的分析报告，或下载当前清洗后的数据。",
                "Save a self-contained report or download the cleaned dataset."),
      shiny::uiOutput("export_panel")
    )
  )
}

workbench_ui <- function() {
  tags <- htmltools::tags
  shiny::fluidPage(
    title = "S2R+ Workbench",
    tags$head(tags$link(rel = "stylesheet", href = "workbench.css"),
              tags$script(src = "workbench.js")),
    tags$div(class = "app-shell",
      tags$aside(class = "side-rail",
        tags$div(class = "brand", tags$span(class = "brand-mark", `aria-hidden` = "true", "↗"),
                 tags$div(tags$strong("S2R+"), tags$div(wb_text("分析工作台", "Analysis workbench")))),
        tags$nav(`aria-label` = "Workflow steps", class = "step-list",
          wb_step("import", "01", "导入", "Import"),
          wb_step("clean", "02", "清洗", "Clean"),
          wb_step("analyze", "03", "分析", "Analyze"),
          wb_step("report", "04", "报告", "Report")
        ),
        tags$div(class = "local-status", tags$span(`aria-hidden` = "true"), wb_text("本地会话", "Local session"))
      ),
      tags$main(class = "main-area", id = "workbench-main",
        tags$div(class = "topline",
          tags$span(class = "topline-label", shiny::textOutput("source_name", inline = TRUE)),
          shiny::selectInput("language", wb_text("界面语言", "Language"), selectize = FALSE,
                             c("简体中文" = "zh", "English" = "en"), width = "178px")
        ),
        tags$div(class = "page-content", wb_pages())
      )
    )
  )
}
