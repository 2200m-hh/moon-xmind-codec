// SVG balanced mind-map renderer for the browser demo.
//
// Pure DOM/SVG APIs, no dependencies. Every piece of text coming from an
// untrusted .xmind file is inserted via textContent, never innerHTML.
//
// Layout: the root sits in the middle; top-level branches are balanced between
// the right and left side by visible subtree size, deeper levels grow outward
// with smooth cubic connectors. Supports collapsing sub-trees, search
// highlighting, boundary boxes, relationship arcs and standalone SVG export.

const SVG_NS = "http://www.w3.org/2000/svg";

export const TREE_NODE_LIMIT = 240;

const NODE_W = 176;
const NODE_H = 38;
const H_GAP = 46;
const V_GAP = 12;
const PAD = 28;

const SVG_EXPORT_STYLES = `
  svg { background: #0d1117; }
  text { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Noto Sans CJK SC", sans-serif; }
  .tree-edge { fill: none; stroke: #3b5b85; stroke-width: 1.8; }
  .tree-edge.kind-detached { stroke: #a371f7; stroke-dasharray: 5 4; }
  .tree-edge.kind-summary { stroke: #d29922; stroke-dasharray: 2 4; }
  .tree-node { cursor: pointer; outline: none; }
  .tree-node rect { fill: #132033; stroke: #2f5f9e; stroke-width: 1.3; }
  .tree-node.kind-root rect { fill: #17365c; stroke: #58a6ff; stroke-width: 2; }
  .tree-node.kind-detached rect { fill: #201a33; stroke: #8957e5; }
  .tree-node.kind-summary rect { fill: #2b2412; stroke: #d29922; }
  .tree-node.selected rect { stroke: #f0883e; stroke-width: 2.6; }
  .tree-node.match rect { stroke: #3fb950; stroke-width: 2.2; }
  .tree-node.dimmed { opacity: 0.35; }
  .tree-node text { fill: #e6edf3; font-size: 12.5px; font-weight: 500; pointer-events: none; }
  .tree-node-dot { fill: #79c0ff; }
  .tree-toggle-bg { fill: #0d1117; stroke: #58a6ff; stroke-width: 1.2; }
  .tree-toggle-sign { stroke: #58a6ff; stroke-width: 1.6; stroke-linecap: round; }
  .tree-toggle:hover .tree-toggle-bg { fill: #1f6feb; }
  .tree-boundary rect { fill: rgba(88, 166, 255, 0.08); stroke: rgba(88, 166, 255, 0.55); stroke-width: 1.2; stroke-dasharray: 6 4; }
  .tree-boundary-label { fill: #79c0ff; font-size: 11px; font-weight: 600; }
  .tree-relation-line { fill: none; stroke: #f778ba; stroke-width: 1.7; stroke-dasharray: 7 5; }
  .tree-relation-label { fill: #ff9bce; font-size: 10.5px; font-weight: 600; paint-order: stroke; stroke: #0d1117; stroke-width: 4px; stroke-linejoin: round; }
`;

/**
 * Truncate a title to fit `max` half-width columns (CJK counts as 2) with an
 * ellipsis, matching the fixed node box width without clipping glyphs.
 * @param {unknown} value
 * @param {number} max
 * @returns {string}
 */
export function shortTitle(value, max = 21) {
  const chars = Array.from(String(value ?? ""));
  const widthOf = (ch) => {
    const cp = ch.codePointAt(0);
    return cp >= 0x2e80 || (cp >= 0xff00 && cp <= 0xffef) ? 2 : 1;
  };
  let total = 0;
  for (const ch of chars) total += widthOf(ch);
  if (total <= max) return chars.join("");
  let out = "";
  let used = 0;
  for (const ch of chars) {
    const w = widthOf(ch);
    if (used + w > max - 1) break;
    out += ch;
    used += w;
  }
  return out + "…";
}

function svgEl(name, attrs = {}) {
  const el = document.createElementNS(SVG_NS, name);
  for (const [key, value] of Object.entries(attrs)) {
    el.setAttribute(key, String(value));
  }
  return el;
}

function topicHasChildren(topic) {
  const groups = [
    Array.isArray(topic?.children) ? topic.children : [],
    Array.isArray(topic?.detached) ? topic.detached : [],
    Array.isArray(topic?.summaryChildren) ? topic.summaryChildren : [],
  ];
  return groups.some((items) => items.some((item) => item && typeof item === "object"));
}

