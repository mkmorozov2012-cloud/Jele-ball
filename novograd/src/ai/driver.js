import { nodePos, nearestNode, DIRS, inGrid } from '../world/roadGraph.js';

const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

// Physics-driven AI driver: steers a Vehicle towards a goal, eases off for corners, unsticks itself.
export class Driver {
  constructor(car) { this.car = car; this.stuck = 0; this.reverse = 0; this.node = null; this.prev = null; }

  // opts: { vmax, stop } — stop: brake to a halt when within 9 m of the goal
  drive(dt, goal, col, { vmax = this.car.spec.maxSpeed, stop = false } = {}) {
    const car = this.car;
    const gx = goal.x - car.pos.x, gz = goal.z - car.pos.z, gd = Math.hypot(gx, gz);
    const diff = wrap(Math.atan2(gx, gz) - car.heading);
    const sp = car.speed;
    let throttle = 1, brake = 0, steer = Math.max(-1, Math.min(1, diff * 2.2));
    if (Math.abs(diff) > 0.7 && sp > 11) { throttle = 0; brake = 0.7; }
    if (sp > vmax) throttle = 0;
    if (stop && gd < 9) { throttle = 0; brake = sp > 1 ? 1 : 0; }
    if (this.reverse > 0) { this.reverse -= dt; throttle = 0; brake = 1; steer = -Math.sign(diff || 1); }
    else if (throttle > 0 && Math.abs(sp) < 1) { if ((this.stuck += dt) > 1.4) { this.reverse = 1.3; this.stuck = 0; } }
    else this.stuck = 0;
    car.update(dt, { throttle, brake, steer, handbrake: 0 }, col);
  }

  // Drive from intersection to intersection, preferring ones far from `threat` (null = wander).
  flee(dt, threat, col, vmax) {
    const car = this.car;
    const here = this.node && nodePos(...this.node);
    if (!this.node || Math.hypot(here.x - car.pos.x, here.z - car.pos.z) < 12) {
      const f = car.forward;
      const cur = this.node || nearestNode(car.pos.x + f.x * 45, car.pos.z + f.y * 45);
      if (!this.node) { this.node = cur; } else {
        let best = null, bs = -Infinity;
        for (const d of DIRS) {
          const n = [cur[0] + d[0], cur[1] + d[1]];
          if (!inGrid(n[0], n[1]) || (this.prev && n[0] === this.prev[0] && n[1] === this.prev[1])) continue;
          const p = nodePos(...n);
          const sc = (threat ? Math.hypot(p.x - threat.x, p.z - threat.z) : 0) + Math.random() * 70;
          if (sc > bs) { bs = sc; best = n; }
        }
        this.prev = cur; this.node = best || this.prev;
      }
    }
    this.drive(dt, nodePos(...this.node), col, { vmax });
  }
}
