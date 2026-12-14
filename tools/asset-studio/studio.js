import * as T from 'three';
import { GLTFLoader } from 'gltf-loader';
import { OrbitControls } from 'orbit-controls';

const $ = id => document.getElementById(id);
const stage = $('stage');
const renderer = new T.WebGLRenderer({canvas: $('world'), alpha:true, antialias:true});
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
const scene = new T.Scene();
const camera = new T.PerspectiveCamera(33, 1, 0.01, 100);
const controls = new OrbitControls(camera, $('world'));
controls.enablePan = false;
controls.maxPolarAngle = Math.PI * 0.51;
controls.autoRotateSpeed = 2;
const sky = new T.HemisphereLight();
const sun = new T.DirectionalLight();
const rim = new T.DirectionalLight(0xffdeaa, 2);
sun.position.set(3, 5, 4);
rim.position.set(-2, 3, -4);
scene.add(sky, sun, rim);
const moods = [
  ['#142d39','#ffd089',0xffebd1,0x978581,1.65,0xffdcab,2.05],
  ['#38647b','#c8e8df',0xf2f7ff,0xafac98,1.95,0xffffff,1.9],
  ['#10162e','#7496b3',0x98bffa,0x78759e,1.45,0xbdd5ff,1.55]
];
function light() {
  const [top, glow, up, down, fill, key, power] = moods[$('light').selectedIndex];
  stage.style.setProperty('--sky',top);
  stage.style.setProperty('--haze',glow);
  sky.color.set(up);
  sky.groundColor.set(down);
  sky.intensity = fill;
  sun.color.set(key);
  sun.intensity = power;
  rim.color.set($('light').selectedIndex === 2 ? 0x99dfff : 0xffdeaa);
}
$('light').onchange = light;
light();

// Mountain silhouettes and a speckled twilight sky behind the transparent canvas.
function landscape(w,h) {
  const c = $('land');
  c.width = w * 2;
  c.height = h * 2;
  const ctx = c.getContext('2d');
  ctx.scale(2,2);
  let seed = 42;
  const random = () => (seed = seed*16807 % 2147483647) / 2147483647;
  for (const [i,color] of ['#26434d52','#193a41aa','#10292ef2','#0c2024'].entries()) {
    const ridge = x => h*(0.52 + i*0.108 + 0.065*Math.cos(x/w*7 + i*0.6 - 3.5)
      + 0.032*Math.sin(x/w*19 + i*12) + 0.014*Math.sin(x/w*39 + i));
    ctx.fillStyle = color;
    ctx.beginPath();
    ctx.moveTo(0,h);
    for(let x=0;x<=w+5;x+=5) ctx.lineTo(x, ridge(x) - random()*4);
    ctx.lineTo(w,h);
    ctx.fill();
    if(i<1) continue;
    for(let x=0; x<w; x+=4 + i*2) {
      const y = ridge(x)+5, tree = h*(0.02 + random()*0.055)*i;
      ctx.beginPath();
      for(let j=0;j<4;j++){
        const dy = y-tree+j*tree*0.18, dx = tree*(0.07+j*0.026);
        ctx.moveTo(x,dy);
        ctx.lineTo(x+dx,dy+0.48*tree);
        ctx.lineTo(x-dx,dy+0.48*tree);
      }
      ctx.fill();
    }
  }
  for(let i=0;i<140;i++){
    ctx.fillStyle = 'rgba(255,226,153,'+random()*0.8+')';
    ctx.beginPath();
    ctx.arc(random()*w,random()*h,random()*1.55,0,Math.PI*2);
    ctx.fill();
  }
}

const stand = new T.Group();
scene.add(stand);
for (const [radius, depth, y, color] of [
  [1,0.11,-0.075,0x4e3830],[1.01,0.016,-0.043,0xc49a5c],
  [0.985,0.022,-0.012,0x795437],[0.92,0.003,0,0xd4b073],[0.91,0.004,0.001,0x5a4533]
]) {
  const layer = new T.Mesh(new T.CylinderGeometry(radius,radius,depth,96),new T.MeshStandardMaterial({color}));
  layer.position.y = y;
  stand.add(layer);
}
const canvas = document.createElement('canvas');
canvas.width = canvas.height = 128;
const ctx = canvas.getContext('2d');
const shadow = ctx.createRadialGradient(64,64,0,64,64,64);
shadow.addColorStop(0,'#140a05bd');
shadow.addColorStop(1,'#140a0500');
ctx.fillStyle = shadow;
ctx.fillRect(0,0,128,128);
const contact = new T.Mesh(new T.PlaneGeometry(1.55,1.12),new T.MeshBasicMaterial({
  map:new T.CanvasTexture(canvas),transparent:true,depthWrite:false
}));
contact.rotation.x = -Math.PI/2;
contact.position.y = 0.005;
stand.add(contact);