function parseRange(text) {
  const match = /^\((\d+),(\d+)\)$/.exec(String(text ?? "").trim());
  if (!match) return null;
  const start = Number(match[1]);
  const end = Number(match[2]);
  if (!Number.isFinite(start) || !Number.isFinite(end) || start > end) return null;
  return [start, end];
}

/**
 * Build the visible subtree capped at `maxNodes` in pre-order. Keys are stable
 * structural paths (`r`, `r-a0`, `r-a0-d1`, ...) so collapsing a branch never
 * renumbers unrelated nodes. Subtrees listed in `collapsed` are shown as a
 * single node with `collapsed: true`.
 *
 * Returns `{ root, count, truncated }` with nodes shaped
 * `{ key, topic, kind, depth, children, attachedChildren, parent, collapsed, hasChildren, span, ... }`.
 */
export function buildVisibleTree(root, maxNodes = TREE_NODE_LIMIT, collapsed = new Set()) {
  let count = 0;
  let truncated = false;
  const collapsedSet = collapsed instanceof Set ? collapsed : new Set(collapsed || []);

  function visit(topic, kind, depth, key, parent) {
    count += 1;
    const node = {
      key,
      topic,
      kind,
      depth,
      parent,
      children: [],
      attachedChildren: [],
      collapsed: collapsedSet.has(key),
      hasChildren: topicHasChildren(topic),
      span: 1,
      row: 0,
      x: 0,
      y: 0,
      cy: 0,
      left: 0,
      side: kind === "root" ? "center" : "right",
      match: false,
      dimmed: false,
    };
    if (node.collapsed) return node;
    const groups = [
      [Array.isArray(topic.children) ? topic.children : [], "attached", "a"],
      [Array.isArray(topic.detached) ? topic.detached : [], "detached", "d"],
      [Array.isArray(topic.summaryChildren) ? topic.summaryChildren : [], "summary", "s"],
    ];
    for (const [items, childKind, code] of groups) {
      for (let i = 0; i < items.length; i += 1) {
        const child = items[i];
        if (!child || typeof child !== "object") continue;
        if (count >= maxNodes) {
          truncated = true;
          break;
        }
        const childNode = visit(child, childKind, depth + 1, `${key}-${code}${i}`, node);
        node.children.push(childNode);
        if (childKind === "attached") node.attachedChildren.push(childNode);
      }
    }
    return node;
  }

  const visibleRoot = root && typeof root === "object" ? visit(root, "root", 0, "r", null) : null;
  return { root: visibleRoot, count, truncated };
}

function measureSpan(node) {
  if (node.children.length === 0) {
    node.span = 1;
  } else {
    let total = 0;
    for (const child of node.children) total += measureSpan(child);
    node.span = total;
  }
  return node.span;
}

function collectNodes(node, out) {
  if (!node) return out;
  out.push(node);
  for (const child of node.children) collectNodes(child, out);
  return out;
}

function shiftSubtree(node, dy) {
  node.cy += dy;
  for (const child of node.children) shiftSubtree(child, dy);
}

function subtreeBounds(targets) {
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  const visit = (node) => {
    minX = Math.min(minX, node.x);
    minY = Math.min(minY, node.y);
    maxX = Math.max(maxX, node.x + NODE_W);
    maxY = Math.max(maxY, node.y + NODE_H);
    for (const child of node.children) visit(child);
  };
  for (const node of targets) visit(node);
  return { minX, minY, maxX, maxY };
}

function topicMatches(topic, query) {
  if (!query) return false;
  const hay = [
    topic.title,
    topic.notes,
    ...(Array.isArray(topic.labels) ? topic.labels : []),
    ...(Array.isArray(topic.markers) ? topic.markers : []),
    topic.href,
  ]
    .filter((value) => value !== undefined && value !== null)
    .join("\n")
    .toLowerCase();
  return hay.includes(query);
}

function anchorPoints(a, b) {
  const ax = a.x + NODE_W / 2;
  const ay = a.cy;
  const bx = b.x + NODE_W / 2;
  const by = b.cy;
  const dx = bx - ax;
  const dy = by - ay;
  if (Math.abs(dx) >= Math.abs(dy)) {
    if (dx >= 0) return [{ x: a.x + NODE_W, y: ay }, { x: b.x, y: by }];
    return [{ x: a.x, y: ay }, { x: b.x + NODE_W, y: by }];
  }
  if (dy >= 0) return [{ x: ax, y: a.y + NODE_H }, { x: bx, y: b.y }];
  return [{ x: ax, y: a.y }, { x: bx, y: b.y + NODE_H }];
}

