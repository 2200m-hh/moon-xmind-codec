import { renderTopicTree } from "./tree.js";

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

function downloadBytes(bytes, filename) {
  const blob = new Blob([bytes], { type: "application/vnd.xmind.workbook" });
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

function updateExportControls(report) {
  const ready = Boolean(report && report.ok);
  exportCurrentButton.disabled = !ready;
  exportMarkdownButton.disabled = !ready;
  markdownEditor.disabled = !ready;
  if (ready) {
    markdownEditor.value = report.markdown || "";
    exportStatus.textContent = "可导出为现代 content.json .xmind";
    exportStatus.className = "muted";
    markdownExportStatus.textContent = "可编辑上方 Markdown 后重新导出";
    markdownExportStatus.className = "muted";
  } else {
    markdownEditor.value = "";
    exportStatus.textContent = "等待有效输入";
    exportStatus.className = "muted";
    markdownExportStatus.textContent = "等待有效输入";
    markdownExportStatus.className = "muted";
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

function renderActiveSheet(sheets) {
  const sheet = sheets[activeSheetIndex] || sheets[0];
  if (!sheet || !sheet.root) {
    treeWrap.dataset.state = "empty";
    renderTopicTree(treeSvg, null);
    treeTruncated.classList.add("hidden");
    renderSheetRelations(null);
    renderTopicDetail(null, null);
    return;
  }
  treeWrap.dataset.state = "ready";
  const info = renderTopicTree(treeSvg, sheet.root, {
    selectedKey,
    onSelect: (node) => {
      selectedKey = node.key;
      for (const el of treeSvg.querySelectorAll(".tree-node")) {
        const isSelected = el.getAttribute("data-node-key") === node.key;
        el.classList.toggle("selected", isSelected);
        el.setAttribute("aria-pressed", isSelected ? "true" : "false");
      }
      renderTopicDetail(node.topic, node.kind);
    },
  });
  renderSheetRelations(sheet);
  if (info.nodes.length > 0) {
    const node = info.nodes.find((entry) => entry.key === selectedKey) || info.nodes[0];
    selectedKey = node.key;
    for (const el of treeSvg.querySelectorAll(".tree-node")) {
      const isSelected = el.getAttribute("data-node-key") === selectedKey;
      el.classList.toggle("selected", isSelected);
      el.setAttribute("aria-pressed", isSelected ? "true" : "false");
    }
    renderTopicDetail(node.topic, node.kind);
  } else {
    renderTopicDetail(null, null);
  }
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
      renderSheetTabs(sheets);
      renderActiveSheet(sheets);
    });
    sheetTabs.appendChild(button);
  });
}

function renderTreeSection(report) {
  const sheets = report && report.ok && Array.isArray(report.tree) ? report.tree : [];
  activeSheetIndex = 0;
  selectedKey = null;
  renderSheetTabs(sheets);
  if (sheets.length === 0) {
    treeWrap.dataset.state = report && report.ok ? "empty" : "fail";
    renderTopicTree(treeSvg, null);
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

    renderTreeSection(report);
    updateExportControls(report);
    return { rc, report };
  } catch (err) {
    resultPanel.dataset.state = "error";
    currentInputBytes = null;
    currentReport = null;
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
  // Programmatic hook for automated tests: inspect the selected tree state.
  globalThis.__xmindDemo = {
    analyzeBytes,
    runBytesRaw: (bytes) => analyzeBytes(bytes, "cdp-test.xmind"),
    isReady: () => wasmExports !== null,
    exportCurrentXmindBytes,
    exportMarkdownBytes,
    getTreeState: () => ({
      nodes: Number(treeSvg.dataset.nodes || "0"),
      sheets: Array.isArray(currentReport?.tree) ? currentReport.tree.length : 0,
      activeSheetIndex,
      selectedKey,
      treeState: treeWrap.dataset.state,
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