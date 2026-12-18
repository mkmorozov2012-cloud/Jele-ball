import * as THREE from 'three';
import { CAR_TYPES, createCarMesh } from './carModels.js';
import { groundY } from '../world/city.js';
import { WATER_Y } from '../world/region.js';

let nextId = 1;

// Arcade "bicycle model" car: longitudinal drive + lateral tyre grip, collisions as two circles.
export class Vehicle {
  constructor(scene, type, color, x, z, heading) {
    this.id = nextId++;
    this.type = type;
    this.spec = CAR_TYPES[type];
    this.color = color;
    const m = createCarMesh(type, color);
    Object.assign(this, { mesh: m.group, body: m.body, wheels: m.wheels, lights: m.lights, lod: m.lod });
    this.far = false;
    this.health = 100; // engine: <50 smokes, <25 limps, 0 catches fire and explodes
    this.wrecked = false;
    scene.add(this.mesh);
    this.pos = new THREE.Vector3(x, groundY(x, z), z);
    this.heading = heading;
    this.vel = new THREE.Vector2(0, 0); // world x,z
    this.steer = 0;
    this.wheelSpin = 0;
    this.roll = 0; this.pitch = 0;
    this.driver = null;
    this.radius = this.spec.W / 2;
    this.lastImpact = 0;
    this.headlightsOn = false;
    this.sync();
  }

  // Swap to the low-detail mesh at distance.
  setFar(far) {
    if (!this.lod || far === this.far) return;
    this.far = far;
    this.lod.visible = far; this.body.visible = !far;
    for (const w of this.wheels) w.pivot.visible = !far;
  }

  damage(v) {
    if (v > 4 && !this.wrecked) this.health = Math.max(0, this.health - (v - 4) * 2.6);
  }

  get forward() { return new THREE.Vector2(Math.sin(this.heading), Math.cos(this.heading)); }
  get speed() { return this.vel.dot(this.forward); } // signed, m/s

  // Collision circles centres (front, back).
  circles() {
    const off = this.spec.L / 2 - this.radius;
    const fx = Math.sin(this.heading) * off, fz = Math.cos(this.heading) * off;
    return [{ x: this.pos.x + fx, z: this.pos.z + fz }, { x: this.pos.x - fx, z: this.pos.z - fz }];
  }

  update(dt, ctl, col) {
    const s = this.spec;
    const fwd = this.forward, right = new THREE.Vector2(-fwd.y, fwd.x); // at heading 0: fwd +z, right -x
    let vf = this.vel.dot(fwd), vl = this.vel.dot(right);
    if (this.drowned) { vf *= 1 - Math.min(1, dt * 1.5); vl *= 1 - Math.min(1, dt * 1.5); } // water drag
    const dead = this.health <= 0 || this.wrecked;
    const throttle = ctl && !dead ? ctl.throttle * (this.health < 25 ? 0.55 : 1) : 0, brake = ctl ? ctl.brake : 0, hand = ctl ? ctl.handbrake : (this.driver ? 0 : 1);

    if (throttle > 0) vf += s.accel * throttle * Math.max(0, 1 - vf / s.maxSpeed) * dt * (vf < 0 ? 2.5 : 1);
    if (brake > 0) {
      if (vf > 0.5) vf = Math.max(0, vf - s.brake * brake * dt);
      else vf = Math.max(-s.maxSpeed * 0.3, vf - s.accel * 0.6 * brake * dt);
    }
    // Rolling resistance + aero drag; parked/handbrake cars stop quickly.
    vf -= vf * (0.15 + Math.abs(vf) * 0.004) * dt;
    if (!throttle && !brake) vf -= Math.sign(vf) * Math.min(Math.abs(vf), 1.2 * dt);
    if (hand) vf -= Math.sign(vf) * Math.min(Math.abs(vf), 7 * dt);

    // Lateral grip: handbrake lets the rear slide.
    const grip = s.grip * (hand && Math.abs(vf) > 3 ? 0.25 : 1);
    vl *= Math.exp(-grip * dt);

    // Steering: less lock at high speed.
    const target = (ctl ? ctl.steer : 0) * s.steer * (1 - 0.65 * Math.min(1, Math.abs(vf) / s.maxSpeed));
    this.steer += (target - this.steer) * Math.min(1, dt * 6);
    const wheelbase = s.L * 0.6;
    let yaw = (vf / wheelbase) * Math.tan(this.steer);
    if (hand && Math.abs(vf) > 3) yaw *= 1.35;
    this.heading += yaw * dt;

    const nf = this.forward, nr = new THREE.Vector2(-nf.y, nf.x);
    this.vel.set(nf.x * vf + nr.x * vl, nf.y * vf + nr.y * vl);
    this.pos.x += this.vel.x * dt;
    this.pos.z += this.vel.y * dt;

    this.collideStatic(col);
    const gy = groundY(this.pos.x, this.pos.z);
    this.pos.y += (gy - this.pos.y) * Math.min(1, dt * (this.drowned ? 0.6 : 12)); // sinks slowly
    if (gy < WATER_Y - 1.1 && this.pos.y < WATER_Y - 0.4) { this.drowned = true; this.health = 0; }

    // Visual body motion.
    const accelF = (vf - (this._lastVf ?? vf)) / Math.max(dt, 1e-3);
    this._lastVf = vf;
    this.pitch += (THREE.MathUtils.clamp(-accelF * 0.004, -0.05, 0.05) - this.pitch) * Math.min(1, dt * 5);
    this.roll += (THREE.MathUtils.clamp(-yaw * vf * 0.0045, -0.07, 0.07) - this.roll) * Math.min(1, dt * 5);
    this.wheelSpin += (vf / s.wheelR) * dt;
    this.sync();
  }

