#!/usr/bin/env python3
"""Validate repository documentation, local links, and GitHub workflow files."""

from __future__ import annotations

import re
import sys
from pathlib import Path
from urllib.parse import unquote

try:
    import yaml
except ModuleNotFoundError:
    sys.stderr.write("PyYAML is required. Run: python -m pip install -r requirements-dev.txt\n")
    raise SystemExit(2)

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
WORKFLOWS = ROOT / ".github" / "workflows"
FORMS = ROOT / ".github" / "ISSUE_TEMPLATE"

REQUIRED_FILES = [
    "README.md",
    "LICENSE",
    "NOTICE",
    "CONTRIBUTING.md",
    "CODE_OF_CONDUCT.md",
    "SECURITY.md",
    "CHANGELOG.md",
    "requirements-dev.txt",
    ".github/workflows/ci.yml",
    ".github/dependabot.yml",
    ".github/PULL_REQUEST_TEMPLATE.md",
    ".github/ISSUE_TEMPLATE/config.yml",
    ".github/ISSUE_TEMPLATE/bug_report.yml",
    ".github/ISSUE_TEMPLATE/compatibility_gap.yml",
    ".github/ISSUE_TEMPLATE/feature_request.yml",
    ".github/ISSUE_TEMPLATE/research_task.yml",
    "docs/README.md",
    "docs/charter.md",
    "docs/architecture.md",
    "docs/compatibility.md",
    "docs/workflow.md",
    "docs/roadmap.md",
    "docs/design/stata-compatible-r-runtime.md",
    "docs/decisions/0001-naming.md",
    "docs/decisions/0002-compatibility-metric.md",
    "packages/README.md",
    "corpus/README.md",
    "tools/check_project.py",
]

PACKAGES = ["s2rparser", "s2rdta", "s2rruntime", "s2rcmds", "s2r"]

IGNORED_MARKDOWN_DIRS = {".git", ".venv", ".deps", ".local-r", "node_modules", "renv", "_site"}
VALID_DOC_STATUSES = {"draft", "accepted", "superseded", "archived"}
FRONT_MATTER_RE = re.compile(r"\A---\r?\n(.*?)\r?\n---\r?\n", re.DOTALL)
LINK_RE = re.compile(r"!?\[[^\]]*\]\(([^)\n]+)\)")
EXTERNAL_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")

YAML_CACHE = {}


def fail(report, rel, message):
    report["errors"].append((rel, message))


def load_yaml(rel, report):
    if rel in YAML_CACHE:
        return YAML_CACHE[rel]
    path = ROOT / rel
    try:
        text = path.read_text(encoding="utf-8")
        data = yaml.safe_load(text)
    except (OSError, yaml.YAMLError) as exc:
        fail(report, rel, "cannot parse YAML: " + str(exc))
        YAML_CACHE[rel] = None
        return None
    report["yaml_files"] += 1
    if data is None:
        fail(report, rel, "YAML file is empty")
    YAML_CACHE[rel] = data
    return data


def check_required_files(report):
    for rel in REQUIRED_FILES:
        if not (ROOT / rel).is_file():
            fail(report, rel, "required file is missing")


def check_readme_and_license(report):
    readme = ROOT / "README.md"
    if readme.is_file():
        text = readme.read_text(encoding="utf-8")
        if not text.startswith("# S2R+\n"):
            fail(report, "README.md", "must start with the level-one heading: # S2R+")
        for marker in ["s2r::s2r_do", "ADR-0001", "ADR-0002", "Apache License 2.0"]:
            if marker not in text:
                fail(report, "README.md", "missing expected content: " + marker)
    license_file = ROOT / "LICENSE"
    if license_file.is_file():
        text = license_file.read_text(encoding="utf-8")
        if "Apache License" not in text or "Version 2.0" not in text:
            fail(report, "LICENSE", "does not look like the Apache License 2.0 text")


