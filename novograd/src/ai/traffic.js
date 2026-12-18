import { N, DIRS, inGrid, laneStart, turnCurve, STOP } from '../world/roadGraph.js';
import { BLOCK } from '../config.js';

const TYPES = ['vesta', 'vesta', 'orion', 'orion', 'orion', 'taxi', 'taxi', 'taiga', 'gruz', 'volna', 'bizon', 'strela', 'patrol'];
const SEG = BLOCK - 2 * STOP;

// Ambient traffic: kinematic drivers on the inner lanes that obey signals and keep distance.
// A hard knock releases a car to normal physics (it becomes an abandoned wreck).
export class Traffic {
  constructor({ cars, lights, rng, spawn, remove }) {
    Object.assign(this, { cars, lights, rng, spawn, remove });
    this.max = 52;
    this.filled = false; // first update fills the streets around the player at once
    this.owned = new Set();
  }

  _place(car, ai) {
    const p = this._pose(ai);
    car.pos.set(p.x, 0, p.z);
    car.heading = p.h;
  }

  _pose(ai) {
    if (ai.phase === 'seg') {
      const s = laneStart(ai.i, ai.j, ai.d);
      return { x: s.x + ai.d[0] * ai.s, z: s.z + ai.d[1] * ai.s, h: Math.atan2(ai.d[0], ai.d[1]) };
    }
    const t = Math.min(1, ai.s / ai.curve.len), a = ai.curve.at(t), b = ai.curve.at(Math.min(1, t + 0.02));
    const h = (b.x - a.x) ** 2 + (b.z - a.z) ** 2 > 1e-8 ? Math.atan2(b.x - a.x, b.z - a.z) : Math.atan2(ai.next[0], ai.next[1]);
    return { x: a.x, z: a.z, h };
  }

  _chooseNext(i, j, d) {
    const opts = DIRS.filter((n) => !(n[0] === -d[0] && n[1] === -d[1]) && inGrid(i + n[0], j + n[1]));
    const straight = opts.find((n) => n[0] === d[0] && n[1] === d[1]);
    if (straight && this.rng() < 0.55) return straight;
    return this.rng.pick(opts);
  }

  _trySpawn(focus, minD = 65) {
    for (let k = 0; k < 12; k++) {
      const i = Math.floor(this.rng() * N), j = Math.floor(this.rng() * N), d = this.rng.pick(DIRS);
      const ti = i + d[0], tj = j + d[1];
      if (!inGrid(ti, tj)) continue;
      const s = this.rng() * SEG;
      const st = laneStart(i, j, d);
      const x = st.x + d[0] * s, z = st.z + d[1] * s;
      const dist = Math.hypot(x - focus.x, z - focus.z);
      if (dist < minD || dist > 160) continue;
      if (this.cars.some((c) => Math.abs(c.pos.x - x) < 12 && Math.abs(c.pos.z - z) < 12)) continue;
      const car = this.spawn(this.rng.pick(TYPES), x, z, Math.atan2(d[0], d[1]));
      car.ai = { i, j, d, s, phase: 'seg', next: this._chooseNext(ti, tj, d), speed: 9, vmax: this.rng.range(10.5, 14.5), braking: false };
      car.driver = 'ai';
      this.owned.add(car);
      return true;
    }
  }

