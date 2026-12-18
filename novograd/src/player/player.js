import * as THREE from 'three';
import { groundY } from '../world/city.js';
import { WATER_Y } from '../world/region.js';
import { characterReady, createCharacter } from './character.js';

const WALK = 2.6, RUN = 6.8, CROUCH = 1.4, JUMP = 5.2, GRAVITY = 18, RADIUS = 0.35;

// Jointed character built from capsules, animated procedurally (walk/run/crouch/jump/idle).
function buildModel() {
  const mat = (color, rough = 0.8) => new THREE.MeshStandardMaterial({ color, roughness: rough });
  const skin = mat('#c99a7a', 0.6), jacket = mat('#2b2f36', 0.55), shirt = mat('#9e2a2b'), jeans = mat('#34495e', 0.9), shoe = mat('#151515', 0.5), hair = mat('#1e1510', 1);
  const root = new THREE.Group();
  const part = (geo, m, parent, x = 0, y = 0, z = 0) => { const p = new THREE.Mesh(geo, m); p.position.set(x, y, z); p.castShadow = true; parent.add(p); return p; };
  const joint = (parent, x, y, z) => { const j = new THREE.Group(); j.position.set(x, y, z); parent.add(j); return j; };

  const hips = joint(root, 0, 0.95, 0);
  part(new THREE.CapsuleGeometry(0.16, 0.12, 4, 10), jeans, hips, 0, 0.02, 0).scale.set(1.15, 1, 0.8);
  const spine = joint(hips, 0, 0.1, 0);
  const torso = part(new THREE.CapsuleGeometry(0.19, 0.34, 4, 12), jacket, spine, 0, 0.3, 0);
  torso.scale.set(1.12, 1, 0.72);
  part(new THREE.BoxGeometry(0.16, 0.3, 0.05), shirt, spine, 0, 0.36, 0.13);
  const neck = joint(spine, 0, 0.62, 0);
  part(new THREE.CylinderGeometry(0.05, 0.06, 0.1, 8), skin, neck, 0, 0.03, 0);
  const head = joint(neck, 0, 0.17, 0);
  part(new THREE.SphereGeometry(0.115, 16, 12), skin, head).scale.set(0.9, 1.08, 1);
  part(new THREE.SphereGeometry(0.12, 12, 8, 0, Math.PI * 2, 0, Math.PI * 0.55), hair, head, 0, 0.02, -0.01);
  for (const s of [-1, 1]) part(new THREE.SphereGeometry(0.014, 6, 4), mat('#111'), head, s * 0.04, 0.02, 0.1);

  const limb = (parent, x, y, len, r, m) => {
    const j = joint(parent, x, y, 0);
    part(new THREE.CapsuleGeometry(r, len, 4, 8), m, j, 0, -len / 2 - r * 0.3, 0);
    return j;
  };
  const arms = [], legs = [];
  for (const s of [-1, 1]) {
    const sh = limb(spine, s * 0.25, 0.5, 0.24, 0.06, jacket);
    const el = limb(sh, 0, -0.3, 0.22, 0.05, jacket);
    part(new THREE.SphereGeometry(0.05, 8, 6), skin, el, 0, -0.3, 0.01);
    arms.push({ sh, el, s });
    const hip = limb(hips, s * 0.1, -0.02, 0.36, 0.085, jeans);
    const knee = limb(hip, 0, -0.44, 0.34, 0.07, jeans);
    part(new THREE.BoxGeometry(0.11, 0.08, 0.26), shoe, knee, 0, -0.44, 0.05);
    legs.push({ hip, knee, s });
  }
  return { root, hips, spine, head, neck, arms, legs };
}

export class Player {
  constructor(scene) {
    if (characterReady()) { // rigged Blender character with baked clips
      this.rig = createCharacter();
      this.mesh = this.rig.root;
      this.model = { head: this.rig.head || { visible: true } };
    } else {
      this.model = buildModel();
      this.mesh = this.model.root;
    }
    scene.add(this.mesh);
    this.pos = new THREE.Vector3(10, 0.15, 30);
    this.vel = new THREE.Vector3();
    this.facing = 0;
    this.grounded = true;
    this.crouch = false;
    this.phase = 0;
    this.moveSpeed = 0;
    this.health = 100;
    this.vehicle = null;
    this.stepDistance = 0;
  }

  get headHeight() { return this.crouch ? 1.15 : 1.62; }

