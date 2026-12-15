// Render the weekday-in-visit-card sketch.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { launch, connect, sleep } from './tools/cdp.mjs';

const ROOT = path.resolve('.');
const PORT = 9347;
const source = path.join(ROOT, 'design', 'src', 'visits-weekday-sketch.html');

const { proc, port } = await launch({ port: PORT });
try {
  const cdp = await connect(port);
  await cdp.send('Page.enable');
  await cdp.send('Runtime.enable');
  await cdp.send('Emulation.setDeviceMetricsOverride', {
    width: 1900,
    height: 1400,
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
  if (size.w !== 1900 || size.h !== 1400) {
    throw new Error(`Unexpected canvas ${size.w}x${size.h}`);
  }
  const result = await cdp.send('Page.captureScreenshot', {
    format: 'png',
    captureBeyondViewport: true,
    clip: { x: 0, y: 0, width: 1900, height: 1400, scale: 1 },
  });
  const out = path.join(ROOT, 'design', 'mockups', '17-visits-weekday.png');
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, Buffer.from(result.data, 'base64'));
  console.log('design/mockups/17-visits-weekday.png 1900x1400');
  cdp.close();
} finally {
  proc.kill();
}
