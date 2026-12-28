#!/usr/bin/env node
// End-to-end test for the browser demo:
//   1) instantiate web/xmind-codec.wasm directly in Node (zero imports) and assert reports,
//      package write-back export and Markdown -> .xmind export;
//   2) launch headless Chrome/Chromium, open web/index.html over HTTP, click every sample,
//      exercise the file-input and drag-and-drop paths, the SVG topic tree / node detail /
//      sheet tabs / relationship list, browser downloads for both export buttons, and assert
//      DOM output & zero exceptions.
//
// Uses only Node.js >= 22 built-ins (no npm install required).

import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const WEB_DIR = path.join(ROOT, "web");
const WASM_PATH = path.join(WEB_DIR, "xmind-codec.wasm");
const SAMPLES_JS = path.join(WEB_DIR, "samples.js");

const DIGEST_BASE = "e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22";
const DIGEST_CHANGED = "f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123";
const DIGEST_METADATA = "43ef366ef4f00a6ebfbe6ad58c7d47eb5c307aabee8dc44794a50aafa2d7fc3c";

const EXPORT_FUNCTIONS = [
  "xmind_reset_input",
  "xmind_push_byte",
  "xmind_analyze",
  "xmind_get_out_len",
  "xmind_get_out_byte",
  "xmind_export_xmind",
  "xmind_export_markdown",
  "xmind_get_export_len",
  "xmind_get_export_byte",
  "xmind_get_error_len",
  "xmind_get_error_byte",
];

function loadSamples() {
  const source = fs.readFileSync(SAMPLES_JS, "utf8");
  const eq = source.indexOf("=");
  assert.ok(eq > 0, "samples.js must assign globalThis.XMIND_SAMPLES");
  const literal = source.slice(eq + 1).trim().replace(/;\s*$/, "");
  return JSON.parse(literal);
}

const EXPECT = {
  minimal: { ok: true, rc: 0, format: "content.json", digest: DIGEST_BASE, topics: 3 },
  stored: { ok: true, rc: 0, format: "content.json", digest: DIGEST_BASE, topics: 3 },
  reordered: { ok: true, rc: 0, format: "content.json", digest: DIGEST_BASE, topics: 3 },
  changed: { ok: true, rc: 0, format: "content.json", digest: DIGEST_CHANGED, topics: 3 },
  legacy: { ok: true, rc: 0, format: "content.xml", sheets: 2, topics: 15, relationships: 1 },
  relations: { ok: true, rc: 0, format: "content.json", relationships: 1 },
  metadata: { ok: true, rc: 0, format: "content.json", digest: DIGEST_METADATA, topics: 3, sheets: 1 },
  traversal: {
    ok: false,
    rc: 1,
    check: "check: FAIL unsafe member ../evil.txt: parent-directory segment",
  },
};

function assertReport(sample, report, rc) {
  const expected = EXPECT[sample.id];
  assert.ok(expected, `unexpected sample id ${sample.id}`);
  assert.equal(rc, expected.rc, `${sample.id}: wasm status code`);
  assert.equal(report.ok, expected.ok, `${sample.id}: report.ok`);
  assert.equal(typeof report.check, "string");
  assert.ok(!report.check.includes("src/zip_"), `${sample.id}: check message leaks source location`);
  if (expected.format !== undefined) assert.equal(report.format, expected.format);
  if (expected.digest !== undefined) assert.equal(report.digest, expected.digest);
  if (expected.topics !== undefined) assert.equal(report.topics, expected.topics);
  if (expected.sheets !== undefined) assert.equal(report.sheets, expected.sheets);
  if (expected.relationships !== undefined) {
    assert.equal(report.relationships, expected.relationships);
  }
  if (expected.check !== undefined) assert.equal(report.check, expected.check);
  assert.ok(Array.isArray(report.losses), `${sample.id}: losses must be an array`);
  assert.ok(Array.isArray(report.tree), `${sample.id}: tree must be an array`);
  if (report.ok) {
    assert.ok(report.markdown.startsWith("#"), `${sample.id}: markdown export should start with heading`);
    assert.ok(report.tree.length >= 1, `${sample.id}: tree should contain at least one sheet`);
    assert.ok(report.tree[0].root, `${sample.id}: tree sheet should expose a root topic`);
  } else {
    assert.equal(report.digest, "", `${sample.id}: failed package must not emit digest`);
    assert.equal(report.markdown, "", `${sample.id}: failed package must not emit markdown`);
    assert.equal(report.tree.length, 0, `${sample.id}: failed package must not emit tree`);
  }
}

function pushBytes(ex, bytes) {
  ex.xmind_reset_input();
  for (let i = 0; i < bytes.length; i++) {
    ex.xmind_push_byte(bytes[i]);
  }
}

function readBytes(lenFn, byteFn) {
  const ex = lenFn;
  const n = ex();
  const out = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    out[i] = byteFn(i);
  }
  return out;
}

