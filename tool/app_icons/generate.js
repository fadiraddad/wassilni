#!/usr/bin/env node
// Draws every launcher icon from the SVGs next to this file:
//   customer.svg / store.svg / courier.svg  the full icon (512x512, first <rect> is the background)
//   admin.svg                               the admin panel (web only)
//   notification.svg                        the white W in the Android status bar
// and the logo without a background for the customer app's opening animation and the admin panel.
// Needs Playwright with Chromium. Run from the repo root: node tool/app_icons/generate.js
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '../..');
const read = (f) => fs.readFileSync(path.join(__dirname, f), 'utf8');
const inner = (svg) => svg.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();

  // body is drawn on a 512x512 canvas and saved size x size pixels
  async function png(body, size, file) {
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(`<style>body{margin:0}svg{display:block}</style><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="${size}" height="${size}">${body}</svg>`);
    const out = path.join(root, file);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    await page.screenshot({ path: out, omitBackground: true });
  }
  const scaled = (body, k) => `<g transform="translate(256 256) scale(${k}) translate(-256 -256)">${body}</g>`;

  const load = (app) => {
    const full = inner(read(`${app}.svg`));
    const bg = full.match(/<rect id="bg"[^>]*fill="(#\w+)"/)[1];
    const art = full.replace(/<rect id="bg"[^>]*\/>/, '');
    return { full, bg, art };
  };
  const round = (body) => `<clipPath id="r"><rect width="512" height="512" rx="112"/></clipPath><g clip-path="url(#r)">${body}</g>`;

  async function webIcons(app, { full, bg, art }) {
    const web = `apps/${app}/web`;
    for (const s of [192, 512]) {
      await png(round(full), s, `${web}/icons/Icon-${s}.png`);
      await png(`<rect width="512" height="512" fill="${bg}"/>${scaled(art, 0.88)}`, s, `${web}/icons/Icon-maskable-${s}.png`);
    }
  }

  for (const app of ['customer', 'store', 'courier']) {
    const { full, bg, art } = load(app);
    const rounded = round(full);
    // Android 8+ shows the middle 72 of 108 units, in the phone's own shape; .93 keeps the pin inside a circle
    const layer = scaled(art, (72 / 108) * 0.93);

    const res = `apps/${app}/android/app/src/main/res`;
    for (const [name, k] of Object.entries(densities)) {
      await png(rounded, 48 * k, `${res}/mipmap-${name}/ic_launcher.png`);
      await png(layer, 108 * k, `${res}/mipmap-${name}/ic_launcher_foreground.png`);
      await png(inner(read('notification.svg')), 24 * k, `${res}/drawable-${name}/ic_notification.png`);
    }
    fs.writeFileSync(path.join(root, res, 'values/ic_launcher_background.xml'),
      `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">${bg}</color>\n</resources>\n`);
    fs.mkdirSync(path.join(root, res, 'mipmap-anydpi-v26'), { recursive: true });
    fs.writeFileSync(path.join(root, res, 'mipmap-anydpi-v26/ic_launcher.xml'),
      `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
`);

    // iPhone: square, Apple rounds the corners itself
    const set = `apps/${app}/ios/Runner/Assets.xcassets/AppIcon.appiconset`;
    for (const img of JSON.parse(fs.readFileSync(path.join(root, set, 'Contents.json'))).images) {
      await png(full, Math.round(parseFloat(img.size) * parseInt(img.scale)), `${set}/${img.filename}`);
    }

    await png(rounded, 32, `apps/${app}/web/favicon.png`);
    await webIcons(app, load(app));
  }

  // admin panel: the browser tab is too small for the name, so it shows the W alone
  await webIcons('admin', load('admin'));
  await png(round(`<rect width="512" height="512" fill="#FF7900"/>${scaled(inner(read('notification.svg')), 0.94)}`), 64, 'apps/admin/web/favicon.png');

  // white logo, cropped to its edges (the apps tint it)
  const logo = inner(read('customer.svg')).replace(/<rect id="bg"[^>]*\/>/, '');
  await page.setViewportSize({ width: 1200, height: 800 });
  await page.setContent(`<style>body{margin:0}svg{display:block}</style><svg xmlns="http://www.w3.org/2000/svg" viewBox="43.4 106 432 288" width="1200" height="800">${logo}</svg>`);
  for (const app of ['customer', 'admin']) {
    fs.mkdirSync(path.join(root, `apps/${app}/assets`), { recursive: true });
    await page.screenshot({ path: path.join(root, `apps/${app}/assets/logo.png`), omitBackground: true });
  }
  await browser.close();
})();
