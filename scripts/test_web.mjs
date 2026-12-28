#!/usr/bin/env node
// End-to-end test for the browser demo:
//   1) instantiate web/xmind-codec.wasm directly in Node (zero imports) and assert reports;
//   2) launch headless Chrome/Chromium, open web/index.html over HTTP, click every sample,
//      exercise the file-input and drag-and-drop paths, and assert DOM output & zero exceptions.
//
// Uses only Node.js >= 22 built-ins (no npm install required).

import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const WEB_DIR = path.join(ROOT, "web");
const WASM_PATH = path.join(WEB_DIR, "xmind-codec.wasm");
const SAMPLES_JS = path.join(WEB_DIR, "samples.js");

const DIGEST_BASE = "e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22";
const DIGEST_CHANGED = "f7039b6fb6d4fcb9fb2d546c41422ffbf7c75d59b2734757742a39c1ec087123";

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
  if (report.ok) {
    assert.ok(report.markdown.startsWith("#"), `${sample.id}: markdown export should start with heading`);
  } else {
    assert.equal(report.digest, "", `${sample.id}: failed package must not emit digest`);
    assert.equal(report.markdown, "", `${sample.id}: failed package must not emit markdown`);
  }
}

function callWasm(ex, bytes) {
  ex.xmind_reset_input();
  for (let i = 0; i < bytes.length; i++) {
    ex.xmind_push_byte(bytes[i]);
  }
  const rc = ex.xmind_analyze();
  const out = new Uint8Array(ex.xmind_get_out_len());
  for (let i = 0; i < out.length; i++) {
    out[i] = ex.xmind_get_out_byte(i);
  }
  const jsonText = new TextDecoder("utf-8", { fatal: true }).decode(out);
  return { rc, jsonText, report: JSON.parse(jsonText) };
}

async function testWasmDirect(samples) {
  const wasmBytes = fs.readFileSync(WASM_PATH);
  const mod = new WebAssembly.Module(wasmBytes);
  const imports = WebAssembly.Module.imports(mod);
  assert.equal(imports.length, 0, `expected zero wasm imports, got ${JSON.stringify(imports)}`);

  const { instance } = await WebAssembly.instantiate(wasmBytes, {});
  const ex = instance.exports;
  for (const name of [
    "xmind_reset_input",
    "xmind_push_byte",
    "xmind_analyze",
    "xmind_get_out_len",
    "xmind_get_out_byte",
  ]) {
    assert.equal(typeof ex[name], "function", `missing export ${name}`);
  }

  for (const sample of samples) {
    const bytes = Uint8Array.from(atob(sample.base64), (c) => c.charCodeAt(0));
    const { rc, jsonText, report } = callWasm(ex, bytes);
    assertReport(sample, report, rc);
    const again = callWasm(ex, bytes);
    assert.equal(again.jsonText, jsonText, `${sample.id}: deterministic output`);
  }

  // State isolation: a rejected package must not poison the next valid run.
  const bad = Uint8Array.from(atob(samples.find((s) => s.id === "traversal").base64), (c) => c.charCodeAt(0));
  callWasm(ex, bad);
  const goodBytes = Uint8Array.from(atob(samples.find((s) => s.id === "minimal").base64), (c) => c.charCodeAt(0));
  const recovered = callWasm(ex, goodBytes);
  assert.equal(recovered.rc, 0);
  assert.equal(recovered.report.digest, DIGEST_BASE);

  // Edge cases: empty and non-ZIP garbage.
  assert.equal(callWasm(ex, new Uint8Array(0)).rc, 1);
  assert.equal(callWasm(ex, new TextEncoder().encode("not a zip")).rc, 1);

  console.log(`wasm-direct: PASS (${samples.length} samples + invariance + state isolation + edge cases)`);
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

async function testBrowser(samples, screenshotPath) {
  const chromeBin = findChrome();
  if (!chromeBin) {
    throw new Error("Chrome/Chromium not found; set CHROME_BIN or run with SKIP_BROWSER=1");
  }
  const { server, url, requests } = await startStaticServer();
  const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), "xmind-web-test-"));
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
        };
      })()`);
      assert.equal(view.state, expected.ok ? "pass" : "fail", `${sample.id}: DOM state`);
      assert.equal(view.status, expected.ok ? "PASS" : "FAIL", `${sample.id}: DOM status label`);
      if (expected.digest) assert.equal(view.digest, expected.digest, `${sample.id}: DOM digest`);
      if (expected.check) assert.equal(view.detail, expected.check, `${sample.id}: DOM check detail`);
      assert.equal(view.mdChildren, 0, `${sample.id}: markdown must render as plain text (XSS safe)`);
      assert.ok(view.losses >= 1, `${sample.id}: loss list rendered`);
    }

    // Leave a good-looking pass state on screen for the screenshot: metadata.xmind upload.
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
      };
    })()`);
    assert.ok(uploadView.label.includes("metadata-upload.xmind"), uploadView.label);
    assert.equal(uploadView.state, "pass");
    assert.equal(uploadView.digest.length, 64);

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
      }), 150));
    })()`);
    assert.equal(dropView.state, "fail", "drop traversal -> FAIL state");
    assert.ok(dropView.detail.includes("parent-directory segment"), dropView.detail);
    assert.equal(dropView.bannerHidden, true, "expected rejection must not raise UI error banner");

    // Restore metadata-upload view and take screenshot for visual review.
    await cdp.eval(`document.getElementById("file-input").value = ""`);
    await cdp.eval(`document.querySelector('button[data-sample-id="legacy"]').click()`);
    if (screenshotPath) {
      const shot = await cdp.send("Page.captureScreenshot", { format: "png" });
      fs.writeFileSync(screenshotPath, Buffer.from(shot.data, "base64"));
      console.log(`screenshot saved: ${screenshotPath}`);
    }

    assert.deepEqual(cdp.exceptions, [], `uncaught page exceptions: ${cdp.exceptions.join("; ")}`);
    const external = requests.filter((u) => u.startsWith("http://") || u.startsWith("//"));
    assert.deepEqual(external, [], "page must not fetch external URLs");
    console.log(`browser-e2e: PASS (${samples.length} buttons + file input upload + drag-drop + zero exceptions)`);
  } finally {
    if (cdp) cdp.close();
    if (chrome) {
      chrome.kill("SIGKILL");
    }
    server.close();
    try { fs.rmSync(profileDir, { recursive: true, force: true }); } catch { /* best effort */ }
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
