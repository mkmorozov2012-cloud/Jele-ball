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
      const t = T.facade(kind, 100 + v * 17 + kind.length);
      const photo = kind === 'glass' ? T.photoFacade() : null;
      if (photo) { // walls use 16x14 m UV tiles; rescale to the photo's 20 m tile
        photo.repeat.set(T.FACADE_W / T.FACADE_PHOTO, T.FACADE_H / T.FACADE_PHOTO);
        photo.offset.set(v * 0.33, 0);
      }
      const mat = new THREE.MeshStandardMaterial({ map: photo || t.map, emissiveMap: photo || t.emissiveMap, emissive: photo ? '#5c5040' : 0xffffff, emissiveIntensity: 0, roughness: photo ? 0.12 : rough, metalness: photo ? 0.35 : metal });
      if (kind === 'plaster' && v === 1) mat.color.set('#f0d8c8');
      if (kind === 'pastel' && v === 1) mat.color.set('#e8d2a6');
      if (kind === 'pastel' && v === 2) mat.color.set('#c9b6d6');
      if (kind === 'glass' && v === 2) mat.color.set('#dfe6ea');
      m[kind + v] = mat; night.push(mat);
    }
  }
  const std = (o) => new THREE.MeshStandardMaterial(o);
  m.roof = std({ map: T.roofTexture(), roughness: 0.95 });
  m.trim = std({ color: '#cfcac0', roughness: 0.8 });
  m.sidewalk = std({ map: T.concreteTiles(3), roughness: 0.9 }); wet.push(m.sidewalk);
  m.plaza = std({ map: T.concreteTiles(4, '#b7b2a8'), roughness: 0.85 }); wet.push(m.plaza);
  m.concrete = std({ map: T.concreteTiles(6, '#8d8b86'), roughness: 0.95 });
  m.asphalt = std({ map: T.asphaltTexture(), roughness: 0.9 }); wet.push(m.asphalt);
  m.grass = std({ map: T.grassTexture(), roughness: 1 });
  m.lawn = std({ map: T.grassTexture(8), color: '#b8e0a0', roughness: 1 });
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
  m.awning = [std({ color: '#2d6a4f' }), std({ color: '#9d2b2b' }), std({ color: '#1d3557' }), std({ color: '#e09f3e' })];
  m.roadLine = T.roadTexture(2, 16);
  m.road = std({ map: m.roadLine, roughness: 0.9 }); wet.push(m.road);
  m.highway = std({ map: T.roadTexture(3, 24, 21), roughness: 0.9 }); wet.push(m.highway);
  m.intersection = std({ map: T.intersectionTexture(), roughness: 0.9 }); wet.push(m.intersection);
  m.night = night; m.wet = wet;
  return m;
}
