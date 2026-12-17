import { GRID, lineAt } from '../config.js';

// Intersections form an (GRID+1)^2 grid. Cars drive on the inner lane, right-hand traffic.
export const N = GRID + 1;
export const LANE = 2.0;      // inner lane centre offset from the road centre line
export const STOP = 10;       // stop line distance from the intersection centre

export const nodePos = (i, j) => ({ x: lineAt(i), z: lineAt(j) });
export const inGrid = (i, j) => i >= 0 && j >= 0 && i < N && j < N;
export const rightOf = (dx, dz) => ({ x: -dz, z: dx }); // heading (dx,dz) -> right-hand vector
export const DIRS = [[1, 0], [-1, 0], [0, 1], [0, -1]];

// Lane point at the start (leaving node) or end (stop line before node) of an edge.
export function laneStart(i, j, d) {
  const n = nodePos(i, j), r = rightOf(d[0], d[1]);
  return { x: n.x + d[0] * STOP + r.x * LANE, z: n.z + d[1] * STOP + r.z * LANE };
}
export function laneEnd(i, j, d) {
  const n = nodePos(i, j), r = rightOf(d[0], d[1]);
  return { x: n.x - d[0] * STOP + r.x * LANE, z: n.z - d[1] * STOP + r.z * LANE };
}

export function nearestNode(x, z) {
  const c = (v) => Math.max(0, Math.min(GRID, Math.round((v - lineAt(0)) / (lineAt(1) - lineAt(0)))));
  return [c(x), c(z)];
}

// Breadth-first path over the grid; returns the list of nodes after `from` (empty if already there).
export function pathTo(from, to) {
  const key = (a) => a[0] * 100 + a[1];
  const prev = new Map([[key(from), null]]);
  const q = [from];
  while (q.length) {
    const cur = q.shift();
    if (cur[0] === to[0] && cur[1] === to[1]) break;
    for (const d of DIRS) {
      const nx = [cur[0] + d[0], cur[1] + d[1]];
      if (!inGrid(nx[0], nx[1]) || prev.has(key(nx))) continue;
      prev.set(key(nx), cur); q.push(nx);
    }
  }
  const out = [];
  for (let c = to; c && key(c) !== key(from); c = prev.get(key(c))) out.unshift(c);
  return out;
}

// Quadratic Bezier through an intersection from the stop line (dir d1) to the next lane start (dir d2).
export function turnCurve(i, j, d1, d2) {
  const p0 = laneEnd(i, j, d1), p2 = laneStart(i, j, d2);
  let p1;
  if (d1[0] === d2[0] && d1[1] === d2[1]) p1 = { x: (p0.x + p2.x) / 2, z: (p0.z + p2.z) / 2 };
  else { const t = (p2.x - p0.x) * d1[0] + (p2.z - p0.z) * d1[1]; p1 = { x: p0.x + d1[0] * t, z: p0.z + d1[1] * t }; }
  const at = (t) => ({
    x: (1 - t) ** 2 * p0.x + 2 * (1 - t) * t * p1.x + t * t * p2.x,
    z: (1 - t) ** 2 * p0.z + 2 * (1 - t) * t * p1.z + t * t * p2.z,
  });
  let len = 0, prev = p0;
  for (let k = 1; k <= 8; k++) { const p = at(k / 8); len += Math.hypot(p.x - prev.x, p.z - prev.z); prev = p; }
  return { at, len };
}
