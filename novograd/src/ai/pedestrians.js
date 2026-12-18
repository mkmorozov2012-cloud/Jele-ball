import { characterReady, createCharacter, applyOutfit, setBody, BODIES } from '../player/character.js';
import { GRID, lineAt, ROAD } from '../config.js';
import { districtOf, groundY } from '../world/city.js';

const SIT_FACE = 0, SIT_FWD = 0.12; // bench model faces +z of its rotation
const INSET = ROAD / 2 + 2.9; // walking line: 2.9 m in from the kerb
const OUTFIT = {
  Jacket: ['#2b2f36', '#6b2d2d', '#2f4f3a', '#8a7a5a', '#384a6b', '#5a3d6b', '#4a4f57', '#1f1f1f', '#a0522d'],
  Shirt: ['#e8e2d6', '#9e2a2b', '#4a6fa5', '#d9b44a', '#222', '#7a9e7e'],
  Pants: ['#34495e', '#222', '#5b4a3a', '#7d7f80', '#2c3e50', '#a89f8a'],
  Hair: ['#1e1510', '#4a3020', '#b08850', '#222', '#777', '#8a4b2a'],
  Skin: ['#c99a7a', '#e0b896', '#a8775a', '#f1cfb0', '#d7a98a'],
  Shoes: ['#151515', '#eee', '#5a3a22', '#333'],
};

// Pedestrians walk loops around the sidewalks of blocks near the player, flee speeding cars
// and get knocked down when hit. Ejected drivers run away from their stolen car.
export class Pedestrians {
  constructor(scene, rng, onHit) {
    Object.assign(this, { scene, rng, onHit });
    this.list = [];
    this.pool = []; // despawned rigs, reused instead of cloning skeletons again
    this.max = 32;
    this.filled = false;
  }

  _new(x, z) {
    const c = {};
    for (const k in OUTFIT) c[k] = this.rng.pick(OUTFIT[k]);
    const body = this.rng.pick(BODIES), long = body[0] === 'F' ? this.rng() < 0.8 : this.rng() < 0.08;
    if (body[1] === '2') { c.Skin = this.rng.pick(['#5e3d2c', '#7a4e36', '#4a2f22']); c.Hair = '#141010'; } // african
    else if (body[1] === '3') { c.Skin = this.rng.pick(['#d9b48f', '#c9a07a']); c.Hair = '#121212'; } // asian
    else if (body === 'M6' || body === 'F5') c.Hair = this.rng.pick(['#8a8a8a', '#b5b5b0', '#5a5a5a']); // older
    let r = this.pool.pop();
    if (r) { applyOutfit(r.root, c); setBody(r.root, body, long); r.root.rotation.set(0, 0, 0); r.stop(); } else r = createCharacter(c, body, long);
    const s = this.rng.range(0.96, 1.04); // body height already varies by type
    r.root.scale.setScalar(s);
    this.scene.add(r.root);
    return { r, x, z, hp: 100, h: 0, speed: 0, state: 'walk', timer: 0, walk: this.rng.range(1.1, 1.5), y: groundY(x, z) };
  }

  _spawnOnBlock(focus, minD = 45) {
    const near = (v) => Math.floor((v - lineAt(0)) / (lineAt(1) - lineAt(0))) + Math.floor(this.rng() * 5) - 2; // blocks around the focus
    const bx = near(focus.x), bz = near(focus.z);
    if (bx < 0 || bz < 0 || bx >= GRID || bz >= GRID) return;
    if (districtOf(bx, bz) === 'park' && this.rng() < 0.5) return;
    const x0 = lineAt(bx) + INSET, x1 = lineAt(bx + 1) - INSET, z0 = lineAt(bz) + INSET, z1 = lineAt(bz + 1) - INSET;
    const per = 2 * (x1 - x0) + 2 * (z1 - z0), s = this.rng() * per;
    const loop = { x0, x1, z0, z1, per, bx, bz, dir: this.rng() < 0.5 ? 1 : -1 };
    const p = loopPos(loop, s);
    const d = Math.hypot(p.x - focus.x, p.z - focus.z);
    if (d < minD || d > 95) return;
    if (this.benches && this.rng() < 0.18) { // someone resting on a free bench nearby
      const b = this.rng.pick(this.benches);
      const db = Math.hypot(b.x - focus.x, b.z - focus.z);
      if (db > minD && db < 95 && !this.list.some((q) => q.bench === b)) {
        const ped = this._new(b.x, b.z);
        ped.bench = b; ped.state = 'sit'; ped.loop = loop; ped.s = s;
        ped.h = b.rot + SIT_FACE; ped.x = b.x + Math.sin(ped.h) * SIT_FWD; ped.z = b.z + Math.cos(ped.h) * SIT_FWD;
        ped.y = b.y;
        this.list.push(ped);
        return;
      }
    }
    const ped = this._new(p.x, p.z);
    ped.loop = loop; ped.s = s;
    this.list.push(ped);
  }

