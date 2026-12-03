// Render the two split-tabs sketch boards at exact target resolutions.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { launch, connect, sleep } from './tools/cdp.mjs';

const ROOT = path.resolve('.');
const PORT = 9341;
const source = path.join(ROOT, 'design', 'src', 'split-tabs-sketch.html');

const shots = [
  { w: 2340, h: 1080, scale: 1, file: 'mockups/14-split-tabs-2340x1080.png' },
  { w: 2800, h: 1280, scale: 1.2, file: 'mockups/15-split-tabs-2800x1280.png' },
];

const { proc, port } = await launch({ port: PORT });
try {
  const cdp = await connect(port);
  await cdp.send('Page.enable');
  await cdp.send('Runtime.enable');

  for (const shot of shots) {
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      width: shot.w,
      height: shot.h,
      deviceScaleFactor: 1,
      mobile: false,
    });
    const url = pathToFileURL(source).href +
      `?w=${shot.w}&h=${shot.h}&s=${shot.scale}`;
    await cdp.send('Page.navigate', { url });
    await sleep(1400);
    await cdp.evaluate('document.fonts.ready.then(() => true)');
    await sleep(900);
    const size = await cdp.evaluate(`(() => ({
      w: document.body.scrollWidth,
      h: document.body.scrollHeight
    }))()`);
    if (size.w !== shot.w || size.h !== shot.h) {
      throw new Error(`Unexpected canvas ${size.w}x${size.h}, expected ${shot.w}x${shot.h}`);
    }
    const result = await cdp.send('Page.captureScreenshot', {
      format: 'png',
      captureBeyondViewport: true,
      clip: { x: 0, y: 0, width: shot.w, height: shot.h, scale: 1 },
    });
    const out = path.join(ROOT, 'design', shot.file);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    fs.writeFileSync(out, Buffer.from(result.data, 'base64'));
    console.log(`${shot.file} ${shot.w}x${shot.h}`);
  }
  cdp.close();
} finally {
  proc.kill();
}
