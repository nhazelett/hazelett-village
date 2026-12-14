// Bundle the small set of pinned Three modules into a double-clickable offline viewer.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname } from 'node:path';
import assert from 'node:assert/strict';

process.chdir(dirname(fileURLToPath(import.meta.url)));
const three = 'node_modules/three/';
const read = path => readFileSync(path, 'utf8');
const version = JSON.parse(read(three + 'package.json')).version;
assert.equal(version, JSON.parse(read('package.json')).dependencies.three);
const modules = {
  'three-core': 'build/three.core.min.js',
  'three': 'build/three.module.min.js',
  'geometry-utils': 'examples/jsm/utils/BufferGeometryUtils.js',
  'skeleton-utils': 'examples/jsm/utils/SkeletonUtils.js',
  'gltf-loader': 'examples/jsm/loaders/GLTFLoader.js',
  'orbit-controls': 'examples/jsm/controls/OrbitControls.js',
};
const imports = {};
for (const [key, path] of Object.entries(modules)) {
  const source = read(three + path)
    .replaceAll('./three.core.min.js', 'three-core')
    .replaceAll('../utils/BufferGeometryUtils.js', 'geometry-utils')
    .replaceAll('../utils/SkeletonUtils.js', 'skeleton-utils');
  assert.doesNotMatch(source, /from\s*['"]\.\.?\//);
  imports[key] = 'data:text/javascript;base64,' + Buffer.from(source).toString('base64');
}
function model(path) {
  const bytes = readFileSync('../../game/' + path);
  assert.equal(bytes.toString('ascii', 0, 4), 'glTF', 'Expected GLB at ' + path);
  return bytes.toString('base64');
}
const html = read('studio.html')
  .replace('<!--LICENSE-->', () => read(three + 'LICENSE'))
  .replace('<!--IMPORTS-->', () => JSON.stringify({imports}))
  .replace('<!--SETTLER-->', () => model('characters/settler.glb'))
  .replace('<!--CABIN-->', () => model('art/cabin/cabin-kit.glb'))
  .replace('<!--STUDIO-->', () => read('studio.js'));
mkdirSync('dist', {recursive: true});
writeFileSync('dist/Village-Asset-Studio.html', html);
console.log('Built Village-Asset-Studio.html with Three.js ' + version);
