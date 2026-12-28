import { exportTopicTreeSvg, renderTopicTree } from "./tree.js";

const badge = document.getElementById("wasm-badge");
const sampleButtons = document.getElementById("sample-buttons");
const dropZone = document.getElementById("drop-zone");
const fileInput = document.getElementById("file-input");
const errorBanner = document.getElementById("error-banner");

const resultPanel = document.getElementById("result-panel");
const resultFile = document.getElementById("result-file");
const resultStatus = document.getElementById("result-status");
const resultFormat = document.getElementById("result-format");
const resultMembers = document.getElementById("result-members");
const resultStructure = document.getElementById("result-structure");
const resultRelationships = document.getElementById("result-relationships");
const resultDigest = document.getElementById("result-digest");
const resultCheckDetail = document.getElementById("result-check-detail");
const resultMarkdown = document.getElementById("result-markdown");
const resultLosses = document.getElementById("result-losses");

const treeSvg = document.getElementById("tree-svg");
const treeWrap = document.getElementById("result-tree");
const sheetTabs = document.getElementById("sheet-tabs");
const treeTruncated = document.getElementById("tree-truncated");
const sheetRelations = document.getElementById("sheet-relations");
const detailEmpty = document.getElementById("topic-detail-empty");
const detailBody = document.getElementById("topic-detail-body");
const treeSearch = document.getElementById("tree-search");
const searchStatus = document.getElementById("search-status");
const zoomOutButton = document.getElementById("zoom-out");
const zoomInButton = document.getElementById("zoom-in");
const zoomFitButton = document.getElementById("zoom-fit");
const zoomLevel = document.getElementById("zoom-level");
const exportSvgButton = document.getElementById("export-svg");
const svgExportStatus = document.getElementById("svg-export-status");
const lintBlock = document.getElementById("lint-block");
const lintStatus = document.getElementById("lint-status");
const lintIssues = document.getElementById("lint-issues");
const fixButton = document.getElementById("fix-xmind");
const fixStatus = document.getElementById("fix-status");

const exportCurrentButton = document.getElementById("export-current");
const exportStatus = document.getElementById("export-status");
const markdownEditor = document.getElementById("markdown-editor");
const exportMarkdownButton = document.getElementById("export-markdown");
const markdownExportStatus = document.getElementById("markdown-export-status");

let wasmExports = null;
let activeButton = null;
let currentInputBytes = null;
let currentFileName = "document.xmind";
let currentReport = null;
let activeSheetIndex = 0;
let selectedKey = null;
let currentSheets = [];
const collapsedKeys = new Set();
let searchQuery = "";
let zoom = 1;
let fitOnNextRender = false;
let lastTreeInfo = null;

function showBanner(message) {
  if (!message) {
    errorBanner.textContent = "";
    errorBanner.classList.add("hidden");
    return;
  }
  errorBanner.textContent = message;
  errorBanner.classList.remove("hidden");
}