def check_front_matter(report):
    doc_ids = {}
    if not DOCS.is_dir():
        fail(report, "docs", "documentation directory is missing")
        return
    for path in sorted(DOCS.rglob("*.md")):
        rel = path.relative_to(ROOT).as_posix()
        if path == DOCS / "README.md":
            continue
        text = path.read_text(encoding="utf-8")
        match = FRONT_MATTER_RE.match(text)
        if not match:
            fail(report, rel, "missing YAML front matter")
            continue
        try:
            meta = yaml.safe_load(match.group(1))
        except yaml.YAMLError as exc:
            fail(report, rel, "invalid YAML front matter: " + str(exc))
            continue
        report["docs"] += 1
        if not isinstance(meta, dict):
            fail(report, rel, "front matter must be a mapping")
            continue
        for key in ["title", "doc_id", "version", "status", "language"]:
            if key not in meta or str(meta[key]).strip() == "":
                fail(report, rel, "front matter is missing: " + key)
        status = meta.get("status")
        if status not in VALID_DOC_STATUSES:
            fail(report, rel, "front matter status is not one of: draft, accepted, superseded, archived")
        doc_id = meta.get("doc_id")
        if doc_id is not None:
            if doc_id in doc_ids:
                fail(report, rel, "duplicate doc_id " + str(doc_id) + " (also in " + doc_ids[doc_id] + ")")
            else:
                doc_ids[doc_id] = rel
        if path.parent == DOCS / "decisions":
            for key in ["adr", "date"]:
                if key not in meta or str(meta[key]).strip() == "":
                    fail(report, rel, "ADR front matter is missing: " + key)

    plan_rel = "docs/design/stata-compatible-r-runtime.md"
    plan_path = ROOT / plan_rel
    if plan_path.is_file():
        text = plan_path.read_text(encoding="utf-8")
        match = FRONT_MATTER_RE.match(text)
        if match:
            try:
                meta = yaml.safe_load(match.group(1))
            except yaml.YAMLError:
                meta = None
            if isinstance(meta, dict):
                if meta.get("doc_id") != "scr-stata-compatible-r-runtime":
                    fail(report, plan_rel, "archived plan doc_id must remain scr-stata-compatible-r-runtime")
                for key in ["compatibility_goal", "non_goals"]:
                    if key not in meta:
                        fail(report, plan_rel, "archived plan front matter is missing: " + key)
        for marker in [
            "## 0. 机器可读摘要",
            "## 4. 系统架构",
            "## 7. 工作步骤",
            "### 阶段 0：立项与边界",
            "### 阶段 12：治理与扩展",
            "## 10. 务实结论",
        ]:
            if marker not in text:
                fail(report, plan_rel, "archived plan is missing a required section: " + marker)

    roadmap_path = ROOT / "docs" / "roadmap.md"
    if roadmap_path.is_file():
        text = roadmap_path.read_text(encoding="utf-8")
        for number in range(13):
            marker = "### 阶段 " + str(number) + "："
            if marker not in text:
                fail(report, "docs/roadmap.md", "missing phase heading: " + marker)


def check_workflows(report):
    loaded = {}
    if not WORKFLOWS.is_dir():
        fail(report, ".github/workflows", "workflow directory is missing")
        return
    for path in sorted(WORKFLOWS.iterdir()):
        if path.suffix not in {".yml", ".yaml"}:
            continue
        rel = path.relative_to(ROOT).as_posix()
        data = load_yaml(rel, report)
        if not isinstance(data, dict):
            continue
        loaded[rel] = data
        for key in ["name", "jobs"]:
            if key not in data:
                fail(report, rel, "workflow is missing: " + key)
        triggers = data.get("on")
        if isinstance(triggers, str):
            trigger_names = {triggers}
        elif isinstance(triggers, list):
            trigger_names = set(str(item) for item in triggers)
        elif isinstance(triggers, dict):
            trigger_names = set(str(item) for item in triggers.keys())
        else:
            trigger_names = set()
        if not trigger_names:
            fail(report, rel, "workflow has no recognized trigger")
        jobs = data.get("jobs")
        if not isinstance(jobs, dict) or not jobs:
            fail(report, rel, "workflow must define at least one job")
            continue
        for job_name, job in jobs.items():
            if not isinstance(job, dict):
                fail(report, rel, "job must be a mapping: " + str(job_name))
                continue
            if "runs-on" not in job:
                fail(report, rel, "job is missing runs-on: " + str(job_name))
            steps = job.get("steps")
            if not isinstance(steps, list) or not steps:
                fail(report, rel, "job must define steps: " + str(job_name))
                continue
            for step in steps:
                if not isinstance(step, dict):
                    fail(report, rel, "job step must be a mapping: " + str(job_name))
                    continue
                if "uses" not in step and "run" not in step:
                    fail(report, rel, "job step needs uses or run: " + str(job_name))

    ci_rel = ".github/workflows/ci.yml"
    ci = loaded.get(ci_rel)
    if ci is None:
        fail(report, ci_rel, "CI workflow is missing or invalid")
        return
    triggers = ci.get("on")
    trigger_names = set(triggers.keys()) if isinstance(triggers, dict) else set()
    for trigger in ["push", "pull_request", "workflow_dispatch"]:
        if trigger not in trigger_names:
            fail(report, ci_rel, "CI must run on: " + trigger)
    permissions = ci.get("permissions")
    if not isinstance(permissions, dict) or permissions.get("contents") != "read":
        fail(report, ci_rel, "CI must declare permissions with contents: read")
    uses = []
    runs = []
    for job in ci.get("jobs", {}).values():
        if not isinstance(job, dict):
            continue
        for step in job.get("steps", []):
            if not isinstance(step, dict):
                continue
            if "uses" in step:
                uses.append(str(step["uses"]))
            if "run" in step:
                runs.append(str(step["run"]))
    if not any(item.startswith("actions/checkout@") for item in uses):
        fail(report, ci_rel, "CI must use actions/checkout")
    if not any(item.startswith("actions/setup-python@") for item in uses):
        fail(report, ci_rel, "CI must use actions/setup-python")
    if not any("tools/check_project.py" in item for item in runs):
        fail(report, ci_rel, "CI must run tools/check_project.py")
    if not any("requirements-dev.txt" in item for item in runs):
        fail(report, ci_rel, "CI must install requirements-dev.txt")


