// Rodustry: original file (GPL-3.0).
// The picture of what tools/play's client had on the screen (run.sh):
//   node picture.js widths <folder>          writes widths.json: how wide each letter is, for client.luau
//   node picture.js draw <folder> <png>      draws shown.json, and each other one that the script took beside it
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const WIDTH = 960;
const HEIGHT = 600;
const FONT = '"DejaVu Sans"';
// A TextLabel's size is its line's height, and CSS has the letters'.
const LINE = 1.2;

function measure([font, line]) {
  const context = document.createElement('canvas').getContext('2d');
  context.font = `${100 / line}px ${font}`;
  const widths = {};
  for (let code = 32; code < 0x250; code++) widths[code] = context.measureText(String.fromCharCode(code)).width;
  return widths;
}

// In the page. shown: client.luau's. files: the pictures as data, by the name that shown has for them.
async function draw([shown, files, WIDTH, HEIGHT, FONT, LINE]) {
  const images = {};
  for (const name in files) {
    const image = new Image();
    image.src = files[name];
    await image.decode();
    images[name] = image;
  }
  const canvasOf = (width, height) => {
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.ceil(width));
    canvas.height = Math.max(1, Math.ceil(height));
    return canvas;
  };
  // Those made as the game ran: their pixels, and the images drawn over them.
  for (const name in shown.images) {
    const { width, height, pixels, painted } = shown.images[name];
    const canvas = canvasOf(width, height);
    const context = canvas.getContext('2d');
    if (pixels) {
      const bytes = Uint8ClampedArray.from(atob(pixels), letter => letter.charCodeAt(0));
      context.putImageData(new ImageData(bytes, width, height), 0, 0);
    }
    context.imageSmoothingEnabled = false;
    for (const { image, from, size, to: [x, y, w, h, rotation] } of painted) {
      context.setTransform(1, 0, 0, 1, x, y);
      context.rotate((rotation * Math.PI) / 180);
      context.drawImage(images[image], ...from, ...size, -w / 2, -h / 2, w, h);
    }
    images[name] = canvas;
  }
  // Part of an image, in a color. A part of negative size is turned over, and none is the whole image.
  const tinted = (image, from, part, color) => {
    let [x, y] = from || [0, 0];
    let [width, height] = part || [0, 0];
    if (!width && !height) [x, y, width, height] = [0, 0, image.width, image.height];
    const [flipX, flipY] = [width < 0, height < 0];
    if (flipX) [x, width] = [x + width, -width];
    if (flipY) [y, height] = [y + height, -height];
    const canvas = canvasOf(width, height);
    const context = canvas.getContext('2d');
    context.translate(flipX ? canvas.width : 0, flipY ? canvas.height : 0);
    context.scale(flipX ? -1 : 1, flipY ? -1 : 1);
    const stamp = () =>
      context.drawImage(image, x, y, Math.max(width, 0.01), Math.max(height, 0.01), 0, 0, canvas.width, canvas.height);
    stamp();
    // This would add white to half clear pixels.
    if (`${color}` === '255,255,255') return canvas;
    context.globalCompositeOperation = 'multiply';
    context.fillStyle = `rgb(${color})`;
    context.fillRect(0, 0, canvas.width, canvas.height);
    context.globalCompositeOperation = 'destination-in';
    stamp();
    return canvas;
  };

  // An image that repeats, tile of the whole at a time.
  const tiled = (picture, tile, width, height) => {
    const canvas = canvasOf(width, height);
    const context = canvas.getContext('2d');
    context.imageSmoothingEnabled = false;
    const [w, h] = [tile[0] * width, tile[1] * height];
    for (let y = 0; y < height; y += h) for (let x = 0; x < width; x += w) context.drawImage(picture, x, y, w, h);
    return canvas;
  };

  document.body.style.cssText = `margin:0;position:relative;width:${WIDTH}px;height:${HEIGHT}px;overflow:hidden`;
  const world = canvasOf(WIDTH, HEIGHT);
  world.style.cssText = 'position:absolute;left:0;top:0';
  document.body.append(world);
  const context = world.getContext('2d');
  context.fillRect(0, 0, WIDTH, HEIGHT);
  context.imageSmoothingEnabled = false;

  // The world is seen from above, by a camera of one degree.
  const [cameraX, cameraY, cameraZ] = shown.camera;
  const scale = HEIGHT / (2 * cameraY * Math.tan(Math.PI / 360));
  const at = (x, z, angle, run) => {
    context.save();
    context.translate(WIDTH / 2 + (x - cameraX) * scale, HEIGHT / 2 + (z - cameraZ) * scale);
    context.rotate(angle);
    run();
    context.restore();
  };
  const layers = [];
  for (const part of shown.parts) {
    layers.push([part.at[1], () => {
      const [width, height] = part.size.map(size => size * scale);
      at(part.at[0], part.at[2], Math.atan2(part.along[1], part.along[0]), () => {
        context.globalAlpha = Math.max(0, 1 - part.clear);
        context.fillStyle = `rgb(${part.color})`;
        if (part.image) {
          const picture = tinted(images[part.image], part.from, part.part, part.color);
          if (part.tile) {
            const [left, top, wide, high] = part.box;
            context.beginPath();
            context.rect(-width / 2, -height / 2, width, height);
            context.clip();
            context.drawImage(tiled(picture, part.tile, wide * width, high * height),
              (left - 0.5) * width, (top - 0.5) * height, wide * width, high * height);
            return;
          }
          // A mask (shadows, darkness, fog) has a pixel to a tile, and Roblox smooths it as upstream does.
          context.imageSmoothingEnabled = !!(shown.images[part.image] || {}).pixels;
          context.drawImage(picture, -width / 2, -height / 2, width, height);
        } else if (part.text !== undefined) {
          context.font = `${(part.high * height) / LINE}px ${FONT}`;
          context.textAlign = 'center';
          context.textBaseline = 'middle';
          context.fillText(part.text, 0, 0);
        } else if (part.wedge) {
          const bottom = part.flipped ? -height / 2 : height / 2;
          context.beginPath();
          context.moveTo(-width / 2, bottom);
          context.lineTo(width / 2, bottom);
          context.lineTo(width / 2, -bottom);
          context.fill();
        } else {
          context.fillRect(-width / 2, -height / 2, width, height);
        }
      });
    }]);
  }
  // A menu has no world, and no camera over it.
  if (cameraY > 0) for (const [, run] of layers.sort((a, b) => a[0] - b[0])) run();

  const add = (object, parent, parentWidth, parentHeight) => {
    // A stroke is its text's, and what a ViewportFrame shows (a planet) isn't drawn.
    if (object.visible === false || !object.position) return;
    const { position, size } = object;
    const [width, height] = [size[0] * parentWidth + size[1], size[2] * parentHeight + size[3]];
    const box = document.createElement('div');
    box.style.cssText = `position:absolute;left:${position[0] * parentWidth + position[1]}px;` +
      `top:${position[2] * parentHeight + position[3]}px;width:${width}px;height:${height}px;z-index:${object.z};` +
      `transform:rotate(${object.rotation}deg);isolation:isolate;overflow:${object.clips ? 'hidden' : 'visible'};` +
      `background:rgba(${object.back},${1 - object.backClear})`;
    if (object.image) {
      let picture = tinted(images[object.image], object.from, object.part, object.color);
      if (object.tile) picture = tiled(picture, object.tile, width, height);
      picture.style.cssText = `position:absolute;width:${width}px;height:${height}px;opacity:${1 - object.clear}`;
      box.append(picture);
    }
    if (object.text !== undefined) {
      const text = document.createElement('div');
      text.textContent = object.text;
      text.style.cssText = 'position:absolute;inset:0 -50px;display:flex;align-items:center;justify-content:center;' +
        `font:${object.textSize / LINE}px/${object.textSize}px ${FONT};white-space:pre;` +
        `color:rgba(${object.color},${1 - object.clear})`;
      const stroke = object.children.find(child => child.class === 'UIStroke');
      if (stroke) {
        text.style.webkitTextStroke = `${stroke.thickness * 2}px rgba(${stroke.color},${1 - stroke.clear})`;
        text.style.paintOrder = 'stroke fill';
      }
      box.append(text);
    }
    parent.append(box);
    for (const child of object.children) add(child, box, width, height);
  };
  for (const child of shown.screen.children) add(child, document.body, WIDTH, HEIGHT);
}

