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

let wasmExports = null;
let activeButton = null;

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

function readOutput(ex) {
  const length = ex.xmind_get_out_len();
  const out = new Uint8Array(length);
  for (let i = 0; i < length; i++) {
    out[i] = ex.xmind_get_out_byte(i);
  }
  return new TextDecoder("utf-8", { fatal: true }).decode(out);
}

export function analyzeBytes(bytes, label = "未命名文件") {
  if (!wasmExports) {
    throw new Error("wasm-gc module is not ready yet");
  }
  showBanner("");
  // All outputs go through textContent so untrusted .xmind titles cannot inject HTML.
  try {
    wasmExports.xmind_reset_input();
    for (let i = 0; i < bytes.length; i++) {
      wasmExports.xmind_push_byte(bytes[i]);
    }
    const rc = wasmExports.xmind_analyze();
    const report = JSON.parse(readOutput(wasmExports));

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
    return { rc, report };
  } catch (err) {
    resultPanel.dataset.state = "error";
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
      analyzeBytes(decodeBase64(sample.base64), `${sample.filename}（${sample.label}）`);
    });
    sampleButtons.appendChild(button);
  }
}

async function handleFile(file) {
  if (!file) return;
  markActive(null);
  const bytes = new Uint8Array(await file.arrayBuffer());
  analyzeBytes(bytes, file.name);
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

async function boot() {
  setupSamples();
  setupDropZone();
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

    globalThis.__xmindDemo = {
      analyzeBytes,
      runBytesRaw: (bytes) => analyzeBytes(bytes, "cdp-test.xmind"),
      isReady: () => wasmExports !== null,
    };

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