function decodeBase64(b64) {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function readBuffer(lenFn, byteFn) {
  const length = wasmExports[lenFn]();
  const out = new Uint8Array(length);
  for (let i = 0; i < length; i++) {
    out[i] = wasmExports[byteFn](i);
  }
  return out;
}

function readReportText() {
  const out = readBuffer("xmind_get_out_len", "xmind_get_out_byte");
  return new TextDecoder("utf-8", { fatal: true }).decode(out);
}

function readExportError() {
  const out = readBuffer("xmind_get_error_len", "xmind_get_error_byte");
  return new TextDecoder("utf-8", { fatal: false }).decode(out);
}

function pushInputBytes(bytes) {
  wasmExports.xmind_reset_input();
  for (let i = 0; i < bytes.length; i++) {
    wasmExports.xmind_push_byte(bytes[i]);
  }
}

function stripXmindExt(name) {
  const base = String(name || "document").replace(/^.*[\\/]/, "");
  return base.replace(/\.xmind$/i, "").replace(/\.(md|markdown)$/i, "").trim() || "document";
}

/**
 * Ask the wasm module to rewrite the currently loaded package as modern
 * `.xmind` bytes. Returns `{ ok, bytes?, error? }` without downloading.
 */
function exportCurrentXmindBytes() {
  if (!wasmExports) return { ok: false, error: "wasm-gc module is not ready yet" };
  if (!currentInputBytes) return { ok: false, error: "no document loaded" };
  pushInputBytes(currentInputBytes);
  const rc = wasmExports.xmind_export_xmind();
  if (rc !== 0) return { ok: false, error: readExportError() };
  return { ok: true, bytes: readBuffer("xmind_get_export_len", "xmind_get_export_byte") };
}

/**
 * Ask the wasm module to convert UTF-8 Markdown text into `.xmind` bytes.
 */
function exportMarkdownBytes(markdown) {
  if (!wasmExports) return { ok: false, error: "wasm-gc module is not ready yet" };
  const encoded = new TextEncoder().encode(String(markdown ?? ""));
  pushInputBytes(encoded);
  const rc = wasmExports.xmind_export_markdown();
  if (rc !== 0) return { ok: false, error: readExportError() };
  return { ok: true, bytes: readBuffer("xmind_get_export_len", "xmind_get_export_byte") };
}

const FIXABLE_LINT_CODES = new Set([
  "duplicate-sheet-id",
  "duplicate-topic-id",
  "duplicate-relationship-id",
  "duplicate-label",
  "invalid-boundary-range",
  "invalid-summary-range",
  "dangling-summary-topic",
  "dangling-relationship",
]);

function fixCurrentXmindBytes() {
  if (!wasmExports) return { ok: false, error: "wasm-gc module is not ready yet" };
  if (!currentInputBytes) return { ok: false, error: "no document loaded" };
  pushInputBytes(currentInputBytes);
  const rc = wasmExports.xmind_fix_xmind();
  if (rc !== 0) return { ok: false, error: readExportError() };
  const report = JSON.parse(readReportText());
  return {
    ok: true,
    bytes: readBuffer("xmind_get_export_len", "xmind_get_export_byte"),
    report,
  };
}

function downloadBytes(bytes, filename, mime = "application/vnd.xmind.workbook") {
  const blob = new Blob([bytes], { type: mime });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = filename;
  anchor.style.display = "none";
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

function handleExportCurrent() {
  const result = exportCurrentXmindBytes();
  if (!result.ok) {
    exportStatus.textContent = `导出失败：${result.error}`;
    exportStatus.className = "muted fail-text";
    return result;
  }
  const filename = `${stripXmindExt(currentFileName)}-export.xmind`;
  downloadBytes(result.bytes, filename);
  exportStatus.textContent = `已导出 ${filename}（${result.bytes.length.toLocaleString()} 字节）`;
  exportStatus.className = "muted ok-text";
  return { ...result, filename };
}

function handleExportMarkdown() {
  const result = exportMarkdownBytes(markdownEditor.value);
  if (!result.ok) {
    markdownExportStatus.textContent = `导出失败：${result.error}`;
    markdownExportStatus.className = "muted fail-text";
    return result;
  }
  const filename = `${stripXmindExt(currentFileName)}-edited.xmind`;
  downloadBytes(result.bytes, filename);
  markdownExportStatus.textContent = `已导出 ${filename}（${result.bytes.length.toLocaleString()} 字节）`;
  markdownExportStatus.className = "muted ok-text";
  return { ...result, filename };
}

function handleFixXmind() {
  const result = fixCurrentXmindBytes();
  if (!result.ok) {
    fixStatus.textContent = `自动修复失败：${result.error}`;
    fixStatus.className = "muted fail-text";
    return result;
  }
  const base = stripXmindExt(currentFileName);
  const filename = `${base}-fixed.xmind`;
  downloadBytes(result.bytes, filename);
  const report = result.report;
  analyzeBytes(result.bytes, `${filename}（已自动修复）`, filename);
  const summary = `已修复 ${report.applied} 项（Error ${report.beforeErrors}->${report.afterErrors}，Warning ${report.beforeWarnings}->${report.afterWarnings}）并下载 ${filename}`;
  fixStatus.textContent = summary;
  fixStatus.className = "muted ok-text";
  return { ...result, filename, summary };
}

function handleExportSvg() {
  if (!lastTreeInfo || lastTreeInfo.count === 0) {
    svgExportStatus.textContent = "导出 SVG 失败：当前没有可渲染的主题";
    svgExportStatus.className = "muted tree-status fail-text";
    return { ok: false, error: "no rendered tree" };
  }
  const base = stripXmindExt(currentFileName);
  const filename = `${base}-mindmap.svg`;
  const markup = exportTopicTreeSvg(treeSvg, base);
  downloadBytes(markup, filename, "image/svg+xml");
  svgExportStatus.textContent = `已导出 ${filename}（${markup.length.toLocaleString()} 字符）`;
  svgExportStatus.className = "muted tree-status ok-text";
  return { ok: true, filename, markup };
}

function renderLint(report) {
  lintIssues.replaceChildren();
  const lint = report && report.ok && report.lint ? report.lint : null;
  if (!lint) {
    lintBlock.dataset.state = "idle";
    lintStatus.textContent = report && !report.ok ? "—（包未通过检查）" : "等待输入";
    lintStatus.className = "lint-status muted";
    lintBlock.dataset.errors = "0";
    lintBlock.dataset.warnings = "0";
    const li = document.createElement("li");
    li.className = "muted";
    li.textContent = "—";
    lintIssues.appendChild(li);
    return;
  }
  const errors = Number(lint.errors || 0);
  const warnings = Number(lint.warnings || 0);
  const issues = Array.isArray(lint.issues) ? lint.issues : [];
  const state = errors > 0 ? "fail" : warnings > 0 ? "warn" : "pass";
  const label = state === "fail" ? "FAIL" : state === "warn" ? "WARN" : "PASS";
  lintBlock.dataset.state = state;
  lintBlock.dataset.errors = String(errors);
  lintBlock.dataset.warnings = String(warnings);
  lintStatus.textContent = `${label} · ${errors} 个 Error / ${warnings} 个 Warning · ${issues.length} 条问题`;
  lintStatus.className = `lint-status lint-${state}`;
  if (issues.length === 0) {
    const li = document.createElement("li");
    li.className = "muted";
    li.textContent = "未发现语义问题：重复 id、悬空关系、范围越界、空标题与重复标签检查全部通过。";
    lintIssues.appendChild(li);
    return;
  }
  for (const issue of issues) {
    const severity = String(issue.severity || "warning");
    const li = document.createElement("li");
    li.className = `lint-item lint-${severity}`;
    li.dataset.code = String(issue.code || "");
    const code = document.createElement("span");
    code.className = "lint-code";
    code.textContent = `[${severity}] ${issue.code || "unknown"}`;
    const message = document.createElement("span");
    message.className = "lint-message";
    message.textContent = String(issue.message || "");
    const where = document.createElement("span");
    where.className = "lint-where muted";
    const path = issue.path ? ` · ${issue.path}` : "";
    const topicId = issue.topicId ? ` · ${issue.topicId}` : "";
    where.textContent = `${issue.sheet || "?"}${path}${topicId}`;
    li.append(code, message, where);
    lintIssues.appendChild(li);
  }
}

function updateExportControls(report) {
  const ready = Boolean(report && report.ok);
  const hasTree = Boolean(ready && lastTreeInfo && lastTreeInfo.count > 0);
  const issues = ready && report.lint && Array.isArray(report.lint.issues) ? report.lint.issues : [];
  const canFix = ready && issues.some((issue) => FIXABLE_LINT_CODES.has(String(issue.code || "")));
  exportCurrentButton.disabled = !ready;
  exportMarkdownButton.disabled = !ready;
  exportSvgButton.disabled = !hasTree;
  fixButton.disabled = !canFix;
  markdownEditor.disabled = !ready;
  if (ready) {
    markdownEditor.value = report.markdown || "";
    exportStatus.textContent = "可导出为现代 content.json .xmind（保留原包资源）";
    exportStatus.className = "muted";
    markdownExportStatus.textContent = "可编辑上方 Markdown 后重新导出";
    markdownExportStatus.className = "muted";
    svgExportStatus.textContent = hasTree ? "可导出当前画布的独立 SVG" : "等待有效画布";
    svgExportStatus.className = "muted tree-status";
    fixStatus.textContent = canFix ? "可自动修复重复 id / 重复标签 / 越界范围 / 悬空关系" : "无需自动修复";
    fixStatus.className = "muted";
  } else {
    markdownEditor.value = "";
    exportStatus.textContent = "等待有效输入";
    exportStatus.className = "muted";
    markdownExportStatus.textContent = "等待有效输入";
    markdownExportStatus.className = "muted";
    svgExportStatus.textContent = "等待输入";
    svgExportStatus.className = "muted tree-status";
    fixStatus.textContent = "等待可修复的语义问题";
    fixStatus.className = "muted";
  }
}

function makeChips(values) {
  const container = document.createElement("div");
  const list = Array.isArray(values) ? values : [];
  if (list.length === 0) {
    container.textContent = "—";
    container.className = "muted";
    return container;
  }
  for (const value of list) {
    const chip = document.createElement("span");
    chip.className = "chip";
    chip.textContent = String(value);
    container.appendChild(chip);
  }
  return container;
}

function addDetailRow(labelText, id, buildValue) {
  const row = document.createElement("div");
  row.className = "detail-row";
  const label = document.createElement("div");
  label.className = "detail-label";
  label.textContent = labelText;
  const value = document.createElement("div");
  value.className = "detail-value";
  value.id = id;
  const built = buildValue(value);
  if (built) value.appendChild(built);
  row.append(label, value);
  detailBody.appendChild(row);
  return value;
}

function renderTopicDetail(topic, kind) {
  detailBody.replaceChildren();
  if (!topic) {
    detailEmpty.textContent = "该文档没有可显示的节点。";
    detailEmpty.classList.remove("hidden");
    detailBody.classList.add("hidden");
    return;
  }
  detailEmpty.classList.add("hidden");
  detailBody.classList.remove("hidden");

  const title = document.createElement("h4");
  title.id = "topic-detail-title";
  title.textContent = topic.title || "（无标题）";
  detailBody.appendChild(title);

  const kindLabels = {
    root: "根主题",
    attached: "子主题",
    detached: "游离主题",
    summary: "概要主题",
  };
  const meta = document.createElement("p");
  meta.id = "topic-detail-meta";
  meta.className = "topic-meta muted";
  meta.textContent = `${kindLabels[kind] || "主题"} · id: ${topic.id || "（无 id）"}`;
  detailBody.appendChild(meta);

  addDetailRow("备注", "topic-detail-notes", (value) => {
    if (!topic.notes) {
      value.textContent = "—";
      value.classList.add("muted");
      return null;
    }
    const pre = document.createElement("pre");
    pre.className = "detail-notes";
    pre.textContent = String(topic.notes);
    return pre;
  });
  addDetailRow("标签", "topic-detail-labels", (value) => makeChips(topic.labels));
  addDetailRow("标记", "topic-detail-markers", (value) => makeChips(topic.markers));
  addDetailRow("外链", "topic-detail-href", (value) => {
    if (!topic.href) {
      value.textContent = "—";
      value.classList.add("muted");
      return null;
    }
    const code = document.createElement("code");
    code.textContent = String(topic.href);
    return code;
  });
  addDetailRow("边界", "topic-detail-boundaries", (value) => {
    const boundaries = Array.isArray(topic.boundaries) ? topic.boundaries : [];
    if (boundaries.length === 0) {
      value.textContent = "—";
      value.classList.add("muted");
      return null;
    }
    for (const boundary of boundaries) {
      const line = document.createElement("div");
      line.className = "detail-line";
      line.textContent = `${boundary.title || "（边界）"} · range ${boundary.range || "?"}`;
      value.appendChild(line);
    }
    return null;
  });
  addDetailRow("概要", "topic-detail-summaries", (value) => {
    const summaries = Array.isArray(topic.summaries) ? topic.summaries : [];
    if (summaries.length === 0) {
      value.textContent = "—";
      value.classList.add("muted");
      return null;
    }
    for (const summary of summaries) {
      const line = document.createElement("div");
      line.className = "detail-line";
      line.textContent = `${summary.range || "?"} → ${summary.topicId || "?"}`;
      value.appendChild(line);
    }
    return null;
  });
}

function topicTitleIndex(root) {
  const index = new Map();
  function walk(topic) {
    if (!topic || typeof topic !== "object") return;
    if (topic.id) index.set(topic.id, topic.title || topic.id);
    for (const child of topic.children || []) walk(child);
    for (const child of topic.detached || []) walk(child);
    for (const child of topic.summaryChildren || []) walk(child);
  }
  walk(root);
  return index;
}

function renderSheetRelations(sheet) {
  sheetRelations.replaceChildren();
  const relationships = Array.isArray(sheet?.relationships) ? sheet.relationships : [];
  if (relationships.length === 0) {
    sheetRelations.classList.add("hidden");
    return;
  }
  sheetRelations.classList.remove("hidden");
  const heading = document.createElement("div");
  heading.className = "detail-label";
  heading.textContent = `本画布关系（${relationships.length}）`;
  sheetRelations.appendChild(heading);
  const titles = topicTitleIndex(sheet.root);
  for (const relationship of relationships) {
    const item = document.createElement("div");
    item.className = "sheet-relation-item";
    const from = titles.get(relationship.end1Id) || relationship.end1Id || "?";
    const to = titles.get(relationship.end2Id) || relationship.end2Id || "?";
    item.textContent = `${relationship.title || "（关系）"}：${from} → ${to}`;
    sheetRelations.appendChild(item);
  }
}

function applyZoom() {
  if (!lastTreeInfo || lastTreeInfo.count === 0) {
    treeSvg.style.width = "";
    treeSvg.style.height = "";
    zoomLevel.textContent = "100%";
    return;
  }
  treeSvg.style.width = `${Math.max(1, Math.round(lastTreeInfo.width * zoom))}px`;
  treeSvg.style.height = `${Math.max(1, Math.round(lastTreeInfo.height * zoom))}px`;
  zoomLevel.textContent = `${Math.round(zoom * 100)}%`;
}

function setZoom(next) {
  zoom = Math.min(2.5, Math.max(0.25, Math.round(next * 100) / 100));
  applyZoom();
}

function fitZoomToWidth() {
  if (!lastTreeInfo || lastTreeInfo.count === 0 || lastTreeInfo.width <= 0) return;
  const available = treeWrap.clientWidth > 24 ? treeWrap.clientWidth - 24 : lastTreeInfo.width;
  setZoom(Math.min(1, available / lastTreeInfo.width));
}

function updateSelectedClass() {
  for (const el of treeSvg.querySelectorAll(".tree-node")) {
    const isSelected = el.getAttribute("data-node-key") === selectedKey;
    el.classList.toggle("selected", isSelected);
    el.setAttribute("aria-pressed", isSelected ? "true" : "false");
  }
}

function updateSearchStatus(info) {
  if (!info || info.count === 0) {
    searchStatus.textContent = "";
    return;
  }
  const parts = [];
  if (searchQuery) {
    parts.push(info.matches > 0 ? `搜索“${searchQuery}”：${info.matches} 个匹配` : `搜索“${searchQuery}”：没有匹配`);
  } else {
    parts.push(`共 ${info.count} 个可见节点`);
  }
  if (collapsedKeys.size > 0) parts.push(`已折叠 ${collapsedKeys.size} 处`);
  if (info.boundaryCount > 0) parts.push(`${info.boundaryCount} 个边界框`);
  if (info.relationCount > 0) parts.push(`${info.relationCount} 条关系连线`);
  searchStatus.textContent = parts.join(" · ");
}

function renderActiveSheet(sheets) {
  const sheet = sheets[activeSheetIndex] || sheets[0];
  if (!sheet || !sheet.root) {
    treeWrap.dataset.state = "empty";
    lastTreeInfo = null;
    renderTopicTree(treeSvg, null);
    applyZoom();
    searchStatus.textContent = "";
    treeTruncated.classList.add("hidden");
    renderSheetRelations(null);
    renderTopicDetail(null, null);
    return;
  }
  treeWrap.dataset.state = "ready";
  const info = renderTopicTree(treeSvg, sheet.root, {
    selectedKey,
    collapsed: collapsedKeys,
    query: searchQuery,
    relationships: Array.isArray(sheet.relationships) ? sheet.relationships : [],
    title: sheet.title || "",
    onSelect: (node) => {
      selectedKey = node.key;
      updateSelectedClass();
      renderTopicDetail(node.topic, node.kind);
    },
    onToggle: (key) => {
      if (collapsedKeys.has(key)) collapsedKeys.delete(key);
      else collapsedKeys.add(key);
      renderActiveSheet(sheets);
    },
  });
  lastTreeInfo = info;
  if (fitOnNextRender) {
    fitOnNextRender = false;
    fitZoomToWidth();
  } else {
    applyZoom();
  }
  renderSheetRelations(sheet);
  if (info.nodes.length > 0) {
    const node = info.nodes.find((entry) => entry.key === selectedKey) || info.nodes[0];
    selectedKey = node.key;
    updateSelectedClass();
    renderTopicDetail(node.topic, node.kind);
  } else {
    renderTopicDetail(null, null);
  }
  updateSearchStatus(info);
  if (info.truncated) {
    treeTruncated.textContent = `主题较多：仅渲染前 ${info.count} 个节点（完整文档共 ${currentReport?.topics ?? "?"} 个主题）。`;
    treeTruncated.classList.remove("hidden");
  } else {
    treeTruncated.classList.add("hidden");
  }
}

function renderSheetTabs(sheets) {
  sheetTabs.replaceChildren();
  sheets.forEach((sheet, index) => {
    const button = document.createElement("button");
    button.type = "button";
    button.className = `sheet-tab${index === activeSheetIndex ? " active" : ""}`;
    button.dataset.sheetIndex = String(index);
    button.setAttribute("role", "tab");
    button.setAttribute("aria-selected", index === activeSheetIndex ? "true" : "false");
    button.textContent = `画布 ${index + 1}：${sheet.title || "（未命名）"}`;
    button.addEventListener("click", () => {
      if (activeSheetIndex === index) return;
      activeSheetIndex = index;
      selectedKey = null;
      collapsedKeys.clear();
      searchQuery = "";
      treeSearch.value = "";
      zoom = 1;
      fitOnNextRender = true;
      lastTreeInfo = null;
      renderSheetTabs(sheets);
      renderActiveSheet(sheets);
      updateExportControls(currentReport);
    });
    sheetTabs.appendChild(button);
  });
}

function renderTreeSection(report) {
  const sheets = report && report.ok && Array.isArray(report.tree) ? report.tree : [];
  currentSheets = sheets;
  activeSheetIndex = 0;
  selectedKey = null;
  lastTreeInfo = null;
  collapsedKeys.clear();
  searchQuery = "";
  treeSearch.value = "";
  zoom = 1;
  fitOnNextRender = true;
  lastTreeInfo = null;
  renderSheetTabs(sheets);
  if (sheets.length === 0) {
    treeWrap.dataset.state = report && report.ok ? "empty" : "fail";
    renderTopicTree(treeSvg, null);
    applyZoom();
    searchStatus.textContent = "";
    treeTruncated.classList.add("hidden");
    renderSheetRelations(null);
    detailBody.replaceChildren();
    detailBody.classList.add("hidden");
    detailEmpty.textContent = report && report.ok
      ? "该文档没有可显示的主题。"
      : "包未通过检查，无法显示主题树。";
    detailEmpty.classList.remove("hidden");
    return;
  }
  renderActiveSheet(sheets);
}

export function analyzeBytes(bytes, label = "未命名文件", fileName = null) {
  if (!wasmExports) {
    throw new Error("wasm-gc module is not ready yet");
  }
  showBanner("");
  // All outputs go through textContent so untrusted .xmind titles cannot inject HTML.
  try {
    pushInputBytes(bytes);
    const rc = wasmExports.xmind_analyze();
    const report = JSON.parse(readReportText());
    currentInputBytes = bytes;
    currentFileName = fileName || label || "document.xmind";
    currentReport = report;

    resultPanel.dataset.state = report.ok ? "pass" : "fail";
    resultPanel.dataset.fileLabel = label;
    resultFile.textContent = `${label}（${bytes.length.toLocaleString()} 字节）`;
    resultStatus.textContent = report.ok ? "PASS" : "FAIL";
    resultStatus.className = `metric-value status ${report.ok ? "pass" : "fail"}`;
    resultFormat.textContent = report.format || "—";
    resultMembers.textContent = String(report.members);
    resultStructure.textContent = report.ok
      ? `${report.sheets} / ${report.topics} / ${report.depth}`
      : "—";
    resultRelationships.textContent = report.ok ? String(report.relationships) : "—";
    resultDigest.textContent = report.digest || "（无：包未通过检查）";
    resultCheckDetail.textContent = report.check;
    resultMarkdown.textContent = report.markdown || "（未生成：包未通过检查）";

    resultLosses.replaceChildren();
    if (report.losses.length === 0) {
      const li = document.createElement("li");
      li.className = report.ok ? "muted" : "loss-empty";
      li.textContent = report.ok ? "（无报告的丢失项）" : "—";
      resultLosses.appendChild(li);
    } else {
      for (const loss of report.losses) {
        const li = document.createElement("li");
        li.textContent = loss;
        resultLosses.appendChild(li);
      }
    }

    renderLint(report);
    renderTreeSection(report);
    updateExportControls(report);
    return { rc, report };
  } catch (err) {
    resultPanel.dataset.state = "error";
    currentInputBytes = null;
    currentReport = null;
    renderLint(null);
    renderTreeSection(null);
    updateExportControls(null);
    showBanner(`解析异常：${err?.message || err}`);
    throw err;
  }
}

function markActive(button) {
  if (activeButton) activeButton.classList.remove("active");
  activeButton = button || null;
  if (activeButton) activeButton.classList.add("active");
}

function setupSamples() {
  const samples = globalThis.XMIND_SAMPLES || [];
  for (const sample of samples) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "sample-btn";
    button.dataset.sampleId = sample.id;
    button.title = `${sample.source} — ${sample.note}`;
    const titleSpan = document.createElement("span");
    titleSpan.textContent = sample.label;
    const noteSpan = document.createElement("small");
    noteSpan.textContent = sample.note;
    button.append(titleSpan, noteSpan);
    button.addEventListener("click", () => {
      markActive(button);
      analyzeBytes(
        decodeBase64(sample.base64),
        `${sample.filename}（${sample.label}）`,
        sample.filename,
      );
    });
    sampleButtons.appendChild(button);
  }
}

async function handleFile(file) {
  if (!file) return;
  markActive(null);
  const bytes = new Uint8Array(await file.arrayBuffer());
  analyzeBytes(bytes, file.name, file.name);
}

function setupDropZone() {
  fileInput.addEventListener("change", () => {
    handleFile(fileInput.files?.[0]).catch((err) => showBanner(String(err?.message || err)));
  });
  for (const eventName of ["dragenter", "dragover"]) {
    dropZone.addEventListener(eventName, (event) => {
      event.preventDefault();
      dropZone.classList.add("dragover");
    });
  }
  for (const eventName of ["dragleave", "drop"]) {
    dropZone.addEventListener(eventName, (event) => {
      event.preventDefault();
      dropZone.classList.remove("dragover");
    });
  }
  dropZone.addEventListener("drop", (event) => {
    const file = event.dataTransfer?.files?.[0];
    if (!file) return;
    handleFile(file).catch((err) => showBanner(String(err?.message || err)));
  });
}

function setupExportControls() {
  exportCurrentButton.addEventListener("click", () => handleExportCurrent());
  exportMarkdownButton.addEventListener("click", () => handleExportMarkdown());
  exportSvgButton.addEventListener("click", () => handleExportSvg());
  fixButton.addEventListener("click", () => handleFixXmind());
  treeSearch.addEventListener("input", () => {
    searchQuery = treeSearch.value.trim();
    if (currentSheets.length > 0) renderActiveSheet(currentSheets);
  });
  zoomInButton.addEventListener("click", () => setZoom(zoom * 1.2));
  zoomOutButton.addEventListener("click", () => setZoom(zoom / 1.2));
  zoomFitButton.addEventListener("click", () => {
    fitZoomToWidth();
  });
  // Programmatic hook for automated tests: inspect the selected tree state.
  globalThis.__xmindDemo = {
    analyzeBytes,
    runBytesRaw: (bytes) => analyzeBytes(bytes, "cdp-test.xmind"),
    isReady: () => wasmExports !== null,
    exportCurrentXmindBytes,
    exportMarkdownBytes,
    fixCurrentXmindBytes,
    handleFixXmind,
    handleExportSvg,
    exportSvgMarkup: () => exportTopicTreeSvg(treeSvg, stripXmindExt(currentFileName)),
    getTreeState: () => ({
      nodes: Number(treeSvg.dataset.nodes || "0"),
      sheets: Array.isArray(currentReport?.tree) ? currentReport.tree.length : 0,
      activeSheetIndex,
      selectedKey,
      treeState: treeWrap.dataset.state,
      collapsed: collapsedKeys.size,
      searchQuery,
      matches: Number(treeSvg.dataset.matches || "0"),
      zoom,
      zoomLabel: zoomLevel.textContent,
      width: Number(treeSvg.getAttribute("width") || "0"),
      height: Number(treeSvg.getAttribute("height") || "0"),
      styleWidth: treeSvg.style.width,
      boundaries: Number(treeSvg.dataset.boundaries || "0"),
      relations: Number(treeSvg.dataset.relations || "0"),
    }),
    getLintState: () => ({
      state: lintBlock.dataset.state || "idle",
      errors: Number(lintBlock.dataset.errors || "0"),
      warnings: Number(lintBlock.dataset.warnings || "0"),
      status: lintStatus.textContent,
      fixDisabled: fixButton.disabled,
      fixStatus: fixStatus.textContent,
      issues: Array.from(lintIssues.querySelectorAll(".lint-item")).map((li) => ({
        code: li.dataset.code,
        className: li.className,
        text: li.textContent,
      })),
    }),
  };
}

async function boot() {
  setupSamples();
  setupDropZone();
  setupExportControls();
  if (location.protocol === "file:") {
    badge.className = "badge error";
    badge.textContent = "需要本地 HTTP 服务";
    showBanner(
      "file:// 协议下浏览器禁止加载 wasm。请在项目根目录运行：python3 -m http.server 8765 -d web，然后打开 http://localhost:8765/",
    );
    return;
  }
  try {
    const response = await fetch("./xmind-codec.wasm");
    if (!response.ok) {
      throw new Error(`HTTP ${response.status} 加载 xmind-codec.wasm 失败`);
    }
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes, {});
    wasmExports = instance.exports;
    badge.className = "badge ready";
    badge.textContent = `wasm-gc · ${(bytes.byteLength / 1024).toFixed(1)} KB · 零外部 import`;

    // Auto-load the baseline sample so first-time visitors immediately see output.
    const firstButton = sampleButtons.querySelector("button");
    if (firstButton) firstButton.click();
  } catch (err) {
    badge.className = "badge error";
    badge.textContent = "wasm-gc 加载失败";
    showBanner(`无法实例化 wasm-gc 模块（需要支持 Wasm-GC 的现代浏览器）：${err?.message || err}`);
  }
}

boot();