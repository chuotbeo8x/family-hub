// Thử nới từng luật (kế hoạch kiểm thử nâng cao, mục 6): mỗi lần nới một
// chỗ trong firestore.rules hoặc storage.rules rồi chạy lại test luật. Test
// phải đỏ với mọi bản nới; bản nào test vẫn xanh nghĩa là chưa có test giữ
// chỗ đó ("test giả xanh").
//
// Chạy: `npm run test:mutation` (tự bật emulator, khoảng một giờ). Lọc:
// `MUTANT_ONLY=vaultDocs npm run test:mutation` (chỉ bản nới có chữ đó
// trong tên). Xem danh sách bản nới: `node tests/mutation/run.mjs --list`.
//
// Hai kiểu nới:
// - mỗi dòng `allow ...: if <điều kiện>` đổi thành `if true` (mở hẳn);
// - mỗi hàm kiểm tra (trả đúng/sai) trong danh sách dưới đây đổi thành
//   `return true;`.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = new URL('../../', import.meta.url);

// Hàm kiểm tra được nới. Hàm lấy dữ liệu (đường dẫn, cấp, chi, hạn mức…)
// không nằm đây vì đổi thành `true` chỉ làm luật lỗi.
const PREDICATES = {
  'firestore.rules': [
    'signedIn', 'isMember', 'isAdmin', 'validLevel', 'seniorWritable',
    'adminOnly', 'validSyncDelete', 'serverStampedOrDelete', 'isClanMember',
    'validClanLevel', 'validClanDuties', 'isNonViewerClan', 'memberHasDuty',
    'hasDuty', 'personInMyBranch', 'personInMyBranchAfter',
    'memberContributionValid', 'campaignOpen', 'scholarshipVoidValid',
    'underLimit', 'isSysAdminUser', 'canCreateSpace', 'clanPaid',
    'clanPersonRoom', 'userPlanPaid', 'myFamilyPaid', 'vaultRoom',
    'validUserFamilyPointer', 'validUserFamilyIds', 'validUserClanPointer',
    'hasActiveUserSpacePointer', 'validEncryptedBlock', 'validVaultMetaWrite',
    'validVaultDocWrite',
  ],
  'storage.rules': [
    'signedIn', 'isImageUpload', 'isVaultBlobUpload', 'isFamilyMember',
    'validFamilyMediaCategory', 'isClanMember', 'isNonViewerClan',
    'memberHasClanDuty', 'hasClanDuty', 'personInMyClanBranch',
    'isLivingMinorUnclaimedChild', 'isChildOfMyClanPerson',
    'isSelfOrChildClanPerson', 'isMyUnapprovedSubmission',
    'isNewOwnSubmissionPrefix', 'isMySubmission', 'canReadClanScholarship',
    'validClanMediaCategory', 'canWriteClanGenealogy',
    'canWriteClanScholarship', 'canDeleteClanScholarship', 'roomFor',
    'familyStorageRoom', 'vaultStorageRoom',
  ],
};

// Bản nới không làm luật lỏng hơn, hoặc emulator không thử được (đã giải thích
// lý do): không tính là sót. Khoá là tên bản nới bỏ số dòng.
const EQUIVALENT = new Map([
  [
    'firestore.rules hàm signedIn',
    'mọi chỗ dùng đều đọc thêm request.auth.uid (trực tiếp hoặc qua isMember, isAdmin, isClanMember); chưa đăng nhập thì đọc lỗi và bị chặn',
  ],
  [
    'storage.rules hàm signedIn',
    'mọi chỗ dùng đều đọc thêm request.auth.uid; chưa đăng nhập thì đọc lỗi và bị chặn, nên bỏ signedIn() không mở thêm gì',
  ],
  [
    'storage.rules /clans/{cid}/media/{category}/{recordId}/{file} allow update',
    'emulator Storage xét cả lần ghi đè theo luật create, không bao giờ xét update (đã thử 18/12/2026, firebase-tools 15.38); luật update chỉ thử được trên máy chủ thật',
  ],
]);
const keyOf = (name) => name.replace(/:\d+ /, ' ');


/// Vị trí ký tự kết thúc biểu thức bắt đầu ở [from]: dấu `;` (hoặc `}` của
/// khối) đầu tiên ngoài mọi ngoặc và ngoài chuỗi.
function endOfExpr(src, from) {
  let depth = 0;
  let quote = null;
  for (let i = from; i < src.length; i++) {
    const c = src[i];
    if (quote) {
      if (c === '\\') i++;
      else if (c === quote) quote = null;
      continue;
    }
    if (c === '"' || c === "'") quote = c;
    else if (c === '/' && src[i + 1] === '/') {
      i = src.indexOf('\n', i);
      if (i < 0) return src.length;
    } else if (c === '(' || c === '[' || c === '{') depth++;
    else if (c === ')' || c === ']' || c === '}') {
      if (depth === 0) return i;
      depth--;
    } else if (c === ';' && depth === 0) return i;
  }
  return src.length;
}

const lineOf = (src, i) => src.slice(0, i).split('\n').length;

