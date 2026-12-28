// SVG topic-tree renderer for the browser demo.
//
// Pure DOM/SVG APIs, no dependencies. Every piece of text coming from an
// untrusted .xmind file is inserted via textContent, never innerHTML.
//
// Layout: a tidy left-to-right tree where each leaf occupies one row and each
// parent is vertically centered over its visible children. Nodes are laid out
// with fixed widths so text stays crisp in a scrollable SVG canvas.

const SVG_NS = "http://www.w3.org/2000/svg";

export const TREE_NODE_LIMIT = 240;

const NODE_W = 170;
const NODE_H = 38;
const H_GAP = 36;
const V_GAP = 16;
const PAD = 20;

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

/**
 * Build the visible subtree capped at `maxNodes` in pre-order.
 * Returns nodes shaped `{ key, topic, kind, depth, children }`.
 */
export function buildVisibleTree(root, maxNodes = TREE_NODE_LIMIT) {
  let count = 0;
  let sequence = 0;
  let truncated = false;

  function visit(topic, kind, depth) {
    count += 1;
    const node = {
      key: `n${sequence++}`,
      topic,
      kind,
      depth,
      children: [],
      span: 0,
      row: 0,
      x: 0,
      y: 0,
    };
    const groups = [
      [Array.isArray(topic.children) ? topic.children : [], "attached"],
      [Array.isArray(topic.detached) ? topic.detached : [], "detached"],
      [Array.isArray(topic.summaryChildren) ? topic.summaryChildren : [], "summary"],
    ];
    for (const [items, childKind] of groups) {
      for (const child of items) {
        if (count >= maxNodes) {
          truncated = true;
          break;
        }
        if (!child || typeof child !== "object") continue;
        node.children.push(visit(child, childKind, depth + 1));
      }
    }
    return node;
  }

  const visibleRoot = root && typeof root === "object" ? visit(root, "root", 0) : null;
  return { root: visibleRoot, count, truncated };
}

/**
 * Render `root` into the existing SVG element `svg`.
 * @param {SVGSVGElement} svg
 * @param {object|null} root topic tree node from report.tree[i].root
 * @param {{ selectedKey?: string|null, onSelect?: ((node: object) => void)|null, maxNodes?: number }} options
 * @returns {{ count: number, truncated: boolean, width: number, height: number, nodes: object[] }}
 */
export function renderTopicTree(svg, root, options = {}) {
  const { selectedKey = null, onSelect = null, maxNodes = TREE_NODE_LIMIT } = options;
  const { root: tree, count, truncated } = buildVisibleTree(root, maxNodes);

  svg.replaceChildren();
  svg.onclick = null;
  svg.onkeydown = null;
  svg.dataset.nodes = "0";

  if (!tree) {
    svg.setAttribute("viewBox", "0 0 10 10");
    svg.setAttribute("width", "10");
    svg.setAttribute("height", "10");
    return { count: 0, truncated: false, width: 0, height: 0, nodes: [] };
  }

  let cursor = 0;
  let maxDepth = 0;
  const nodes = [];
  const nodeMap = new Map();

  function spanOf(node) {
    if (node.children.length === 0) {
      node.span = 1;
    } else {
      let total = 0;
      for (const child of node.children) total += spanOf(child);
      node.span = total;
    }
    return node.span;
  }

  function place(node) {
    maxDepth = Math.max(maxDepth, node.depth);
    node.x = PAD + node.depth * (NODE_W + H_GAP);
    nodes.push(node);
    nodeMap.set(node.key, node);
    if (node.children.length === 0) {
      node.row = cursor;
      cursor += 1;
    } else {
      const start = cursor;
      for (const child of node.children) place(child);
      node.row = (start + cursor - 1) / 2;
    }
    node.y = PAD + node.row * (NODE_H + V_GAP);
  }

  spanOf(tree);
  place(tree);

  const width = PAD * 2 + (maxDepth + 1) * NODE_W + maxDepth * H_GAP;
  const height = PAD * 2 + Math.max(1, cursor) * NODE_H + Math.max(0, cursor - 1) * V_GAP;
  svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
  svg.setAttribute("width", String(width));
  svg.setAttribute("height", String(height));
  svg.setAttribute("aria-label", `主题树，共 ${count} 个可见节点`);
  svg.dataset.nodes = String(count);

  // Edges are drawn first so node boxes paint on top.
  for (const node of nodes) {
    for (const child of node.children) {
      const x1 = node.x + NODE_W;
      const y1 = node.y + NODE_H / 2;
      const x2 = child.x;
      const y2 = child.y + NODE_H / 2;
      const bend = Math.max(22, (x2 - x1) * 0.5);
      svg.appendChild(
        svgEl("path", {
          d: `M ${x1} ${y1} C ${x1 + bend} ${y1}, ${x2 - bend} ${y2}, ${x2} ${y2}`,
          class: `tree-edge kind-${child.kind}`,
          "data-from": node.key,
          "data-to": child.key,
        }),
      );
    }
  }

  for (const node of nodes) {
    const topic = node.topic || {};
    const prefix = node.kind === "detached" ? "◇ " : node.kind === "summary" ? "◈ " : "";
    const label = shortTitle(prefix + (topic.title || "（无标题）"));
    const selected = node.key === selectedKey;
    const group = svgEl("g", {
      class: `tree-node kind-${node.kind}${selected ? " selected" : ""}`,
      transform: `translate(${node.x} ${node.y})`,
      tabindex: "0",
      role: "button",
      "data-node-key": node.key,
      "data-kind": node.kind,
      "aria-label": `主题：${topic.title || "（无标题）"}`,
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
    svg.appendChild(group);
  }

  const selectNode = (key) => {
    const node = nodeMap.get(key);
    if (node && typeof onSelect === "function") onSelect(node);
  };
  svg.onclick = (event) => {
    const target = event.target && typeof event.target.closest === "function"
      ? event.target.closest(".tree-node")
      : null;
    if (target) selectNode(target.getAttribute("data-node-key"));
  };
  svg.onkeydown = (event) => {
    if (event.key !== "Enter" && event.key !== " ") return;
    const target = event.target && typeof event.target.closest === "function"
      ? event.target.closest(".tree-node")
      : null;
    if (target) {
      event.preventDefault();
      selectNode(target.getAttribute("data-node-key"));
    }
  };

  return { count, truncated, width, height, nodes };
}