  collideStatic(col) {
    this.lastImpact = 0;
    const cs = this.circles();
    for (const c of cs) {
      const p = { x: c.x, z: c.z };
      const n = col.resolveCircle(p, this.radius, this.pos.y + 0.3);
      if (!n) continue;
      this.pos.x += p.x - c.x; this.pos.z += p.z - c.z;
      const vn = this.vel.x * n.x + this.vel.y * n.z;
      if (vn < 0) {
        this.vel.x -= 1.3 * vn * n.x; this.vel.y -= 1.3 * vn * n.z;
        this.vel.multiplyScalar(0.8);
        this.lastImpact = Math.max(this.lastImpact, -vn);
      }
    }
    this.damage(this.lastImpact);
  }

  sync() {
    this.mesh.position.copy(this.pos);
    this.mesh.rotation.y = this.heading;
    this.body.rotation.set(this.pitch, 0, this.roll);
    for (const w of this.wheels) {
      w.spin.rotation.x = this.wheelSpin;
      if (w.front) w.pivot.rotation.y = this.steer;
    }
  }

  setLights(on, braking, time) {
    this.lights.head.emissiveIntensity = on ? 3 : 0.04;
    this.lights.tail.emissiveIntensity = braking ? 3 : on ? 1.2 : 0.4;
    if (this.lights.bar) {
      const phase = Math.floor(time * 6) % 2;
      this.lights.bar.red.emissiveIntensity = this.siren && phase ? 6 : 0;
      this.lights.bar.blue.emissiveIntensity = this.siren && !phase ? 6 : 0;
    }
  }

  // Seat position in world space (left-hand drive).
  seatWorld(out = new THREE.Vector3()) {
    out.set(0.38, this.spec.H * 0.78, -0.15).applyAxisAngle(new THREE.Vector3(0, 1, 0), this.heading);
    return out.add(this.pos);
  }

  // Exit point on the driver's side.
  exitPoint() {
    const side = this.spec.W / 2 + 0.7;
    return new THREE.Vector3(this.pos.x + Math.cos(this.heading) * side, this.pos.y, this.pos.z - Math.sin(this.heading) * side);
  }
}

// Pairwise car-car collisions with mass-weighted impulses. Returns the strongest impact speed for the given car.
export function collideVehicles(cars, focus) {
  let impact = 0;
  for (let i = 0; i < cars.length; i++) {
    const a = cars[i];
    for (let j = i + 1; j < cars.length; j++) {
      const b = cars[j];
      if (Math.abs(a.pos.x - b.pos.x) > 7 || Math.abs(a.pos.z - b.pos.z) > 7) continue;
      if (a.vel.lengthSq() < 0.01 && b.vel.lengthSq() < 0.01) continue;
      for (const ca of a.circles()) for (const cb of b.circles()) {
        const dx = cb.x - ca.x, dz = cb.z - ca.z, rr = a.radius + b.radius;
        const d2 = dx * dx + dz * dz;
        if (d2 >= rr * rr || d2 === 0) continue;
        const d = Math.sqrt(d2), nx = dx / d, nz = dz / d, pen = rr - d;
        const ia = 1 / a.spec.mass, ib = 1 / b.spec.mass, sum = ia + ib;
        a.pos.x -= nx * pen * ia / sum; a.pos.z -= nz * pen * ia / sum;
        b.pos.x += nx * pen * ib / sum; b.pos.z += nz * pen * ib / sum;
        const rel = (b.vel.x - a.vel.x) * nx + (b.vel.y - a.vel.y) * nz;
        if (rel < 0) {
          const jImp = (-(1.3) * rel) / sum;
          a.vel.x -= nx * jImp * ia; a.vel.y -= nz * jImp * ia;
          b.vel.x += nx * jImp * ib; b.vel.y += nz * jImp * ib;
          // Off-centre hits spin the car a little.
          a.heading += (Math.random() - 0.5) * Math.min(0.3, -rel * 0.01);
          b.heading += (Math.random() - 0.5) * Math.min(0.3, -rel * 0.01);
          a.damage(-rel * 0.8); b.damage(-rel * 0.8);
          if (-rel > 3) { a.bump = Math.max(a.bump || 0, -rel); b.bump = Math.max(b.bump || 0, -rel); a.hitBy = b; b.hitBy = a; }
          if (a === focus || b === focus) impact = Math.max(impact, -rel);
        }
      }
    }
  }
  return impact;
}
