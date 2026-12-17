import { N, nodePos, nearestNode, pathTo } from '../world/roadGraph.js';

const MAX_UNITS = 8;
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

// Wanted level 0-5 and the police cars hunting the player.
export class Police {
  constructor({ cars, col, rng, spawn, remove, hud }) {
    Object.assign(this, { cars, col, rng, spawn, remove, hud });
    this.level = 0;
    this.units = [];
    this.unseen = 0;
    this.seen = false;
    this.bustTimer = 0;
    this.spawnCooldown = 0;
    this.heat = 0; // seconds of being seen at the current level; escalates slowly
    this.lastCrime = {};
  }

  // A crime at `pos`. witnessed=false crimes only count if a cop can see it.
  crime(kind, stars, pos, needsWitness = false) {
    const now = performance.now();
    if (this.lastCrime[kind] && now - this.lastCrime[kind] < 1500) return; // one event per impact
    this.lastCrime[kind] = now;
    if (needsWitness && !this._copSees(pos, 70)) return;
    const before = this.level;
    this.level = Math.min(5, Math.max(this.level, 0) + stars);
    this.unseen = 0; this.heat = 0;
    if (this.level > before) this.hud.toast(`Розыск: ${'★'.repeat(this.level)}`, 2);
  }

  clear() {
    this.level = 0; this.unseen = 0; this.heat = 0; this.bustTimer = 0;
    for (const u of this.units) { u.car.siren = false; u.car.police = true; }
  }

  _copSees(pos, range) {
    for (const c of this.cars) {
      if (!c.spec.police || c.driver === 'player' || c.wrecked) continue;
      if (!c.ai && !this.units.some((u) => u.car === c)) continue; // parked empty police car sees nothing
      const dx = pos.x - c.pos.x, dz = pos.z - c.pos.z, d = Math.hypot(dx, dz);
      if (d > range) continue;
      if (d < 20) return true;
      if (this.col.raycast({ x: c.pos.x, y: 1.2, z: c.pos.z }, { x: dx / d, y: 0, z: dz / d }, d) >= d - 0.5) return true;
    }
    return false;
  }

  _spawnUnit(target) {
    for (let k = 0; k < 8; k++) {
      const i = Math.floor(this.rng() * N), j = Math.floor(this.rng() * N);
      const p = nodePos(i, j), d = Math.hypot(p.x - target.x, p.z - target.z);
      if (d < 130 || d > 240) continue;
      if (this.cars.some((c) => Math.abs(c.pos.x - p.x) < 9 && Math.abs(c.pos.z - p.z) < 9)) continue;
      const car = this.spawn('patrol', p.x, p.z, Math.atan2(target.x - p.x, target.z - p.z));
      this._enlist(car);
      return;
    }
  }

  _enlist(car) {
    car.ai = null; car.driver = 'cop'; car.siren = true; car.police = true;
    this.units.push({ car, path: [], repath: 0, stuck: 0, reverse: 0, skill: this.rng.range(0.85, 1.05) });
  }

  // target: {x,z} player position; playerCar: vehicle or null. Returns 'busted' when arrested.
  update(dt, target, playerCar, playerSpeed) {
    // drop dead/removed units; free units far away
    this.units = this.units.filter((u) => this.cars.includes(u.car) && u.car.driver !== 'player');
    for (const u of [...this.units]) {
      const d = Math.hypot(u.car.pos.x - target.x, u.car.pos.z - target.z);
      if (d > 320 || (this.level === 0 && d > 160)) { this.units.splice(this.units.indexOf(u), 1); this.remove(u.car); }
    }

    if (this.level > 0) {
      // traffic patrols nearby join the chase
      for (const c of this.cars) if (c.ai && c.spec.police && this.units.length < MAX_UNITS && Math.hypot(c.pos.x - target.x, c.pos.z - target.z) < 120) this._enlist(c);
      if ((this.spawnCooldown -= dt) <= 0 && this.units.length < Math.min(MAX_UNITS, this.level * 2)) { this._spawnUnit(target); this.spawnCooldown = 2.5; }
    }

    this.seen = this.level > 0 && this._copSees(target, 55 + this.level * 10);
    if (this.level > 0) {
      if (this.seen) {
        this.unseen = 0;
        if ((this.heat += dt) > 45 && this.level < 5) { this.level++; this.heat = 0; this.hud.toast(`Розыск: ${'★'.repeat(this.level)}`, 2); }
      } else if ((this.unseen += dt) > 8 + this.level * 3) {
        this.hud.toast('Вы ушли от погони', 3);
        this.clear();
      }
    }

    for (const u of this.units) this._drive(u, dt, target, playerCar);

    // Busted: a cop car stopped next to a slow/stationary player while wanted.
    let close = false;
    if (this.level > 0 && playerSpeed < 1.5) {
      for (const u of this.units) if (Math.abs(u.car.speed) < 3 && Math.hypot(u.car.pos.x - target.x, u.car.pos.z - target.z) < 12) close = true;
    }
    this.bustTimer = close ? this.bustTimer + dt : Math.max(0, this.bustTimer - dt);
    if (this.bustTimer > 2.5) { this.bustTimer = 0; return 'busted'; }
    return null;
  }

  _drive(u, dt, target, playerCar) {
    const car = u.car;
    if (this.level === 0) { car.update(dt, { throttle: 0, brake: 1, steer: 0, handbrake: 0 }, this.col); return; }
    const dx = target.x - car.pos.x, dz = target.z - car.pos.z, dist = Math.hypot(dx, dz);
    let goal = target;
    const direct = dist < 45 && this.col.raycast({ x: car.pos.x, y: 1.2, z: car.pos.z }, { x: dx / dist, y: 0, z: dz / dist }, dist) >= dist - 0.5;
    if (!direct) {
      if ((u.repath -= dt) <= 0) { u.path = pathTo(nearestNode(car.pos.x, car.pos.z), nearestNode(target.x, target.z)); u.repath = 1.5; }
      while (u.path.length && Math.hypot(nodePos(...u.path[0]).x - car.pos.x, nodePos(...u.path[0]).z - car.pos.z) < 11) u.path.shift();
      if (u.path.length) goal = nodePos(...u.path[0]);
    }
    const gx = goal.x - car.pos.x, gz = goal.z - car.pos.z, gd = Math.hypot(gx, gz);
    const diff = wrap(Math.atan2(gx, gz) - car.heading);
    const sp = car.speed;
    let throttle = 1, brake = 0, steer = Math.max(-1, Math.min(1, diff * 2.2));
    // ease off for sharp corners and when about to reach a stationary player
    if (Math.abs(diff) > 0.7 && sp > 11) { throttle = 0; brake = 0.7; }
    const pSp = playerCar ? Math.abs(playerCar.speed) : 0;
    if (direct && dist < 9 && pSp < 3) { throttle = 0; brake = sp > 1 ? 1 : 0; }
    const vmax = car.spec.maxSpeed * u.skill * (0.7 + this.level * 0.06);
    if (sp > vmax) throttle = 0;
    // unstick: reverse with opposite lock
    if (u.reverse > 0) { u.reverse -= dt; throttle = 0; brake = 1; steer = -Math.sign(diff || 1); }
    else if (throttle > 0 && Math.abs(sp) < 1) { if ((u.stuck += dt) > 1.4) { u.reverse = 1.3; u.stuck = 0; } }
    else u.stuck = 0;
    if (gd < 3 && !direct) throttle = 0.5;
    car.update(dt, { throttle, brake, steer, handbrake: 0 }, this.col);
  }
}