/// Đường `match` bao quanh vị trí [at], để tên bản nới dễ đọc.
function matchPathAt(src, at) {
  const stack = [];
  const re = /match\s+(\/\S+)\s*\{|\{|\}/g;
  let m;
  while ((m = re.exec(src)) && m.index < at) {
    if (m[1] !== undefined) stack.push(m[1].trim());
    else if (m[0] === '{') stack.push(null);
    else stack.pop();
  }
  return stack.filter(Boolean).join('').replace('/databases/{database}/documents', '').replace('/b/{bucket}/o', '') || '/';
}

function mutantsFor(file) {
  const src = readFileSync(new URL(file, root), 'utf8');
  const out = [];
  const allowRe = /allow\s+([a-z, ]+?)\s*:\s*if\s+/g;
  let m;
  while ((m = allowRe.exec(src))) {
    const start = m.index + m[0].length;
    const end = endOfExpr(src, start);
    const cond = src.slice(start, end).trim();
    if (cond === 'true') continue;
    out.push({
      file,
      name: `${file}:${lineOf(src, m.index)} ${matchPathAt(src, m.index)} allow ${m[1].trim()}`,
      text: src.slice(0, start) + 'true' + src.slice(end),
    });
  }
  for (const fn of PREDICATES[file]) {
    const fm = new RegExp(`function\\s+${fn}\\s*\\([^)]*\\)\\s*\\{`).exec(src);
    if (!fm) throw new Error(`${file}: không thấy hàm ${fn}`);
    const bodyStart = fm.index + fm[0].length;
    // Tìm `}` đóng thân hàm (thân có thể có nhiều câu let …; return …;).
    let close = bodyStart;
    let depth = 1;
    for (; close < src.length && depth > 0; close++) {
      if (src[close] === '{') depth++;
      else if (src[close] === '}') depth--;
    }
    out.push({
      file,
      name: `${file}:${lineOf(src, fm.index)} hàm ${fn}`,
      text: src.slice(0, bodyStart) + '\n      return true;\n    ' + src.slice(close - 1),
    });
  }
  return out;
}

const args = process.argv.slice(2);
const only = args.includes('--only')
  ? args[args.indexOf('--only') + 1]
  : process.env.MUTANT_ONLY || null;
let mutants = [...mutantsFor('firestore.rules'), ...mutantsFor('storage.rules')];
if (only) mutants = mutants.filter((x) => x.name.includes(only));
// Chia việc cho hai máy/hai emulator: MUTANT_FROM, MUTANT_TO (đếm từ 1, gồm cả hai đầu).
const from = Number(process.env.MUTANT_FROM || 1);
const to = Number(process.env.MUTANT_TO || mutants.length);
const offset = from - 1;
mutants = mutants.slice(offset, to);

if (args.includes('--list')) {
  for (const x of mutants) console.log(x.name);
  console.log(`${mutants.length} bản nới`);
  process.exit(0);
}

const dir = mkdtempSync(join(tmpdir(), 'rules-mutant-'));
const results = [];
for (const [i, x] of mutants.entries()) {
  const path = join(dir, x.file);
  writeFileSync(path, x.text);
  const env = { ...process.env };
  env[x.file === 'firestore.rules' ? 'FIRESTORE_RULES_FILE' : 'STORAGE_RULES_FILE'] = path;
  const t0 = Date.now();
  const r = spawnSync('npx', ['vitest', 'run', '--no-file-parallelism', '--bail=1', '--reporter=dot'], {
    cwd: root,
    env,
    encoding: 'utf8',
    timeout: 10 * 60 * 1000,
  });
  const output = `${r.stdout}\n${r.stderr}`;
  const broken = /compil|Parse error|INVALID_ARGUMENT|Unexpected '/i.test(output) && !/AssertionError|PERMISSION_DENIED|expected/i.test(output);
  const status = broken ? 'lỗi luật' : r.status === 0 ? 'SÓT' : 'bị bắt';
  // Test đầu tiên đỏ, để xem bản nới bị bắt đúng chỗ.
  const firstFail = (output.match(/FAIL\s+(tests\/\S+ > .*)/) ?? [])[1] ?? '';
  results.push({ ...x, status });
  console.log(`[${i + 1 + offset}/${mutants.length + offset}] ${status.padEnd(7)} ${((Date.now() - t0) / 1000).toFixed(0)}s  ${x.name}`);
  if (firstFail) console.log(`      ← ${firstFail.slice(0, 160)}`);
  if (broken) console.log(output.slice(0, 2000));
}

const survived = results.filter((x) => x.status === 'SÓT' && !EQUIVALENT.has(keyOf(x.name)));
const explained = results.filter((x) => x.status === 'SÓT' && EQUIVALENT.has(keyOf(x.name)));
const broken = results.filter((x) => x.status === 'lỗi luật');
console.log(`\n${results.length} bản nới: ${results.filter((x) => x.status === 'bị bắt').length} bị test bắt, ${explained.length} không tính (có lý do), ${survived.length} sót, ${broken.length} lỗi luật.`);
for (const x of explained) console.log(`  KHÔNG TÍNH: ${x.name} — ${EQUIVALENT.get(keyOf(x.name))}`);
for (const x of survived) console.log(`  SÓT: ${x.name}`);
for (const x of broken) console.log(`  LỖI LUẬT: ${x.name}`);
process.exit(survived.length || broken.length ? 1 : 0);
