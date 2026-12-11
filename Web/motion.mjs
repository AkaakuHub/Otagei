export async function loadCatalog() {
  const response = await fetch(new URL("../Sources/OtageiMotion/Resources/techniques.json", import.meta.url));
  if (!response.ok) throw new Error("技データを読み込めませんでした。");
  return indexCatalog(await response.json());
}

export function indexCatalog(data) {
  if (!Array.isArray(data) || data.length === 0) throw new Error("技データが空です。");
  const catalog = new Map();
  for (const { id, name, beats, keys } of data) {
    if (typeof id !== "string" || !id || catalog.has(id) || typeof name !== "string" ||
        !name || !Number.isFinite(beats) || beats <= 0 || !Array.isArray(keys) ||
        keys.length < 2 || keys[0].beat !== 0) throw new Error("技データの形式が不正です。");
    let previous = -Infinity;
    for (const { beat, pose } of keys) {
      if (!(beat > previous && beat < beats) || !Array.isArray(pose) ||
          pose.length !== 7 || !pose.every(Number.isFinite)) {
        throw new Error(`${name}の姿勢データの形式が不正です。`);
      }
      previous = beat;
    }
    catalog.set(id, { id, name, beats, keys });
  }
  return catalog;
}

export function validateSequence(catalog, value) {
  if (!value || !Number.isInteger(value.bpm) || value.bpm < 40 || value.bpm > 240 ||
      !Array.isArray(value.techniques) || value.techniques.length === 0 ||
      !value.techniques.every(id => catalog.has(id))) throw new Error("技連のBPMまたは技を確認してください。");
  return { bpm: value.bpm, techniques: [...value.techniques] };
}

export function makeTrack(catalog, sequence) {
  const { bpm, techniques } = validateSequence(catalog, sequence);
  const entries = techniques.map(id => catalog.get(id));
  const length = entries.reduce((total, entry) => total + entry.beats, 0);
  return seconds => {
    let beat = (Math.max(0, Number.isFinite(seconds) ? seconds : 0) % (length * 60 / bpm)) * bpm / 60;
    for (const [index, technique] of entries.entries()) {
      if (beat >= technique.beats && index < entries.length - 1) {
        beat -= technique.beats;
        continue;
      }
      const upper = technique.keys.findIndex(key => key.beat > beat);
      const next = entries[(index + 1) % entries.length];
      const left = upper < 0 ? technique.keys.at(-1) : technique.keys[upper - 1];
      const right = upper < 0 ? { beat: technique.beats, pose: next.keys[0].pose } : technique.keys[upper];
      const t = (beat - left.beat) / (right.beat - left.beat);
      const mix = t * t * (3 - 2 * t);
      return {
        name: technique.name,
        pose: left.pose.map((angle, joint) => (angle + (right.pose[joint] - angle) * mix) * Math.PI / 180),
      };
    }
  };
}