function callWasm(ex, bytes) {
  pushBytes(ex, bytes);
  const rc = ex.xmind_analyze();
  const out = readBytes(ex.xmind_get_out_len, ex.xmind_get_out_byte);
  const jsonText = new TextDecoder("utf-8", { fatal: true }).decode(out);
  return { rc, jsonText, report: JSON.parse(jsonText) };
}

function callExportXmind(ex, bytes) {
  pushBytes(ex, bytes);
  const rc = ex.xmind_export_xmind();
  if (rc !== 0) {
    return {
      rc,
      bytes: new Uint8Array(0),
      error: new TextDecoder("utf-8", { fatal: false }).decode(
        readBytes(ex.xmind_get_error_len, ex.xmind_get_error_byte),
      ),
    };
  }
  return {
    rc,
    bytes: readBytes(ex.xmind_get_export_len, ex.xmind_get_export_byte),
    error: "",
  };
}

function callExportMarkdown(ex, markdownText) {
  pushBytes(ex, new TextEncoder().encode(markdownText));
  const rc = ex.xmind_export_markdown();
  if (rc !== 0) {
    return {
      rc,
      bytes: new Uint8Array(0),
      error: new TextDecoder("utf-8", { fatal: false }).decode(
        readBytes(ex.xmind_get_error_len, ex.xmind_get_error_byte),
      ),
    };
  }
  return {
    rc,
    bytes: readBytes(ex.xmind_get_export_len, ex.xmind_get_export_byte),
    error: "",
  };
}

function assertZipMagic(bytes, label) {
  assert.ok(bytes.length > 100, `${label}: exported package looks too small (${bytes.length} B)`);
  assert.equal(bytes[0], 0x50, `${label}: PK magic byte 0`);
  assert.equal(bytes[1], 0x4b, `${label}: PK magic byte 1`);
}

async function testWasmDirect(samples) {
  const wasmBytes = fs.readFileSync(WASM_PATH);
  const mod = new WebAssembly.Module(wasmBytes);
  const imports = WebAssembly.Module.imports(mod);
  assert.equal(imports.length, 0, `expected zero wasm imports, got ${JSON.stringify(imports)}`);

  const { instance } = await WebAssembly.instantiate(wasmBytes, {});
  const ex = instance.exports;
  for (const name of EXPORT_FUNCTIONS) {
    assert.equal(typeof ex[name], "function", `missing export ${name}`);
  }

  for (const sample of samples) {
    const bytes = Uint8Array.from(atob(sample.base64), (c) => c.charCodeAt(0));
    const { rc, jsonText, report } = callWasm(ex, bytes);
    assertReport(sample, report, rc);
    const again = callWasm(ex, bytes);
    assert.equal(again.jsonText, jsonText, `${sample.id}: deterministic output`);
  }

  // Write-back export: every valid sample re-encodes to a deterministic modern
  // `.xmind` package that re-analyzes with an equivalent logical document.
  for (const sample of samples) {
    const expected = EXPECT[sample.id];
    if (!expected.ok) continue;
    const originalBytes = Uint8Array.from(atob(sample.base64), (c) => c.charCodeAt(0));
    const original = callWasm(ex, originalBytes).report;
    const first = callExportXmind(ex, originalBytes);
    assert.equal(first.rc, 0, `${sample.id}: export exit code (${first.error})`);
    assertZipMagic(first.bytes, `${sample.id}: export`);
    const second = callExportXmind(ex, originalBytes);
    assert.equal(second.rc, 0);
    assert.deepEqual(Array.from(first.bytes), Array.from(second.bytes), `${sample.id}: deterministic export`);
    const reanalyzed = callWasm(ex, first.bytes);
    assert.equal(reanalyzed.rc, 0, `${sample.id}: re-analyze exported bytes`);
    assert.equal(reanalyzed.report.ok, true);
    assert.equal(reanalyzed.report.format, "content.json");
    assert.equal(reanalyzed.report.topics, original.topics, `${sample.id}: topics preserved`);
    assert.equal(reanalyzed.report.sheets, original.sheets, `${sample.id}: sheets preserved`);
    assert.equal(reanalyzed.report.relationships, original.relationships, `${sample.id}: relationships preserved`);
    assert.equal(reanalyzed.report.markdown, original.markdown, `${sample.id}: markdown preserved`);
    assert.deepEqual(reanalyzed.report.tree, original.tree, `${sample.id}: topic tree preserved`);
    if (sample.id !== "legacy") {
      // Legacy content.xml is projected then rewritten as modern content.json;
      // its raw JSON canonical digest legitimately changes with the format upgrade.
      assert.equal(reanalyzed.report.digest, original.digest, `${sample.id}: digest preserved`);
    }
    const third = callExportXmind(ex, first.bytes);
    assert.equal(third.rc, 0);
    assert.deepEqual(Array.from(third.bytes), Array.from(first.bytes), `${sample.id}: export is a fixed point`);
  }

  // Invalid package export fails cleanly with no leaked source locations.
  const bad = Uint8Array.from(atob(samples.find((s) => s.id === "traversal").base64), (c) => c.charCodeAt(0));
  const badExport = callExportXmind(ex, bad);
  assert.equal(badExport.rc, 1);
  assert.equal(badExport.bytes.length, 0);
  assert.ok(badExport.error.includes("parent-directory segment"), badExport.error);
  assert.ok(!badExport.error.includes("src/"), `export error leaks source location: ${badExport.error}`);

  // Markdown -> .xmind export in the wasm module.
  const markdownInput = [
    "# 从 wasm 导出",
    "@id: ws-sheet",
    "- Root",
    "  @id: r1",
    "  - Child A",
    "    @id: c1",
    "    @labels: 演示, wasm",
    "",
  ].join("\n");
  const mdExport = callExportMarkdown(ex, markdownInput);
  assert.equal(mdExport.rc, 0, mdExport.error);
  assertZipMagic(mdExport.bytes, "markdown export");
  const mdReport = callWasm(ex, mdExport.bytes);
  assert.equal(mdReport.rc, 0);
  assert.equal(mdReport.report.ok, true);
  assert.equal(mdReport.report.format, "content.json");
  assert.equal(mdReport.report.sheets, 1);
  assert.equal(mdReport.report.topics, 2);
  assert.ok(mdReport.report.markdown.includes("# 从 wasm 导出"), mdReport.report.markdown);
  assert.ok(mdReport.report.markdown.includes("@labels: 演示, wasm"), mdReport.report.markdown);

  const emptyMd = callExportMarkdown(ex, "");
  assert.equal(emptyMd.rc, 1);
  assert.equal(emptyMd.bytes.length, 0);
  assert.ok(emptyMd.error.includes("sheet heading"), emptyMd.error);
  assert.ok(!emptyMd.error.includes("src/"), emptyMd.error);

  pushBytes(ex, new Uint8Array([0xff, 0xfe, 0xfd]));
  assert.equal(ex.xmind_export_markdown(), 1, "invalid UTF-8 markdown must be rejected");
  const utf8Error = new TextDecoder("utf-8", { fatal: false }).decode(
    readBytes(ex.xmind_get_error_len, ex.xmind_get_error_byte),
  );
  assert.ok(utf8Error.includes("UTF-8"), utf8Error);
  assert.ok(!utf8Error.includes("src/"), utf8Error);

  // State isolation: a rejected package must not poison the next valid run.
  const goodBytes = Uint8Array.from(atob(samples.find((s) => s.id === "minimal").base64), (c) => c.charCodeAt(0));
  const recovered = callWasm(ex, goodBytes);
  assert.equal(recovered.rc, 0);
  assert.equal(recovered.report.digest, DIGEST_BASE);

  // Edge cases: empty and non-ZIP garbage.
  assert.equal(callWasm(ex, new Uint8Array(0)).rc, 1);
  assert.equal(callWasm(ex, new TextEncoder().encode("not a zip")).rc, 1);

  console.log(
    `wasm-direct: PASS (${samples.length} samples + tree report + write-back export + markdown export + invariance + state isolation + edge cases)`,
  );
}