def check_dependabot(report):
    rel = ".github/dependabot.yml"
    data = load_yaml(rel, report)
    if not isinstance(data, dict):
        return
    if data.get("version") != 2:
        fail(report, rel, "Dependabot config version must be 2")
    updates = data.get("updates")
    if not isinstance(updates, list) or not updates:
        fail(report, rel, "Dependabot config must define updates")
        return
    ecosystems = {item.get("package-ecosystem") for item in updates if isinstance(item, dict)}
    for expected in ["github-actions", "pip"]:
        if expected not in ecosystems:
            fail(report, rel, "Dependabot config is missing ecosystem: " + expected)


def check_issue_forms(report):
    if not FORMS.is_dir():
        fail(report, ".github/ISSUE_TEMPLATE", "issue form directory is missing")
        return
    names = set()
    form_count = 0
    for path in sorted(FORMS.glob("*.yml")):
        rel = path.relative_to(ROOT).as_posix()
        data = load_yaml(rel, report)
        if data is None:
            continue
        if path.name == "config.yml":
            if not isinstance(data, dict) or data.get("blank_issues_enabled") is not False:
                fail(report, rel, "issue config should disable blank issues")
            continue
        form_count += 1
        if not isinstance(data, dict):
            fail(report, rel, "issue form must be a mapping")
            continue
        for key in ["name", "description", "body"]:
            if key not in data:
                fail(report, rel, "issue form is missing: " + key)
        name = data.get("name")
        if name in names:
            fail(report, rel, "duplicate issue form name: " + str(name))
        names.add(name)
        labels = data.get("labels")
        if labels is not None and not (isinstance(labels, list) and all(isinstance(item, str) for item in labels)):
            fail(report, rel, "issue form labels must be a list of strings")
        body = data.get("body")
        if not isinstance(body, list) or not body:
            fail(report, rel, "issue form must define body fields")
            continue
        seen_ids = set()
        for field in body:
            if not isinstance(field, dict):
                fail(report, rel, "issue form field must be a mapping")
                continue
            field_type = field.get("type")
            attributes = field.get("attributes")
            if field_type not in {"markdown", "textarea", "input", "dropdown", "checkboxes"}:
                fail(report, rel, "unsupported issue form field type: " + str(field_type))
                continue
            if not isinstance(attributes, dict):
                fail(report, rel, "issue form field needs attributes")
                continue
            if field_type == "markdown":
                if not str(attributes.get("value", "")).strip():
                    fail(report, rel, "markdown field needs a value")
                continue
            field_id = field.get("id")
            if not isinstance(field_id, str) or not field_id:
                fail(report, rel, "issue form field needs a string id")
            elif field_id in seen_ids:
                fail(report, rel, "duplicate issue form field id: " + field_id)
            else:
                seen_ids.add(field_id)
            if not str(attributes.get("label", "")).strip():
                fail(report, rel, "issue form field needs a label: " + str(field_id))
            if field_type == "dropdown":
                options = attributes.get("options")
                if not isinstance(options, list) or not options:
                    fail(report, rel, "dropdown needs options: " + str(field_id))
            if field_type == "checkboxes":
                options = attributes.get("options")
                if not isinstance(options, list) or not options:
                    fail(report, rel, "checkboxes field needs options: " + str(field_id))
    if form_count == 0:
        fail(report, ".github/ISSUE_TEMPLATE", "no issue forms were found")


