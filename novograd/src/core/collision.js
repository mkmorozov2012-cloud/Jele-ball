// Static 2D (XZ) collision world: axis-aligned boxes and circles in a uniform hash grid.
const CELL = 30;

export class CollisionWorld {
  constructor() { this.cells = new Map(); }

  _key(cx, cz) { return cx * 100003 + cz; }

  _insert(obj, minX, maxX, minZ, maxZ) {
    for (let cx = Math.floor(minX / CELL); cx <= Math.floor(maxX / CELL); cx++)
      for (let cz = Math.floor(minZ / CELL); cz <= Math.floor(maxZ / CELL); cz++) {
        const k = this._key(cx, cz);
        let list = this.cells.get(k);
        if (!list) this.cells.set(k, (list = []));
        list.push(obj);
      }
  }

  addBox(minX, maxX, minZ, maxZ, height = 100) {
    const b = { box: true, minX, maxX, minZ, maxZ, h: height };
    this._insert(b, minX, maxX, minZ, maxZ);
    return b;
  }

  addCircle(x, z, r, height = 10) {
    const c = { box: false, x, z, r, h: height };
    this._insert(c, x - r, x + r, z - r, z + r);
    return c;
  }

  query(x, z, r) {
    const out = new Set();
    for (let cx = Math.floor((x - r) / CELL); cx <= Math.floor((x + r) / CELL); cx++)
      for (let cz = Math.floor((z - r) / CELL); cz <= Math.floor((z + r) / CELL); cz++) {
        const list = this.cells.get(this._key(cx, cz));
        if (list) for (const o of list) out.add(o);
      }
    return out;
  }

  // Push a circle out of all static shapes. Returns the summed push normal (or null), mutating p.
  resolveCircle(p, r, y = 0) {
    let nx = 0, nz = 0, hit = false;
    for (const o of this.query(p.x, p.z, r)) {
      if (y > o.h) continue; // above the obstacle (e.g. standing on a low wall)
      let dx, dz;
      if (o.box) {
        const cx = Math.max(o.minX, Math.min(p.x, o.maxX));
        const cz = Math.max(o.minZ, Math.min(p.z, o.maxZ));
        dx = p.x - cx; dz = p.z - cz;
        let d2 = dx * dx + dz * dz;
        if (d2 === 0) { // centre is inside the box: push out along the shallowest axis
          const pens = [p.x - o.minX, o.maxX - p.x, p.z - o.minZ, o.maxZ - p.z];
          const m = pens.indexOf(Math.min(...pens));
          const push = pens[m] + r;
          const dir = [[-1, 0], [1, 0], [0, -1], [0, 1]][m];
          p.x += dir[0] * push; p.z += dir[1] * push;
          nx += dir[0]; nz += dir[1]; hit = true;
          continue;
        }
        if (d2 >= r * r) continue;
        const d = Math.sqrt(d2);
        p.x += (dx / d) * (r - d); p.z += (dz / d) * (r - d);
        nx += dx / d; nz += dz / d; hit = true;
      } else {
        dx = p.x - o.x; dz = p.z - o.z;
        const rr = r + o.r, d2 = dx * dx + dz * dz;
        if (d2 >= rr * rr || d2 === 0) continue;
        const d = Math.sqrt(d2);
        p.x += (dx / d) * (rr - d); p.z += (dz / d) * (rr - d);
        nx += dx / d; nz += dz / d; hit = true;
      }
    }
    if (!hit) return null;
    const l = Math.hypot(nx, nz) || 1;
    return { x: nx / l, z: nz / l };
  }

  // Distance along a 3D ray (origin o, unit dir d) to the first box, up to maxDist. Used by the camera.
  raycast(o, d, maxDist) {
    let best = maxDist;
    const mx = o.x + d.x * maxDist * 0.5, mz = o.z + d.z * maxDist * 0.5;
    for (const b of this.query(mx, mz, maxDist * 0.5 + 1)) {
      if (!b.box) continue;
      let t0 = 0, t1 = best;
      const ax = [[o.x, d.x, b.minX, b.maxX], [o.y, d.y, 0, b.h], [o.z, d.z, b.minZ, b.maxZ]];
      let ok = true;
      for (const [oo, dd, lo, hi] of ax) {
        if (Math.abs(dd) < 1e-6) { if (oo < lo || oo > hi) { ok = false; break; } continue; }
        let ta = (lo - oo) / dd, tb = (hi - oo) / dd;
        if (ta > tb) [ta, tb] = [tb, ta];
        t0 = Math.max(t0, ta); t1 = Math.min(t1, tb);
        if (t0 > t1) { ok = false; break; }
      }
      if (ok && t0 < best) best = t0;
    }
    return best;
  }
}