  update(dt, input, camYaw, col, cars) {
    if (input.hit('KeyZ')) this.crouch = !this.crouch;
    const mx = input.axis('KeyA', 'KeyD'), mz = input.axis('KeyS', 'KeyW');
    const running = input.key('ShiftLeft') || input.key('ShiftRight');
    if (running && (mx || mz)) this.crouch = false;
    const speed = this.crouch ? CROUCH : running ? RUN : WALK;

    // Camera-relative movement: forward = (sin yaw, cos yaw), right = (-cos yaw, sin yaw).
    let dx = Math.sin(camYaw) * mz - Math.cos(camYaw) * mx, dz = Math.cos(camYaw) * mz + Math.sin(camYaw) * mx;
    const len = Math.hypot(dx, dz);
    const accel = this.grounded ? 12 : 3;
    if (len > 0) {
      dx /= len; dz /= len;
      this.vel.x += (dx * speed - this.vel.x) * Math.min(1, accel * dt);
      this.vel.z += (dz * speed - this.vel.z) * Math.min(1, accel * dt);
      const target = Math.atan2(dx, dz);
      let diff = target - this.facing;
      diff = Math.atan2(Math.sin(diff), Math.cos(diff));
      this.facing += diff * Math.min(1, dt * 12);
    } else {
      this.vel.x -= this.vel.x * Math.min(1, accel * dt);
      this.vel.z -= this.vel.z * Math.min(1, accel * dt);
    }

    if (input.hit('Space') && this.grounded && !this.crouch) { this.vel.y = JUMP; this.grounded = false; }
    this.vel.y -= GRAVITY * dt;
    this.pos.addScaledVector(this.vel, dt);

    let g = groundY(this.pos.x, this.pos.z);
    this.swimming = g < WATER_Y - 1.25;
    if (this.swimming) { // float with the head above the surface, slow strokes
      g = WATER_Y - 1.3;
      const sp = Math.hypot(this.vel.x, this.vel.z);
      if (sp > 2.2) { this.vel.x *= 2.2 / sp; this.vel.z *= 2.2 / sp; }
      if (this.vel.y > 0) this.vel.y = 0;
    }
    if (this.pos.y <= g) {
      if (!this.grounded && this.vel.y < -12) this.health -= (-this.vel.y - 12) * 6; // fall damage
      this.pos.y = g; this.vel.y = 0; this.grounded = true;
    } else if (this.grounded && this.vel.y <= 0 && this.pos.y - g < 0.3) { // step down a curb
      this.pos.y = g; this.vel.y = 0;
    } else this.grounded = false;

    col.resolveCircle(this.pos, RADIUS, this.pos.y);
    for (const car of cars) { // cars are solid
      if (Math.abs(car.pos.x - this.pos.x) > 5 || Math.abs(car.pos.z - this.pos.z) > 5) continue;
      for (const c of car.circles()) {
        const ddx = this.pos.x - c.x, ddz = this.pos.z - c.z, rr = car.radius + RADIUS, d = Math.hypot(ddx, ddz);
        if (d < rr && d > 0 && this.pos.y < car.pos.y + car.spec.H) { this.pos.x += (ddx / d) * (rr - d); this.pos.z += (ddz / d) * (rr - d); }
      }
    }

    this.moveSpeed = Math.hypot(this.vel.x, this.vel.z);
    this.stepDistance += this.grounded ? this.moveSpeed * dt : 0;
    this.animate(dt);
  }

  animate(dt) {
    if (this.rig) return this.animateRig(dt);
    const m = this.model, v = this.moveSpeed;
    this.mesh.position.copy(this.pos);
    this.mesh.rotation.y = this.facing;
    const run = THREE.MathUtils.clamp((v - WALK) / (RUN - WALK), 0, 1);
    this.phase += dt * (v > 0.1 ? 2.2 + v * 1.25 : 0);
    const amp = Math.min(1, v / WALK) * (0.55 + run * 0.35);
    const sw = Math.sin(this.phase);
    const crouchK = this.crouch ? 1 : 0;
    m._crouch = (m._crouch || 0) + (crouchK - (m._crouch || 0)) * Math.min(1, dt * 10);
    const c = m._crouch;

    m.hips.position.y = 0.95 - c * 0.38 + (v > 0.1 ? Math.abs(Math.cos(this.phase)) * 0.04 * (1 + run) : Math.sin(performance.now() * 0.002) * 0.006);
    m.spine.rotation.x = run * 0.25 + c * 0.35;
    for (const l of m.legs) {
      const s = l.s === 1 ? sw : -sw;
      l.hip.rotation.x = -s * amp - c * 1.1;
      l.knee.rotation.x = Math.max(0, Math.sin(this.phase + (l.s === 1 ? 0 : Math.PI) - 0.6)) * amp * 1.3 + c * 1.9;
      if (!this.grounded) { l.hip.rotation.x = -0.5 * (l.s === 1 ? 1 : 0.2); l.knee.rotation.x = 0.9; }
    }
    for (const a of m.arms) {
      const s = a.s === 1 ? -sw : sw;
      a.sh.rotation.x = -s * amp * 0.9 - c * 0.3;
      a.sh.rotation.z = a.s * (0.08 + run * 0.05);
      a.el.rotation.x = -(0.25 + run * 1.1 + amp * 0.2);
      if (!this.grounded) { a.sh.rotation.x = -1.2; a.sh.rotation.z = a.s * 0.4; }
    }
  }

  animateRig(dt) {
    const v = this.moveSpeed, r = this.rig;
    this.mesh.position.copy(this.pos);
    this.mesh.rotation.y = this.facing;
    let a;
    if (!this.grounded) a = r.play('Jump', 0.15);
    else if (this.crouch) { a = r.play('Crouch'); a.timeScale = v > 0.2 ? v / 0.9 : 0; }
    else if (v > WALK + 0.8) { a = r.play('Run'); a.timeScale = Math.min(1.6, v / 4.2); }
    else if (v > 0.3) { a = r.play('Walk'); a.timeScale = Math.min(2, v / 1.4); }
    else a = r.play('Idle', 0.3);
    r.mixer.update(dt);
  }

  // Seated pose while driving.
  sit(dt = 0) {
    if (this.rig) { this.rig.play('Sit', 0.1); this.rig.mixer.update(dt); return; }
    const m = this.model;
    m.hips.position.y = 0.5;
    m.spine.rotation.x = -0.1;
    for (const l of m.legs) { l.hip.rotation.x = -1.4; l.knee.rotation.x = 1.3; }
    for (const a of m.arms) { a.sh.rotation.x = -1.0; a.sh.rotation.z = a.s * -0.15; a.el.rotation.x = -0.5; }
  }
}
