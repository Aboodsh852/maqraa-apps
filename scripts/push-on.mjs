// Turns instant push on, from the three files Firebase gives. Run by the owner, on his own computer:
//   node scripts/push-on.mjs [folder of the files] [folder of the server]
//   node scripts/push-on.mjs --key        the server's key alone: nothing to paste, nothing to press
// It prints no key and copies none into this folder: the server's key goes to Cloudflare, the apps' public values to GitHub.
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline/promises';

const args = process.argv.slice(2).filter((a) => a !== '--key'), keyOnly = process.argv.includes('--key');
const from = args[0] ?? join(homedir(), 'Downloads'), server = args[1] ?? join(homedir(), 'Desktop', 'maqraa-platform');
const APP = 'org.alerteqaa.maqraa', REPO = 'Aboodsh852/maqraa-apps';
const files = readdirSync(from).filter((f) => /\.(json|plist)$/.test(f)).map((f) => join(from, f)).filter((f) => statSync(f).size < 200_000).sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs);
const read = (f) => { try { return readFileSync(f, 'utf8'); } catch { return ''; } }, json = (f) => { try { return JSON.parse(read(f)); } catch { return null; } };
const stop = (t) => { console.error(t); process.exit(1); };

const android = files.filter((f) => f.endsWith('.json')).map(json).find((j) => j?.client?.some((c) => c.client_info?.android_client_info?.package_name === APP));
if (!android) stop('google-services.json of the maqraa was not found in ' + from);
const project = android.project_info.project_id;
const account = files.filter((f) => f.endsWith('.json')).find((f) => { const j = json(f); return j?.type === 'service_account' && j.project_id === project; });
if (!account) stop('the service account file of ' + project + ' was not found in ' + from);
const plist = files.filter((f) => f.endsWith('.plist')).map(read).find((t) => t.includes(APP) && t.includes(project));

const run = (what, cmd, input, cwd) => { const r = spawnSync(cmd, { input, cwd, shell: true, encoding: 'utf8', env: { ...process.env, NODE_OPTIONS: '--dns-result-order=ipv4first --network-family-autoselection-attempt-timeout=3000' } }); console.log((r.status === 0 ? 'done    ' : 'FAILED  ') + what); if (r.status !== 0) { console.error((r.stderr || r.stdout || '').slice(-400)); process.exitCode = 1; } };
const c = android.client.find((c) => c.client_info.android_client_info?.package_name === APP);
const values = [`app=${c.client_info.mobilesdk_app_id}`, `key=${c.api_key[0].current_key}`, `project=${project}`, `sender=${android.project_info.project_number}`].join('\n');
// GitHub's own page, the value already copied: he pastes it and saves.
const paste = async (name, value) => {
  spawnSync('clip', { input: value, shell: true }); spawnSync(`start "" "https://github.com/${REPO}/settings/secrets/actions/new"`, { shell: true });
  const ask = createInterface({ input: process.stdin, output: process.stdout }); await ask.question(`\nIn the page that opened:\n  Name:   ${name}\n  Secret: paste (Ctrl+V), then «Add secret».\nPress Enter here when it is saved. `); ask.close();
};
if (!keyOnly) await paste('PUSH_PROPERTIES', values);
if (keyOnly) { /* already saved */ } else if (plist) await paste('GOOGLE_SERVICE_INFO', plist); else console.log('skipped iPhone: GoogleService-Info.plist was not found');
const key = JSON.stringify(json(account));
run('server key, try-out site', 'npx wrangler secret put FCM_ACCOUNT --env demo', key, server);
run('server key, the maqraa', 'npx wrangler secret put FCM_ACCOUNT --env=""', key, server);
console.log('Now delete the service account file from your computer: ' + account);
