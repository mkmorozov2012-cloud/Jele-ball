import * as THREE from 'three';
import { N, nodePos } from './roadGraph.js';
import { groundY } from './city.js';

const CYCLE = 32; // s: x-axis green 0-12, yellow 12-15, all red 15-16, z-axis green 16-28, yellow 28-31

// Traffic signals at every intersection; state() is what AI drivers obey.
export class TrafficLights {
  constructor(scene, col) {
    this.t = 0;
    const count = N * N * 4;
    const pole = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.07, 0.09, 4.4, 8).translate(0, 2.2, 0), new THREE.MeshStandardMaterial({ color: '#2a2d30', metalness: 0.7, roughness: 0.4 }), count);
    const head = new THREE.InstancedMesh(new THREE.BoxGeometry(0.34, 1.05, 0.26).translate(0, 3.75, 0.08), new THREE.MeshStandardMaterial({ color: '#1c1e20', roughness: 0.6 }), count);
    const lampGeo = new THREE.SphereGeometry(0.11, 10, 8);
    this.lamps = ['red', 'yellow', 'green'].map(() => new THREE.InstancedMesh(lampGeo, new THREE.MeshBasicMaterial({ toneMapped: false }), count));
    this.heads = []; // { i, j, axis }
    const m = new THREE.Matrix4(), q = new THREE.Quaternion(), up = new THREE.Vector3(0, 1, 0), one = new THREE.Vector3(1, 1, 1);
    let k = 0;
    for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
      const c = nodePos(i, j);
      // corner = near-right corner for each approach; head faces the approaching traffic
      for (const [sx, sz, rot, axis] of [[-1, -1, Math.PI, 'z'], [1, 1, 0, 'z'], [-1, 1, -Math.PI / 2, 'x'], [1, -1, Math.PI / 2, 'x']]) {
        const x = c.x + sx * 9.3, z = c.z + sz * 9.3, y = groundY(x, z);
        q.setFromAxisAngle(up, rot);
        m.compose(new THREE.Vector3(x, y, z), q, one);
        pole.setMatrixAt(k, m); head.setMatrixAt(k, m);
        const fwd = new THREE.Vector3(0, 0, 0.22).applyQuaternion(q);
        ['red', 'yellow', 'green'].forEach((_, li) => {
          m.compose(new THREE.Vector3(x + fwd.x, y + 4.07 - li * 0.32, z + fwd.z), q, one);
          this.lamps[li].setMatrixAt(k, m);
        });
        col.addCircle(x, z, 0.12, 4);
        this.heads.push({ i, j, axis });
        k++;
      }
    }
    for (const o of [pole, head, ...this.lamps]) { o.castShadow = o !== this.lamps[0] && o !== this.lamps[1] && o !== this.lamps[2]; o.computeBoundingSphere(); scene.add(o); }
    this._last = '';
    this.update(0);
  }

  phase(i, j) { return (this.t + ((i + j) % 4) * 4) % CYCLE; }

  // 'green' | 'yellow' | 'red' for traffic moving along `axis` ('x' or 'z') through node (i, j).
  state(i, j, axis) {
    const p = this.phase(i, j);
    const g0 = axis === 'x' ? 0 : 16;
    if (p >= g0 && p < g0 + 12) return 'green';
    if (p >= g0 + 12 && p < g0 + 15) return 'yellow';
    return 'red';
  }

  update(dt) {
    this.t += dt;
    const sig = Math.floor(this.t); // colours only change on whole seconds
    if (sig === this._last) return;
    this._last = sig;
    const on = [new THREE.Color(4, 0.2, 0.1), new THREE.Color(4, 2.6, 0.1), new THREE.Color(0.2, 4, 1)];
    const off = [new THREE.Color(0.12, 0.02, 0.02), new THREE.Color(0.12, 0.09, 0.02), new THREE.Color(0.02, 0.1, 0.04)];
    this.heads.forEach((h, k) => {
      const s = this.state(h.i, h.j, h.axis);
      const lit = s === 'red' ? 0 : s === 'yellow' ? 1 : 2;
      for (let li = 0; li < 3; li++) this.lamps[li].setColorAt(k, li === lit ? on[li] : off[li]);
    });
    for (const l of this.lamps) l.instanceColor.needsUpdate = true;
  }
}
