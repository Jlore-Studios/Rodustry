// Rodustry: original file (GPL-3.0).
// The picture of what tools/play's client had on the screen (run.sh):
//   node picture.js widths <folder>          writes widths.json: how wide each letter is, for client.luau
//   node picture.js draw <folder> <png>      draws shown.json, and each shown-name.json as <png>-name
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

// As client.luau has them.
const [WIDTH, HEIGHT] = process.env.PHONE ? [844, 390] : [960, 600];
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
    const { width, height, pixels, painted, white } = shown.images[name];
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
    if (white) {
      context.setTransform(1, 0, 0, 1, 0, 0);
      context.globalCompositeOperation = 'source-in';
      context.fillStyle = '#fff';
      context.fillRect(0, 0, width, height);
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
          let picture = tinted(images[part.image], part.from, part.part, part.color);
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
}

// The file of an image: the client's own pictures by their numbers.
function data(folder, name) {
  const file = path.join(folder, `${/^rbxassetid:\/\/(\d+)$/.exec(name)[1]}.png`);
  return `data:image/png;base64,${fs.readFileSync(file).toString('base64')}`;
}

// Lune writes an empty list as an empty object.
const list = value => (Array.isArray(value) ? value : []);

function read(folder, name) {
  const shown = JSON.parse(fs.readFileSync(path.join(folder, name)));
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
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT }, deviceScaleFactor: process.env.PHONE ? 2 : 1 });
  if (what === 'widths') {
    fs.writeFileSync(path.join(folder, 'widths.json'), JSON.stringify(await page.evaluate(measure, [FONT, LINE])));
  } else {
    for (const name of fs.readdirSync(folder)) {
      const photo = /^shown(-.*)?\.json$/.exec(name);
      if (!photo) continue;
      await page.evaluate(draw, read(folder, name));
      await page.screenshot({ path: picture.replace(/(\.png)?$/, `${photo[1] || ''}.png`) });
    }
  }
  await browser.close();
})();
