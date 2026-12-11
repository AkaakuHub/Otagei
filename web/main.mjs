import { loadCatalog, makeTrack, validateSequence } from "../shared/motion/web.mjs";
import { renderStage } from "./stage.mjs";

const get = id => document.getElementById(id);
const canvas = get("stage");
const bpm = get("bpm");
const now = get("now");
const error = get("error");
const play = get("play");
const file = get("file");
const storageKey = "otagei.sequence";
let catalog, sequence, track, solo = null;
let playing = false;
let seconds = 0;
let previousTime;

function report(message = "") {
  error.textContent = message;
  error.hidden = !message;
}

function button(label, action, disabled = false) {
  const element = document.createElement("button");
  element.textContent = label;
  element.disabled = disabled;
  element.addEventListener("click", action);
  return element;
}

function rebuildSequence() {
  bpm.value = sequence.bpm;
  const rows = sequence.techniques.map((id, index, entries) => {
    const row = document.createElement("li");
    const title = document.createElement("span");
    title.textContent = catalog.get(id).name;
    const controls = document.createElement("div");
    controls.className = "actions";
    controls.append(
      button("上へ", () => move(index, -1), index === 0),
      button("下へ", () => move(index, 1), index === entries.length - 1),
      button("削除", () => update({ ...sequence, techniques: entries.filter((_, i) => i !== index) }), entries.length === 1),
    );
    row.append(title, controls);
    return row;
  });
  get("sequence").replaceChildren(...rows);
}

function update(next) {
  try {
    sequence = validateSequence(catalog, next);
    try {
      localStorage.setItem(storageKey, JSON.stringify(sequence));
      report();
    } catch {
      report("このブラウザに技連を保存できませんでした。");
    }
    rebuildSequence();
    prepare(solo);
  } catch (cause) {
    report(cause.message);
    bpm.value = sequence.bpm;
  }
}

function move(index, direction) {
  const techniques = [...sequence.techniques];
  const target = index + direction;
  [techniques[index], techniques[target]] = [techniques[target], techniques[index]];
  update({ ...sequence, techniques });
}

function prepare(id, start = playing) {
  solo = id;
  track = makeTrack(catalog, id === null ? sequence : { bpm: sequence.bpm, techniques: [id] });
  seconds = 0;
  previousTime = undefined;
  setPlaying(start);
}

function setPlaying(value) {
  playing = value;
  previousTime = undefined;
  play.textContent = playing ? "一時停止" : "再生";
}

function frame(timestamp) {
  if (playing && previousTime !== undefined) seconds += (timestamp - previousTime) / 1000;
  previousTime = playing ? timestamp : undefined;
  const current = track?.(seconds);
  if (now.value !== (current?.name ?? "")) now.value = current?.name ?? "";
  renderStage(canvas, current?.pose);
  requestAnimationFrame(frame);
}

try {
  catalog = await loadCatalog();
  sequence = { bpm: 120, techniques: [...catalog.keys()] };
  try {
    const saved = localStorage.getItem(storageKey);
    if (saved) sequence = validateSequence(catalog, JSON.parse(saved));
  } catch (cause) {
    report(cause.message);
  }
  get("count").value = `${catalog.size}技`;
  for (const technique of catalog.values()) {
    const row = document.createElement("li");
    const title = document.createElement("span");
    title.textContent = `${technique.name} · ${technique.beats}拍`;
    const actions = document.createElement("div");
    actions.className = "actions";
    actions.append(button("表示", () => prepare(technique.id, true)), button("技連へ追加", () => {
      update({ ...sequence, techniques: [...sequence.techniques, technique.id] });
    }));
    row.append(title, actions);
    get("catalog").append(row);
  }
  rebuildSequence();
  prepare(null, !matchMedia("(prefers-reduced-motion: reduce)").matches);
  play.disabled = false;
  get("reset").disabled = false;
  play.addEventListener("click", () => setPlaying(!playing));
  get("reset").addEventListener("click", () => prepare(solo));
  get("play-sequence").addEventListener("click", () => prepare(null, true));
  bpm.addEventListener("change", () => update({ ...sequence, bpm: bpm.valueAsNumber }));
  get("import").addEventListener("click", () => file.click());
  file.addEventListener("change", async () => {
    const input = file.files[0];
    file.value = "";
    if (!input) return;
    try { update(JSON.parse(await input.text())); }
    catch (cause) { report(cause.message); }
  });
  get("export").addEventListener("click", () => {
    const link = document.createElement("a");
    const url = URL.createObjectURL(new Blob([JSON.stringify(sequence, null, 2)], { type: "application/json" }));
    link.href = url;
    link.download = "otagei-sequence.json";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  });
  requestAnimationFrame(frame);
} catch (cause) {
  report(cause.message);
  for (const id of ["play-sequence", "import", "export", "bpm"]) get(id).disabled = true;
}
