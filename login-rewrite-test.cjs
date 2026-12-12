#!/usr/bin/env node
/* CarDeck 登录重写回归测试
   1) 动态：用 web/index.html 里的真实脚本（IIFE 内注入导出钩子）+ 最小 DOM 桩，跑 6 条行为断言。
   2) 静态契约：网页不再有账户屏障符号、原生不再有 accountSnapshotAfter、CCSession 文件读写存在。
   用法：node login-rewrite-test.cjs   （退出码 0 = 全绿）
*/
const fs = require('fs');
const vm = require('vm');
const path = require('path');

const ROOT = '/var/minis/workspace/CarDeck-v1.21.2';
const HTML = path.join(ROOT, 'web/index.html');
const VCM = path.join(ROOT, 'CarDeckWebVC.m');
const SESSION_M = path.join(ROOT, 'CCSession.m');

let pass = 0, fail = 0;
const fails = [];
function ok(cond, name, detail) {
  if (cond) { pass++; console.log('  PASS  ' + name); }
  else { fail++; fails.push(name + (detail ? ' → ' + detail : '')); console.log('  FAIL  ' + name + (detail ? ' → ' + detail : '')); }
}
function eq(actual, expected, name) {
  ok(actual === expected, name, 'got ' + JSON.stringify(actual) + ', want ' + JSON.stringify(expected));
}
function section(t) { console.log('\n== ' + t + ' =='); }

/* ---------- 构建沙盒（真实网页脚本 + DOM 桩） ---------- */
const buildSandbox = require('/var/minis/workspace/login-rewrite-sandbox.cjs');
const sandboxSource = buildSandbox(HTML);

section('动态行为（真实网页函数 + DOM 桩）');
try {
  vm.runInThisContext(sandboxSource, { filename: 'web-inline-sandbox.js' });
} catch (e) {
  console.log('  FAIL  沙盒加载：' + e.message);
  fail++;
}
const T = globalThis.__T;
ok(!!T && typeof T.applySession === 'function', '沙盒导出 applySession');
if (T) {
  const { state, applySession, applyNative, $ } = T;
  const bridge = T.bridge;
  const view = (id) => $('[data-view="' + id + '"]');
  const visible = (id) => {
    const el = view(id);
    return !!el && el.style.visibility !== 'hidden' && el.hidden !== true;
  };

  /* 1. 有凭据冷启动 → 已登录，主页面可见 */
  applySession({ signedIn: true, userName: '张三', userAvatar: '', carId: 'CAR-1',
                 model: '深蓝SL03', licensePlate: '粤B12345', pinSet: true, hasData: true, generation: 2 });
  eq(state.signedIn, true, '冷启动有凭据：state.signedIn=true');
  eq($('#profileName').textContent, '张三', '冷启动有凭据：资料卡显示昵称');
  eq($('#loginForm').hidden, true, '冷启动有凭据：登录表单隐藏');
  eq($('#logoutRow').hidden, false, '冷启动有凭据：退出按钮可见');
  eq($('#loginSubmitBtn').disabled, true, '冷启动有凭据：提交按钮禁用');
  eq($('#loginPanel').hidden, true, '冷启动有凭据：登录面板收起');
  ok(['overview', 'status', 'control', 'energy'].every(visible), '冷启动有凭据：主页面四个视图可见（无 visibility 屏障）',
     ['overview', 'status', 'control', 'energy'].filter((v) => !visible(v)).join(',') + ' 不可见');

  /* 2. 无凭据（退出后代数递增）→ 未登录 */
  applySession({ signedIn: false, userName: '', carId: '', model: '未获取', licensePlate: '', pinSet: false, hasData: false, generation: 3 });
  eq(state.signedIn, false, '无凭据：state.signedIn=false');
  eq($('#profileName').textContent, '未登录', '无凭据：资料卡显示未登录');
  eq($('#loginForm').hidden, false, '无凭据：登录表单可见');
  eq($('#logoutRow').hidden, true, '无凭据：退出按钮隐藏');
  eq($('#loginPanel').hidden, false, '无凭据：登录面板展开');
  eq($('#loginSubmitBtn').disabled, false, '无凭据：提交按钮可点');

  /* 3. 登录成功 → 已登录 + 面板收起 */
  bridge.loginResult(true, '登录成功');
  applySession({ signedIn: true, userName: '李四', carId: 'CAR-2', model: '深蓝S7',
                 licensePlate: '', pinSet: false, hasData: false, generation: 3 });
  eq(state.signedIn, true, '登录成功：已登录');
  eq($('#loginPanel').hidden, true, '登录成功：面板收起');
  eq($('#loginForm').hidden, true, '登录成功：表单隐藏');
  eq($('#logoutRow').hidden, false, '登录成功：退出按钮出现');
  eq($('#profileName').textContent, '李四', '登录成功：账户栏换成新昵称');

  /* 4. 退出 → 未登录 + 面板展开 */
  applySession({ signedIn: false, userName: '', carId: '', model: '未获取', licensePlate: '',
                 pinSet: false, hasData: false, generation: 4 });
  eq(state.signedIn, false, '退出：未登录');
  eq($('#loginPanel').hidden, false, '退出：面板展开');
  eq($('#loginForm').hidden, false, '退出：表单可见');
  eq($('#logoutRow').hidden, true, '退出：退出按钮隐藏');
  eq($('#accountValue').textContent, '登录', '退出：账户栏回到「登录」');

  /* 5. 登录后迟到的旧「未登录」快照不得回退 */
  applySession({ signedIn: true, userName: '王五', carId: 'CAR-3', model: '深蓝SL03',
                 licensePlate: '粤B99999', pinSet: true, hasData: true, generation: 10 });
  const nameBefore = $('#profileName').textContent;
  applySession({ signedIn: false, generation: 9 });                 // 旧代数的迟到快照
  eq(state.signedIn, true, '迟到旧会话（generation 更小）：不回退');
  eq($('#profileName').textContent, nameBefore, '迟到旧会话：账户栏姓名不变');
  applyNative({ signedIn: false, userName: '', model: '未获取', licensePlate: '', pinSet: false });  // 旧字段路径
  eq(state.signedIn, true, '旧字段 signedIn=false 的推送：不回退');
  bridge.profileEvent({ signedIn: false });                          // 旧桥 profileEvent
  eq(state.signedIn, true, '旧桥 profileEvent(false)：不回退');
  ok(typeof bridge.accountViewCleared === 'undefined', '旧桥 accountViewCleared 已移除');

  /* 6. 手填替换 → 清旧资料 */
  const oldPlate = '粤B99999';
  ok(String($('#profileSub').textContent).indexOf(oldPlate) >= 0, '替换前：资料卡显示旧车牌', String($('#profileSub').textContent));
  bridge.credentialsSaved(true, 'access 已存 · refresh 已存 · carId 已存', true);
  eq(state.userName, '', '手填替换：旧昵称已清');
  applySession({ signedIn: true, userName: '', carId: 'CAR-9', model: '', licensePlate: '', pinSet: false,
                 hasData: false, generation: 12 });
  eq($('#profileName').textContent, '用户名未获取', '手填替换：新账户未获取昵称时不残留旧昵称',
     String($('#profileName').textContent));
  ok(String($('#profileSub').textContent).indexOf(oldPlate) < 0, '手填替换：资料卡不再显示旧车牌',
     String($('#profileSub').textContent));
  eq(state.licensePlate, '', '手填替换：state.licensePlate 已清空');
}

