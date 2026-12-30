// Rodustry: original file (GPL-3.0).
// The picture of what tools/play's client had on the screen (run.sh):
//   node picture.js widths <folder>          writes widths.json: how wide each letter is, for client.luau
//   node picture.js draw <folder>            draws each of shots.json: shown1.json, and so on
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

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
    context.drawImage(image, x, y, Math.max(width, 0.01), Math.max(height, 0.01), 0, 0, canvas.width, canvas.height);
    if (`${color}` === '255,255,255') return canvas;
    // Pixel by pixel: the canvas's own multiply would add the color itself to a pixel that is half clear.
    const pixels = context.getImageData(0, 0, canvas.width, canvas.height);
    for (let at = 0; at < pixels.data.length; at++) if (at % 4 < 3) pixels.data[at] *= color[at % 4] / 255;
    context.putImageData(pixels, 0, 0);
    return canvas;
  };

  // An image that is sliced: its corners are so large, and what is between them is stretched.
  const sliced = (picture, width, height, [left, top, right, bottom, scale]) => {
    const canvas = document.createElement('canvas');
    [canvas.width, canvas.height] = [Math.max(1, Math.round(width * devicePixelRatio)), Math.max(1, Math.round(height * devicePixelRatio))];
    const context = canvas.getContext('2d');
    context.scale(canvas.width / width, canvas.height / height);
    const fits = Math.min(scale, width / (left + picture.width - right), height / (top + picture.height - bottom));
    const [us, vs] = [[0, left, right, picture.width], [0, top, bottom, picture.height]];
    const xs = [0, left * fits, width - (picture.width - right) * fits, width];
    const ys = [0, top * fits, height - (picture.height - bottom) * fits, height];
    for (let row = 0; row < 3; row++) for (let column = 0; column < 3; column++) {
      const [wide, high] = [xs[column + 1] - xs[column], ys[row + 1] - ys[row]];
      if (wide > 0 && high > 0) context.drawImage(picture, us[column], vs[row], us[column + 1] - us[column], vs[row + 1] - vs[row],
        xs[column], ys[row], wide, high);
    }
    return canvas;
  };
  // An image that repeats, in tiles of so many pixels, over a canvas whose left top is so far into the first.
  const tiled = (picture, width, height, tile, offset) => {
    const canvas = canvasOf(width, height);
    const context = canvas.getContext('2d');
    for (let y = -offset[1]; y < height; y += tile[1]) {
      for (let x = -offset[0]; x < width; x += tile[0]) context.drawImage(picture, x, y, ...tile);
    }
    return canvas;
  };

  document.body.replaceChildren();
  document.body.style.cssText = `margin:0;position:relative;width:${WIDTH}px;height:${HEIGHT}px;overflow:hidden`;
  const world = canvasOf(WIDTH, HEIGHT);
  world.style.cssText = 'position:absolute;left:0;top:0';
  document.body.append(world);
  const context = world.getContext('2d');
  context.fillRect(0, 0, WIDTH, HEIGHT);
  context.imageSmoothingEnabled = false;

  // The world is seen from above.
  const [cameraX, cameraY, cameraZ, fieldOfView] = shown.camera;
  const scale = HEIGHT / (2 * cameraY * Math.tan((fieldOfView * Math.PI) / 360));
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
          let [from, cell] = [part.from, part.part];
          if (part.uv) {
            const { width: wide, height: tall } = images[part.image];
            const [u, v, across, down] = part.uv;
            [from, cell] = [[u * wide, v * tall], [across * wide, down * tall]];
          }
          let picture = tinted(images[part.image], from, cell, part.color);
          if (part.tile) {
            const [tile, offset] = [part.tile, part.offset].map(studs => studs.map(size => size * scale));
            picture = tiled(picture, width, height, tile, offset);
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
          const top = part.turned ? height / 2 : -height / 2;
          context.beginPath();
          context.moveTo(-width / 2, -top);
          context.lineTo(width / 2, -top);
          context.lineTo(width / 2, top);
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
      if (object.tile) {
        const [across, wide, down, tall] = object.tile;
        picture = tiled(picture, width, height, [across * width + wide, down * height + tall], [0, 0]);
      } else if (object.slice) {
        picture = sliced(picture, width, height, object.slice);
      }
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

  // A prompt, and the keyboard that a phone has for it, which takes some 55 of a hundred of the screen's height.
  if (shown.prompt) {
    const free = document.createElement('div');
    const [left, top, width, height] = shown.free;
    free.style.cssText = `position:absolute;left:${left}px;top:${top}px;width:${width}px;height:${height}px;z-index:2147483646`;
    document.body.append(free);
    for (const child of shown.prompt.children) add(child, free, width, height);
    const keys = document.createElement('div');
    keys.textContent = 'keyboard';
    keys.style.cssText = `position:absolute;left:0;bottom:0;width:${WIDTH}px;height:${HEIGHT * 0.55}px;background:rgba(150,150,165,0.8);` +
      `z-index:2147483646;display:flex;align-items:center;justify-content:center;font:20px ${FONT}`;
    if (shown.keyboard) document.body.append(keys);
  }

  // What a phone and Roblox put over it: a phone's notch at either side, and the buttons of the top bar.
  const cover = (left, top, width, height, color, radius) => {
    const box = document.createElement('div');
    box.style.cssText = `position:absolute;left:${left}px;top:${top}px;width:${width}px;height:${height}px;` +
      `background:${color};border-radius:${radius}px;z-index:2147483647`;
    document.body.append(box);
  };
  if (shown.bar) {
    const [left, top, width, height] = shown.bar;
    for (const x of [12, 64, 116]) cover(left + x, top + 7, Math.min(44, width - x), height - 14, 'rgba(90,90,100,0.75)', 22);
  }
  for (const [i, x] of [[0, 0], [2, WIDTH - (shown.edges || [])[2]]]) {
    if ((shown.edges || [])[i]) cover(x, 0, shown.edges[i], HEIGHT, 'rgba(90,90,100,0.45)', 0);
  }
}

