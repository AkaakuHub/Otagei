const add = (a, b) => a.map((value, index) => value + b[index]);
const rotateX = ([x, y, z], a) => [x, y * Math.cos(a) - z * Math.sin(a), y * Math.sin(a) + z * Math.cos(a)];
const rotateY = ([x, y, z], a) => [x * Math.cos(a) + z * Math.sin(a), y, z * Math.cos(a) - x * Math.sin(a)];
const rotateZ = ([x, y, z], a) => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a), z];

export function renderStage(canvas, pose) {
  const ratio = Math.min(devicePixelRatio || 1, 2);
  const width = Math.round(canvas.clientWidth * ratio);
  const height = Math.round(canvas.clientHeight * ratio);
  if (!width || !height) return;
  if (canvas.width !== width || canvas.height !== height) {
    canvas.width = width;
    canvas.height = height;
  }
  const context = canvas.getContext("2d");
  const unit = Math.min(width / 3.3, height / 2.4);
  const ground = [width / 2, height * 0.82];
  const project = point => {
    const [x, y, z] = rotateX(rotateY(point, -0.28), 0.18);
    const perspective = 3.5 / (3.5 - z);
    return [ground[0] + x * unit * perspective, ground[1] - y * unit * perspective, z];
  };
  const background = context.createLinearGradient(0, 0, 0, height);
  background.addColorStop(0, "#172833");
  background.addColorStop(1, "#10171d");
  context.fillStyle = background;
  context.fillRect(0, 0, width, height);
  context.lineCap = "round";
  for (let offset = -2; offset <= 2; offset += 0.5) {
    stroke(project([offset, 0, -2]), project([offset, 0, 2]), 0.006, "#45616b");
    stroke(project([-2, 0, offset]), project([2, 0, offset]), 0.006, "#45616b");
  }
  if (!pose) return;
  const parts = [];
  const body = ([x, y, z]) => add([0, 1.1, 0], rotateY([x, y, z], pose[0]));
  const line = (from, to, thickness, color, glow = false) => {
    const a = project(from);
    const b = project(to);
    parts.push({ a, b, thickness, color, glow, depth: (a[2] + b[2]) / 2 });
  };
  for (const side of [-1, 1]) {
    const x = side * 0.15;
    line([x, 0.08, 0], [x, 0.88, 0], 0.14, "#6586a1");
    line([x, 0.04, -0.05], [x, 0.04, 0.15], 0.09, "#cbdde3");
    const [lift, outward, bend] = pose.slice(side < 0 ? 1 : 4, side < 0 ? 4 : 7);
    const shoulder = [side * 0.23, 0.18, 0];
    const arm = point => body(add(shoulder, rotateX(rotateZ(point, outward), lift)));
    const forearm = point => arm(add([0, -0.30, 0], rotateX(point, bend)));
    line(body(shoulder), arm([0, -0.30, 0]), 0.115, "#88aac1");
    line(arm([0, -0.30, 0]), forearm([0, -0.26, 0]), 0.10, "#a6c4d4");
    line(forearm([0, -0.23, 0.075]), forearm([0, -0.44, 0.075]), 0.045,
      side < 0 ? "#85ffd9" : "#ff89c7", true);
  }
  line(body([0, -0.14, 0]), body([0, 0.11, 0]), 0.31, "#526f8a");
  line(body([0, 0.35, 0]), body([0, 0.36, 0]), 0.25, "#e2f1f4");
  for (const { a, b, thickness, color, glow } of parts.sort((x, y) => x.depth - y.depth)) {
    context.shadowColor = color;
    context.shadowBlur = glow ? 12 * ratio : 0;
    stroke(a, b, thickness, color);
  }
  context.shadowBlur = 0;

  function stroke(from, to, thickness, color) {
    context.beginPath();
    context.moveTo(from[0], from[1]);
    context.lineTo(to[0], to[1]);
    context.lineWidth = thickness * unit;
    context.strokeStyle = color;
    context.stroke();
  }
}
