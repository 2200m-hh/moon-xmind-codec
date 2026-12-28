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
const DIGEST_LINT = "cff98be726b24edafff6d02c2614a152b0b79d57b1edcf0775c7cbf491ecd91f";
const DIGEST_REALAPP = "4c1d7c79ce99c3debf25a49874e5a22c054971335abc8fd88eff3ad06b955f66";

const EXPORT_FUNCTIONS = [
  "xmind_reset_input",
  "xmind_push_byte",
  "xmind_analyze",
  "xmind_get_out_len",
  "xmind_get_out_byte",
  "xmind_export_xmind",
  "xmind_export_markdown",
  "xmind_fix_xmind",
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
  lint: {
    ok: true,
    rc: 0,
    format: "content.json",
    digest: DIGEST_LINT,
    topics: 6,
    sheets: 1,
    relationships: 2,
    lint: { state: "fail", errors: 3, warnings: 2, issues: 5 },
  },
  realapp: {
    ok: true,
    rc: 0,
    format: "content.json",
    digest: DIGEST_REALAPP,
    topics: 6,
    sheets: 1,
    relationships: 0,
    members: 6,
    lint: { state: "pass", errors: 0, warnings: 0, issues: 0 },
  },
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
  if (expected.members !== undefined) assert.equal(report.members, expected.members);
  if (expected.relationships !== undefined) {
    assert.equal(report.relationships, expected.relationships);
  }
  if (expected.check !== undefined) assert.equal(report.check, expected.check);
  assert.ok(Array.isArray(report.losses), `${sample.id}: losses must be an array`);
  assert.ok(Array.isArray(report.tree), `${sample.id}: tree must be an array`);
  assert.ok(report.lint && typeof report.lint === "object", `${sample.id}: report.lint object`);
  assert.ok(Array.isArray(report.lint.issues), `${sample.id}: report.lint.issues array`);
  if (report.ok) {
    assert.ok(report.markdown.startsWith("#"), `${sample.id}: markdown export should start with heading`);
    assert.ok(report.tree.length >= 1, `${sample.id}: tree should contain at least one sheet`);
    assert.ok(report.tree[0].root, `${sample.id}: tree sheet should expose a root topic`);
    const expectedLint = expected.lint || { errors: 0, warnings: 0, issues: 0 };
    assert.equal(report.lint.errors, expectedLint.errors, `${sample.id}: lint errors`);
    assert.equal(report.lint.warnings, expectedLint.warnings, `${sample.id}: lint warnings`);
    assert.equal(report.lint.issues.length, expectedLint.issues, `${sample.id}: lint issue count`);
    assert.equal(report.lint.ok, expectedLint.errors === 0, `${sample.id}: lint.ok`);
  } else {
    assert.equal(report.digest, "", `${sample.id}: failed package must not emit digest`);
    assert.equal(report.markdown, "", `${sample.id}: failed package must not emit markdown`);
    assert.equal(report.tree.length, 0, `${sample.id}: failed package must not emit tree`);
    assert.equal(report.lint.ok, false, `${sample.id}: lint.ok on failed package`);
    assert.equal(report.lint.issues.length, 0, `${sample.id}: no lint issues on failed package`);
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

function callFixXmind(ex, bytes) {
  pushBytes(ex, bytes);
  const rc = ex.xmind_fix_xmind();
  if (rc !== 0) {
    return {
      rc,
      error: new TextDecoder("utf-8", { fatal: false }).decode(
        readBytes(ex.xmind_get_error_len, ex.xmind_get_error_byte),
      ),
      bytes: readBytes(ex.xmind_get_export_len, ex.xmind_get_export_byte),
    };
  }
  const report = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(
    readBytes(ex.xmind_get_out_len, ex.xmind_get_out_byte),
  ));
  const out = readBytes(ex.xmind_get_export_len, ex.xmind_get_export_byte);
  return { rc, report, bytes: out };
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
    if (sample.id === "realapp") {
      // The XMind desktop fixture carries non-logical resource members; converting
      // keeps them (and lists them in manifest.json) instead of silently dropping them.
      assert.equal(original.members, 6, "realapp fixture starts with 6 ZIP members");
      assert.equal(first.bytes.length > 300, true, "realapp export non-trivial");
      const rawZip = Buffer.from(first.bytes).toString("latin1");
      assert.ok(rawZip.includes("Thumbnails/thumbnail.png"), "realapp export keeps thumbnail member");
      assert.ok(!rawZip.includes("content.xml"), "realapp export drops legacy content.xml placeholder");
      assert.equal(reanalyzed.report.members, 4, "realapp export has 3 core members + thumbnail");
    }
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

  // Semantic auto-fix in the wasm module: lint fixture 3 errors + 2 warnings ->
  // 4 repairs -> 0 errors + 1 warning (empty-title), byte-idempotent.
  const lintBytes = Uint8Array.from(atob(samples.find((s) => s.id === "lint").base64), (c) => c.charCodeAt(0));
  const fixed = callFixXmind(ex, lintBytes);
  assert.equal(fixed.rc, 0, `fix exit code (${fixed.error})`);
  assertZipMagic(fixed.bytes, "fix output");
  assert.equal(fixed.report.ok, true);
  assert.equal(fixed.report.applied, 4);
  assert.equal(fixed.report.beforeErrors, 3);
  assert.equal(fixed.report.afterErrors, 0);
  assert.equal(fixed.report.beforeWarnings, 2);
  assert.equal(fixed.report.afterWarnings, 1);
  assert.deepEqual(
    fixed.report.actions.map((a) => a.code).sort(),
    ["dangling-relationship", "duplicate-label", "duplicate-topic-id", "invalid-boundary-range"],
  );
  const fixedReport = callWasm(ex, fixed.bytes);
  assert.equal(fixedReport.rc, 0);
  assert.equal(fixedReport.report.ok, true);
  assert.equal(fixedReport.report.lint.errors, 0, "fixed doc has zero errors");
  assert.equal(fixedReport.report.lint.warnings, 1, "fixed doc keeps empty-title warning");
  assert.equal(fixedReport.report.topics, 6);
  assert.equal(fixedReport.report.relationships, 1, "dangling relationship removed, valid kept");
  const fixedAgain = callFixXmind(ex, fixed.bytes);
  assert.equal(fixedAgain.rc, 0);
  assert.equal(fixedAgain.report.applied, 0, "fixed doc needs no further repair");
  assert.deepEqual(Array.from(fixedAgain.bytes), Array.from(fixed.bytes), "fix is byte-idempotent");
  // State isolation: a rejected package must not poison the next valid run.
  const goodBytes = Uint8Array.from(atob(samples.find((s) => s.id === "minimal").base64), (c) => c.charCodeAt(0));
  const recovered = callWasm(ex, goodBytes);
  assert.equal(recovered.rc, 0);
  assert.equal(recovered.report.digest, DIGEST_BASE);
  const cleanFix = callFixXmind(ex, goodBytes);
  assert.equal(cleanFix.rc, 0);
  assert.equal(cleanFix.report.applied, 0, "clean doc needs no repair");

  // Edge cases: empty and non-ZIP garbage.
  assert.equal(callWasm(ex, new Uint8Array(0)).rc, 1);
  assert.equal(callWasm(ex, new TextEncoder().encode("not a zip")).rc, 1);

  console.log(
    `wasm-direct: PASS (${samples.length} samples + tree report + write-back export + fix export + markdown export + invariance + state isolation + edge cases)`,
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
          exportSvgDisabled: document.getElementById("export-svg").disabled,
          fixDisabled: document.getElementById("fix-xmind").disabled,
          editorValue: document.getElementById("markdown-editor").value,
          lintBlockState: document.getElementById("lint-block").dataset.state,
          lintState: __xmindDemo.getLintState(),
          lintItems: document.querySelectorAll("#lint-issues .lint-item").length,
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
        const expectedLint = expected.lint || { state: "pass", errors: 0, warnings: 0, issues: 0 };
        assert.equal(view.lintBlockState, expectedLint.state, `${sample.id}: lint panel state`);
        assert.equal(view.lintState.state, expectedLint.state, `${sample.id}: lint API state`);
        assert.equal(view.lintState.errors, expectedLint.errors, `${sample.id}: lint panel errors`);
        assert.equal(view.lintState.warnings, expectedLint.warnings, `${sample.id}: lint panel warnings`);
        assert.equal(view.lintState.issues.length, expectedLint.issues, `${sample.id}: lint panel issue rows`);
        assert.equal(view.lintItems, expectedLint.issues, `${sample.id}: lint issue list items`);
        const lintLabel = expectedLint.state === "fail" ? "FAIL" : expectedLint.state === "warn" ? "WARN" : "PASS";
        assert.ok(view.lintState.status.startsWith(lintLabel), `${sample.id}: lint status prefix`);
        assert.ok(view.lintState.status.includes(`${expectedLint.errors} 个 Error`), `${sample.id}: lint error count text`);
        assert.ok(view.lintState.status.includes(`${expectedLint.warnings} 个 Warning`), `${sample.id}: lint warning count text`);
        assert.equal(view.exportSvgDisabled, false, `${sample.id}: SVG export enabled`);
        assert.equal(view.fixDisabled, sample.id !== "lint", `${sample.id}: fix button only enabled when fixable issues exist`);
      } else {
        assert.equal(view.treeState, "fail", `${sample.id}: failed package tree state`);
        assert.equal(view.treeNodes, 0, `${sample.id}: failed package has no tree nodes`);
        assert.equal(view.treeEdges, 0, `${sample.id}: failed package has no tree edges`);
        assert.equal(view.sheetTabs, 0, `${sample.id}: failed package has no sheet tabs`);
        assert.equal(view.detailTitle, "", `${sample.id}: failed package has no detail title`);
        assert.equal(view.exportDisabled, true, `${sample.id}: export disabled on failed package`);
        assert.equal(view.markdownExportDisabled, true, `${sample.id}: markdown export disabled on fail`);
        assert.equal(view.exportSvgDisabled, true, `${sample.id}: SVG export disabled on fail`);
        assert.equal(view.fixDisabled, true, `${sample.id}: fix button disabled on fail`);
        assert.equal(view.lintBlockState, "idle", `${sample.id}: lint panel idle on failed package`);
        assert.equal(view.lintState.state, "idle", `${sample.id}: lint API idle on failed package`);
        assert.equal(view.lintState.issues.length, 0, `${sample.id}: no lint rows on failed package`);
        assert.equal(view.lintItems, 0, `${sample.id}: no lint list items on failed package`);
        assert.ok(view.lintState.status.includes("包未通过检查"), `${sample.id}: failed package lint status`);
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
      const allNodes = [...document.querySelectorAll("#tree-svg .tree-node")];
      const rootNode = allNodes.find((g) => g.getAttribute("data-kind") === "root");
      const rootX = Number((rootNode.getAttribute("transform").match(/translate\\(([-\\d.]+)/) || [])[1]);
      let leftCount = 0;
      let rightCount = 0;
      for (const g of allNodes) {
        const x = Number((g.getAttribute("transform").match(/translate\\(([-\\d.]+)/) || [])[1]);
        if (x < rootX - 1) leftCount += 1;
        else if (x > rootX + 1) rightCount += 1;
      }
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
        boundaryCount: document.querySelectorAll("#tree-svg .tree-boundary").length,
        boundaryLabels: [...document.querySelectorAll("#tree-svg .tree-boundary-label")].map((t) => t.textContent),
        relationCount: document.querySelectorAll("#tree-svg .tree-relation").length,
        relationLabels: [...document.querySelectorAll("#tree-svg .tree-relation-label")].map((t) => t.textContent),
        sideCounts: { left: leftCount, right: rightCount },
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
    assert.equal(relView.boundaryCount, 1, "relations sample draws one boundary box");
    assert.ok(relView.boundaryLabels.some((label) => label.includes("Group A")), relView.boundaryLabels.join("|"));
    assert.equal(relView.relationCount, 1, "relations sample draws one relationship arc");
    assert.ok(relView.relationLabels.some((label) => label.includes("A to B")), relView.relationLabels.join("|"));
    assert.equal(relView.treeState.boundaries, 1, "getTreeState().boundaries");
    assert.equal(relView.treeState.relations, 1, "getTreeState().relations");
    assert.deepEqual(relView.sideCounts, { left: 1, right: 4 }, `balanced sides: ${JSON.stringify(relView.sideCounts)}`);

    // Mind-map workbench interactions: collapse / expand, search, zoom, and SVG export.
    const workbenchView = await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="relations"]').click();
      const nodeByTitle = (title) => [...document.querySelectorAll("#tree-svg .tree-node")].find((g) => g.querySelector("text").textContent.trim() === title);
      const toggleOf = (title) => nodeByTitle(title).querySelector(".tree-toggle");
      const initial = {
        nodes: document.querySelectorAll("#tree-svg .tree-node").length,
        boundaries: __xmindDemo.getTreeState().boundaries,
        relations: __xmindDemo.getTreeState().relations,
        toggleCount: document.querySelectorAll("#tree-svg .tree-toggle").length,
        selectedTitle: document.getElementById("topic-detail-title").textContent,
      };
      toggleOf("A").querySelector(".tree-toggle-sign").dispatchEvent(new MouseEvent("click", { bubbles: true }));
      const collapsed = {
        nodes: document.querySelectorAll("#tree-svg .tree-node").length,
        collapsedCount: __xmindDemo.getTreeState().collapsed,
        boundaries: __xmindDemo.getTreeState().boundaries,
        relations: __xmindDemo.getTreeState().relations,
        aCollapsed: Boolean(document.querySelector("#tree-svg .tree-node.collapsed")),
        selectedTitle: document.getElementById("topic-detail-title").textContent,
      };
      toggleOf("A").querySelector(".tree-toggle-bg").dispatchEvent(new MouseEvent("click", { bubbles: true }));
      const expanded = {
        nodes: document.querySelectorAll("#tree-svg .tree-node").length,
        collapsedCount: __xmindDemo.getTreeState().collapsed,
        boundaries: __xmindDemo.getTreeState().boundaries,
        relations: __xmindDemo.getTreeState().relations,
        aCollapsed: Boolean(document.querySelector("#tree-svg .tree-node.collapsed")),
      };
      const search = document.getElementById("tree-search");
      search.value = "summary";
      search.dispatchEvent(new Event("input", { bubbles: true }));
      const searched = {
        match: document.querySelectorAll("#tree-svg .tree-node.match").length,
        dimmed: document.querySelectorAll("#tree-svg .tree-node.dimmed").length,
        status: document.getElementById("search-status").textContent,
        matches: __xmindDemo.getTreeState().matches,
        query: __xmindDemo.getTreeState().searchQuery,
      };
      search.value = "";
      search.dispatchEvent(new Event("input", { bubbles: true }));
      const cleared = {
        match: document.querySelectorAll("#tree-svg .tree-node.match").length,
        dimmed: document.querySelectorAll("#tree-svg .tree-node.dimmed").length,
        status: document.getElementById("search-status").textContent,
      };
      const svg = document.getElementById("tree-svg");
      const naturalW = Number(svg.getAttribute("width"));
      const naturalH = Number(svg.getAttribute("height"));
      const zoomInitial = {
        label: document.getElementById("zoom-level").textContent,
        styleW: svg.style.width,
        zoom: __xmindDemo.getTreeState().zoom,
        containerWidth: document.getElementById("result-tree").clientWidth,
      };
      document.getElementById("zoom-in").click();
      const zoomedIn = {
        label: document.getElementById("zoom-level").textContent,
        styleW: svg.style.width,
        styleH: svg.style.height,
        attrW: Number(svg.getAttribute("width")),
        zoom: __xmindDemo.getTreeState().zoom,
      };
      document.getElementById("zoom-out").click();
      const zoomReset = {
        label: document.getElementById("zoom-level").textContent,
        styleW: svg.style.width,
        zoom: __xmindDemo.getTreeState().zoom,
      };
      document.getElementById("zoom-out").click();
      const zoomedOut = {
        label: document.getElementById("zoom-level").textContent,
        styleW: svg.style.width,
        zoom: __xmindDemo.getTreeState().zoom,
      };
      document.getElementById("zoom-fit").click();
      const fitted = {
        label: document.getElementById("zoom-level").textContent,
        styleW: svg.style.width,
        zoom: __xmindDemo.getTreeState().zoom,
      };
      return { initial, collapsed, expanded, searched, cleared, naturalW, naturalH, zoomInitial, zoomedIn, zoomReset, zoomedOut, fitted };
    })()`);
    assert.equal(workbenchView.initial.nodes, 6, "relations baseline has 6 visible nodes");
    assert.equal(workbenchView.initial.boundaries, 1);
    assert.equal(workbenchView.initial.relations, 1);
    assert.ok(workbenchView.initial.toggleCount >= 2, "root and A expose collapse toggles");
    assert.equal(workbenchView.collapsed.nodes, 3, "collapsing A hides its three descendants");
    assert.equal(workbenchView.collapsed.collapsedCount, 1);
    assert.equal(workbenchView.collapsed.boundaries, 0, "boundary hidden while its children collapse");
    assert.equal(workbenchView.collapsed.relations, 1, "relationship to B stays visible");
    assert.equal(workbenchView.collapsed.aCollapsed, true);
    assert.equal(workbenchView.collapsed.selectedTitle, "Root", "collapse keeps a visible selection");
    assert.equal(workbenchView.expanded.nodes, 6, "expanding A restores descendants");
    assert.equal(workbenchView.expanded.collapsedCount, 0);
    assert.equal(workbenchView.expanded.boundaries, 1);
    assert.equal(workbenchView.expanded.relations, 1);
    assert.equal(workbenchView.expanded.aCollapsed, false);
    assert.equal(workbenchView.searched.match, 1, "search highlights one summary node");
    assert.equal(workbenchView.searched.dimmed, 5, "non-matching nodes dim");
    assert.ok(workbenchView.searched.status.includes("1 个匹配"), workbenchView.searched.status);
    assert.equal(workbenchView.searched.matches, 1);
    assert.equal(workbenchView.searched.query, "summary");
    assert.equal(workbenchView.cleared.match, 0);
    assert.equal(workbenchView.cleared.dimmed, 0);
    assert.ok(workbenchView.cleared.status.includes("6 个可见节点"), workbenchView.cleared.status);
    const fitZoom = workbenchView.zoomInitial.zoom;
    assert.ok(fitZoom <= 1 && fitZoom >= 0.25, `initial auto-fit zoom ${fitZoom}`);
    assert.equal(workbenchView.zoomInitial.label, `${Math.round(fitZoom * 100)}%`, "initial zoom label reflects auto-fit");
    assert.equal(workbenchView.zoomInitial.styleW, `${Math.round(workbenchView.naturalW * fitZoom)}px`);
    assert.ok(
      workbenchView.zoomInitial.containerWidth === 0 ||
        parseInt(workbenchView.zoomInitial.styleW, 10) <= workbenchView.zoomInitial.containerWidth,
      `auto-fit keeps map inside viewport: ${workbenchView.zoomInitial.styleW} vs ${workbenchView.zoomInitial.containerWidth}`,
    );
    const zoomInExpected = Math.min(2.5, Math.round(fitZoom * 1.2 * 100) / 100);
    assert.equal(workbenchView.zoomedIn.label, `${Math.round(zoomInExpected * 100)}%`);
    assert.equal(workbenchView.zoomedIn.attrW, workbenchView.naturalW, "zoom does not rewrite SVG width attribute");
    assert.equal(workbenchView.zoomedIn.styleW, `${Math.round(workbenchView.naturalW * zoomInExpected)}px`);
    assert.equal(workbenchView.zoomedIn.styleH, `${Math.round(workbenchView.naturalH * zoomInExpected)}px`);
    assert.equal(workbenchView.zoomedIn.zoom, zoomInExpected);
    const zoomOutExpected = Math.min(2.5, Math.max(0.25, Math.round((zoomInExpected / 1.2) * 100) / 100));
    assert.equal(workbenchView.zoomReset.label, `${Math.round(zoomOutExpected * 100)}%`);
    assert.equal(workbenchView.zoomReset.zoom, zoomOutExpected);
    assert.equal(workbenchView.zoomReset.styleW, `${Math.round(workbenchView.naturalW * zoomOutExpected)}px`);
    const zoomOut2Expected = Math.min(2.5, Math.max(0.25, Math.round((zoomOutExpected / 1.2) * 100) / 100));
    assert.equal(workbenchView.zoomedOut.label, `${Math.round(zoomOut2Expected * 100)}%`);
    assert.equal(workbenchView.zoomedOut.zoom, zoomOut2Expected);
    assert.equal(workbenchView.zoomedOut.styleW, `${Math.round(workbenchView.naturalW * zoomOut2Expected)}px`);
    assert.ok(parseInt(workbenchView.zoomedOut.styleW, 10) < workbenchView.naturalW, "zoom-out shrinks rendered width");
    assert.equal(workbenchView.fitted.zoom, fitZoom, "fit button returns to auto-fit zoom");
    assert.equal(workbenchView.fitted.label, workbenchView.zoomInitial.label);
    assert.equal(workbenchView.fitted.styleW, workbenchView.zoomInitial.styleW);

    // SVG download: serializes the current mind map with embedded stylesheet & background.
    const svgExportStatus = await cdp.eval(`(() => {
      document.getElementById("export-svg").click();
      return document.getElementById("svg-export-status").textContent;
    })()`);
    assert.ok(svgExportStatus.includes("modern-relations-mindmap.svg"), svgExportStatus);
    const svgMarkup = (await waitForDownload(downloadDir, "modern-relations-mindmap.svg")).toString("utf8");
    assert.ok(svgMarkup.startsWith("<?xml"), "SVG export starts with XML declaration");
    for (const token of [
      'xmlns="http://www.w3.org/2000/svg"',
      "<style",
      "Group A",
      "A to B",
      "tree-relation-line",
      "tree-boundary",
      `width="${workbenchView.naturalW}"`,
      'fill="#0d1117"',
    ]) {
      assert.ok(svgMarkup.includes(token), `SVG export missing ${token}`);
    }
    assert.ok(!svgMarkup.includes('<svg id="tree-svg"'), "exported SVG must not keep page-only id");
    assert.ok(!/style="width:\s*\d/.test(svgMarkup), "exported SVG must not keep interactive zoom inline style");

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

    // Semantic Lint panel on the lint sample: structure PASS, lint FAIL with 3 errors + 2 warnings.
    const lintView = await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="lint"]').click();
      const items = [...document.querySelectorAll("#lint-issues .lint-item")];
      const api = __xmindDemo.getLintState();
      return {
        blockState: document.getElementById("lint-block").dataset.state,
        panelState: document.getElementById("result-panel").dataset.state,
        panelStatus: document.getElementById("result-status").textContent,
        status: document.getElementById("lint-status").textContent,
        statusClass: document.getElementById("lint-status").className,
        issues: items.map((li) => ({ code: li.dataset.code, cls: li.className, text: li.textContent })),
        errorItems: document.querySelectorAll("#lint-issues .lint-item.lint-error").length,
        warningItems: document.querySelectorAll("#lint-issues .lint-item.lint-warning").length,
        errors: api.errors,
        warnings: api.warnings,
        apiState: api.state,
        exportDisabled: document.getElementById("export-current").disabled,
        exportSvgDisabled: document.getElementById("export-svg").disabled,
        fixDisabled: document.getElementById("fix-xmind").disabled,
        fixStatus: document.getElementById("fix-status").textContent,
        treeNodes: document.querySelectorAll("#tree-svg .tree-node").length,
        boundaries: __xmindDemo.getTreeState().boundaries,
        relations: __xmindDemo.getTreeState().relations,
        emptyTitleNode: [...document.querySelectorAll("#tree-svg .tree-node")].some((g) => g.querySelector("text").textContent.trim() === "（无标题）"),
      };
    })()`);
    assert.equal(lintView.blockState, "fail", "lint panel state for lint sample");
    assert.equal(lintView.panelState, "pass", "structure check still PASS when lint has errors");
    assert.equal(lintView.panelStatus, "PASS");
    assert.ok(lintView.status.includes("3 个 Error / 2 个 Warning"), lintView.status);
    assert.ok(lintView.status.includes("5 条问题"), lintView.status);
    assert.ok(lintView.statusClass.includes("lint-fail"), lintView.statusClass);
    assert.equal(lintView.issues.length, 5);
    assert.equal(lintView.errorItems, 3);
    assert.equal(lintView.warningItems, 2);
    assert.deepEqual(
      lintView.issues.map((issue) => issue.code).sort(),
      ["dangling-relationship", "duplicate-label", "duplicate-topic-id", "empty-title", "invalid-boundary-range"],
    );
    assert.ok(lintView.issues.filter((issue) => issue.cls.includes("lint-error")).every((issue) => issue.text.includes("[error]")));
    assert.ok(lintView.issues.filter((issue) => issue.cls.includes("lint-warning")).every((issue) => issue.text.includes("[warning]")));
    assert.equal(lintView.errors, 3);
    assert.equal(lintView.warnings, 2);
    assert.equal(lintView.apiState, "fail");
    assert.equal(lintView.exportDisabled, false, "lint errors do not block .xmind export");
    assert.equal(lintView.exportSvgDisabled, false);
    assert.equal(lintView.treeNodes, 6);
    assert.equal(lintView.boundaries, 0, "invalid boundary range is skipped by renderer");
    assert.equal(lintView.relations, 1, "dangling relationship is skipped, valid one rendered");
    assert.equal(lintView.emptyTitleNode, true, "empty title renders placeholder text");
    assert.equal(lintView.fixDisabled, false, "fix button enabled for fixable lint issues");
    assert.ok(lintView.fixStatus.includes("可自动修复"), lintView.fixStatus);

    // Browser auto-fix e2e: click fix -> downloads modern-lint-issues-fixed.xmind,
    // UI switches to repaired package with 0 errors + 1 warning (empty-title).
    const fixView = await cdp.eval(`(() => {
      document.getElementById("fix-xmind").click();
      const api = __xmindDemo.getLintState();
      return {
        fixStatus: document.getElementById("fix-status").textContent,
        fixStatusClass: document.getElementById("fix-status").className,
        lintState: api.state,
        errors: api.errors,
        warnings: api.warnings,
        fixDisabled: api.fixDisabled,
        treeNodes: document.querySelectorAll("#tree-svg .tree-node").length,
        relations: __xmindDemo.getTreeState().relations,
        label: document.getElementById("result-file").textContent,
        digest: document.getElementById("result-digest").textContent,
      };
    })()`);
    assert.ok(fixView.fixStatus.includes("已修复 4 项"), fixView.fixStatus);
    assert.ok(fixView.fixStatus.includes("modern-lint-issues-fixed.xmind"), fixView.fixStatus);
    assert.ok(fixView.fixStatusClass.includes("ok-text"), fixView.fixStatusClass);
    assert.equal(fixView.lintState, "warn", "fixed doc has warnings only");
    assert.equal(fixView.errors, 0, "fixed doc errors");
    assert.equal(fixView.warnings, 1, "fixed doc warnings");
    assert.equal(fixView.fixDisabled, true, "fixed doc needs no further fix");
    assert.equal(fixView.treeNodes, 6, "fixed doc keeps 6 topics");
    assert.equal(fixView.relations, 1, "fixed doc keeps valid relationship only");
    assert.ok(fixView.label.includes("modern-lint-issues-fixed.xmind"), fixView.label);
    assert.notEqual(fixView.digest, DIGEST_LINT, "fixed doc digest changes");
    const fixedDownload = await waitForDownload(downloadDir, "modern-lint-issues-fixed.xmind");
    assertZipMagic(fixedDownload, "downloaded modern-lint-issues-fixed.xmind");
    const fixedDownloadReport = callWasm(wasmEx, new Uint8Array(fixedDownload)).report;
    assert.equal(fixedDownloadReport.ok, true);
    assert.equal(fixedDownloadReport.lint.errors, 0);
    assert.equal(fixedDownloadReport.lint.warnings, 1);
    assert.equal(fixedDownloadReport.topics, 6);
    assert.equal(fixedDownloadReport.relationships, 1);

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

    // Browser download e2e #3: realapp export keeps Thumbnails/thumbnail.png resource member.
    const realStatus = await cdp.eval(`(() => {
      document.querySelector('button[data-sample-id="realapp"]').click();
      document.getElementById("export-current").click();
      return document.getElementById("export-status").textContent;
    })()`);
    assert.ok(realStatus.includes("real-app-fixture-export.xmind"), realStatus);
    const realBytes = await waitForDownload(downloadDir, "real-app-fixture-export.xmind");
    assertZipMagic(realBytes, "downloaded real-app-fixture-export.xmind");
    const realReport = callWasm(wasmEx, new Uint8Array(realBytes)).report;
    assert.equal(realReport.ok, true);
    assert.equal(realReport.format, "content.json");
    assert.equal(realReport.digest, DIGEST_REALAPP, "realapp export keeps normalized digest");
    assert.equal(realReport.members, 4, "realapp export has 3 core members + thumbnail");
    const realRawZip = Buffer.from(realBytes).toString("latin1");
    assert.ok(realRawZip.includes("Thumbnails/thumbnail.png"), "downloaded realapp export keeps thumbnail member");
    assert.ok(!realRawZip.includes("content.xml"), "downloaded realapp export drops legacy content.xml placeholder");

    const downloadedFiles = fs.readdirSync(downloadDir).sort();
    assert.deepEqual(
      downloadedFiles,
      ["minimal-edited.xmind", "minimal-export.xmind", "modern-lint-issues-fixed.xmind", "modern-relations-mindmap.svg", "real-app-fixture-export.xmind"],
      `unexpected downloads: ${downloadedFiles.join(", ")}`,
    );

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

    // Narrow-viewport pass: page must not overflow horizontally, toolbar wraps,
    // node detail stacks to one column, and "适应" still fits the map to the viewport.
    await cdp.send("Emulation.setDeviceMetricsOverride", {
      width: 390,
      height: 844,
      deviceScaleFactor: 1,
      mobile: true,
    });
    const mobileView = await cdp.eval(`(async () => {
      await new Promise((resolve) => setTimeout(resolve, 120));
      document.getElementById("zoom-fit").click();
      await new Promise((resolve) => setTimeout(resolve, 60));
      const svg = document.getElementById("tree-svg");
      const detail = document.getElementById("topic-detail-body");
      return {
        innerWidth: window.innerWidth,
        bodyScrollWidth: document.documentElement.scrollWidth,
        treeWrapWidth: document.getElementById("result-tree").clientWidth,
        styleW: svg.style.width,
        zoom: __xmindDemo.getTreeState().zoom,
        detailColumns: getComputedStyle(detail).gridTemplateColumns.trim().split(/\s+/).length,
        toolbarHeight: Math.round(document.querySelector(".tree-toolbar").getBoundingClientRect().height),
      };
    })()`);
    assert.ok(mobileView.bodyScrollWidth <= mobileView.innerWidth + 1, `mobile horizontal overflow: ${JSON.stringify(mobileView)}`);
    assert.equal(mobileView.detailColumns, 1, "mobile detail panel collapses to one column");
    assert.ok(mobileView.toolbarHeight > 44, `mobile toolbar wraps: ${JSON.stringify(mobileView)}`);
    assert.ok(mobileView.zoom >= 0.25 && mobileView.zoom <= 1, `mobile fit zoom: ${mobileView.zoom}`);
    assert.ok(
      parseInt(mobileView.styleW, 10) <= mobileView.treeWrapWidth + 1,
      `mobile fit width ${mobileView.styleW} vs wrap ${mobileView.treeWrapWidth}`,
    );

    assert.deepEqual(cdp.exceptions, [], `uncaught page exceptions: ${cdp.exceptions.join("; ")}`);
    const external = requests.filter((u) => u.startsWith("http://") || u.startsWith("//"));
    assert.deepEqual(external, [], "page must not fetch external URLs");
    console.log(
      `browser-e2e: PASS (${samples.length} buttons + mind-map workbench/lint panel + fix export + file input upload + drag-drop + 5 downloads + zero exceptions)`,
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