import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

// Street props (CC0 Poly Haven models decimated by tools/blender/decimate_props.py), one InstancedMesh per material.
const MODELS = { hydrant: 'fire_hydrant', trash: 'metal_trash_can', utility: 'utility_box_01', planter: 'planter_box_01', parkLamp: 'street_lamp_01',
  bench: 'painted_wooden_bench', cafe: 'outdoor_table_chair_set_01', plant: 'potted_plant_02', bag: 'trashbag', barrier: 'concrete_road_barrier' };

async function loadMerged(loader, name) {
  const gltf = await loader.loadAsync(`${import.meta.env.BASE_URL}assets/props/${name}.glb`);
  gltf.scene.updateMatrixWorld(true);
  const byMat = new Map();
  gltf.scene.traverse((o) => {
    if (!o.isMesh) return;
    const g = o.geometry.clone().applyMatrix4(o.matrixWorld);
    for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(k)) g.deleteAttribute(k);
    if (!byMat.has(o.material)) byMat.set(o.material, []);
    byMat.get(o.material).push(g.index ? g.toNonIndexed() : g);
  });
  return [...byMat].map(([mat, geos]) => ({ mat, geo: mergeGeometries(geos) }));
}

export async function addProps(scene, spots, lampNightMats) {
  const loader = new GLTFLoader();
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), up = new THREE.Vector3(0, 1, 0), one = new THREE.Vector3(1, 1, 1);
  await Promise.all(Object.entries(MODELS).map(async ([kind, file]) => {
    const list = spots[kind];
    if (!list?.length) return;
    let parts;
    try { parts = await loadMerged(loader, file); } catch (e) { console.warn('prop failed', file, e); return; }
    for (const { mat, geo } of parts) {
      if (kind === 'parkLamp' && /glass|light|bulb|lamp/i.test(mat.name)) { // glow at night
        mat.emissive = new THREE.Color('#ffd9a0'); mat.emissiveIntensity = 0; lampNightMats.push(mat);
      }
      const im = new THREE.InstancedMesh(geo, mat, list.length);
      list.forEach((s, i) => im.setMatrixAt(i, m.compose(new THREE.Vector3(s.x, s.y, s.z), q.setFromAxisAngle(up, s.rot || 0), one)));
      if (mat.alphaTest > 0 || mat.transparent) { mat.side = THREE.DoubleSide; mat.transparent = false; mat.alphaTest = 0.5; } // leaves
      im.castShadow = im.receiveShadow = true;
      im.computeBoundingSphere();
      scene.add(im);
    }
  }));
}
