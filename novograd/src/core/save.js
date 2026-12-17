const KEY = 'novograd_save_v1';
const SETTINGS = 'novograd_settings';

export const hasSave = () => !!localStorage.getItem(KEY);
export function writeSave(data) { localStorage.setItem(KEY, JSON.stringify({ ...data, savedAt: Date.now() })); }
export function readSave() {
  try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } // corrupt save -> treat as none
}
export const clearSave = () => localStorage.removeItem(KEY);
export function readSettings() {
  try { return { quality: 'medium', ...JSON.parse(localStorage.getItem(SETTINGS) || '{}') }; } catch { return { quality: 'medium' }; }
}
export const writeSettings = (s) => localStorage.setItem(SETTINGS, JSON.stringify(s));
