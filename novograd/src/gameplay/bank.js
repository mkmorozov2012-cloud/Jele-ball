import * as THREE from 'three';
import { characterReady, createCharacter } from '../player/character.js';

const STAFF = { Jacket: '#2b3a55', Shirt: '#f4f4f4', Pants: '#1c1c22', Shoes: '#111111' };
const GUARD = { Jacket: '#2e2e2e', Shirt: '#9a9a9a', Pants: '#1e1e1e', Shoes: '#0d0d0d', Hair: '#1a1410' };
const ROB_TIME = 12;      // seconds the player must hold the hall
const COOLDOWN = 600;     // seconds before the bank can be robbed again

// Bank robbery: aim a gun inside the hall, hold it while the tellers fill the bag, get out.
// ctx: { scene, player, police, hud, money, combat, officers, rng }
export class Bank {
  constructor(ctx, info) {
    Object.assign(this, { ctx, info });
    this.state = 'idle'; this.timer = 0; this.progress = 0;
    this.staff = null; this.guard = null;
  }

  _spawnStaff() {
    const { scene, rng } = this.ctx;
    const skins = ['#e0b896', '#c99a7a', '#8d5e43', '#f1cfb0'];
    this.staff = this.info.tellers.map((p, i) => {
      const body = ['F1', 'M2', 'F3'][i];
      const r = createCharacter({ ...STAFF, Skin: rng.pick(skins), Hair: rng.pick(['#2a1c12', '#141010', '#6b4a2a']) }, body);
      r.root.position.set(p.x, 0.15, p.z); r.root.rotation.y = Math.PI; // face the customers (north)
      r.play('Idle'); r.mixer.update(rng() * 3);
      scene.add(r.root);
      return r;
    });
    const g = this.info.guard;
    this.guard = createCharacter({ ...GUARD, Skin: rng.pick(skins) }, 'M5', false);
    this.guard.root.position.set(g.x, 0.15, g.z); this.guard.root.rotation.y = Math.PI * 0.75;
    this.guard.play('Idle'); scene.add(this.guard.root);
  }

  inside(p) { const b = this.info; return p.x > b.x0 && p.x < b.x1 && p.z > b.z0 && p.z < b.z1; }

  markers() { return [{ x: this.info.door.x, z: this.info.door.z, color: this.state === 'idle' ? '#2ec4b6' : '#555', r: 8, label: '$' }]; }

  update(dt) {
    const { player, police, hud, money, combat, officers } = this.ctx;
    if (!this.staff) { if (characterReady()) this._spawnStaff(); else return; }
    const near = Math.hypot(player.pos.x - this.info.door.x, player.pos.z - this.info.door.z) < 90;
    if (near) { for (const r of this.staff) r.mixer.update(dt); if (this.guard) this.guard.mixer.update(dt); }
    const inside = !player.vehicle && this.inside(player.pos);

    if (this.state === 'idle') {
      if (inside && combat.current && player.aiming) this._start();
      else if (inside) return `Ограбление: прицельтесь в кассира (<b>ПКМ</b>)`;
    } else if (this.state === 'robbing') {
      if (!inside) { this._end(false); return ''; }
      this.progress += dt / ROB_TIME;
      if (this.progress >= 1) { this._end(true); return ''; }
      return `Кассиры собирают деньги: <b>${Math.floor(this.progress * 100)}%</b> — не выходите`;
    } else if ((this.timer -= dt) <= 0 && !near) this._reset(); // reopen when nobody is watching
    return '';
  }

  _start() {
    const { police, officers, player, hud } = this.ctx;
    this.state = 'robbing'; this.progress = 0;
    police.crime('robbery', 3, player.pos);
    for (const r of this.staff) r.play('Crouch');
    if (this.guard) { // the guard draws and becomes a hostile shooter
      const p = this.guard.root.position;
      officers.spawnAt(p.x, p.z, this.guard.root.rotation.y, GUARD);
      this.guard.root.removeFromParent(); this.guard = null;
    }
    hud.toast('Это ограбление! Сработала сигнализация', 2.5);
  }

  _end(ok) {
    const { money, hud, rng } = this.ctx;
    this.state = 'closed'; this.timer = ok ? COOLDOWN : 120;
    for (const r of this.staff) r.play('Idle');
    if (ok) { const sum = Math.round(rng.range(15000, 32000) / 100) * 100; money.add(sum, 'Ограбление банка'); hud.toast(`Добыча: <b>$${sum.toLocaleString('ru-RU')}</b>. Уходите от полиции!`, 4); }
    else hud.toast('Ограбление сорвано', 2.5);
  }

  _reset() {
    this.state = 'idle';
    if (!this.guard) {
      const g = this.info.guard;
      this.guard = createCharacter({ ...GUARD, Skin: '#c99a7a' }, 'M5', false);
      this.guard.root.position.set(g.x, 0.15, g.z); this.guard.root.rotation.y = Math.PI * 0.75;
      this.guard.play('Idle'); this.ctx.scene.add(this.guard.root);
    }
  }

  serialize() { return { state: this.state === 'robbing' ? 'idle' : this.state, timer: this.timer }; }
  load(s) { if (s?.state === 'closed') { this.state = 'closed'; this.timer = s.timer; } }
}
