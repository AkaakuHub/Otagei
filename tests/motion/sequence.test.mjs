import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { indexCatalog, makeTrack, validateSequence } from "../../shared/motion/web.mjs";

const data = await readFile(new URL("../../shared/motion/Resources/techniques.json", import.meta.url), "utf8");
const catalog = indexCatalog(JSON.parse(data));
const radians = degrees => degrees * Math.PI / 180;

test("技連は拍数に従って技を切り替え、終端から先頭へ戻る", () => {
  const track = makeTrack(catalog, { bpm: 120, techniques: ["cross", "sweep", "sweep"] });
  assert.equal(track(0).name, "交差");
  assert.equal(track(1.999).name, "交差");
  assert.equal(track(2).name, "左右振り");
  assert.deepEqual(track(2), track(4));
  assert.deepEqual(track(0), track(6));
});

test("最後の拍は次の技の初期姿勢へ補間される", () => {
  const track = makeTrack(catalog, { bpm: 60, techniques: ["cross", "sweep"] });
  const last = catalog.get("cross").keys.at(-1).pose;
  const first = catalog.get("sweep").keys[0].pose;
  const middle = track(3.5).pose;
  assert.ok(middle.every((angle, i) => Math.abs(angle - radians((last[i] + first[i]) / 2)) < 1e-12));
  assert.deepEqual(track(4).pose, first.map(radians));
});

test("書き出した技連は順番と重複を保ち、未登録の技や範囲外のBPMを拒否する", () => {
  const preset = { bpm: 174, techniques: ["sweep", "cross", "sweep"] };
  assert.deepEqual(validateSequence(catalog, JSON.parse(JSON.stringify(preset))), preset);
  for (const invalid of [
    { ...preset, bpm: 0 },
    { ...preset, bpm: 120.5 },
    { ...preset, techniques: [] },
    { ...preset, techniques: ["missing"] },
  ]) {
    assert.throws(() => validateSequence(catalog, invalid));
  }
});
