import * as THREE from 'three';

const RESPAWN = 300; // seconds

// Cash packages hidden around the city; collected with E, they respawn after a while.
export class Pickups {
  constructor(scene, spots, rng) {
    const geo = new THREE.BoxGeometry(0.42, 0.16, 0.24);
    const mat = new THREE.MeshStandardMaterial({ color: '#3f8f46', emissive: '#2bd14a', emissiveIntensity: 0.5, roughness: 0.6 });
    const band = new THREE.MeshStandardMaterial({ color: '#f1e4b0' });
    this.items = spots.map((p, i) => {
      const g = new THREE.Group();
      const m = new THREE.Mesh(geo, mat); m.castShadow = true; g.add(m);
      const b = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.17, 0.25), band); g.add(b);
      g.position.copy(p).setY(p.y + 0.7);
      scene.add(g);
      return { id: i, mesh: g, base: g.position.y, amount: 50 + Math.floor(rng() * 10) * 25, timer: 0 };
    });
  }

  update(dt, t) {
    for (const it of this.items) {
      if (it.timer > 0) { it.timer -= dt; it.mesh.visible = it.timer <= 0; continue; }
      it.mesh.rotation.y += dt * 1.5;
      it.mesh.position.y = it.base + Math.sin(t * 2 + it.id) * 0.1;
    }
  }

  nearest(pos, maxDist = 2) {
    let best = null, bd = maxDist;
    for (const it of this.items) {
      if (it.timer > 0) continue;
      const d = Math.hypot(it.mesh.position.x - pos.x, it.mesh.position.z - pos.z);
      if (d < bd) { bd = d; best = it; }
    }
    return best;
  }

  collect(it) { it.timer = RESPAWN; it.mesh.visible = false; return it.amount; }
}
