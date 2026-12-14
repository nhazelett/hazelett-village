// Exercise the actual inline module graph and both bundled game assets without a GPU.
import { registerHooks } from 'node:module';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
const html = readFileSync('dist/Village-Asset-Studio.html','utf8');
const {imports} = JSON.parse(html.match(/<script type="importmap">(.+?)<\/script>/)[1]);
registerHooks({
  resolve(specifier,context,next) {
    return Object.hasOwn(imports,specifier) ? {url:imports[specifier],shortCircuit:true} : next(specifier,context);
  }
});
const T = await import('three');
const {GLTFLoader} = await import('gltf-loader');
await import('orbit-controls');
// Skip image decoding only. The Playwright test uses the real embedded images.
async function parse(id) {
  const bytes = Buffer.from(html.split('id="'+id+'" type="application/octet-stream">')[1].split('<')[0],'base64');
  const gltf = JSON.parse(bytes.toString('utf8',20,20+bytes.readUInt32LE(12)));
  assert.ok(gltf.images.every(image => image.bufferView !== undefined));
  return new GLTFLoader().parseAsync(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.length),'');
}
globalThis.self = globalThis;
globalThis.createImageBitmap = async blob => {
  assert.ok(blob.size > 0);
  return {width:1, height:1};
};
globalThis.ProgressEvent ??= class { constructor(type, props){Object.assign(this, props, {type})} };
const {scene,animations} = await parse('settler');
const mixer = new T.AnimationMixer(scene);
const head = scene.getObjectByName('Head');
assert.ok(head?.isBone);
function bounds(obj) {
  const size = new T.Box3().setFromObject(obj,true).getSize(new T.Vector3());
  assert.ok(Number.isFinite(size.length()) && size.length()>0);
  return size;
}
console.log('Three r'+T.REVISION, 'settler size in metres',bounds(scene).toArray().map(v=>v.toFixed(3)));
assert.ok(animations.length);
for(const clip of animations) {
  mixer.stopAllAction();
  mixer.clipAction(clip).play();
  const samples = new Set();
  for(let i=0;i<8;i++){
    mixer.update(clip.duration/8);
    scene.updateMatrixWorld(true);
    bounds(scene);
    samples.add(head.matrixWorld.elements.join(','));
  }
  assert.ok(samples.size>1,clip.name+' did not move');
  console.log(clip.name,samples.size,'distinct head poses');
}
const kit = await parse('cabin');
assert.ok(kit.scene.getObjectByName('bench'));
for(const part of kit.scene.children) bounds(part);
console.log(kit.scene.children.length,'cabin parts with finite bounds');
