import * as THREE from 'three';
import { characterReady, createCharacter } from '../player/character.js';
import { gunMesh, poseAim } from '../gameplay/weapons.js';
import { groundY } from '../world/city.js';

const UNIFORM = { Jacket: '#1b2a4a', Shirt: '#9fb6d8', Pants: '#141a26', Shoes: '#0d0d0d', Hair: '#1a1410' };
const _d = new THREE.Vector3();

// Police officers on foot: leave their car near a wanted player, close in and shoot.
export class Officers {
  constructor(scene, rng) {
    Object.assign(this, { scene, rng });
    this.list = [];
  }

  spawnFrom(car, n) {
    if (!characterReady()) return;
    for (let k = 0; k < n; k++) {
      const side = k ? -1 : 1, h = car.heading;
      const x = car.pos.x + Math.cos(h) * side * 1.6, z = car.pos.z - Math.sin(h) * side * 1.6;
      this.spawnAt(x, z, h);
    }
  }

  // One armed officer (or, with `colors`, a bank guard) standing at x,z.
  spawnAt(x, z, h, colors = UNIFORM) {
    if (!characterReady()) return;
    const r = createCharacter({ ...colors, Skin: this.rng.pick(['#c99a7a', '#e0b896', '#8d5e43', '#a8775a']) }, this.rng.pick(['M1', 'M2', 'M3', 'M5', 'F1']), false);
    const gun = gunMesh('pistol');
    this.scene.add(r.root, gun);
    this.list.push({ r, gun, x, z, y: groundY(x, z), h, hp: 100, cool: this.rng.range(0.8, 1.6), downT: 0 });
  }

  hurt(o, dmg, dir) {
    o.hp -= dmg;
    if (o.hp > 0) return;
    o.downT = 30; o.r.stop(); o.gun.visible = false;
    o.r.root.position.set(o.x + dir.x * 0.6, o.y + 0.12, o.z + dir.z * 0.6);
    o.r.root.rotation.set(-Math.PI / 2, Math.atan2(dir.x, dir.z), 0, 'YXZ');
  }

  // ctx: { player, col, police, audio, fx, hurtPlayer(dmg), flash }
  update(dt, ctx) {
    const { player, col, police } = ctx;
    for (const o of [...this.list]) {
      const dx = player.pos.x - o.x, dz = player.pos.z - o.z, dist = Math.hypot(dx, dz);
      if (o.hp <= 0) { if ((o.downT -= dt) < 0 || dist > 150) this._remove(o); continue; }
      if (dist > 180 || (police.level === 0 && (o.calm = (o.calm || 0) + dt) > 8)) { this._remove(o); continue; }
      const eye = { x: o.x, y: o.y + 1.6, z: o.z };
      const los = dist < 1 || col.raycast(eye, { x: dx / dist, y: 0, z: dz / dist }, dist) >= dist - 0.5;
      let speed = 0;
      if (police.level > 0 && (dist > 14 || !los)) { // close in
        speed = dist > 30 ? 5 : 3.2;
        o.x += (dx / dist) * speed * dt; o.z += (dz / dist) * speed * dt;
        const p = { x: o.x, z: o.z }; col.resolveCircle(p, 0.35, o.y); o.x = p.x; o.z = p.z;
      }
      o.y = groundY(o.x, o.z);
      o.h = Math.atan2(dx, dz);
      const r = o.r;
      r.root.position.set(o.x, o.y, o.z); r.root.rotation.set(0, o.h, 0);
      (speed > 3.5 ? r.play('Run') : speed > 0 ? r.play('Walk') : r.play('Idle', 0.3)).timeScale = speed > 3.5 ? speed / 4.2 : speed > 0 ? speed / 1.4 : 1;
      r.mixer.update(dt);
      // aim and shoot when they can see the player
      const armed = police.level > 0 && los && dist < 45;
      _d.set(dx, player.pos.y + 1.2 - (o.y + 1.4), dz).normalize();
      const hand = armed ? poseAim(r.root, _d) : r.root.getObjectByName('hand_r')?.getWorldPosition(new THREE.Vector3());
      if (hand) o.gun.position.copy(hand);
      if (armed) o.gun.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), _d);
      else o.gun.quaternion.setFromEuler(new THREE.Euler(Math.PI / 2, o.h, 0, 'YXZ'));
      if (armed && speed < 3.5 && (o.cool -= dt) <= 0) {
        o.cool = this.rng.range(0.55, 1.1);
        ctx.audio.shot('pistol', Math.max(0, dist - 5));
        const sp = player.vehicle ? Math.abs(player.vehicle.speed) : player.moveSpeed;
        const p = Math.max(0.06, Math.min(0.5, 0.55 - dist * 0.015 - sp * 0.03)) * (player.crouch ? 0.6 : 1);
        const muzzle = o.gun.localToWorld(new THREE.Vector3(0, 0.02, 0.2));
        const miss = Math.random() > p;
        const tgt = new THREE.Vector3(player.pos.x + (miss ? (Math.random() - 0.5) * 3 : 0), player.pos.y + 1.1 + (miss ? Math.random() : 0), player.pos.z + (miss ? (Math.random() - 0.5) * 3 : 0));
        ctx.tracer(muzzle, tgt);
        if (!miss) {
          if (player.vehicle) { player.vehicle.damage(7); if (Math.random() < 0.35) ctx.hurtPlayer(6); }
          else { ctx.hurtPlayer(9); ctx.fx.emit(tgt.x, tgt.y, tgt.z, 'blood', 5); }
        }
      }
    }
  }

  _remove(o) {
    o.r.root.removeFromParent(); o.gun.removeFromParent();
    this.list.splice(this.list.indexOf(o), 1);
  }
}