function startStaticServer() {
  const mime = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".wasm": "application/wasm",
    ".json": "application/json; charset=utf-8",
  };
  const requests = [];
  const server = http.createServer((req, res) => {
    const urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
    requests.push(urlPath);
    if (urlPath === "/favicon.ico") {
      res.writeHead(204);
      res.end();
      return;
    }
    const rel = urlPath === "/" ? "/index.html" : urlPath;
    const filePath = path.resolve(WEB_DIR, "." + rel);
    if (!filePath.startsWith(WEB_DIR + path.sep) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      res.writeHead(404);
      res.end("not found");
      return;
    }
    res.writeHead(200, {
      "content-type": mime[path.extname(filePath)] || "application/octet-stream",
      "cache-control": "no-store",
    });
    res.end(fs.readFileSync(filePath));
  });
  return new Promise((resolve) => {
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      resolve({ server, port, url: `http://127.0.0.1:${port}/`, requests });
    });
  });
}

function findChrome() {
  if (process.env.CHROME_BIN && fs.existsSync(process.env.CHROME_BIN)) {
    return process.env.CHROME_BIN;
  }
  for (const candidate of ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser"]) {
    const r = spawnSync("which", [candidate], { encoding: "utf8" });
    if (r.status === 0 && r.stdout.trim()) return r.stdout.trim();
  }
  return null;
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.exceptions = [];
    this.ready = new Promise((resolve, reject) => {
      this.ws.addEventListener("open", resolve, { once: true });
      this.ws.addEventListener("error", reject, { once: true });
    });
    this.ws.addEventListener("message", (event) => {
      const msg = JSON.parse(typeof event.data === "string" ? event.data : String(event.data));
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(JSON.stringify(msg.error)));
        else resolve(msg.result);
      } else if (msg.method === "Runtime.exceptionThrown") {
        this.exceptions.push(msg.params.exceptionDetails?.text || JSON.stringify(msg.params));
      }
    });
  }

  async send(method, params = {}) {
    await this.ready;
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  async eval(expression) {
    const res = await this.send("Runtime.evaluate", {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (res.exceptionDetails) {
      throw new Error(`browser eval failed: ${JSON.stringify(res.exceptionDetails)}`);
    }
    return res.result.value;
  }

  close() {
    try { this.ws.close(); } catch { /* ignore */ }
  }
}

async function waitFor(fn, timeoutMs, label) {
  const start = Date.now();
  let lastError = null;
  while (Date.now() - start < timeoutMs) {
    try {
      const v = await fn();
      if (v) return v;
    } catch (err) {
      lastError = err;
    }
    await new Promise((r) => setTimeout(r, 120));
  }
  throw new Error(`timeout waiting for ${label}${lastError ? `: ${lastError.message}` : ""}`);
}

async function waitForDownload(downloadDir, filename, timeoutMs = 15000) {
  const target = path.join(downloadDir, filename);
  await waitFor(() => {
    if (!fs.existsSync(target)) return false;
    if (fs.existsSync(`${target}.crdownload`)) return false;
    return fs.statSync(target).size > 0;
  }, timeoutMs, `download ${filename}`);
  return fs.readFileSync(target);
}

async function testBrowser(samples, screenshotPath) {
  const chromeBin = findChrome();
  if (!chromeBin) {
    throw new Error("Chrome/Chromium not found; set CHROME_BIN or run with SKIP_BROWSER=1");
  }
  const { server, url, requests } = await startStaticServer();
  const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), "xmind-web-test-"));
  const downloadDir = fs.mkdtempSync(path.join(os.tmpdir(), "xmind-downloads-"));
  const { instance: wasmInstance } = await WebAssembly.instantiate(fs.readFileSync(WASM_PATH), {});
  const wasmEx = wasmInstance.exports;
  let chrome = null;
  let cdp = null;

  try {
    chrome = spawn(
      chromeBin,
      [
        "--headless=new",
        "--no-sandbox",
        "--disable-gpu",
        "--disable-dev-shm-usage",
        "--no-first-run",
        "--no-default-browser-check",
        "--remote-debugging-port=0",
        `--user-data-dir=${profileDir}`,
        "about:blank",
      ],
      { stdio: ["ignore", "pipe", "pipe"] },
    );
    const browserWs = await new Promise((resolve, reject) => {
      let stderr = "";
      const timer = setTimeout(() => reject(new Error(`Chrome DevTools timeout:\n${stderr}`)), 20000);
      chrome.stderr.on("data", (chunk) => {
        stderr += chunk.toString();
        const m = stderr.match(/DevTools listening on (ws:\/\/[^\s]+)/);
        if (m) {
          clearTimeout(timer);
          resolve(m[1]);
        }
      });
      chrome.on("exit", (code) => {
        clearTimeout(timer);
        reject(new Error(`Chrome exited early (${code}):\n${stderr}`));
      });
    });
    const port = new URL(browserWs).port;
    const targets = await fetch(`http://127.0.0.1:${port}/json/list`).then((r) => r.json());
    const pageTarget = targets.find((t) => t.type === "page");
    assert.ok(pageTarget?.webSocketDebuggerUrl, "page target with webSocketDebuggerUrl not found");

    cdp = new CdpClient(pageTarget.webSocketDebuggerUrl);
    await cdp.send("Page.enable");
    await cdp.send("Runtime.enable");
    try {
      await cdp.send("Browser.setDownloadBehavior", {
        behavior: "allow",
        downloadPath: downloadDir,
        eventsEnabled: false,
      });
    } catch {
      await cdp.send("Page.setDownloadBehavior", { behavior: "allow", downloadPath: downloadDir });
    }
    await cdp.send("Emulation.setDeviceMetricsOverride", {
      width: 1280,
      height: 1400,
      deviceScaleFactor: 1,
      mobile: false,
    });
    await cdp.send("Page.navigate", { url });
    await waitFor(() => cdp.eval("Boolean(globalThis.__xmindDemo && __xmindDemo.isReady())"), 20000, "wasm ready");

    const badge = await cdp.eval(`({
      text: document.getElementById("wasm-badge").textContent,
      cls: document.getElementById("wasm-badge").className,
      bannerHidden: document.getElementById("error-banner").classList.contains("hidden"),
      buttons: document.querySelectorAll("#sample-buttons button").length,
    })`);
    assert.ok(badge.cls.includes("ready"), `badge should be ready: ${JSON.stringify(badge)}`);
    assert.ok(badge.text.includes("wasm-gc"), badge.text);
    assert.equal(badge.bannerHidden, true, "error banner must be hidden on boot");
    assert.equal(badge.buttons, samples.length, "all sample buttons rendered");

    for (const sample of samples) {
      const expected = EXPECT[sample.id];
      const view = await cdp.eval(`(() => {
        document.querySelector('button[data-sample-id="${sample.id}"]').click();
        return {
          state: document.getElementById("result-panel").dataset.state,
          status: document.getElementById("result-status").textContent,
          digest: document.getElementById("result-digest").textContent,
          detail: document.getElementById("result-check-detail").textContent,
          md: document.getElementById("result-markdown").textContent,
          mdChildren: document.getElementById("result-markdown").children.length,
          losses: document.querySelectorAll("#result-losses li").length,
          treeNodes: document.querySelectorAll("#tree-svg .tree-node").length,
          treeEdges: document.querySelectorAll("#tree-svg .tree-edge").length,
          treeState: document.getElementById("result-tree").dataset.state,
          sheetTabs: document.querySelectorAll("#sheet-tabs .sheet-tab").length,
          detailTitle: document.getElementById("topic-detail-title")?.textContent || "",
          exportDisabled: document.getElementById("export-current").disabled,
          markdownExportDisabled: document.getElementById("export-markdown").disabled,
          editorValue: document.getElementById("markdown-editor").value,
          treeStateApi: __xmindDemo.getTreeState(),
        };
      })()`);
      assert.equal(view.state, expected.ok ? "pass" : "fail", `${sample.id}: DOM state`);
      assert.equal(view.status, expected.ok ? "PASS" : "FAIL", `${sample.id}: DOM status label`);
      if (expected.digest) assert.equal(view.digest, expected.digest, `${sample.id}: DOM digest`);
      if (expected.check) assert.equal(view.detail, expected.check, `${sample.id}: DOM check detail`);
      assert.equal(view.mdChildren, 0, `${sample.id}: markdown must render as plain text (XSS safe)`);
      assert.ok(view.losses >= 1, `${sample.id}: loss list rendered`);
      if (expected.ok) {
        assert.equal(view.treeState, "ready", `${sample.id}: tree state`);
        assert.ok(view.treeNodes >= 1, `${sample.id}: tree nodes rendered`);
        assert.ok(view.detailTitle.length > 0, `${sample.id}: root detail auto-selected`);
        assert.equal(view.sheetTabs, expected.sheets ?? 1, `${sample.id}: sheet tab count`);
        assert.equal(view.exportDisabled, false, `${sample.id}: export button enabled`);
        assert.equal(view.markdownExportDisabled, false, `${sample.id}: markdown export enabled`);
        assert.equal(view.editorValue, view.md, `${sample.id}: markdown editor prefilled`);
        assert.equal(view.treeStateApi.nodes, view.treeNodes, `${sample.id}: getTreeState().nodes`);
      } else {
        assert.equal(view.treeState, "fail", `${sample.id}: failed package tree state`);
        assert.equal(view.treeNodes, 0, `${sample.id}: failed package has no tree nodes`);
        assert.equal(view.treeEdges, 0, `${sample.id}: failed package has no tree edges`);
        assert.equal(view.sheetTabs, 0, `${sample.id}: failed package has no sheet tabs`);
        assert.equal(view.detailTitle, "", `${sample.id}: failed package has no detail title`);
        assert.equal(view.exportDisabled, true, `${sample.id}: export disabled on failed package`);
        assert.equal(view.markdownExportDisabled, true, `${sample.id}: markdown export disabled on fail`);
      }
    }

    // Topic tree interactions on the relations sample: boundary / summary nodes & relationship list.
    const relView = await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="relations"]').click();
      const nodes = [...document.querySelectorAll("#tree-svg .tree-node")];
      const findNode = (title) => nodes.find((g) => g.querySelector("text").textContent.trim().replace(/^[◇◈]\\s*/, "") === title);
      const a = findNode("A");
      a.dispatchEvent(new MouseEvent("click", { bubbles: true }));
      const afterA = {
        title: document.getElementById("topic-detail-title").textContent,
        meta: document.getElementById("topic-detail-meta").textContent,
        boundaries: document.getElementById("topic-detail-boundaries").textContent,
        summaries: document.getElementById("topic-detail-summaries").textContent,
        selectedKeys: [...document.querySelectorAll("#tree-svg .tree-node.selected")].map((g) => g.getAttribute("data-node-key")),
        aKey: a.getAttribute("data-node-key"),
        ariaPressed: a.getAttribute("aria-pressed"),
      };
      const summary = nodes.find((g) => g.getAttribute("data-kind") === "summary");
      summary.dispatchEvent(new MouseEvent("click", { bubbles: true }));
      const afterSummary = {
        title: document.getElementById("topic-detail-title").textContent,
        meta: document.getElementById("topic-detail-meta").textContent,
      };
      const root = nodes.find((g) => g.getAttribute("data-kind") === "root");
      root.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
      const afterRoot = {
        title: document.getElementById("topic-detail-title").textContent,
        selected: [...document.querySelectorAll("#tree-svg .tree-node.selected")].map((g) => g.getAttribute("data-node-key")),
      };
      const detachedNodes = document.querySelectorAll('#tree-svg .tree-node[data-kind="detached"]').length;
      const summaryNodes = document.querySelectorAll('#tree-svg .tree-node[data-kind="summary"]').length;
      const summaryEdges = document.querySelectorAll("#tree-svg .tree-edge.kind-summary").length;
      const relationsEl = document.getElementById("sheet-relations");
      const treeState = __xmindDemo.getTreeState();
      return {
        nodeCount: nodes.length,
        summaryNodes,
        summaryEdges,
        detachedNodes,
        relationsHidden: relationsEl.classList.contains("hidden"),
        relationsText: relationsEl.textContent,
        afterA,
        afterSummary,
        afterRoot,
        treeState,
        svgSize: {
          width: Number(document.getElementById("tree-svg").getAttribute("width") || 0),
          height: Number(document.getElementById("tree-svg").getAttribute("height") || 0),
        },
      };
    })()`);
    assert.equal(relView.nodeCount, 6, "relations sample has 6 topics");
    assert.equal(relView.summaryNodes, 1, "relations sample has one summary topic");
    assert.ok(relView.summaryEdges >= 1, "summary edges drawn");
    assert.equal(relView.detachedNodes, 0);
    assert.equal(relView.relationsHidden, false, "relationship list visible");
    assert.ok(relView.relationsText.includes("A to B"), relView.relationsText);
    assert.ok(relView.relationsText.includes("A → B"), relView.relationsText);
    assert.equal(relView.afterA.title, "A");
    assert.ok(relView.afterA.meta.includes("子主题"), relView.afterA.meta);
    assert.ok(relView.afterA.boundaries.includes("Group A"), relView.afterA.boundaries);
    assert.ok(relView.afterA.boundaries.includes("(0,1)"), relView.afterA.boundaries);
    assert.ok(relView.afterA.summaries.includes("(0,1) → sum1"), relView.afterA.summaries);
    assert.deepEqual(relView.afterA.selectedKeys, [relView.afterA.aKey]);
    assert.equal(relView.afterA.ariaPressed, "true");
    assert.equal(relView.afterSummary.title, "Summary of A");
    assert.ok(relView.afterSummary.meta.includes("概要主题"), relView.afterSummary.meta);
    assert.equal(relView.afterRoot.title, "Root");
    assert.equal(relView.afterRoot.selected.length, 1);
    assert.equal(relView.treeState.selectedKey, relView.afterRoot.selected[0]);
    assert.ok(relView.svgSize.width > 200 && relView.svgSize.height > 40, `svg size ${JSON.stringify(relView.svgSize)}`);

    // Legacy: two sheet tabs, switching sheets re-renders the tree (7 -> 8 nodes) and relationship list.
    const legacyView = await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="legacy"]').click();
      const tabs = [...document.querySelectorAll("#sheet-tabs .sheet-tab")];
      const before = {
        tabs: tabs.length,
        labels: tabs.map((t) => t.textContent),
        nodes: document.querySelectorAll("#tree-svg .tree-node").length,
        detached: document.querySelectorAll('#tree-svg .tree-node[data-kind="detached"]').length,
        title: document.getElementById("topic-detail-title").textContent,
        active: document.querySelector("#sheet-tabs .sheet-tab.active")?.dataset.sheetIndex,
      };
      tabs[1].click();
      const after = {
        nodes: document.querySelectorAll("#tree-svg .tree-node").length,
        detached: document.querySelectorAll('#tree-svg .tree-node[data-kind="detached"]').length,
        title: document.getElementById("topic-detail-title").textContent,
        active: document.querySelector("#sheet-tabs .sheet-tab.active")?.dataset.sheetIndex,
        activeIndex: __xmindDemo.getTreeState().activeSheetIndex,
        relationsText: document.getElementById("sheet-relations").textContent,
        relationsHidden: document.getElementById("sheet-relations").classList.contains("hidden"),
        selectedCount: document.querySelectorAll("#tree-svg .tree-node.selected").length,
      };
      return { before, after };
    })()`);
    assert.equal(legacyView.before.tabs, 2, "legacy has two sheet tabs");
    assert.ok(legacyView.before.labels[0].includes("first sheet"), legacyView.before.labels[0]);
    assert.ok(legacyView.before.labels[1].includes("second sheet"), legacyView.before.labels[1]);
    assert.equal(legacyView.before.nodes, 7, "legacy sheet 1 node count");
    assert.equal(legacyView.before.detached, 1, "legacy sheet 1 detached node");
    assert.equal(legacyView.before.title, "root node");
    assert.equal(legacyView.before.active, "0");
    assert.equal(legacyView.after.nodes, 8, "legacy sheet 2 node count");
    assert.equal(legacyView.after.detached, 0, "legacy sheet 2 has no detached node");
    assert.equal(legacyView.after.title, "root node");
    assert.equal(legacyView.after.active, "1");
    assert.equal(legacyView.after.activeIndex, 1);
    assert.equal(legacyView.after.selectedCount, 1, "root auto-selected on sheet switch");
    assert.equal(legacyView.after.relationsHidden, false, "legacy sheet 2 relationship visible");
    assert.ok(legacyView.after.relationsText.includes("relationship test"), legacyView.after.relationsText);
    assert.ok(legacyView.after.relationsText.includes("→"), legacyView.after.relationsText);

    // Metadata: clicking a topic shows notes / labels / markers / href.
    const metadataView = await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="metadata"]').click();
      const nodes = [...document.querySelectorAll("#tree-svg .tree-node")];
      const payment = nodes.find((g) => g.querySelector("text").textContent.trim() === "Payment");
      payment.dispatchEvent(new MouseEvent("click", { bubbles: true }));
      return {
        nodeCount: nodes.length,
        dots: document.querySelectorAll("#tree-svg .tree-node-dot").length,
        title: document.getElementById("topic-detail-title").textContent,
        meta: document.getElementById("topic-detail-meta").textContent,
        notes: document.getElementById("topic-detail-notes").textContent,
        labels: [...document.querySelectorAll("#topic-detail-labels .chip")].map((c) => c.textContent),
        markers: [...document.querySelectorAll("#topic-detail-markers .chip")].map((c) => c.textContent),
        href: document.getElementById("topic-detail-href").textContent,
      };
    })()`);
    assert.equal(metadataView.nodeCount, 3, "metadata sample has 3 topics");
    assert.ok(metadataView.dots >= 1, "nodes with metadata show a dot");
    assert.equal(metadataView.title, "Payment");
    assert.ok(metadataView.notes.includes("card payments"), metadataView.notes);
    assert.deepEqual(metadataView.labels, ["MVP", "Payments"]);
    assert.deepEqual(metadataView.markers, ["priority-1", "task-start"]);
    assert.equal(metadataView.href, "https://example.com/payments");

    // Leave a good-looking pass state on screen for the upload test: metadata.xmind file input.
    const metaBytes = fs.readFileSync(path.join(ROOT, "fixtures/modern/metadata.xmind"));
    const metaB64 = metaBytes.toString("base64");
    const uploadView = await cdp.eval(`(async () => {
      const raw = atob("${metaB64}");
      const bytes = new Uint8Array(raw.length);
      for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
      const file = new File([bytes], "metadata-upload.xmind");
      const dt = new DataTransfer();
      dt.items.add(file);
      const input = document.getElementById("file-input");
      input.files = dt.files;
      input.dispatchEvent(new Event("change", { bubbles: true }));
      await new Promise((r) => setTimeout(r, 150));
      return {
        label: document.getElementById("result-file").textContent,
        state: document.getElementById("result-panel").dataset.state,
        digest: document.getElementById("result-digest").textContent,
        treeNodes: document.querySelectorAll("#tree-svg .tree-node").length,
      };
    })()`);
    assert.ok(uploadView.label.includes("metadata-upload.xmind"), uploadView.label);
    assert.equal(uploadView.state, "pass");
    assert.equal(uploadView.digest, DIGEST_METADATA);
    assert.equal(uploadView.treeNodes, 3);

    // Drag-and-drop rejection path.
    const dropView = await cdp.eval(`(() => {
      const raw = atob("${samples.find((s) => s.id === "traversal").base64}");
      const bytes = new Uint8Array(raw.length);
      for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
      const file = new File([bytes], "evil.xmind");
      const dt = new DataTransfer();
      dt.items.add(file);
      const dz = document.getElementById("drop-zone");
      dz.dispatchEvent(new DragEvent("drop", { bubbles: true, cancelable: true, dataTransfer: dt }));
      return new Promise((resolve) => setTimeout(() => resolve({
        state: document.getElementById("result-panel").dataset.state,
        detail: document.getElementById("result-check-detail").textContent,
        bannerHidden: document.getElementById("error-banner").classList.contains("hidden"),
        treeNodes: document.querySelectorAll("#tree-svg .tree-node").length,
        exportDisabled: document.getElementById("export-current").disabled,
      }), 150));
    })()`);
    assert.equal(dropView.state, "fail", "drop traversal -> FAIL state");
    assert.ok(dropView.detail.includes("parent-directory segment"), dropView.detail);
    assert.equal(dropView.bannerHidden, true, "expected rejection must not raise UI error banner");
    assert.equal(dropView.treeNodes, 0, "drop traversal clears tree");
    assert.equal(dropView.exportDisabled, true, "drop traversal disables export");

    // Browser download e2e #1: export current minimal document -> minimal-export.xmind.
    await cdp.eval(`
      document.getElementById("file-input").value = "";
      document.querySelector('button[data-sample-id="minimal"]').click();
      document.getElementById("export-current").click();
    `);
    const exportStatus = await cdp.eval(`document.getElementById("export-status").textContent`);
    assert.ok(exportStatus.includes("minimal-export.xmind"), exportStatus);
    const exportedBytes = await waitForDownload(downloadDir, "minimal-export.xmind");
    assertZipMagic(exportedBytes, "downloaded minimal-export.xmind");
    const exportedReport = callWasm(wasmEx, new Uint8Array(exportedBytes)).report;
    assert.equal(exportedReport.ok, true);
    assert.equal(exportedReport.format, "content.json");
    assert.equal(exportedReport.digest, DIGEST_BASE, "downloaded export keeps normalized digest");
    assert.equal(exportedReport.members, 3, "downloaded export has 3 ZIP members");

    // Browser download e2e #2: edit Markdown in the textarea -> minimal-edited.xmind.
    const editedMarkdown = [
      "# Edited Sheet",
      "@id: edited-sheet",
      "- Edited Root",
      "  @id: edited-root",
      "  - New Child",
      "    @id: new-child",
      "",
    ].join("\n");
    const mdStatus = await cdp.eval(`(() => {
      const editor = document.getElementById("markdown-editor");
      editor.value = ${JSON.stringify(editedMarkdown)};
      editor.dispatchEvent(new Event("input", { bubbles: true }));
      document.getElementById("export-markdown").click();
      return document.getElementById("markdown-export-status").textContent;
    })()`);
    assert.ok(mdStatus.includes("minimal-edited.xmind"), mdStatus);
    const editedBytes = await waitForDownload(downloadDir, "minimal-edited.xmind");
    assertZipMagic(editedBytes, "downloaded minimal-edited.xmind");
    const editedReport = callWasm(wasmEx, new Uint8Array(editedBytes)).report;
    assert.equal(editedReport.ok, true);
    assert.equal(editedReport.format, "content.json");
    assert.equal(editedReport.sheets, 1);
    assert.equal(editedReport.topics, 2);
    assert.ok(editedReport.markdown.includes("# Edited Sheet"), editedReport.markdown);
    assert.ok(editedReport.markdown.includes("New Child"), editedReport.markdown);

    // Invalid Markdown export must show a clean error and not download another file.
    const invalidView = await cdp.eval(`(async () => {
      const editor = document.getElementById("markdown-editor");
      editor.value = "no heading here";
      document.getElementById("export-markdown").click();
      await new Promise((r) => setTimeout(r, 300));
      return {
        status: document.getElementById("markdown-export-status").textContent,
        cls: document.getElementById("markdown-export-status").className,
      };
    })()`);
    assert.ok(invalidView.status.startsWith("导出失败："), invalidView.status);
    assert.ok(invalidView.status.includes("sheet heading"), invalidView.status);
    assert.ok(!invalidView.status.includes("src/"), invalidView.status);
    assert.ok(invalidView.cls.includes("fail-text"), invalidView.cls);
    const downloadedFiles = fs.readdirSync(downloadDir).sort();
    assert.deepEqual(downloadedFiles, ["minimal-edited.xmind", "minimal-export.xmind"], `unexpected downloads: ${downloadedFiles.join(", ")}`);

    // Leave a representative state on screen for the screenshot: relations sample with node A selected.
    await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="relations"]').click();
      const node = [...document.querySelectorAll("#tree-svg .tree-node")].find(
        (g) => g.querySelector("text").textContent.trim() === "A"
      );
      node.dispatchEvent(new MouseEvent("click", { bubbles: true }));
      window.scrollTo(0, 0);
    })()`);
    if (screenshotPath) {
      await cdp.send("Emulation.setDeviceMetricsOverride", {
        width: 1280,
        height: 2100,
        deviceScaleFactor: 1,
        mobile: false,
      });
      await cdp.eval("(() => { window.scrollTo(0, 0); return document.documentElement.scrollHeight; })()");
      const shot = await cdp.send("Page.captureScreenshot", { format: "png" });
      fs.writeFileSync(screenshotPath, Buffer.from(shot.data, "base64"));
      console.log(`screenshot saved: ${screenshotPath}`);
    }

    assert.deepEqual(cdp.exceptions, [], `uncaught page exceptions: ${cdp.exceptions.join("; ")}`);
    const external = requests.filter((u) => u.startsWith("http://") || u.startsWith("//"));
    assert.deepEqual(external, [], "page must not fetch external URLs");
    console.log(
      `browser-e2e: PASS (${samples.length} buttons + SVG tree/detail/sheet tabs + file input upload + drag-drop + 2 downloads + zero exceptions)`,
    );
  } finally {
    if (cdp) cdp.close();
    if (chrome) {
      chrome.kill("SIGKILL");
    }
    server.close();
    try { fs.rmSync(profileDir, { recursive: true, force: true }); } catch { /* best effort */ }
    try { fs.rmSync(downloadDir, { recursive: true, force: true }); } catch { /* best effort */ }
  }
}

async function main() {
  assert.ok(fs.existsSync(WASM_PATH), `missing ${WASM_PATH}; run bash scripts/build-web.sh first`);
  const samples = loadSamples();
  await testWasmDirect(samples);
  if (process.env.SKIP_BROWSER === "1") {
    console.log("browser-e2e: SKIPPED (SKIP_BROWSER=1)");
    return;
  }
  const screenshotIdx = process.argv.indexOf("--screenshot");
  const screenshotPath = screenshotIdx >= 0 ? process.argv[screenshotIdx + 1] : null;
  await testBrowser(samples, screenshotPath);
}

main().catch((err) => {
  console.error("web-test: FAIL", err);
  process.exit(1);
});