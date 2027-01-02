# S2R+

<img src="docs/assets/s2r-icon.png" alt="S2R+ icon with code brackets around a bar chart" width="112" height="112">

**Replace Stata workflows with R and make data analysis accessible to beginners**

[简体中文](README.md) · English

[![GitHub Actions](https://github.com/zedeo7/S2R-plus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zedeo7/S2R-plus/actions/workflows/ci.yml)
[![Version 0.1.1](https://img.shields.io/badge/version-0.1.1-blue.svg)](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1)
[![Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

S2R+ is an independent Stata source compatibility runtime. It parses local `.do` files, expands macros one statement at a time, and runs supported commands in R. The current prototype reads local `.dta` data, creates and replaces variables, shapes data with `count`, `sort`, `keep`, and `drop`, computes summaries, fits ordinary least squares models, and generates predictions. The runtime runs without a Stata installation.

The long-term goal is to replace complete Stata analysis workflows with R. The first bilingual, no-code workbench covers import, cleaning, analysis (including two-group mean comparison), visualization, and reports. Later phases add project replay and script migration. The workbench and compatibility runtime share the R computation engine. Source compatibility, workflow replacement, and completion of beginner tasks each have their own evidence. [Product roadmap (Chinese)](docs/product-roadmap.md) · [ADR-0003 (Chinese)](docs/decisions/0003-r-first-analysis-system.md)

Phases 21–28 plan SPSS and SAS data import, `.sps`/`.sas` source preflight, and verified command subsets in the same workbench. [Multi-source roadmap (Chinese)](docs/multi-source-roadmap.md)

> [!IMPORTANT]
> **Pre-alpha · M1 prototype.** Test coverage defines the current compatibility scope. Use synthetic data and trusted scripts to evaluate migration. For research or production results, verify numerical output and behavior against the original workflow. [M1 prototype specification](docs/specs/m1-runtime.md)

## Install from source

You need **R 4.2 or later**. Data input and output use `haven`. Start by cloning the repository.

```sh
git clone https://github.com/zedeo7/S2R-plus.git
cd S2R-plus
```

Open R in the repository root and install the five packages in dependency order.

```r
install.packages("haven", repos = "https://cloud.r-project.org")

packages <- c("s2rparser", "s2rdta", "s2rruntime", "s2rcmds", "s2r")
for (package in packages) {
  install.packages(file.path("packages", package), repos = NULL, type = "source")
}
```

You can also download the five source packages from the [v0.1.1 release page](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1) and install them in the order above.

## Run a complete example

### Use the graphical workbench

After installing the R packages above, run `install.packages(c("shiny", "readr"), repos = "https://cloud.r-project.org")` in R. Run `Rscript tools/run_workbench.R` from the repository root to open the local workbench in your browser. In RStudio, you can also open `apps/workbench/app.R` and click **Run App**.

Choose **Import, Clean, Analyze, and Report** in the app. Load the practice data or a local CSV or DTA file, preview and apply cleaning, then run a summary, a linear regression, or a two-group mean comparison (Welch t test). Download a standalone HTML report and the cleaned CSV. [Prototype scope and test data (Chinese)](docs/specs/beginner-workbench.md)

### Run a script in R

The R code below creates a synthetic dataset and a do-file in a temporary directory. The regression uses the first five rows and predicts across all six.

```r
demo_dir <- tempfile("s2r-demo-")
dir.create(demo_dir)
dta <- file.path(demo_dir, "observations.dta")
script <- file.path(demo_dir, "analysis.do")

haven::write_dta(data.frame(x = 1:6, y = c(6, 6, 12, 14, 17, 20)), dta,
                 version = 14L)
writeLines(c(
  "version 19",
  sprintf('use "%s", clear', normalizePath(dta, winslash = "/")),
  "generate double x2 = x * 2",
  "quietly summarize x2",
  "regress y x if x <= 5",
  "predict double fitted, xb"
), script)

result <- s2r::s2r_do(script)
stopifnot(result$ok)
result$r$mean                         # 7
result$e$b                           # x = 3, _cons = 2
as.double(as.data.frame(result$data)$fitted)  # 5 8 11 14 17 20
```

For your own script, call `s2r::s2r_do("analysis.do")`. The input must be a local UTF-8 file. Relative data paths in `use` resolve from **R’s current working directory**. To export the result from R, call `s2rdta::s2r_write_dta(result$data, "output.dta")`. By default, the writer rejects an existing destination.

| Result field | Contents |
| --- | --- |
| `ok`, `rc` | Whether the script succeeded and the first uncaptured failure code. Success returns `0` |
| `data` | The active dataset, convertible with `as.data.frame()` |
| `r`, `e` | Summary and estimation results, including coefficients `e$b`, covariance `e$V`, and estimation sample `e$sample` |
| `diagnostics`, `log` | Diagnostics with source locations and an execution record with commands, macro references, and output |

If a script fails, inspect `result$diagnostics` first. `s2r_do()` stops at the first uncaptured command error by default. Set `stop_on_error = FALSE` to continue running later commands and collect diagnostics. Script-level frontend errors stop execution before any command runs. [`s2r_execute()` reference](packages/s2rruntime/man/s2r_execute.Rd)

## Data shaping, two-group comparison, and summary kernel

### Data shaping commands

`count`, `sort`, `keep`, and `drop` can be used directly in a `.do` script. The example below continues from the synthetic data above:

```r
shaping_script <- file.path(demo_dir, "shaping.do")
writeLines(c(
  sprintf('use "%s", clear', normalizePath(dta, winslash = "/")),
  "sort y x",
  "keep if x >= 2",
  "count if y >= 12",
  "quietly summarize y"
), shaping_script)

shaped <- s2r::s2r_do(shaping_script)
as.data.frame(shaped$data)   # x = 2..6, y = 6, 12, 14, 17, 20
shaped$r$mean                # 13.8; summarize has replaced the earlier count r(N)
```

`sort` performs a stable multi-key sort; numeric missing values follow `.`, `.a` … `.z`, and strings sort by UTF-8 code units. `keep` and `drop` select rows with `if/in` or columns with a variable list; row selection keeps `e(sample)` aligned and metadata stays with the dataset and retained columns. See the [data shaping specification (Chinese)](docs/specs/data-shaping.md) for syntax, ordering, zero-row results, and diagnostic codes.

### Two-group mean comparison in the workbench

On the Analyze page, tick **Compare two group means (Welch t test)**, choose a numeric outcome and a grouping variable with exactly two groups, and inspect group statistics, the mean difference with a 95% confidence interval, a boxplot, and a bilingual HTML report. The workbench calls R `stats::t.test(var.equal = FALSE)`; the practice dataset's `group` column has three groups, so load a two-group dataset to compare. See the [workbench specification (Chinese)](docs/specs/beginner-workbench.md).

### Optional native summary kernel

On x86-64 with GNU/Clang, `summarize` uses a C + SSE2 assembly kernel; other platforms use a C loop, and the runtime falls back to pure R when the native routine is unavailable. You can also force pure R with `options(s2r.summary.engine = "r")`. On the recorded Windows x86-64 benchmark, the kernel is about 2.2–2.4× faster than pure R from 10,000 rows up; end-to-end `summarize` is about 1.4–1.8× faster from 100,000 to 5,000,000 rows, while small data is dominated by parsing and dispatch. Those numbers come from one machine and are not a cross-platform performance promise. See [ADR-0006](docs/decisions/0006-native-summary-kernel.md) and the [benchmark record](docs/benchmarks/summary-kernel.md).

## Current scope

| Capability | Implemented prototype subset |
| --- | --- |
| Scripts | Comments, continuations, basic local and global macros, `if/in`, `by/bysort` on selected commands, `quietly`, and `capture`. `version` and `set version` update the version context |
| Data | `use` reads local `.dta` files. `generate` and `replace` support a subset of expressions and row qualifiers |
| Data management | Subsets of local-file [`append`](docs/specs/append.md), keyed [`merge`](docs/specs/merge.md), numeric-period [`reshape`](docs/specs/reshape.md), and [`count`, `sort`, `keep`, `drop`](docs/specs/data-shaping.md) |
| Statistics | Unweighted `summarize`, full-rank unweighted OLS with `regress`, and `predict, xb` or `predict, residuals`. On x86-64 with GNU/Clang, `summarize` uses an optional C + SSE2 assembly kernel; other platforms use a C loop, and the runtime can fall back to pure R |
| R export | `s2r_write_dta()` writes DTA 14 by default. Round-trip tests cover labels, display formats, extended missing values, and timestamps. Writing notes requires `haven >= 2.6.0` |

The version setting records the script context. Differences between Stata versions still need verification. General `.ado` execution, SSC installation, a Mata subset, graphics, and compatibility reporting are planned. Binary `.plugin` files, full Mata, and redistribution of proprietary Stata material are outside the project scope. The prototype is intended for trusted local inputs while isolation is being designed. [Prototype specification](docs/specs/m1-runtime.md) · [DTA writer reference](packages/s2rdta/man/s2r_write_dta.Rd) · [Security policy](SECURITY.md)

The development branch adds extended macros, string and date expressions, versioned evaluation, synthetic DTA round trips for versions 8–15, in-memory frames, control flow, and authorized file output. Statistical scripts can run logistic regression, t tests, cross-tabulations, stored estimates, and Wald inference. See the [M1/M2 specification](docs/specs/m1-m2-runtime.md) for supported options and remaining acceptance checks.

## Architecture and roadmap

| Package | Responsibility |
| --- | --- |
| `s2rparser` | Parse scripts into syntax structures with source locations and track macro references |
| `s2rdta` | Wrap `s2r_data` and read and write local `.dta` files |
| `s2rruntime` | Evaluate expressions, manage sessions, dispatch commands, and collect diagnostics and logs |
| `s2rcmds` | Register data management and statistical commands |
| `s2r` | Wire up the default commands and expose `s2r_do()` |

The roadmap expands the initial verified workflow into data management, estimation, and ado interpretation. The project measures coverage using corpus-weighted compatibility (WCR) and the share outside scope (BoundaryShare). A frozen corpus baseline is still pending, so there is no headline compatibility rate. [Architecture](docs/architecture.md) · [Roadmap](docs/roadmap.md) · [Later phases](docs/future-development.md) · [Compatibility specification](docs/compatibility.md) · [Naming ADR-0001](docs/decisions/0001-naming.md) · [Metrics ADR-0002](docs/decisions/0002-compatibility-metric.md)

## Testing and contributing

Install the test dependencies in R, then run the checks from the repository root.

```r
install.packages(c("haven", "testthat"), repos = "https://cloud.r-project.org")
```

```sh
Rscript tools/check_r_packages.R
```

The checker builds, tests, and installs each package in dependency order. GitHub Actions runs the same checks on Linux and Windows. When reporting a compatibility gap, include a minimal script, synthetic or redistributable test data, the target Stata version, and the expected result. [Contributing](CONTRIBUTING.md) · [Issue tracker](https://github.com/zedeo7/S2R-plus/issues) · [Corpus guidelines](corpus/README.md) · [Changelog](CHANGELOG.md)

## License

The code and documentation are licensed under the [Apache License 2.0](LICENSE). S2R+ is an independent, unofficial project. “Stata” is a trademark of StataCorp LLC. See [NOTICE](NOTICE) for the trademark and affiliation statement.

## Progress

> Last updated: 2027-01-02 · Current version: [v0.1.1](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1). ✅ Done · 🟡 In progress · ⬜ Not started. Full checklist, status sources, and maintenance notes: [Progress and workflow (Chinese)](docs/progress.md).

```mermaid
flowchart TD
    subgraph TECH["Technical track"]
        M0["✅ M0 · Foundations & boundaries<br/>Stage 0 · v0.1.0"] --> M1["🟡 M1 · End-to-end prototype<br/>Stage 1 released · Stage 2 pending merge"]
        M1 --> M2["🟡 M2 · Data, primitives & estimation<br/>Core subsets implemented · External validation pending"]
        M2 --> M3["⬜ M3 · ado, content & Mata<br/>Stages 6–8"]
        M3 --> M4["⬜ M4 · Output, compatibility & release<br/>Stages 9–12"]
        M4 --> M5["⬜ M5–M8 · Later depth<br/>Stages 13–20"]
        M5 --> M9["⬜ M9–M12 · Multi-source<br/>Stages 21–28 · SPSS / SAS"]
    end
    subgraph PRODUCT["Product track"]
        W["✅ Workbench prototype<br/>Import · Clean · Analyze · Report · v0.1.1"] --> P["⬜ Workbench productization<br/>Projects · Installer · Usability baseline"]
    end
    M2 --> W
    classDef done fill:#d1fae5,stroke:#047857,color:#064e3b;
    classDef doing fill:#fef3c7,stroke:#b45309,color:#78350f;
    classDef todo fill:#f1f5f9,stroke:#94a3b8,color:#334155;
    class M0,W done;
    class M1,M2 doing;
    class P,M3,M4,M5,M9 todo;
```

**Stage checklist**

- [x] M0 foundations and boundaries (v0.1.0)
- [x] Stage 1 minimal vertical slice: the R source runtime prototype
- [x] First Stage 3 data-management subset: `append`/`merge`/`reshape` and `count`/`sort`/`keep`/`drop`
- [x] Workbench prototype and native summary kernel (v0.1.1)
- [ ] Stage 2 parser and runtime hardening (in progress)
- [ ] Stage 4 primitive commands and Stage 5 estimation framework (in progress)
- [ ] Workbench productization: projects, installer, usability baseline
- [ ] M3, M4, and later stages 6–20
- [ ] Multi-source extension, stages 21–28 (SPSS / SAS)
