// World layout constants (metres). City is an N x N grid of blocks centred on the origin.
export const BLOCK = 90;          // distance between road centre lines
export const ROAD = 16;           // road width
export const GRID = 10;           // blocks per side
export const HALF_CITY = (BLOCK * GRID) / 2; // 450
export const CURB = 0.15;         // sidewalk height
export const HIGHWAY = 620;       // ring highway half-size
export const HIGHWAY_W = 24;

export const DAY_LENGTH = 12 * 60; // seconds for a full 24h cycle

export const QUALITY = {
  low:    { shadows: false, shadowMap: 1024, pixelRatio: 0.75, far: 550,  trees: 0.4 },
  medium: { shadows: true,  shadowMap: 2048, pixelRatio: 1,    far: 850,  trees: 0.7 },
  high:   { shadows: true,  shadowMap: 4096, pixelRatio: 1.5,  far: 1300, trees: 1 },
};

// Grid line i (0..GRID) sits at this coordinate.
export const lineAt = (i) => -HALF_CITY + i * BLOCK;