/**
 * Render `root` into the existing SVG element `svg`.
 * @param {SVGSVGElement} svg
 * @param {object|null} root topic tree node from report.tree[i].root
 * @param {{
 *   selectedKey?: string|null,
 *   onSelect?: ((node: object) => void)|null,
 *   onToggle?: ((key: string) => void)|null,
 *   collapsed?: Set<string>|string[],
 *   query?: string,
 *   relationships?: Array<object>,
 *   title?: string,
 *   maxNodes?: number,
 * }} options
 */
export function renderTopicTree(svg, root, options = {}) {
  const {
    selectedKey = null,
    onSelect = null,
    onToggle = null,
    collapsed = new Set(),
    query = "",
    relationships = [],
    title = "",
    maxNodes = TREE_NODE_LIMIT,
  } = options;
  const { root: tree, count, truncated } = buildVisibleTree(root, maxNodes, collapsed);

  svg.replaceChildren();
  svg.onclick = null;
  svg.onkeydown = null;
  svg.dataset.nodes = "0";
  svg.dataset.boundaries = "0";
  svg.dataset.relations = "0";
  svg.dataset.matches = "0";

  if (!tree) {
    svg.setAttribute("viewBox", "0 0 10 10");
    svg.setAttribute("width", "10");
    svg.setAttribute("height", "10");
    return {
      count: 0,
      truncated: false,
      width: 0,
      height: 0,
      nodes: [],
      matches: 0,
      boundaryCount: 0,
      relationCount: 0,
      collapsedKeys: [],
    };
  }

  // 1) Measure spans and split top-level branches between right and left.
  measureSpan(tree);
  const leftBranches = [];
  const rightBranches = [];
  let leftSpan = 0;
  let rightSpan = 0;
  for (const child of tree.children) {
    const size = child.span;
    if (leftSpan < rightSpan) {
      leftBranches.push(child);
      leftSpan += size;
    } else {
      rightBranches.push(child);
      rightSpan += size;
    }
  }

  // 2) Place each side with tidy vertical leaf stacking.
  const xFor = (side, depth) => {
    if (side === "right") return NODE_W / 2 + H_GAP + (depth - 1) * (NODE_W + H_GAP);
    return -NODE_W / 2 - H_GAP - NODE_W - (depth - 1) * (NODE_W + H_GAP);
  };
  const placeSide = (branches, side) => {
    let cursor = 0;
    const place = (node, depth) => {
      node.side = side;
      node.left = xFor(side, depth);
      if (node.children.length === 0) {
        node.cy = cursor + NODE_H / 2;
        cursor += NODE_H + V_GAP;
      } else {
        for (const child of node.children) place(child, depth + 1);
        const first = node.children[0];
        const last = node.children[node.children.length - 1];
        node.cy = (first.cy + last.cy) / 2;
      }
    };
    for (const branch of branches) place(branch, 1);
    const height = branches.length ? cursor - V_GAP : 0;
    return { branches, height };
  };
  const left = placeSide(leftBranches, "left");
  const right = placeSide(rightBranches, "right");
  const maxHeight = Math.max(left.height, right.height);
  tree.side = "center";
  tree.left = -NODE_W / 2;
  tree.cy = maxHeight / 2;
  const leftShift = (maxHeight - left.height) / 2;
  const rightShift = (maxHeight - right.height) / 2;
  for (const branch of left.branches) shiftSubtree(branch, leftShift);
  for (const branch of right.branches) shiftSubtree(branch, rightShift);

  // 3) Normalize into positive SVG coordinates.
  const nodes = collectNodes(tree, []);
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  for (const node of nodes) {
    node.x = node.left;
    node.y = node.cy - NODE_H / 2;
    minX = Math.min(minX, node.x);
    minY = Math.min(minY, node.y);
    maxX = Math.max(maxX, node.x + NODE_W);
    maxY = Math.max(maxY, node.y + NODE_H);
  }
  const dx = PAD - minX;
  const dy = PAD - minY;
  for (const node of nodes) {
    node.x += dx;
    node.y += dy;
    node.cy += dy;
  }
  const width = Math.ceil(maxX - minX + PAD * 2);
  const height = Math.ceil(maxY - minY + PAD * 2);
  svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
  svg.setAttribute("width", String(width));
  svg.setAttribute("height", String(height));
  svg.dataset.nodes = String(count);
  svg.setAttribute("aria-label", `思维导图，共 ${count} 个可见节点`);

  const nodeMap = new Map();
  const nodeById = new Map();
  for (const node of nodes) {
    nodeMap.set(node.key, node);
    const id = node.topic && node.topic.id;
    if (id && !nodeById.has(id)) nodeById.set(id, node);
  }

  // 4) Search highlighting.
  const normalizedQuery = String(query ?? "").trim().toLowerCase();
  let matches = 0;
  if (normalizedQuery) {
    for (const node of nodes) {
      node.match = topicMatches(node.topic || {}, normalizedQuery);
      node.dimmed = !node.match;
      if (node.match) matches += 1;
    }
  }
  svg.dataset.matches = String(matches);

  // SVG <defs>: arrow head for relationship arcs.
  const defs = svgEl("defs");
  const marker = svgEl("marker", {
    id: "tree-relation-arrow",
    viewBox: "0 0 10 10",
    refX: "9",
    refY: "5",
    markerWidth: "7",
    markerHeight: "7",
    orient: "auto-start-reverse",
  });
  marker.appendChild(svgEl("path", { d: "M 0 0 L 10 5 L 0 10 z", class: "tree-relation-arrow" }));
  defs.appendChild(marker);
  svg.appendChild(defs);

  // 5) Boundaries (behind edges and nodes).
  const boundaryLayer = svgEl("g", { class: "tree-boundaries" });
  let boundaryCount = 0;
  for (const node of nodes) {
    const boundaries = Array.isArray(node.topic?.boundaries) ? node.topic.boundaries : [];
    if (boundaries.length === 0 || node.attachedChildren.length === 0) continue;
    for (const boundary of boundaries) {
      const range = parseRange(boundary.range);
      if (!range) continue;
      const [start, end] = range;
      if (end >= node.attachedChildren.length) continue;
      const targets = node.attachedChildren.slice(start, end + 1);
      const box = subtreeBounds(targets);
      if (!Number.isFinite(box.minX)) continue;
      const pad = 8;
      const g = svgEl("g", {
        class: "tree-boundary",
        "data-boundary-id": boundary.id || "",
        "data-topic-id": node.topic?.id || "",
      });
      g.appendChild(
        svgEl("rect", {
          x: box.minX - pad,
          y: box.minY - pad,
          width: box.maxX - box.minX + pad * 2,
          height: box.maxY - box.minY + pad * 2,
          rx: 12,
          ry: 12,
        }),
      );
      const label = svgEl("text", { x: box.minX - pad + 8, y: box.minY - pad - 4, class: "tree-boundary-label" });
      label.textContent = shortTitle(boundary.title || "边界", 30);
      g.appendChild(label);
      boundaryLayer.appendChild(g);
      boundaryCount += 1;
    }
  }
  if (boundaryCount > 0) svg.appendChild(boundaryLayer);
  svg.dataset.boundaries = String(boundaryCount);

  // 6) Edges.
  const edgeLayer = svgEl("g", { class: "tree-edges" });
  for (const node of nodes) {
    for (const child of node.children) {
      const side = child.side === "left" ? "left" : "right";
      let x1;
      let x2;
      let bend;
      if (side === "right") {
        x1 = node.x + NODE_W;
        x2 = child.x;
        bend = Math.max(18, (x2 - x1) * 0.45);
      } else {
        x1 = node.x;
        x2 = child.x + NODE_W;
        bend = Math.max(18, (x1 - x2) * 0.45);
      }
      const y1 = node.y + NODE_H / 2;
      const y2 = child.y + NODE_H / 2;
      const d =
        side === "right"
          ? `M ${x1} ${y1} C ${x1 + bend} ${y1}, ${x2 - bend} ${y2}, ${x2} ${y2}`
          : `M ${x1} ${y1} C ${x1 - bend} ${y1}, ${x2 + bend} ${y2}, ${x2} ${y2}`;
      edgeLayer.appendChild(
        svgEl("path", {
          d,
          class: `tree-edge kind-${child.kind}`,
          "data-from": node.key,
          "data-to": child.key,
        }),
      );
    }
  }
  if (nodes.length > 1) svg.appendChild(edgeLayer);

  // 7) Relationship arcs between visible topics.
  const relationLayer = svgEl("g", { class: "tree-relations" });
  let relationCount = 0;
  for (const relationship of Array.isArray(relationships) ? relationships : []) {
    const a = nodeById.get(relationship?.end1Id);
    const b = nodeById.get(relationship?.end2Id);
    if (!a || !b || a === b) continue;
    const [p1, p2] = anchorPoints(a, b);
    const mx = (p1.x + p2.x) / 2;
    const my = (p1.y + p2.y) / 2;
    const dist = Math.hypot(p2.x - p1.x, p2.y - p1.y);
    const bow = Math.min(95, Math.max(28, dist * 0.22));
    let cpX = mx;
    let cpY = my;
    if (Math.abs(p2.x - p1.x) >= Math.abs(p2.y - p1.y)) {
      cpY = my - bow;
    } else {
      cpX = mx + bow;
    }
    const labelX = (p1.x + 2 * cpX + p2.x) / 4;
    const labelY = (p1.y + 2 * cpY + p2.y) / 4 - 6;
    const g = svgEl("g", {
      class: "tree-relation",
      "data-relationship-id": relationship.id || "",
      "data-from-id": relationship.end1Id || "",
      "data-to-id": relationship.end2Id || "",
    });
    g.appendChild(
      svgEl("path", {
        d: `M ${p1.x} ${p1.y} Q ${cpX} ${cpY} ${p2.x} ${p2.y}`,
        class: "tree-relation-line",
        "marker-end": "url(#tree-relation-arrow)",
      }),
    );
    const label = svgEl("text", {
      x: labelX,
      y: labelY,
      "text-anchor": "middle",
      class: "tree-relation-label",
    });
    label.textContent = shortTitle(relationship.title || "关系", 26);
    g.appendChild(label);
    relationLayer.appendChild(g);
    relationCount += 1;
  }
  if (relationCount > 0) svg.appendChild(relationLayer);
  svg.dataset.relations = String(relationCount);

  // 8) Nodes (painted on top).
  const nodeLayer = svgEl("g", { class: "tree-nodes" });
  for (const node of nodes) {
    const topic = node.topic || {};
    const prefix = node.kind === "detached" ? "◇ " : node.kind === "summary" ? "◈ " : "";
    const label = shortTitle(prefix + (topic.title || "（无标题）"));
    const selected = node.key === selectedKey;
    const classes = [
      "tree-node",
      `kind-${node.kind}`,
      selected ? "selected" : "",
      node.match ? "match" : "",
      node.dimmed ? "dimmed" : "",
      node.collapsed ? "collapsed" : "",
    ].filter(Boolean);
    const group = svgEl("g", {
      class: classes.join(" "),
      transform: `translate(${node.x} ${node.y})`,
      tabindex: "0",
      role: "button",
      "data-node-key": node.key,
      "data-kind": node.kind,
      "data-topic-id": topic.id || "",
      "data-match": node.match ? "true" : "false",
      "aria-label": `主题：${topic.title || "（无标题）"}${node.collapsed ? "（已折叠）" : ""}`,
      "aria-pressed": selected ? "true" : "false",
    });
    const tooltip = svgEl("title");
    tooltip.textContent = topic.title || "（无标题）";
    group.appendChild(tooltip);
    group.appendChild(svgEl("rect", { width: NODE_W, height: NODE_H, rx: 9, ry: 9 }));
    const text = svgEl("text", { x: 12, y: NODE_H / 2 + 4.5 });
    text.textContent = label;
    group.appendChild(text);
    const hasMeta =
      Boolean(topic.notes) ||
      Boolean(topic.href) ||
      (Array.isArray(topic.labels) && topic.labels.length > 0) ||
      (Array.isArray(topic.markers) && topic.markers.length > 0) ||
      (Array.isArray(topic.boundaries) && topic.boundaries.length > 0) ||
      (Array.isArray(topic.summaries) && topic.summaries.length > 0);
    if (hasMeta) {
      group.appendChild(svgEl("circle", { cx: NODE_W - 11, cy: 10, r: 3, class: "tree-node-dot" }));
    }
    if (node.hasChildren) {
      const tx = node.side === "left" ? -12 : NODE_W + 12;
      const toggle = svgEl("g", {
        class: `tree-toggle${node.collapsed ? " collapsed" : ""}`,
        "data-toggle-key": node.key,
        tabindex: "0",
        role: "button",
        "aria-expanded": node.collapsed ? "false" : "true",
        "aria-label": node.collapsed ? "展开子主题" : "折叠子主题",
      });
      toggle.appendChild(svgEl("circle", { cx: tx, cy: NODE_H / 2, r: 9, class: "tree-toggle-bg" }));
      toggle.appendChild(
        svgEl("path", {
          d: `M ${tx - 4} ${NODE_H / 2} H ${tx + 4}`,
          class: "tree-toggle-sign",
        }),
      );
      if (node.collapsed) {
        toggle.appendChild(
          svgEl("path", {
            d: `M ${tx} ${NODE_H / 2 - 4} V ${NODE_H / 2 + 4}`,
            class: "tree-toggle-sign",
          }),
        );
      }
      group.appendChild(toggle);
    }
    nodeLayer.appendChild(group);
  }
  svg.appendChild(nodeLayer);

  const selectNode = (key) => {
    const node = nodeMap.get(key);
    if (node && typeof onSelect === "function") onSelect(node);
  };
  const toggleNode = (key) => {
    if (key && typeof onToggle === "function") onToggle(key);
  };
  svg.onclick = (event) => {
    const targetEl = event.target && typeof event.target.closest === "function" ? event.target : null;
    if (!targetEl) return;
    const toggle = targetEl.closest(".tree-toggle");
    if (toggle) {
      event.preventDefault();
      toggleNode(toggle.getAttribute("data-toggle-key"));
      return;
    }
    const target = targetEl.closest(".tree-node");
    if (target) selectNode(target.getAttribute("data-node-key"));
  };
  svg.onkeydown = (event) => {
    if (event.key !== "Enter" && event.key !== " ") return;
    const targetEl = event.target && typeof event.target.closest === "function" ? event.target : null;
    if (!targetEl) return;
    const toggle = targetEl.closest(".tree-toggle");
    if (toggle) {
      event.preventDefault();
      toggleNode(toggle.getAttribute("data-toggle-key"));
      return;
    }
    const target = targetEl.closest(".tree-node");
    if (target) {
      event.preventDefault();
      selectNode(target.getAttribute("data-node-key"));
    }
  };

  return {
    count,
    truncated,
    width,
    height,
    nodes,
    matches,
    boundaryCount,
    relationCount,
    collapsedKeys: nodes.filter((node) => node.collapsed).map((node) => node.key),
  };
}