/* ---------- 静态契约 ---------- */
section('静态契约');
const html = fs.readFileSync(HTML, 'utf8');
const vcm = fs.readFileSync(VCM, 'utf8');
const sessSrc = fs.existsSync(SESSION_M) ? fs.readFileSync(SESSION_M, 'utf8') : '';

const banned = ['accountViewCleared', 'accountViewBlocked', 'loginPending', 'loginSignedInAt'];
for (const sym of banned) {
  const hits = html.split(sym).length - 1;
  eq(hits, 0, 'web/index.html 不再含 ' + sym);
}
ok(/function\s+applySession\s*\(/.test(html), 'web 有 applySession 单点判定');
ok(/session\s*\(\s*s\s*\)\s*\{\s*applySession\(s\)/.test(html), 'CarDeckBridge.session(s) → applySession');
ok(/function\s+resetAccountData\s*\(/.test(html), 'web 有 resetAccountData（只清数据，不做屏障）');
eq(html.split('visibility=\'hidden\'').length - 1, 0, 'web 不再用 visibility:hidden 屏障');

const bannedNative = ['accountSnapshotAfter', 'accountViewCleared', 'accountViewGeneration'];
for (const sym of bannedNative) {
  eq(vcm.split(sym).length - 1, 0, 'CarDeckWebVC.m 不再含 ' + sym);
}
ok(/-\s*\(void\)emitSession/.test(vcm), 'CarDeckWebVC.m 有 emitSession');
ok(/CarDeckBridge\.session\(%@\)/.test(vcm), 'emitSession 下发 window.CarDeckBridge.session');
for (const hook of ['didFinishNavigation', 'isEqualToString:@"login"', 'isEqualToString:@"logout"', 'isEqualToString:@"saveCredentials"', 'isEqualToString:@"refresh"']) {
  ok(vcm.indexOf(hook) >= 0, 'CarDeckWebVC.m 保留分支 ' + hook);
}

ok(fs.existsSync(path.join(ROOT, 'CCSession.h')), 'CCSession.h 存在');
ok(sessSrc.length > 0, 'CCSession.m 存在');
for (const sym of ['session.json', 'NSDataWritingAtomic', 'NSDocumentDirectory', 'writeToFile', 'kSecClassGenericPassword']) {
  ok(sessSrc.indexOf(sym) >= 0, 'CCSession.m 含 ' + sym);
}
ok(/\+ \(NSDictionary<NSString \*, id> \*\)current/.test(sessSrc), 'CCSession +current');
ok(/\+ \(void\)updateAccess:/.test(sessSrc), 'CCSession +updateAccess:refresh:carId:');
ok(/\+ \(void\)updateProfileName:/.test(sessSrc), 'CCSession +updateProfileName:avatar:model:plate:');
ok(/\+ \(BOOL\)hasCredentials/.test(sessSrc), 'CCSession +hasCredentials');
ok(/\+ \(void\)clear/.test(sessSrc), 'CCSession +clear');
ok(/\[CCSession clear\]/.test(fs.readFileSync(path.join(ROOT, 'CCAPI.m'), 'utf8')), 'CCAPI clearCredentials 会清会话文件');
ok(/CCSession\.m/.test(fs.readFileSync(path.join(ROOT, 'project.yml'), 'utf8')), 'project.yml 已加入 CCSession.m');

section('结果');
console.log('PASS ' + pass + ' / FAIL ' + fail);
if (fail) { console.log('失败项：\n - ' + fails.join('\n - ')); process.exit(1); }
process.exit(0);
