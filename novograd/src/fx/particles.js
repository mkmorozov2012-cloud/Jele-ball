import * as THREE from 'three';

const MAX = 600;

// One draw call for all smoke/fire/sparks: GPU points with per-particle size, colour and alpha.
export class Particles {
  constructor(scene) {
    this.pos = new Float32Array(MAX * 3); this.col = new Float32Array(MAX * 3);
    this.size = new Float32Array(MAX); this.alpha = new Float32Array(MAX);
    this.vel = new Float32Array(MAX * 3); this.life = new Float32Array(MAX); this.max = new Float32Array(MAX); this.grow = new Float32Array(MAX); this.add = new Uint8Array(MAX);
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3));
    g.setAttribute('color', new THREE.BufferAttribute(this.col, 3));
    g.setAttribute('size', new THREE.BufferAttribute(this.size, 1));
    g.setAttribute('alpha', new THREE.BufferAttribute(this.alpha, 1));
    this.geo = g;
    const mat = new THREE.ShaderMaterial({
      transparent: true, depthWrite: false,
      uniforms: { scale: { value: 600 } },
      vertexShader: `attribute float size; attribute float alpha; attribute vec3 color; varying float vA; varying vec3 vC; uniform float scale;
        void main(){ vA = alpha; vC = color; vec4 mv = modelViewMatrix * vec4(position, 1.0); gl_PointSize = size * scale / -mv.z; gl_Position = projectionMatrix * mv; }`,
      fragmentShader: `varying float vA; varying vec3 vC;
        void main(){ float d = length(gl_PointCoord - 0.5); if (d > 0.5) discard; gl_FragColor = vec4(vC, vA * smoothstep(0.5, 0.1, d)); }`,
    });
    this.points = new THREE.Points(g, mat);
    this.points.frustumCulled = false;
    scene.add(this.points);
    this.n = 0;
  }

  // kind: 'smoke' | 'black' | 'fire' | 'spark' | 'blood' | 'dust'
  emit(x, y, z, kind, count = 1) {
    for (let k = 0; k < count; k++) {
      const i = this.n; this.n = (this.n + 1) % MAX;
      const r = () => Math.random() - 0.5;
      this.pos.set([x + r() * 0.4, y, z + r() * 0.4], i * 3);
      const fire = kind === 'fire', spark = kind === 'spark' || kind === 'blood';
      this.vel.set(spark ? [r() * 8, Math.random() * 5, r() * 8] : [r() * 0.6, fire ? 2.2 : 1.4, r() * 0.6], i * 3);
      const c = kind === 'blood' ? [0.35, 0.02, 0.02] : kind === 'dust' ? [0.6, 0.57, 0.5] : kind === 'black' ? [0.08, 0.08, 0.08] : kind === 'smoke' ? [0.75, 0.75, 0.75] : fire ? [1.6, 0.6 + Math.random() * 0.3, 0.1] : [2, 1.4, 0.5];
      this.col.set(c, i * 3);
      this.max[i] = this.life[i] = spark ? 0.5 : fire ? 0.6 : 2.4;
      this.size[i] = spark ? 0.15 : fire ? 0.9 : 0.8;
      this.grow[i] = spark ? 0 : fire ? -0.6 : 1.4;
      this.add[i] = fire || kind === 'spark' ? 1 : 0;
      if (kind === 'blood') { this.size[i] = 0.12; this.max[i] = this.life[i] = 0.6; }
      if (kind === 'dust') { this.size[i] = 0.25; this.grow[i] = 1; this.max[i] = this.life[i] = 0.7; this.vel.set([r() * 1.5, 1, r() * 1.5], i * 3); }
    }
  }

  update(dt) {
    for (let i = 0; i < MAX; i++) {
      if (this.life[i] <= 0) { this.alpha[i] = 0; continue; }
      this.life[i] -= dt;
      const t = this.life[i] / this.max[i];
      this.pos[i * 3] += this.vel[i * 3] * dt; this.pos[i * 3 + 1] += this.vel[i * 3 + 1] * dt; this.pos[i * 3 + 2] += this.vel[i * 3 + 2] * dt;
      if (this.grow[i] === 0) this.vel[i * 3 + 1] -= 9.8 * dt;
      this.size[i] = Math.max(0.05, this.size[i] + this.grow[i] * dt);
      this.alpha[i] = this.add[i] ? t : Math.min(1, (1 - t) * 4) * t * 0.55;
    }
    for (const k of ['position', 'size', 'alpha', 'color']) this.geo.attributes[k].needsUpdate = true;
  }
}