def strip_markdown_code(text):
    text = re.sub(r"(?ms)^[ \t]*(```|~~~)[^\n]*\n.*?^[ \t]*\1[ \t]*$", "", text)
    return re.sub(r"`[^`\n]*`", "", text)


def check_local_links(report):
    root_resolved = ROOT.resolve()
    for path in sorted(ROOT.rglob("*.md")):
        rel = path.relative_to(ROOT)
        if any(part in IGNORED_MARKDOWN_DIRS for part in rel.parts):
            continue
        text = strip_markdown_code(path.read_text(encoding="utf-8"))
        for match in LINK_RE.finditer(text):
            raw = match.group(1).strip()
            if not raw:
                continue
            if raw.startswith("<"):
                end = raw.find(">")
                if end == -1:
                    continue
                target = raw[1:end]
            else:
                target = raw.split()[0]
            target = target.strip()
            if not target or target.startswith("#"):
                continue
            if EXTERNAL_RE.match(target) or target.startswith("//"):
                continue
            target = target.split("#", 1)[0]
            if not target:
                continue
            target = unquote(target)
            if target.startswith("/"):
                candidate = root_resolved / target.lstrip("/")
            else:
                candidate = path.parent / target
            resolved = candidate.resolve()
            report["local_links"] += 1
            try:
                resolved.relative_to(root_resolved)
            except ValueError:
                fail(report, rel.as_posix(), "local link escapes the repository: " + target)
                continue
            if not resolved.exists():
                fail(report, rel.as_posix(), "broken local link: " + target)


def check_package_versions(report):
    versions = {}
    internal_imports = {}
    for package in PACKAGES:
        rel = "packages/" + package + "/DESCRIPTION"
        path = ROOT / rel
        if not path.is_file():
            fail(report, rel, "DESCRIPTION is missing")
            continue
        text = path.read_text(encoding="utf-8")
        match = re.search(r"(?m)^Version:\s*(\S+)\s*$", text)
        if not match:
            fail(report, rel, "Version field is missing")
            continue
        versions[package] = match.group(1)
        imports = re.search(r"(?m)^Imports:\s*(.*(?:\n[ \t]+.*)*)", text)
        if imports:
            for dependency, minimum in re.findall(r"(s2r\w+)\s*\(>=\s*([^)]+)\)", imports.group(1)):
                internal_imports.setdefault(package, {})[dependency] = minimum.strip()
    if not versions:
        return
    distinct = sorted(set(versions.values()))
    if len(distinct) != 1:
        fail(report, "packages/*/DESCRIPTION", "package versions disagree: " + ", ".join(
            package + "=" + version for package, version in sorted(versions.items())
        ))
        return
    version = distinct[0]
    report["package_version"] = version
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    if version.endswith(".9000"):
        if "## [Unreleased]" not in changelog:
            fail(report, "CHANGELOG.md", "development version requires an Unreleased section")
    elif "## [" + version + "]" not in changelog:
        fail(report, "CHANGELOG.md", "missing release section for package version " + version)
    for package, dependencies in sorted(internal_imports.items()):
        for dependency, minimum in sorted(dependencies.items()):
            if minimum != version:
                fail(
                    report,
                    "packages/" + package + "/DESCRIPTION",
                    "internal dependency " + dependency + " requires >= " + minimum + ", expected " + version,
                )


def main():
    report = {"errors": [], "yaml_files": 0, "docs": 0, "local_links": 0}
    check_required_files(report)
    check_readme_and_license(report)
    check_front_matter(report)
    check_workflows(report)
    check_dependabot(report)
    check_issue_forms(report)
    check_local_links(report)
    check_package_versions(report)
    if report["errors"]:
        print("Repository checks failed with " + str(len(report["errors"])) + " error(s):", file=sys.stderr)
        for rel, message in report["errors"]:
            print("  - " + rel + ": " + message, file=sys.stderr)
        return 1
    print(
        "Repository checks passed: "
        + str(len(REQUIRED_FILES)) + " required files, "
        + str(report["yaml_files"]) + " YAML files, "
        + str(report["docs"]) + " docs with front matter, "
        + str(report["local_links"]) + " local links, all packages at "
        + str(report.get("package_version", "unknown")) + "."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