  // A driver pulled out of a car: runs away from `from` for a while, then despawns.
  spawnFleeing(x, z, from) {
    if (!characterReady()) return;
    const ped = this._new(x, z);
    ped.state = 'free'; ped.timer = 9;
    ped.h = Math.atan2(x - from.x, z - from.z);
    this.list.push(ped);
  }

  _remove(ped) {
    this.scene.remove(ped.r.root);
    this.pool.push(ped.r);
    this.list.splice(this.list.indexOf(ped), 1);
  }

  update(dt, focus, cars, playerCar, col) {
    if (!characterReady()) return;
    if (!this.filled) { this.filled = true; for (let k = 0; k < 400 && this.list.length < this.max; k++) this._spawnOnBlock(focus, 8); }
    if (this.list.filter((p) => p.loop).length < this.max) this._spawnOnBlock(focus);
    for (const ped of [...this.list]) {
      const dist = Math.hypot(ped.x - focus.x, ped.z - focus.z);
      if (dist > 125 || (ped.state === 'down' && (ped.timer -= dt) < 0) || (ped.state === 'free' && (ped.timer -= dt) < 0 && dist > 40)) { this._remove(ped); continue; }
      if (ped.state === 'down') continue;

      // threats: any fast car close by
      let threat = null;
      for (const c of cars) {
        const dx = ped.x - c.pos.x, dz = ped.z - c.pos.z;
        if (Math.abs(dx) > 14 || Math.abs(dz) > 14) continue;
        const sp = Math.abs(c.speed);
        // hit test against the car's two circles
        for (const p of c.circles()) {
          if (sp > 3.5 && Math.hypot(ped.x - p.x, ped.z - p.z) < c.radius + 0.35 && Math.abs(c.pos.y - ped.y) < 1.5) {
            this._knock(ped, c);
            if (c === playerCar) this.onHit?.(ped, c);
            break;
          }
        }
        if (ped.state === 'down') break;
        if (sp > 6 && (c === playerCar || !c.ai)) threat = c;
      }
      if (ped.state === 'down') continue;
      if (threat && ped.state === 'sit') { ped.state = 'free'; ped.timer = 6; ped.h = Math.atan2(ped.x - threat.pos.x, ped.z - threat.pos.z); ped.bench = null; }
      else if (threat && (ped.state === 'walk' || ped.state === 'pause')) { ped.state = 'panic'; ped.timer = 5; }
      else if (ped.state === 'walk' && this.rng() < dt * 0.025) { ped.state = 'pause'; ped.timer = this.rng.range(3, 9); } // stops to look around / phone

      let speed;
      if (ped.state === 'sit') speed = -1;
      else if (ped.state === 'wait') { // at the kerb until the walk phase
        speed = 0;
        const c = ped.cross, g0 = c.axis === 'x' ? 0 : 16, ph = this.lights.phase(c.i, c.j);
        if (ph >= g0 && ph < g0 + 3) ped.state = 'cross';
        else if ((ped.timer -= dt) < 0) ped.state = 'walk';
      } else if (ped.state === 'cross') {
        speed = 2.0;
        const c = ped.cross, dx = c.tx - ped.x, dz = c.tz - ped.z, L = Math.hypot(dx, dz);
        ped.h = Math.atan2(dx, dz);
        if (L < speed * dt + 0.05) { // reached the far kerb: continue around the new block
          ped.x = c.tx; ped.z = c.tz; ped.loop = c.loop; ped.s = c.s; ped.state = 'walk'; ped.cross = null; ped.cool = 20;
        } else { ped.x += dx / L * speed * dt; ped.z += dz / L * speed * dt; }
      }
      else if (ped.state === 'pause') {
        speed = 0;
        if ((ped.timer -= dt) < 0) ped.state = 'walk';
      } else if (ped.state === 'free') {
        speed = 5.5;
        ped.x += Math.sin(ped.h) * speed * dt; ped.z += Math.cos(ped.h) * speed * dt;
        const p = { x: ped.x, z: ped.z };
        const n = col.resolveCircle(p, 0.35, ped.y);
        if (n) { ped.x = p.x; ped.z = p.z; ped.h += 1.2; }
      } else {
        if (ped.state === 'panic' && (ped.timer -= dt) < 0) ped.state = 'walk';
        if (ped.state === 'panic' && threat) { // run along the loop away from the car
          const a = loopPos(ped.loop, ped.s + 1), b = loopPos(ped.loop, ped.s - 1);
          ped.loop.dir = Math.hypot(a.x - threat.pos.x, a.z - threat.pos.z) > Math.hypot(b.x - threat.pos.x, b.z - threat.pos.z) ? 1 : -1;
        }
        speed = ped.state === 'panic' ? 5.2 : ped.walk;
        ped.s = (ped.s + ped.loop.dir * speed * dt + ped.loop.per) % ped.loop.per;
        ped.cool = (ped.cool || 0) - dt;
        if (ped.state === 'walk' && ped.cool < 0 && this.lights) this._maybeCross(ped, speed * dt);
        const p = loopPos(ped.loop, ped.s), q = loopPos(ped.loop, ped.s + ped.loop.dir * 0.6);
        ped.x = p.x; ped.z = p.z;
        const th = Math.atan2(q.x - p.x, q.z - p.z);
        let dh = th - ped.h; dh = Math.atan2(Math.sin(dh), Math.cos(dh));
        ped.h += dh * Math.min(1, dt * 8);
      }
      if (ped.state !== 'sit') ped.y = groundY(ped.x, ped.z);
      const r = ped.r;
      r.root.position.set(ped.x, ped.y, ped.z);
      r.root.rotation.y = ped.h;
      const a = speed > 3 ? r.play('Run') : speed > 0 ? r.play('Walk') : r.play(speed < 0 ? 'Sit' : 'Idle', 0.4);
      a.timeScale = speed > 3 ? speed / 4.2 : speed > 0 ? speed / 1.4 : 1;
      if (speed < 0) speed = 0;
      r.mixer.update(dist < 60 ? dt : dt * 1); // keep in sync; cheap enough for ~20 rigs
    }
  }