/**
 * Serialize the currently rendered SVG into a standalone document with an
 * embedded stylesheet and background, suitable for `.svg` download.
 * @param {SVGSVGElement} svg
 * @param {string} title
 * @returns {string}
 */
export function exportTopicTreeSvg(svg, title = "moon-xmind-codec") {
  const clone = svg.cloneNode(true);
  clone.setAttribute("xmlns", SVG_NS);
  // Drop page-only hooks and interactive zoom style so the standalone file
  // always opens at its natural layout size without selection/search noise.
  clone.removeAttribute("style");
  clone.removeAttribute("id");
  clone.removeAttribute("role");
  clone.removeAttribute("aria-label");
  clone.removeAttribute("tabindex");
  clone.querySelectorAll(".selected, .match, .dimmed").forEach((el) => {
    el.classList.remove("selected", "match", "dimmed");
  });
  clone.querySelectorAll("[aria-pressed]").forEach((el) => el.setAttribute("aria-pressed", "false"));
  const width = Number(svg.getAttribute("width") || 800);
  const height = Number(svg.getAttribute("height") || 600);
  const titleEl = document.createElementNS(SVG_NS, "title");
  titleEl.textContent = `${title} · mind map`;
  const styleEl = document.createElementNS(SVG_NS, "style");
  styleEl.textContent = SVG_EXPORT_STYLES;
  const bgEl = document.createElementNS(SVG_NS, "rect");
  bgEl.setAttribute("x", "0");
  bgEl.setAttribute("y", "0");
  bgEl.setAttribute("width", String(width));
  bgEl.setAttribute("height", String(height));
  bgEl.setAttribute("fill", "#0d1117");
  clone.insertBefore(bgEl, clone.firstChild);
  clone.insertBefore(titleEl, clone.firstChild);
  clone.insertBefore(styleEl, clone.firstChild);
  const xml = new XMLSerializer().serializeToString(clone);
  return `<?xml version="1.0" encoding="UTF-8"?>\n${xml}\n`;
}