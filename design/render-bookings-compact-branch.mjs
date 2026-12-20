// Render the compact-booking / branch-visibility sketch.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { launch, connect, sleep } from './tools/cdp.mjs';

const ROOT = path.resolve('.');
const PORT = 9348;
const WIDTH = 2200;
const HEIGHT = 1540;
const source = path.join(ROOT, 'design', 'src', 'bookings-compact-branch-sketch.html');

const { proc, port } = await launch({ port: PORT });
try {
  const cdp = await connect(port);
  await cdp.send('Page.enable');
  await cdp.send('Runtime.enable');
  await cdp.send('Emulation.setDeviceMetricsOverride', {
    width: WIDTH,
    height: HEIGHT,
    deviceScaleFactor: 1,
    mobile: false,
  });
  await cdp.send('Page.navigate', { url: pathToFileURL(source).href });
  await sleep(1400);
  await cdp.evaluate('document.fonts.ready.then(() => true)');
  await sleep(900);
  const size = await cdp.evaluate(`(() => ({
    w: document.body.scrollWidth,
    h: document.body.scrollHeight
  }))()`);
  if (size.w !== WIDTH || size.h !== HEIGHT) {
    throw new Error(`Unexpected canvas ${size.w}x${size.h}`);
  }
  const result = await cdp.send('Page.captureScreenshot', {
    format: 'png',
    captureBeyondViewport: true,
    clip: { x: 0, y: 0, width: WIDTH, height: HEIGHT, scale: 1 },
  });
  const out = path.join(ROOT, 'design', 'mockups', '18-bookings-compact-branch.png');
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, Buffer.from(result.data, 'base64'));
  console.log('design/mockups/18-bookings-compact-branch.png 2200x1540');
  cdp.close();
} finally {
  proc.kill();
}