  // At a block corner: sometimes wait for the signal and cross to the next block over the zebra.
  _maybeCross(ped, step) {
    const L = ped.loop, w = L.x1 - L.x0, d = L.z1 - L.z0;
    const corners = [[0, 0, 0], [w, 1, 0], [w + d, 1, 1], [2 * w + d, 0, 1]];
    const c = corners.find(([cs]) => Math.abs(ped.s - cs) <= step + 0.01);
    if (!c) return;
    ped.cool = 4;
    if (this.rng() > 0.45) return;
    const [, xs, zs] = c, alongX = this.rng() < 0.5;
    const dx = alongX ? (xs ? 1 : -1) : 0, dz = alongX ? 0 : (zs ? 1 : -1);
    const nbx = L.bx + dx, nbz = L.bz + dz;
    if (nbx < 0 || nbz < 0 || nbx >= GRID || nbz >= GRID) return;
    const x0 = lineAt(nbx) + INSET, x1 = lineAt(nbx + 1) - INSET, z0 = lineAt(nbz) + INSET, z1 = lineAt(nbz + 1) - INSET;
    const loop = { x0, x1, z0, z1, per: L.per, bx: nbx, bz: nbz, dir: L.dir };
    const nxs = dx ? 1 - xs : xs, nzs = dz ? 1 - zs : zs; // corner reached on the new block
    const s = [[0, 2 * w + d], [w, w + d]][nxs][nzs];
    const p = loopPos(L, c[0]);
    ped.x = p.x; ped.z = p.z;
    // crossing along x crosses the road that carries z traffic: walk while x has green
    ped.cross = { i: L.bx + xs, j: L.bz + zs, axis: dx ? 'x' : 'z', tx: dx ? (dx > 0 ? x0 : x1) : p.x, tz: dz ? (dz > 0 ? z0 : z1) : p.z, loop, s };
    ped.state = 'wait'; ped.timer = 40;
    ped.h = Math.atan2(dx, dz);
  }

  // Gunfire nearby: everyone runs away from (x, z).
  scare(x, z, r) {
    for (const q of this.list) {
      if (q.state === 'down' || q.state === 'free' || Math.hypot(q.x - x, q.z - z) > r) continue;
      q.state = 'free'; q.timer = this.rng.range(6, 10); q.bench = null;
      q.h = Math.atan2(q.x - x, q.z - z) + this.rng.range(-0.4, 0.4);
    }
  }

  kill(ped, dx, dz) {
    ped.state = 'down'; ped.timer = 40; ped.hp = 0; ped.bench = null;
    const r = ped.r;
    r.stop();
    r.root.position.set(ped.x + dx * 0.5, ped.y + 0.12, ped.z + dz * 0.5);
    r.root.rotation.set(-Math.PI / 2, Math.atan2(dx, dz), 0, 'YXZ');
  }

  _knock(ped, car) {
    ped.state = 'down'; ped.timer = 25;
    const r = ped.r;
    r.stop();
    const f = car.forward;
    ped.x += f.x * 1.6; ped.z += f.y * 1.6;
    r.root.position.set(ped.x, groundY(ped.x, ped.z) + 0.12, ped.z);
    r.root.rotation.set(-Math.PI / 2, Math.atan2(f.x, f.y), 0, 'YXZ');
  }
}

function loopPos(L, s) {
  const w = L.x1 - L.x0, d = L.z1 - L.z0;
  s = ((s % L.per) + L.per) % L.per;
  if (s < w) return { x: L.x0 + s, z: L.z0 };
  s -= w; if (s < d) return { x: L.x1, z: L.z0 + s };
  s -= d; if (s < w) return { x: L.x1 - s, z: L.z1 };
  s -= w; return { x: L.x0, z: L.z1 - s };
}