// The file of an image: the client's own pictures by their numbers.
function data(folder, name) {
  const file = path.join(folder, `${/^rbxassetid:\/\/(\d+)$/.exec(name)[1]}.png`);
  return `data:image/png;base64,${fs.readFileSync(file).toString('base64')}`;
}

// Lune writes an empty list as an empty object.
const list = value => (Array.isArray(value) ? value : []);

function read(folder, name) {
  const shown = JSON.parse(fs.readFileSync(path.join(folder, `${name}.json`)));
  const files = {};
  const take = name => {
    if (name && !shown.images[name]) files[name] = data(folder, name);
  };
  const walk = object => {
    object.children = list(object.children);
    take(object.image);
    object.children.forEach(walk);
  };
  walk(shown.screen);
  shown.parts = list(shown.parts);
  shown.parts.forEach(part => take(part.image));
  for (const image of Object.values(shown.images)) {
    if (image.file) image.pixels = fs.readFileSync(path.join(folder, image.file)).toString('base64');
    image.painted = list(image.painted);
    image.painted.forEach(one => take(one.image));
  }
  return [shown, files, WIDTH, HEIGHT, FONT, LINE];
}

(async () => {
  const [, , what, folder, picture] = process.argv;
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } });
  if (what === 'widths') {
    fs.writeFileSync(path.join(folder, 'widths.json'), JSON.stringify(await page.evaluate(measure, [FONT, LINE])));
  } else {
    for (const file of fs.readdirSync(folder).sort((a, b) => fs.statSync(path.join(folder, a)).mtimeMs - fs.statSync(path.join(folder, b)).mtimeMs).filter(file => file.endsWith('.json') && file !== 'widths.json')) {
      const name = path.basename(file, '.json');
      await page.setContent('');
      await page.evaluate(draw, read(folder, name));
      await page.screenshot({ path: name === 'shown' ? picture : picture.replace(/(\.png)?$/, `-${name}.png`) });
    }
  }
  await browser.close();
})();
