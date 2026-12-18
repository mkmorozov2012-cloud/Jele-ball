import * as THREE from 'three';
import * as T from './textures.js';

// Shared city materials. `night` materials get emissiveIntensity driven by the day cycle,
// `wet` ones lose roughness when it rains.
export function createMaterials() {
  const m = {};
  const night = [], wet = [];
  const facadeKinds = { glass: [0.15, 0.75], office: [0.6, 0.1], brick: [0.9, 0], plaster: [0.85, 0], pastel: [0.85, 0], villa: [0.7, 0], metal: [0.55, 0.45] };
  for (const [kind, [rough, metal]] of Object.entries(facadeKinds)) {
    for (let v = 0; v < 3; v++) {
      const tints = { pastel: ['#f3e7c8', '#cfe0d6', '#e8cfc4'], villa: [null, '#f4efe6', '#ece6da'], metal: [null, '#8fa3b3', '#c8c8c8'], plaster: [null, '#f0d8c8', '#e4e0d0'] };
      const t = T.facade(kind, 100 + v * 17 + kind.length, tints[kind]?.[v] ?? null);
      const photo = kind === 'glass' ? T.photoFacade() : null;
      if (photo) { // walls use 16x14 m UV tiles; rescale to the photo's 20 m tile
        photo.repeat.set(T.FACADE_W / T.FACADE_PHOTO, T.FACADE_H / T.FACADE_PHOTO);
        photo.offset.set(v * 0.33, 0);
      }
      const mat = photo
        ? new THREE.MeshStandardMaterial({ map: photo, emissiveMap: photo, emissive: '#5c5040', emissiveIntensity: 0, roughness: 0.12, metalness: 0.35 })
        : new THREE.MeshStandardMaterial({ map: t.map, emissiveMap: t.emissiveMap, emissive: 0xffffff, emissiveIntensity: 0, normalMap: t.normalMap,
            roughnessMap: t.armMap, metalnessMap: t.armMap, aoMap: t.armMap, aoMapIntensity: 0.7, roughness: 1, metalness: 1 });
      if (kind === 'glass' && v === 2) mat.color.set('#dfe6ea');
      m[kind + v] = mat; night.push(mat);
    }
  }
  const std = (o) => new THREE.MeshStandardMaterial(o);
  m.roof = std({ map: T.roofTexture(), roughness: 0.95 });
  m.trim = std({ color: '#cfcac0', roughness: 0.8 });
  // PBR scan material; `repeat` = texture tiles per builder UV unit (builder UVs are in 8 m or 4 m units).
  const pbr = (name, repeat, fallback, extra = {}) => {
    const t = T.scan(name, repeat);
    if (!t.map) return std({ map: fallback, roughness: 0.9, ...extra });
    return std({ map: t.map, normalMap: t.normalMap, roughnessMap: t.armMap, aoMap: t.armMap, roughness: 1, ...extra });
  };
  const asph = (repU, repV) => { const t = T.scan('asphalt_05', 1, false); if (t.normalMap) t.normalMap.repeat.set(repU, repV); if (t.armMap) t.armMap.repeat.set(repU, repV); return { normalMap: t.normalMap, roughnessMap: t.armMap, roughness: t.armMap ? 1 : 0.9 }; };
  m.sidewalk = pbr('concrete_pavement', 8 / 3, T.concreteTiles(3)); wet.push(m.sidewalk);
  m.plaza = pbr('concrete_pavement', 8 / 3, T.concreteTiles(4, '#b7b2a8'), { color: '#d8d4cc' }); wet.push(m.plaza);
  m.concrete = pbr('concrete_floor_02', 2, T.concreteTiles(6, '#8d8b86'));
  m.asphalt = std({ map: T.asphaltTexture(), ...asph(2, 2) }); wet.push(m.asphalt);
  m.grass = pbr('leafy_grass', 3, T.grassTexture(), { roughness: 1 });
  m.lawn = pbr('leafy_grass', 2, T.grassTexture(8), { color: '#c8e8b0', roughness: 1 });
  m.path = std({ map: T.concreteTiles(12, '#c2b49a'), roughness: 1 });
  m.water = std({ color: '#2a5f78', roughness: 0.05, metalness: 0.4 });
  m.pool = std({ color: '#3fb6d8', roughness: 0.05, metalness: 0.2, emissive: '#0a4050', emissiveIntensity: 0.4 });
  m.hedge = std({ color: '#2f5a26', roughness: 1 });
  m.paint = std({ color: '#e8e8e2', roughness: 0.8 });
  m.tank = std({ color: '#c9ccce', roughness: 0.35, metalness: 0.6 });
  m.rust = std({ color: '#8a5a3c', roughness: 0.8, metalness: 0.3 });
  m.contRed = std({ color: '#a8352a', roughness: 0.7, metalness: 0.3 });
  m.contBlue = std({ color: '#2a4f8a', roughness: 0.7, metalness: 0.3 });
  m.contGreen = std({ color: '#3f7a3a', roughness: 0.7, metalness: 0.3 });
  m.canopy = std({ color: '#f2f2f2', roughness: 0.5, emissive: '#fff4dd', emissiveIntensity: 0 }); night.push(m.canopy);
  m.red = std({ color: '#c8281e', roughness: 0.5 });
  m.win = std({ color: '#1b2630', roughness: 0.08, metalness: 0.7 });
  m.stone = std({ color: '#d9d2c3', roughness: 0.75 });
  m.marble = std({ color: '#ece8e0', roughness: 0.18, metalness: 0.05 });
  m.wood = std({ color: '#5a3a24', roughness: 0.55 });
  m.brass = std({ color: '#b08d45', roughness: 0.3, metalness: 0.9 });
  m.ceilLight = std({ color: '#ffffff', emissive: '#fff3dc', emissiveIntensity: 1.6 });
  m.beacon = std({ color: '#401010', emissive: '#ff2010', emissiveIntensity: 0 }); night.push(m.beacon); // aviation lights
  m.awning = [std({ color: '#2d6a4f' }), std({ color: '#9d2b2b' }), std({ color: '#1d3557' }), std({ color: '#e09f3e' })];
  m.roadLine = T.roadTexture(2, 16);
  m.road = std({ map: m.roadLine, ...asph(4, 2) }); wet.push(m.road);
  m.highway = std({ map: T.roadTexture(3, 24, 21), ...asph(6, 2.5) }); wet.push(m.highway);
  m.intersection = std({ map: T.intersectionTexture(), ...asph(4, 4) }); wet.push(m.intersection);
  // Road decks sit a few cm above the terrain: pull them forward in depth so they never z-fight.
  for (const r of [m.road, m.highway, m.intersection]) Object.assign(r, { polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -4 });
  m.night = night; m.wet = wet;
  return m;
}