// A face for a picture of a player's that Roblox would have.
const FACE = `<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><rect width="100" height="100" fill="#5b7fa6"/>
<circle cx="50" cy="50" r="30" fill="#f2c79b"/><circle cx="40" cy="45" r="4"/><circle cx="60" cy="45" r="4"/>
<path d="M38 60q12 10 24 0" fill="none" stroke="#000" stroke-width="3"/></svg>`;

// The file of an image: the client's own pictures by their numbers.
function data(folder, name) {
  if (name.startsWith('rbxthumb://')) return `data:image/svg+xml;base64,${Buffer.from(FACE).toString('base64')}`;
  const picture = `${/^rbxassetid:\/\/(\d+)$/.exec(name)[1]}.png`;
  // A friend's folder is in the first player's, which has them.
  const own = path.join(folder, picture);
  const file = fs.existsSync(own) ? own : path.join(folder, '..', picture);
  return `data:image/png;base64,${fs.readFileSync(file).toString('base64')}`;
}

// Lune writes an empty list as an empty object.
const list = value => (Array.isArray(value) ? value : []);

function read(folder, number) {
  const shown = JSON.parse(fs.readFileSync(path.join(folder, `shown${number}.json`)));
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
  if (shown.prompt) walk(shown.prompt);
  shown.parts = list(shown.parts);
  shown.parts.forEach(part => take(part.image));
  for (const image of Object.values(shown.images)) {
    if (image.file) image.pixels = fs.readFileSync(path.join(folder, image.file)).toString('base64');
    image.painted = list(image.painted);
    image.painted.forEach(one => take(one.image));
  }
  return [shown, files, ...shown.window, FONT, LINE];
}

(async () => {
  const [, , what, folder] = process.argv;
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: process.env.PHONE ? 2 : 1 });
  if (what === 'widths') {
    fs.writeFileSync(path.join(folder, 'widths.json'), JSON.stringify(await page.evaluate(measure, [FONT, LINE])));
  } else {
    const shots = JSON.parse(fs.readFileSync(path.join(folder, 'shots.json')));
    for (let i = 0; i < shots.length; i++) {
      const shown = read(folder, i + 1);
      await page.setViewportSize({ width: shown[2], height: shown[3] });
      await page.setContent('');
      await page.evaluate(draw, shown);
      await page.screenshot({ path: shots[i].file });
    }
  }
  await browser.close();
})();
