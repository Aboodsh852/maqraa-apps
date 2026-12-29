// Signs in to the LOCAL maqraa exactly as the apps do (derived key, Origin header, cookie kept by hand) and saves what
// every screen asks for, as made-up answers for the picture tests.
//   node scripts/answers.mjs http://127.0.0.1:3100
import { pbkdf2 } from 'node:crypto';
import { promisify } from 'node:util';
import { writeFileSync } from 'node:fs';
import http from 'node:http';
import https from 'node:https';
const site = process.argv[2] ?? 'http://127.0.0.1:3100', out = new URL('../android/app/src/test/resources/answers/', import.meta.url);
// Never the real maqraa: a local server, or the try-out copy with its made-up people.
const demo = site === 'https://maqraa-demo.abdallahshaqoor8.workers.dev';
if (!demo && !/^http:\/\/(127\.0\.0\.1|localhost):/.test(site)) throw new Error('local or demo only');
const call = (method, path, body, cookie) => new Promise((ok, no) => {
  const r = (demo ? https : http).request(site + '/api' + path, { method, headers: { 'user-agent': 'MaqraaApp/1.0.0 (Android 16)', ...(cookie ? { cookie } : {}), ...(method === 'POST' ? { origin: site, 'content-type': 'application/json' } : {}) } }, (res) => { let t = ''; res.setEncoding('utf8'); res.on('data', (c) => (t += c)); res.on('end', () => ok({ status: res.statusCode, body: JSON.parse(t || '{}'), cookie: res.headers['set-cookie']?.[0]?.split(';')[0] })); });
  r.on('error', no); r.end(body ? JSON.stringify(body) : undefined);
});
const derive = async (salt, n) => (await promisify(pbkdf2)('12345678', Buffer.from(salt, 'base64url'), n, 32, 'sha256')).toString('base64url');
const ASKS = {
  '333333': ['/me', '/student/home', '/notices', '/student/progress', '/student/words', '/student/turns', '/student/mushaf', '/student/notebook', '/student/month', '/student/ijazat', '/student/certs', '/student/known', '/student/quiz', '/student/days', '/me/devices', '/push'],
  '222222': ['/me', '/supervisor/home', '/notices', '/supervisor/waiting', '/supervisor/hours', '/supervisor/plans', '/supervisor/questions', '/supervisor/log', '/supervisor/lessons', '/announcements'],
  '222224': ['/me', '/supervisor/isnad'],
  '111111': ['/me', '/admin/home', '/notices', '/admin/requests', '/admin/wants', '/admin/halaqat?s=first', '/admin/people?role=student', '/admin/people?role=supervisor', '/admin/report?days=30', '/admin/automation', '/admin/audit'],
};
let bad = 0;
await Promise.all(Object.entries(ASKS).map(async ([code, list]) => {
  const s = await call('POST', '/auth/start', { code }), l = await call('POST', '/auth/login', { code, key: await derive(s.body.salt, s.body.iterations) });
  if (l.status !== 200 || !l.cookie) { bad++; return console.log(code, 'sign-in failed', l.status, l.body); }
  const saved = {}, ask = async (p) => { const r = await call('GET', p, null, l.cookie); if (r.status !== 200) { bad++; console.log(code, p, r.status, r.body); } saved[p] = r.body; return r.body; };
  for (const p of list) await ask(p);
  if (code === '222222') { const h = saved['/supervisor/home'].halaqat[0]; for (const p of ['', '/mushaf', '/month']) await ask(`/supervisor/students/${h.student.id}${p}`); await ask(`/supervisor/halaqat/${h.id}/free`); await ask(`/supervisor/halaqat/${h.id}/whole`); }
  if (code === '333333') await ask(`/student/halaqat/${saved['/student/home'].halaqat[0].id}/free`);
  if (code === '111111') { await ask(`/admin/people/${saved['/admin/people?role=student'].people[0].id}`); await ask(`/admin/people/${saved['/admin/people?role=supervisor'].people[0].id}`); const x = saved['/admin/halaqat?s=first'].sheikhs[0]?.id; if (x) await ask(`/admin/halaqat?s=${x}`); }
  writeFileSync(new URL(`${code}.json`, out), JSON.stringify(saved));
  console.log(code, l.body.user.role, Object.keys(saved).length, 'answers');
}));
process.exit(bad ? 1 : 0);
