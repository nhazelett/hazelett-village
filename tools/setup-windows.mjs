// Companion to Setup Development Tools.bat. All managed files stay under LocalAppData.
import { appendFileSync, copyFileSync, createReadStream, existsSync, mkdirSync,
  mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';

// Scope these settings to setup and each tool shell, including child processes.
const quiet = { DOTNET_CLI_TELEMETRY_OPTOUT:'1', DOTNET_NOLOGO:'1', VSCMD_SKIP_SENDTELEMETRY:'1' };
Object.assign(process.env, quiet);
const source = dirname(dirname(fileURLToPath(import.meta.url)));
const home = join(process.env.LOCALAPPDATA, 'Hazelett Village', 'DevTools');
const log = join(home, 'Setup.log');
const launch = join(home, 'Launch');
const sys = join(process.env.SystemRoot, 'System32');
const nodeDir = dirname(process.execPath);
const installed = join(home, 'Studio');
const studio = join(installed, 'tools', 'asset-studio');
const browserDir = join(home, 'Browsers');
const godot = {
  name: 'Godot 4.6.1', dir: 'Godot-4.6.1',
  exe: 'Godot_v4.6.1-stable_win64_console.exe', version: /^4\.6\.1\.stable/,
  url: 'https://github.com/godotengine/godot/releases/download/4.6.1-stable/Godot_v4.6.1-stable_win64.exe.zip',
  hash: '088da0457e2d1f7f8a45e6d4605a42b756ea33b9ccd75059bdbc01bb31c2b40d'
};
const blender = {
  name: 'Blender 5.3.1', dir: 'blender-5.3.1-windows-x64',
  exe: 'blender.exe', version: /^Blender 5\.3\.1\b/,
  url: 'https://download.blender.org/release/Blender5.3/blender-5.3.1-windows-x64.zip',
  hash: '7545c1e6e505297e8ba63d2cd6939daeba6c90c91946a8f6b7ef741e334b8005',
  nested: true
};
function note(message) {
  console.log(message);
  appendFileSync(log, message + '\r\n');
}
function run(exe, args, cwd = home) {
  const result = spawnSync(exe, args, {cwd, encoding:'utf8', timeout: 900000, windowsHide:true});
  const output = (result.stdout || '') + (result.stderr || '');
  appendFileSync(log, output + '\r\n');
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error(exe + ' exited with code ' + result.status);
  return result.stdout.trim();
}
async function portable(tool) {
  const folder = join(home,tool.dir);
  const executable = join(folder,tool.exe);
  if (!existsSync(executable)) {
    if (existsSync(folder)) throw Error('Incomplete install. Rename this folder before retrying: ' + folder);
    const stage = mkdtempSync(join(home,'install-'));
    try {
      note('Downloading ' + tool.name + ' ...');
      const zip = join(stage,'package.zip');
      run(join(sys,'curl.exe'), ['--fail','--location','--silent','--show-error','--retry','2',
        '--proto','=https','--proto-redir','=https','--output',zip,tool.url]);
      const hash = createHash('sha256');
      for await (const chunk of createReadStream(zip)) hash.update(chunk);
      if (hash.digest('hex') !== tool.hash) throw Error(tool.name + ' checksum mismatch');
      note('Verified archive. Extracting ' + tool.name + ' ...');
      const unpack = join(stage,'unpack');
      mkdirSync(unpack);
      run(join(sys,'tar.exe'),['-xf',zip,'-C',unpack]);
      const root = tool.nested ? join(unpack,tool.dir) : unpack;
      if (!existsSync(join(root,tool.exe))) throw Error('Unexpected archive layout for ' + tool.name);
      renameSync(root, folder);
    } finally {
      rmSync(stage,{recursive:true,force:true,maxRetries:3});
    }
  }
  const version = run(executable,tool === blender ? ['--offline-mode','--factory-startup','--version'] : ['--version']);
  if (!tool.version.test(version)) throw Error('Unexpected version for ' + tool.name);
  note(tool.name + ' verified.');
}
function launcher(name, commands) {
  writeFileSync(join(launch,name+'.bat'),['@echo off','setlocal DisableDelayedExpansion',
    ...Object.entries(quiet).map(([key,value])=>'set "'+key+'='+value+'"'),
    'cd /d "%~dp0.."', ...commands, ''].join('\r\n'), 'ascii');
}

async function setup() {
  if (process.platform !== 'win32' || process.arch !== 'x64' || process.version !== 'v24.24.0')
    throw Error('Use the supplied Windows x64 setup launcher.');
  note('Node.js '+process.version+' verified.');
  process.env.PLAYWRIGHT_BROWSERS_PATH = browserDir;
  delete process.env.CHROMIUM_PATH;
  note('[2/5] Checking the Three.js and Playwright packages ...');
  const inputs = ['package.json','package-lock.json','build.mjs','studio.html','studio.js',
    'check.mjs','smoke.cjs','README.md'].map(file=>join('tools','asset-studio',file));
  inputs.push('game/characters/settler.glb','game/art/cabin/cabin-kit.glb');
  for(const file of inputs) {
    const target = join(installed,file);
    mkdirSync(dirname(target),{recursive:true});
    copyFileSync(join(source,file),target);
  }
  const npm = join(nodeDir,'node_modules','npm','bin','npm-cli.js');
  // npm ci is restricted to our private copy, never a developer's working tree.
  run(process.execPath,[npm,'ci','--ignore-scripts','--no-audit','--no-fund','--include=dev','--prefer-offline'],studio);
  for(const dep of ['three','playwright']){
    const pkg = JSON.parse(readFileSync(join(studio,'node_modules',dep,'package.json'),'utf8'));
    note(dep+' '+pkg.version+' installed.');
  }
  note('[3/5] Checking Chromium and testing the offline viewer. This may take a few minutes ...');
  run(process.execPath,['node_modules/playwright/cli.js','install','chromium','--only-shell'],studio);
  run(process.execPath,[npm,'test'],studio);
  note('Village models, animation and browser checks passed.');
  note('[4/5] Checking the pinned Godot editor ...');
  await portable(godot);
  note('[5/5] Checking Blender. The first download is large ...');
  await portable(blender);
  mkdirSync(launch,{recursive:true});
  writeLaunchers();
  note('PASS - development tools installed and checked.');
}

function writeLaunchers() {
  launcher('Asset Studio',['start "" "Studio\\tools\\asset-studio\\dist\\Village-Asset-Studio.html"']);
  launcher('Godot',['start "" "'+godot.dir+'\\Godot_v4.6.1-stable_win64.exe"']);
  launcher('Blender',['start "" "'+blender.dir+'\\blender.exe" --offline-mode']);
  mkdirSync(join(home,'bin'),{recursive:true});
  writeFileSync(join(home,'bin','blender.cmd'), ['@echo off','setlocal DisableDelayedExpansion',
    ...Object.keys(quiet).map(key=>'set "'+key+'=1"'),
    '"%~dp0..\\'+blender.dir+'\\blender.exe" --offline-mode --factory-startup %*',''].join('\r\n'), 'ascii');
  launcher('Development Console',[
    'set "PATH=%CD%\\bin;%CD%\\node-v24.24.0-win-x64;%CD%\\'+blender.dir+';%PATH%"',
    'set "BLENDER=%CD%\\bin\\blender.cmd"',
    'set "GODOT=%CD%\\'+godot.dir+'\\'+godot.exe+'"',
    'set "PLAYWRIGHT_BROWSERS_PATH=%CD%\\Browsers"',
    'cd /d "Studio\\tools\\asset-studio"',
    'echo Run npm test here to verify Asset Studio. GODOT points to the pinned editor.',
    '"%SystemRoot%\\System32\\cmd.exe" /d /k'
  ]);
}
setup().catch(error=>{note('ERROR: '+error.message);process.exitCode=1});