  update(dt, focus, player) {
    // despawn far cars (including released wrecks); keep police units
    for (const c of this.owned) {
      if (c === player.vehicle || c.police) { this.owned.delete(c); continue; }
      if (Math.hypot(c.pos.x - focus.x, c.pos.z - focus.z) > 200) { this.owned.delete(c); this.remove(c); }
    }
    let active = 0;
    for (const c of this.owned) if (c.ai) active++;
    if (!this.filled) { this.filled = true; for (let k = 0; k < this.max * 3 && active < this.max; k++) if (this._trySpawn(focus, 25)) active++; }
    if (active < this.max) this._trySpawn(focus);

    for (const car of this.owned) {
      const ai = car.ai;
      if (!ai) continue;
      if ((car.bump || 0) > 2) { car.ai = null; car.driver = null; car.bump = 0; continue; } // knocked out of its lane
      car.bump = 0;
      const fx = Math.sin(car.heading), fz = Math.cos(car.heading);
      let vDes = ai.vmax;
      const turning = ai.next[0] !== ai.d[0] || ai.next[1] !== ai.d[1];
      if (ai.phase === 'turn') vDes = turning ? 6.5 : ai.vmax;
      let gap = Infinity;
      if (ai.phase === 'seg') {
        const left = SEG - ai.s;
        if (turning) vDes = Math.min(vDes, 6.5 + left * 0.35);
        const ti = ai.i + ai.d[0], tj = ai.j + ai.d[1];
        const sig = this.lights.state(ti, tj, ai.d[0] ? 'x' : 'z');
        if (sig === 'red' || (sig === 'yellow' && left > ai.speed * 1.2 + 2)) gap = Math.min(gap, left + 0.5);
        // left turn: yield to oncoming traffic that is about to cross the junction
        else if (ai.next[0] === ai.d[1] && ai.next[1] === -ai.d[0] && left < 12) {
          for (const o of this.owned) {
            if (o === car || !o.ai || o.ai.phase !== 'seg' || o.ai.d[0] !== -ai.d[0] || o.ai.d[1] !== -ai.d[1]) continue;
            const ol = SEG - o.ai.s;
            if (o.ai.i + o.ai.d[0] === ti && o.ai.j + o.ai.d[1] === tj && ol < 35 && o.ai.speed > 1) { gap = Math.min(gap, left + 0.5); break; }
          }
        }
      }
      // nearest obstacle ahead in our lane: cars and the player on foot
      const consider = (x, z, len, lat = 1.9) => {
        const rx = x - car.pos.x, rz = z - car.pos.z;
        const along = rx * fx + rz * fz;
        if (along <= 0 || along > 30) return;
        if (Math.abs(rx * fz - rz * fx) > lat) return;
        gap = Math.min(gap, along - len);
      };
      for (const o of this.cars) if (o !== car && Math.abs(o.pos.x - car.pos.x) < 32 && Math.abs(o.pos.z - car.pos.z) < 32) consider(o.pos.x, o.pos.z, (o.spec.L + car.spec.L) / 2 + 1.5);
      if (!player.vehicle) consider(player.pos.x, player.pos.z, car.spec.L / 2 + 1.5);
      for (const q of this.crossing || []) if (Math.abs(q.x - car.pos.x) < 32 && Math.abs(q.z - car.pos.z) < 32) consider(q.x, q.z, car.spec.L / 2 + 2, ai.phase === 'turn' ? 4 : 2.6); // turning cars yield wider
      if (gap < Infinity) vDes = Math.min(vDes, Math.sqrt(Math.max(0, 2 * 6 * (gap - 1))));
      const prev = ai.speed;
      ai.speed += Math.max(-9 * dt, Math.min(3 * dt, vDes - ai.speed));
      ai.speed = Math.max(0, ai.speed);
      ai.braking = ai.speed < prev - 0.02 || (ai.speed < 0.3 && gap < 5);
      ai.s += ai.speed * dt;
      // gridlock safety valve: a car stuck for long out of the player's sight is recycled
      ai.stopT = ai.speed < 0.1 ? (ai.stopT || 0) + dt : 0;
      if (ai.stopT > 30 && Math.hypot(car.pos.x - focus.x, car.pos.z - focus.z) > 60) { this.owned.delete(car); this.remove(car); continue; }

      // advance along the lane graph
      if (ai.phase === 'seg' && ai.s >= SEG) {
        const ti = ai.i + ai.d[0], tj = ai.j + ai.d[1];
        ai.s -= SEG; ai.phase = 'turn'; ai.curve = turnCurve(ti, tj, ai.d, ai.next); ai.ti = ti; ai.tj = tj;
      }
      if (ai.phase === 'turn' && ai.s >= ai.curve.len) {
        ai.s -= ai.curve.len; ai.i = ai.ti; ai.j = ai.tj; ai.d = ai.next; ai.phase = 'seg';
        ai.next = this._chooseNext(ai.i + ai.d[0], ai.j + ai.d[1], ai.d);
      }
      const oldH = car.heading;
      this._place(car, ai);
      let dh = car.heading - oldH; dh = Math.atan2(Math.sin(dh), Math.cos(dh));
      car.steer = Math.max(-0.6, Math.min(0.6, dh / Math.max(dt, 1e-3) / Math.max(ai.speed, 1) * car.spec.L * 0.6));
      car.vel.set(Math.sin(car.heading) * ai.speed, Math.cos(car.heading) * ai.speed);
      car.wheelSpin += (ai.speed / car.spec.wheelR) * dt;
      car.sync();
    }
  }
}