let current, size, mixer, helper, userModel, settler, kit;
let playing = true;
function frame() {
  if(!size) return;
  const r = stand.scale.x;
  const fit = Math.max(size.y*0.78 + r*0.2, r*1.15/camera.aspect);
  const distance = fit / Math.tan(T.MathUtils.degToRad(camera.fov/2));
  camera.near = distance / 1000;
  camera.far = distance * 15;
  controls.minDistance = distance*0.11;
  controls.maxDistance = distance*3;
  controls.target.set(0,size.y*0.47,0);
  camera.position.set(0.33,0.17,1).normalize().multiplyScalar(distance).add(controls.target);
  camera.updateProjectionMatrix();
  controls.update();
}
new ResizeObserver(() => {
  const w = stage.clientWidth, h = stage.clientHeight;
  renderer.setSize(w,h,false);
  camera.aspect = w/h;
  landscape(w,h);
  frame();
}).observe(stage);

const title = value => value.replace(/[_-]/g,' ').replace(/^./, a => a.toUpperCase());
function materials(root) {
  const result = new Set();
  root.traverse(obj => {
    if(obj.material) [obj.material].flat().forEach(m => result.add(m));
  });
  return result;
}
function dispose(root) {
  const textures = new Set();
  for(const m of materials(root)){
    for(const v of Object.values(m)) if(v?.isTexture) textures.add(v);
    m.dispose();
  }
  for(const tex of textures){
    tex.source.data?.close?.();
    tex.dispose();
  }
  root.traverse(o => {o.geometry?.dispose(); o.skeleton?.dispose()});
}
function setPressed(id,value) {
  $(id).setAttribute('aria-pressed',String(value));
}
function toggle(id, fn) {
  $(id).onclick = () => {
    const value = $(id).getAttribute('aria-pressed') !== 'true';
    setPressed(id,value);
    fn(value);
  };
}
toggle('spin', on => controls.autoRotate = on);
toggle('wire', on => {
  for(const m of materials(current)) m.wireframe = on;
});
toggle('bones', on => helper.visible = on);
$('reset').onclick = () => {
  controls.autoRotate = false;
  setPressed('spin',false);
  frame();
};
$('play').onclick = () => {
  playing = !playing;
  $('play').textContent = playing ? 'Pause' : 'Play';
};
$('credits').onclick = () => document.querySelector('dialog').showModal();

function measure(root) {
  const box = new T.Box3().setFromObject(root,true);
  const extent = box.getSize(new T.Vector3());
  if(box.isEmpty() || !Number.isFinite(extent.length()) || extent.length() < 1e-6)
    throw Error('No measurable geometry');
  return {box,extent};
}
function show(root, label, animations = []) {
  if (current) {
    mixer.stopAllAction();
    mixer.uncacheRoot(current);
    for(const m of materials(current)) m.wireframe = false;
    current.parent.removeFromParent();
    current.removeFromParent();
    helper.removeFromParent();
    helper.dispose();
  }
  const holder = new T.Group();
  holder.add(root);
  scene.add(holder);
  current = root;
  mixer = new T.AnimationMixer(root);
  const clips = $('clip');
  clips.replaceChildren(...animations.map((clip,i) => new Option(title(clip.name || 'Clip '+(i+1)),i)));
  clips.disabled = $('play').disabled = !animations.length;
  if (!animations.length) clips.add(new Option('Static model'));
  playing = animations.length > 0;
  $('play').textContent = playing ? 'Pause' : 'Play';
  clips.onchange = () => {
    mixer.stopAllAction();
    mixer.clipAction(animations[clips.selectedIndex]).reset().play();
    mixer.update(0);
  };
  if (animations.length) {
    clips.selectedIndex = Math.max(0,animations.findIndex(c => /idle/i.test(c.name)));
    clips.onchange();
  }
  const {box,extent} = measure(root);
  size = extent;
  const center = box.getCenter(new T.Vector3());
  const radius = Math.max(Math.hypot(size.x,size.z)*0.58,size.y*0.4);
  stand.scale.setScalar(radius);
  holder.position.set(-center.x, -box.min.y+radius*0.006, -center.z);
  let bones = 0, triangles = 0;
  root.traverse(o => {
    if (o.isBone) bones++;
    if (o.isMesh) triangles += (o.geometry.index || o.geometry.attributes.position).count / 3 * (o.isInstancedMesh ? o.count : 1);
  });
  helper = new T.SkeletonHelper(root);
  helper.visible = false;
  scene.add(helper);
  $('bones').disabled = !bones;
  setPressed('bones',false);
  setPressed('wire',false);
  $('name').textContent = label;
  $('metrics').textContent = size.y.toFixed(2)+' m tall · '+Math.round(triangles).toLocaleString('en-US')+' triangles · '+bones+' bones';
  $('notice').hidden = true;
  frame();
}

