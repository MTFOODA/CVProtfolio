// Compile the editable SVG master to the native launcher assets.
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const sharp = require(require.resolve('sharp', { paths: [root, path.join(root, 'build/deploy-tools')] }));
const dir = path.join(root, 'assets/branding');
const source = fs.readFileSync(path.join(dir, 'brand_mark.svg'), 'utf8');
const render = (svg, width) => sharp(Buffer.from(svg), {density: 288}).resize({width}).png();

async function build() {
  for (const [name, scale] of [['app_icon', 1], ['app_icon_foreground', .70], ['app_icon_web', .82]]) {
    const icon = source.replace('rx="112"', 'rx="0"').replace('<g id="emblem">',
      `<g transform="translate(256 256) scale(${scale}) translate(-256 -256)">`);
    await render(icon, 1024).toFile(path.join(dir, name + '.png'));
  }
  await render(source, 512).toFile(path.join(dir, 'app_logo.png'));
  for (const size of [1, 2, 3]) {
    const file = size === 1 ? 'LaunchImage.png' : 'LaunchImage@' + size + 'x.png';
    await render(source, 100 * size).toFile(path.join(root,
      'ios/Runner/Assets.xcassets/LaunchImage.imageset', file));
  }
  const card = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630">
    <rect width="1200" height="630" fill="#F3F8FF"/>
    <image x="80" y="185" width="260" height="260" xmlns:xlink="http://www.w3.org/1999/xlink"
      xlink:href="data:image/png;base64,${(await render(source, 520).toBuffer()).toString('base64')}"/>
    <g font-family="Arial, sans-serif" fill="#102C50" font-weight="bold" font-size="64">
      <text x="395" y="257">CV &amp; Portfolio</text><text x="395" y="342">Builder</text>
    </g>
    <rect x="398" y="393" width="127" height="8" rx="4" fill="#0875E4"/>
    <text x="395" y="462" font-family="Arial, sans-serif" font-size="28" fill="#435674">Your story. Moving forward.</text>
  </svg>`;
  await render(card, 1200).toFile(path.join(root, 'web/social-preview.png'));
}
build().catch(error => { console.error(error); process.exitCode = 1; });
