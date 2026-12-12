/* Run: node tests/web-live-settings.test.js. No network, no vehicle APIs. */
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const html = fs.readFileSync(require('path').join(__dirname,'../web/index.html'),'utf8');
const model = html.slice(html.indexOf('  // System Live Activity only.'), html.indexOf('  /* ===== v1.8.7', html.indexOf('  // System Live Activity only.')));
const functions = html.slice(html.indexOf('  function liveSetNotice('), html.indexOf('  /* ---------------- tabs + sheet plumbing'));
function fixture(stored) {
  const data = new Map(stored ? [['uz-live-activity-layout-v1',JSON.stringify(stored)]] : []), messages = [], timers = [], intervals = [], elements = new Map(), listeners = {};
  const context = vm.createContext({TextEncoder, Set, Math, Date, JSON, Number, Object, String, Array,
    window:{webkit:{messageHandlers:{cardeck:{postMessage:p=>messages.push(p)}}},CarDeckBridge:null},
    localStorage:{getItem:k=>data.get(k)||null,setItem:(k,v)=>data.set(k,v)},
    document:{addEventListener:(kind,fn)=>listeners[kind]=fn},
    $:s=>elements.get(s)||null, $$:()=>[], esc:s=>String(s).replace(/[<>&"]/g,'_'),
    safeStore:k=> { const v=data.get(k); return v ? JSON.parse(v) : null; },
    nativePost:(type,p)=>messages.push({type,...p}),
    setTimeout:(fn,ms)=>{fn.delay=ms;timers.push(fn);return timers.length;},clearTimeout:()=>{},
    setInterval:(fn,ms)=>{fn.delay=ms;intervals.push(fn);return intervals.length;},clearInterval:()=>{}
  });
  vm.runInContext(model+'\n'+functions,context);
  const run = s=>vm.runInContext(s,context);
  context.window.CarDeckBridge = {livePreviewResult: ok => run(`livePreviewResult(${Boolean(ok)})`)};
  const plain = s=>JSON.parse(JSON.stringify(run(s)));
  return {run,plain,messages,timers,intervals,data,elements,listeners};
}
let n=0;function test(name,fn){fn();n++;console.log('PASS '+name);}
test('contract defaults and sparse encoding',()=>{
 const f=fixture(); assert.equal(f.run('liveCompact(liveActivityConfig.layout)'),'{"v":1}');
 assert.deepEqual(f.plain('liveActivityConfig.layout.regions.lockScreen.metrics'),['soc','power','range','eta','energy','cabin']);
 assert.deepEqual(f.plain('liveActivityConfig.layout.regions.expandedCenter.metrics'),[]);
 assert.equal(f.run('liveActivityConfig.layout.regions.compactLeading.showLabel'),false);
 assert.equal(f.run('liveActivityConfig.layout.regions.lockScreen.backgroundOpacity'),0.92);
});
test('unknown IDs deduplicated and limited, explicit hidden kept',()=>{
 const f=fixture();const r=f.plain(`liveNormalize({v:1,regions:{compactLeading:{metrics:['unknown','soc','soc','power']},expandedBottom:{metrics:['soc','power','voltage','current','eta']},lockScreen:{metrics:[]}}})`);
 assert.deepEqual(r.regions.compactLeading.metrics,['soc']);assert.equal(r.regions.expandedBottom.metrics.length,4);assert.deepEqual(r.regions.lockScreen.metrics,[]);
 assert.equal(f.run('liveNormalize({v:2})'),null);assert.equal(f.run('liveNormalize("invalid")'),null);
});
test('font, weight, design, color and background bounds',()=>{
 const f=fixture(),r=f.plain(`liveNormalize({v:1,regions:{compactLeading:{fontSize:99,valueColor:'red',weight:'invalid'},lockScreen:{fontSize:0,design:'serif',backgroundOpacity:7,iconColor:'#ab12cd'}}})`);
 assert.equal(r.regions.compactLeading.fontSize,16);assert.equal(r.regions.compactLeading.valueColor,'#FFFFFF');assert.equal(r.regions.compactLeading.weight,'semibold');
 assert.equal(r.regions.lockScreen.fontSize,14);assert.equal(r.regions.lockScreen.backgroundOpacity,1);assert.equal(r.regions.lockScreen.iconColor,'#AB12CD');assert.equal(r.regions.lockScreen.design,'serif');
});
test('startup render never sends preferences',()=>{const f=fixture();f.run('syncLiveActivityConfig()');assert.equal(f.messages.length,0);});
test('native is authoritative before edits; edits fence old snapshots',()=>{
 const f=fixture();f.run(`liveReceiveNative({liveActivityLayoutJSON:'{"v":1,"regions":{"minimal":{"metrics":["range"]}}}',liveActivityEnabled:false})`);
 assert.equal(f.run('liveActivityConfig.enabled'),false);assert.deepEqual(f.plain('liveActivityConfig.layout.regions.minimal.metrics'),['range']);
 f.run(`liveActivityConfig.layout.regions.minimal.metrics=['power'];liveMarkEdited();liveReceiveNative({liveActivityLayoutJSON:'{"v":1}',liveActivityEnabled:true})`);
 assert.deepEqual(f.plain('liveActivityConfig.layout.regions.minimal.metrics'),['power']);assert.equal(f.run('liveActivityConfig.enabled'),false);
});
test('save requires matching request ack and carries legacy fields',()=>{
 const f=fixture();f.run('liveMarkEdited();liveSave()');const p=f.messages[0];assert.equal(p.type,'liveActivityConfig');assert.equal(typeof p.requestId,'string');assert.equal(p.enabled,true);assert.equal(p.layoutJSON,'{"v":1}');assert.equal(typeof p.items,'string');assert.equal(p.compact,'power');
 assert.match(f.run('liveNotice'),/等待原生/);f.run(`liveActivityConfigResult({requestId:'other',ok:true,layoutJSON:'{"v":1}',enabled:true})`);assert.notEqual(f.run('livePending'),null);
 f.run(`liveActivityConfigResult({requestId:livePending.requestId,ok:true,layoutJSON:'{"v":1}',enabled:true})`);
 assert.equal(f.run('livePending'),null);assert.equal(f.run('liveDirty'),false);assert.match(f.run('liveNotice'),/原生已确认保存/);
});
test('failure and timeout never claim success; retries ignore old ack',()=>{
 const f=fixture();f.run('liveMarkEdited();liveSave()');const id=f.messages[0].requestId;
 f.run(`liveActivityConfigResult({requestId:livePending.requestId,ok:false,error:'设备不支持'})`);assert.match(f.run('liveNotice'),/设备不支持/);assert.equal(f.run('liveDirty'),true);
 f.run('liveSave()');f.timers[1]();assert.match(f.run('liveNotice'),/保存结果未知/);f.run('liveSave()');
 f.run(`liveActivityConfigResult({requestId:${JSON.stringify(id)},ok:true,layoutJSON:'{"v":1}',enabled:true})`);assert.notEqual(f.run('livePending'),null);
});
test('editing during save keeps newer draft and old snapshot cannot undo ack',()=>{
 const f=fixture();f.run(`liveMarkEdited();liveSave();liveActivityConfig.layout.regions.lockScreen.metrics=['soc'];liveMarkEdited();liveActivityConfigResult({requestId:livePending.requestId,ok:true,layoutJSON:'{"v":1}',enabled:true});liveReceiveNative({liveActivityLayoutJSON:'{"v":1}'})`);
 assert.deepEqual(f.plain('liveActivityConfig.layout.regions.lockScreen.metrics'),['soc']);assert.match(f.run('liveNotice'),/上一版/);assert.equal(f.run('liveDirty'),true);
});
test('restart restores pending draft without native overwrite',()=>{
 const f=fixture({v:1,enabled:false,layoutJSON:'{"v":1,"regions":{"minimal":{"metrics":[]}}}',dirty:true});f.run(`liveReceiveNative({liveActivityLayoutJSON:'{"v":1}',liveActivityEnabled:true})`);
 assert.equal(f.run('liveActivityConfig.enabled'),false);assert.deepEqual(f.plain('liveActivityConfig.layout.regions.minimal.metrics'),[]);
});
test('browser-only save and storage failure remain truthful',()=>{
 const f=fixture();f.run('window.webkit=null;liveSave()');assert.match(f.run('liveNotice'),/未保存到原生/);assert.equal(f.messages.length,0);
 f.run(`localStorage.setItem=()=>{throw Error('quota')};liveSave()`);assert.match(f.run('liveNotice'),/存储失败/);
});
test('over budget is blocked; hidden style fields roundtrip',()=>{
 const f=fixture();f.run(`liveActivityConfig.layout.accentColor='#151617';LIVE_REGIONS.forEach(row=>Object.assign(liveActivityConfig.layout.regions[row[0]],{valueColor:'#010203',labelColor:'#040506',iconColor:'#070809',weight:'regular',design:'monospaced',showIcon:false,showUnit:false,showLabel:['compactLeading','compactTrailing','minimal'].includes(row[0]),fontSize:row[3]+0.123456789012345,metrics:['fuelRange','voltage','current','evRange','outside','energy'].slice(0,row[2])}));liveActivityConfig.layout.regions.lockScreen.backgroundColor='#121314';liveActivityConfig.layout.regions.lockScreen.backgroundOpacity=0.3141592653589793`);
 assert.ok(f.run('liveBytes(liveCompact(liveActivityConfig.layout))')>2048);f.run('liveSave()');assert.equal(f.messages.length,0);assert.match(f.run('liveNotice'),/2048/);
});
test('Studio has four scenes with direct selectable slots',()=>{
 const f=fixture();
 let p=f.run('livePreviewHTML()');assert.match(p,/data-live-scene-canvas="compact"/);assert.match(p,/la-compact-pill/);
 assert.match(p,/data-live-slot-region="compactLeading"/);assert.match(p,/data-live-slot-region="compactTrailing"/);
 f.run("liveSelectScene('minimal')");p=f.run('livePreviewHTML()');assert.match(p,/data-live-scene-canvas="minimal"/);assert.match(p,/la-minimal-orb/);assert.equal(f.run('liveRegion'),'minimal');
 f.run("liveSelectScene('expanded')");p=f.run('livePreviewHTML()');assert.match(p,/la-expanded-shell/);
 for(const id of ['expandedLeading','expandedTrailing','expandedCenter','expandedBottom'])assert.match(p,new RegExp('data-live-slot-region="'+id+'"'));
 f.run("liveSelectSlot('expandedCenter')");assert.match(f.run('liveRegionEditorHTML()'),/展开 · 中间/);assert.match(f.run('livePreviewHTML()'),/data-live-slot-region="expandedCenter"[^>]*aria-pressed="true"/);
 f.run("liveSelectScene('lockScreen')");p=f.run('livePreviewHTML()');assert.match(p,/la-lock-card/);assert.match(p,/data-live-lock-slot="gauge"/);assert.match(p,/data-live-lock-slot="kpi"/);
 f.run("liveSelectSlot('lockScreen','gauge')");let inspector=f.run('liveRegionEditorHTML()');assert.match(inspector,/锁屏 · 电量仪表/);assert.match(inspector,/data-live-metric="soc"/);assert.doesNotMatch(inspector,/data-live-metric="power"/);
 f.run("liveSelectSlot('lockScreen','kpi')");inspector=f.run('liveRegionEditorHTML()');assert.match(inspector,/锁屏 · KPI/);assert.doesNotMatch(inspector,/data-live-metric="soc"/);assert.match(inspector,/data-live-metric="power"/);
});
test('four presets generate complete normalized v1 drafts within budget',()=>{
 for(const id of ['charge','minimal','range','monitor']){
  const f=fixture();assert.equal(f.run(`liveApplyPreset(${JSON.stringify(id)})`),true);
  assert.equal(f.run('liveDirty'),true);assert.equal(f.run('liveHistory.length'),1);assert.equal(f.run('liveFuture.length'),0);
  assert.equal(f.run('liveCompact(liveActivityConfig.layout)'),f.run(`liveCompact(livePresetConfig(${JSON.stringify(id)}))`));
  assert.equal(f.run('liveNormalize(liveCompact(liveActivityConfig.layout))!==null'),true);
  assert.ok(f.run('liveBytes(liveCompact(liveActivityConfig.layout))')<=2048);
  assert.equal(f.run('Object.keys(liveActivityConfig.layout.regions).length'),8);
  assert.match(f.run('liveNotice'),/预设/);assert.ok(f.data.get('uz-live-activity-layout-v1').includes('"dirty":true'));
 }
 const f=fixture();f.run("liveApplyPreset('minimal')");assert.deepEqual(f.plain('liveActivityConfig.layout.regions.compactTrailing.metrics'),[]);assert.deepEqual(f.plain('liveActivityConfig.layout.regions.lockScreen.metrics'),['soc','range']);
 f.run("liveApplyPreset('monitor')");assert.equal(f.run('liveActivityConfig.layout.regions.lockScreen.metrics.length'),6);assert.equal(f.run('liveActivityConfig.layout.regions.expandedBottom.metrics.length'),4);
});
test('undo redo use pre-edit snapshots, branch clears redo, history is bounded',()=>{
 const f=fixture(),original=f.run('liveSnapshot()');
 f.run("liveEdit(()=>{liveActivityConfig.layout.regions.compactLeading.metrics=['power']})");
 assert.deepEqual(f.plain('liveActivityConfig.layout.regions.compactLeading.metrics'),['power']);assert.equal(f.run('liveFuture.length'),0);
 f.run('liveUndo()');assert.equal(f.run('liveSnapshot()'),original);assert.equal(f.run('liveFuture.length'),1);assert.equal(f.run('liveDirty'),true);
 f.run('liveRedo()');assert.deepEqual(f.plain('liveActivityConfig.layout.regions.compactLeading.metrics'),['power']);assert.equal(f.run('liveFuture.length'),0);
 f.run('liveUndo()');f.run("liveEdit(()=>{liveActivityConfig.layout.regions.compactLeading.valueColor='#ABCDEF'})");assert.equal(f.run('liveFuture.length'),0);
 for(let i=0;i<75;i++)f.run(`liveEdit(()=>{liveActivityConfig.layout.regions.compactLeading.fontSize=${10+(i%7)}})`);
 assert.equal(f.run('liveHistory.length'),60);assert.equal(f.run('LIVE_HISTORY_LIMIT'),60);
 f.run("liveActivityConfig.enabled=false;liveMarkEdited();liveReceiveNative({liveActivityLayoutJSON:'{\"v\":1}',liveActivityEnabled:true})");assert.equal(f.run('liveActivityConfig.enabled'),false);
});
test('reset is legal normalized v1 and participates in undo and draft persistence',()=>{
 const f=fixture();f.run("liveApplyPreset('monitor');liveEdit(()=>{liveActivityConfig.layout.regions.expandedBottom.metrics=['soc','power','voltage','current']})");
 f.run("liveEdit(()=>{liveActivityConfig.layout=liveNormalize({v:1})})");assert.equal(f.run('liveCompact(liveActivityConfig.layout)'),'{"v":1}');assert.equal(f.run('liveDirty'),true);
 f.run('liveUndo()');assert.deepEqual(f.plain('liveActivityConfig.layout.regions.expandedBottom.metrics'),['soc','power','voltage','current']);
 assert.ok(f.data.get('uz-live-activity-layout-v1').includes('"dirty":true'));
});
test('inspector exposes 15 categorized metrics, independent styles and lock-only background',()=>{
 const f=fixture(),html=f.run('liveRegionEditorHTML()');
 for(const name of ['电量','充电','温度','续航','其他'])assert.match(html,new RegExp('<h5>'+name+'</h5>'));
 const ids=f.plain('LIVE_ITEMS.map(x=>x[0])');assert.equal(ids.length,15);for(const id of ids)assert.match(html,new RegExp('data-live-metric="'+id+'"'));
 assert.match(html,/data-live-field="valueColor"/);assert.match(html,/data-live-field="labelColor"/);assert.match(html,/data-live-field="iconColor"/);assert.doesNotMatch(html,/data-live-field="backgroundColor"/);
 f.run("liveEdit(()=>{liveActivityConfig.layout.regions.compactLeading.weight='bold'})");assert.equal(f.run("liveActivityConfig.layout.regions.compactTrailing.weight"),'semibold');
 f.run("liveSelectScene('lockScreen')");const lock=f.run('liveRegionEditorHTML()');assert.match(lock,/data-live-field="backgroundColor"/);assert.match(lock,/data-live-field="backgroundOpacity"/);
});
test('region caps and explicit hiding survive normalization; lock gauge owns SOC only',()=>{
 const f=fixture();f.run("liveActivityConfig.layout.regions.compactLeading.metrics=[];liveActivityConfig.layout.regions.lockScreen.metrics=['power','soc','range','eta','energy','cabin','odo'];liveActivityConfig.layout=liveNormalize(liveActivityConfig.layout)");
 const n=f.plain('liveNormalize(liveActivityConfig.layout)');assert.deepEqual(n.regions.compactLeading.metrics,[]);assert.equal(n.regions.lockScreen.metrics.length,6);
 assert.match(f.run('livePreviewHTML()'),/compactLeading.*?<span class="la-slot-empty">＋ 添加指标/);
 f.run("liveSelectSlot('lockScreen','kpi')");assert.deepEqual(f.plain('liveSelectedInspectorMetrics()'),['power','range','eta','energy','cabin']);
 f.run("liveSelectSlot('lockScreen','gauge')");assert.deepEqual(f.plain('liveInspectorMetrics()'),['soc']);
});
test('preview prioritizes real state, labels demo fallback and preserves negative temperatures',()=>{
 const f=fixture();let p=f.run('livePreviewHTML()');
 assert.match(p,/演示预览 · 非实时车辆数据/);assert.match(p,/非系统画面/);assert.match(p,/演示 电量 72/);assert.match(p,/aria-pressed="true"/);
 f.run('state={soc:62,chargePower:6.6,packVoltage:359.4,chargeAmp:18.8,kwh:11.4,tempRange:"18–20 °C",cabin:19,outside:8,chargeMinutes:48,range:447,ev:75,fuelRange:372,health:98,odo:2846,chargeGun:"交流",chargingOn:true}');
 p=f.run('livePreviewHTML()');assert.match(p,/实时数据预览 · 非系统画面/);assert.match(p,/实时 电量 62 %/);assert.match(p,/>62</);
 f.run('liveActivityConfig.layout.regions.compactLeading.showLabel=true');assert.match(f.run('livePreviewHTML()'),/电量/);
 assert.match(f.run("liveMetricHTML('outside',liveActivityConfig.layout.regions.lockScreen)"),/>8</);
 f.run('state.outside=-3');assert.match(f.run("liveMetricHTML('outside',liveActivityConfig.layout.regions.lockScreen)"),/-3|−3/);
 f.run('state=undefined;livePreviewMissing=true');p=f.run('livePreviewHTML()');assert.match(p,/演示预览/);assert.match(p,/未知 电量 未知/);assert.match(p,/—/);assert.doesNotMatch(p,/>72</);
});
test('lock canvas has SOC ring and separate KPI grid; unknown SOC is empty and has no percent',()=>{
 const f=fixture();f.run("liveSelectScene('lockScreen')");let p=f.run('livePreviewHTML()');
 assert.match(p,/la-lock-gauge/);assert.match(p,/la-lock-kpi-slot/);assert.match(p,/la-lock-foot/);assert.match(p,/rgba\(16,16,20,0.92\)/);assert.match(p,/stroke-dasharray:199\.1/);assert.match(p,/>72<em>%/);
 assert.doesNotMatch(p,/la-lock-kpi[^>]*>.*?实时 电量/s);
 f.run('state={soc:62,chargingOn:true,chargePower:6.6}');p=f.run('livePreviewHTML()');assert.match(p,/>62<em>%/);assert.match(p,/充电中 6\.6 kW/);assert.match(p,/来源 \d{2}:\d{2}/);assert.match(p,/实时数据预览/);
 f.run('livePreviewMissing=true');p=f.run('livePreviewHTML()');assert.match(p,/stroke-dasharray:0\.0/);assert.match(p,/la-lock-gauge-center[^>]*><span>—<\/span>/);assert.doesNotMatch(p,/—<em>%/);assert.match(p,/状态 —/);
 f.run("livePreviewMissing=false;liveActivityConfig.layout.regions.lockScreen.metrics=['power','range']");p=f.run('livePreviewHTML()');assert.match(p,/la-lock-gauge[^>]*><span class="la-slot-empty">/);assert.doesNotMatch(p,/la-ring-fill/);
});
test('editing input updates config and only refreshes preview within 120ms without rebuilding inspector',()=>{
 const f=fixture(),preview={innerHTML:'',setAttribute:()=>{}},inspector={innerHTML:'KEEP FOCUS'};
 f.elements.set('#livePreview',preview);f.elements.set('#liveInspector',inspector);
 const before=f.timers.length;
 f.listeners.input({target:{matches:s=>s==='[data-live-field]',dataset:{liveField:'valueColor'},value:'#ABCDEF',checked:false}});
 assert.equal(f.timers.length,before+1);assert.equal(f.run('liveActivityConfig.layout.regions.compactLeading.valueColor'),'#ABCDEF');assert.equal(f.run('liveHistory.length'),1);
 assert.ok(f.timers[f.timers.length-1].delay<=120);assert.equal(preview.innerHTML,'');assert.equal(inspector.innerHTML,'KEEP FOCUS');
 f.timers[f.timers.length-1]();assert.match(preview.innerHTML,/#ABCDEF/);assert.equal(inspector.innerHTML,'KEEP FOCUS');
 f.listeners.input({target:{matches:()=>false,dataset:{},value:'',checked:false}});assert.equal(f.timers.length,before+1);
});
test('change after input does not create a duplicate history item or false validation error',()=>{
 const f=fixture(),target={matches:s=>s==='[data-live-field]',dataset:{liveField:'fontSize'},value:'14',checked:false};
 f.listeners.input({target});const notice=f.run('liveNotice');f.listeners.change({target});assert.equal(f.run('liveHistory.length'),1);assert.equal(f.run('liveNotice'),notice);assert.equal(f.run('liveActivityConfig.layout.regions.compactLeading.fontSize'),14);
 target.value='';f.listeners.change({target});assert.match(f.run('liveNotice'),/有效数值/);assert.equal(f.run('liveActivityConfig.layout.regions.compactLeading.fontSize'),14);
});
test('preset and enable edits during save retain newer draft and reject old snapshots',()=>{
 const f=fixture();f.run('liveMarkEdited();liveSave()');const first=f.messages[0];assert.equal(first.layoutJSON,'{"v":1}');
 f.run("liveApplyPreset('range');liveEdit(()=>{liveActivityConfig.enabled=false})");
 f.run(`liveActivityConfigResult({requestId:${JSON.stringify(first.requestId)},ok:true,layoutJSON:'{"v":1}',enabled:true});liveReceiveNative({liveActivityLayoutJSON:'{"v":1}',liveActivityEnabled:true})`);
 assert.equal(f.run('liveActivityConfig.enabled'),false);assert.deepEqual(f.plain('liveActivityConfig.layout.regions.expandedLeading.metrics'),['range']);assert.equal(f.run('liveDirty'),true);assert.match(f.run('liveNotice'),/上一版/);
 f.run('liveSave()');assert.equal(f.messages.length,2);assert.equal(f.messages[1].enabled,false);assert.equal(f.messages[1].layoutJSON,f.run('liveCompact(liveActivityConfig.layout)'));assert.notEqual(f.messages[1].requestId,first.requestId);
 f.run(`liveActivityConfigResult({requestId:${JSON.stringify(first.requestId)},ok:true,layoutJSON:'{"v":1}',enabled:true})`);assert.notEqual(f.run('livePending'),null);
});
test('preview refresh timer is shared and never sends a native preview request',()=>{
 const f=fixture(),preview={innerHTML:'',setAttribute:()=>{}};f.elements.set('#livePreview',preview);
 f.run('liveSchedulePreview();liveSchedulePreview()');assert.equal(f.timers.length,2); // one cancelled, one active; no DOM rebuild until active timer fires
 assert.equal(preview.innerHTML,'');assert.equal(f.messages.length,0);f.timers[1]();assert.match(preview.innerHTML,/非系统画面/);assert.equal(f.messages.length,0);
});
test('temporary Live Activity preview is independent, bounded to 30s and stops only demo',()=>{
 const f=fixture(),body={querySelector:()=>true,innerHTML:''};f.elements.set('#toolBody',body);f.run('livePreviewSetActive(true,false)');
 assert.equal(f.run('islandPreviewActive'),true);assert.equal(f.messages[0].type,'liveActivityPreview');assert.equal(f.messages.length,1);
 assert.match(body.innerHTML,/aria-checked="true"/);assert.match(body.innerHTML,/30 秒后自动关闭/);
 f.run('livePreviewSetActive(false,false)');assert.equal(f.run('islandPreviewActive'),false);assert.equal(f.messages[1].type,'liveActivityStopPreview');
 assert.equal(f.run('liveActivityConfig.enabled'),true);
 f.run('livePreviewSetActive(true,false);window.CarDeckBridge.livePreviewResult(false)');assert.equal(f.run('islandPreviewActive'),false);assert.equal(f.messages.at(-1).type,'liveActivityPreview');
 assert.match(body.innerHTML,/aria-checked="false"/);
});
test('temporary preview countdown sends stop at expiry',()=>{
 const f=fixture(),body={querySelector:()=>true,innerHTML:''};f.elements.set('#toolBody',body);f.run('livePreviewSetActive(true,false)');
 f.run('islandPreviewEndsAt=Date.now()-1');f.intervals[0]();
 assert.equal(f.run('islandPreviewActive'),false);assert.equal(f.messages.at(-1).type,'liveActivityStopPreview');
});
test('fixed charging status preview has four read-only scenes and keeps app capsule separate',()=>{
 assert.ok(html.includes('CarDeck · 应用内胶囊预览'));assert.ok(html.includes('applyNative(p) { liveReceiveNative(p || {}); }'));
 assert.ok(html.includes("nativePost('liveActivityPreview')"));assert.ok(html.includes("nativePost('liveActivityStopPreview')"));assert.ok(html.includes('data-preview-switch'));assert.ok(html.includes('data-tool="islandEditor"'));assert.ok(html.includes('>充电灵动岛<'));assert.ok(html.includes("kind === 'islandEditor'"));
 assert.ok(html.includes('id="toolSheet"'));assert.ok(html.includes('>灵动岛与提醒<'));assert.ok(!html.includes('${liveSettingsHTML()}'));assert.ok(!html.includes('id="liveSettings"'));
 assert.ok(html.includes('la-fixed-preview'));assert.ok(html.includes('la-terminal-island'));assert.ok(html.includes('la-terminal-lock'));assert.ok(html.includes('只读车况'));
 const preview=fixture().run("islandEditorHTML({soc:61,chargePower:4.8,packVoltage:360,chargeAmp:13,tempRange:'20–22°C',chargeMinutes:48,range:420,cabin:20,outside:5})");assert.ok(!preview.includes('data-live-save'));assert.ok(!preview.includes('data-live-preset'));assert.ok(!preview.includes('data-live-metric='));assert.ok(!preview.includes('data-live-field='));assert.match(preview,/61/);assert.match(preview,/4\.8 kW/);
});
console.log(`${n} tests passed`);