const manager = new T.LoadingManager();
manager.setURLModifier(url => {
  if(!/^(blob:|data:)/i.test(url)) throw Error('Use embedded textures and buffers');
  return url;
});
const loader = new GLTFLoader(manager);
function embedded(id) {
  const buffer = Uint8Array.from(atob($(id).textContent), c => c.charCodeAt(0)).buffer;
  return loader.parseAsync(buffer,'');
}
const assets = $('asset');
const pieces = new Map();
assets.onchange = () => {
  if(assets.value==='settler') show(settler.scene,'Settler',settler.animations);
  else if(assets.value==='local') show(userModel.scene,userModel.name,userModel.animations);
  else show(pieces.get(assets.value),title(assets.value));
};
function message(text) {
  $('notice').textContent = text;
  $('notice').hidden = false;
}
let loading = false;
async function loadFile(file) {
  if(!file || loading || !settler) return;
  if(!/\.glb$/i.test(file.name) || file.size > 100*1024*1024)
    return message('Choose a self-contained .glb up to 100 MB.');
  loading = true;
  message('Opening model…');
  try {
    const bytes = await file.arrayBuffer();
    const view = new DataView(bytes);
    if(view.getUint32(0)!==0x676c5446 || view.getUint32(4,true)!==2 || view.getUint32(8,true)!==bytes.byteLength)
      throw Error('Invalid GLB header');
    const json = JSON.parse(new TextDecoder().decode(new Uint8Array(bytes,20,view.getUint32(12,true))));
    if([...(json.images||[]),...(json.buffers||[])].some(i => i.uri && !/^data:/i.test(i.uri)))
      throw Error('External files');
    const candidate = await loader.parseAsync(bytes,'');
    measure(candidate.scene);
    const old = userModel;
    candidate.name = file.name.slice(0,-4);
    show(candidate.scene,candidate.name,candidate.animations);
    userModel = candidate;
    if(old) dispose(old.scene);
    else assets.add(new Option('Local model','local'));
    assets.value = 'local';
  } catch {
    message('Could not open this file. Try an uncompressed GLB with embedded textures.');
  } finally {
    loading = false;
  }
}
$('open').onclick = () => $('file').click();
$('file').onchange = e => {loadFile(e.target.files[0]); e.target.value = ''};
window.ondragover = e => e.preventDefault();
window.ondrop = e => {e.preventDefault(); loadFile(e.dataTransfer.files[0])};

try {
  [settler,kit] = await Promise.all([embedded('settler'),embedded('cabin')]);
  for(const piece of [...kit.scene.children]){
    pieces.set(piece.name,piece);
    assets.add(new Option(title(piece.name),piece.name));
  }
  assets.value = 'settler';
  assets.onchange();
  let last = performance.now();
  renderer.setAnimationLoop(now => {
    const dt = Math.min(0.1,Math.max(0,(now-last)/1000));
    last = now;
    if(playing) mixer.update(dt);
    controls.update(dt);
    renderer.render(scene,camera);
  });
} catch(error) {
  message('Unable to load village models. Open the complete file in Chrome or Edge.');
  console.error(error);
}
