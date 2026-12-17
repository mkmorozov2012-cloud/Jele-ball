import * as THREE from 'three';

// Glowing ground rings + light columns marking interaction points.
const ringGeo = new THREE.RingGeometry(0.75, 1, 40).rotateX(-Math.PI / 2);
const colGeo = new THREE.CylinderGeometry(1, 1, 1, 24, 1, true).translate(0, 0.5, 0);

function columnMaterial(color) {
  const c = document.createElement('canvas'); c.width = 4; c.height = 64;
  const g = c.getContext('2d').createLinearGradient(0, 0, 0, 64);
  g.addColorStop(0, 'rgba(255,255,255,0)'); g.addColorStop(1, 'rgba(255,255,255,0.75)');
  const ctx = c.getContext('2d'); ctx.fillStyle = g; ctx.fillRect(0, 0, 4, 64);
  const t = new THREE.CanvasTexture(c);
  return new THREE.MeshBasicMaterial({ color, map: t, transparent: true, depthWrite: false, side: THREE.DoubleSide, toneMapped: false, blending: THREE.AdditiveBlending });
}

export class Beacon {
  constructor(scene, color, radius = 1.5, height = 2.5) {
    this.group = new THREE.Group();
    const ring = new THREE.Mesh(ringGeo, new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.85, depthWrite: false, toneMapped: false }));
    ring.position.y = 0.05;
    const col = new THREE.Mesh(colGeo, columnMaterial(color));
    this.group.add(ring, col);
    this.group.scale.set(radius, 1, radius);
    col.scale.y = height;
    this.ring = ring;
    this.radius = radius;
    this.color = color;
    scene.add(this.group);
  }
  set(x, y, z) { this.group.position.set(x, y, z); this.group.visible = true; return this; }
  hide() { this.group.visible = false; }
  update(t) { this.ring.rotation.y = t; this.ring.material.opacity = 0.6 + Math.sin(t * 4) * 0.25; }
  inside(p) { return this.group.visible && Math.hypot(p.x - this.group.position.x, p.z - this.group.position.z) < this.radius; }
}
