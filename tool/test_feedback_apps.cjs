const {readFileSync} = require('node:fs');
const {runInNewContext} = require('node:vm');
const assert = require('node:assert/strict');

function sheet(rows = []) {
  let capacity = Math.max(1,rows.length);
  return {
    getMaxRows:()=>capacity, insertRowsAfter:(at,n)=>{assert.equal(at,capacity);capacity+=n},
    rows, getLastRow: () => rows.length, appendRow: row => rows.push(row),
    setFrozenRows() {}, getDataRange: () => ({ getDisplayValues: () => rows.slice() }),
    getRange(start,col,n=1,m=1) {
      assert.ok(start+n-1 <= capacity);
      const read = () => rows.slice(start-1,start-1+n).map(r=>r.slice(col-1,col-1+m));
      return {
        getDisplayValues: read, getValues: read, setNumberFormat() {},
        setValues([r]) { const dest = rows[start-1] ||= Array(11).fill(''); dest.splice(col-1,m,...r); },
        setValue(v) { rows[start-1][col-1] = v; }
      };
    }
  };
}
const tabs = {Feedback:sheet([['Ώρα','Κείμενο','Έκδοση','Σελίδα','','','','Verified'],
                              ['1','text','v','page','device','image','log',true]])};
const book = {getSheetByName:n=>tabs[n],insertSheet:n=>tabs[n]=sheet()};
let key;
const ctx = {
  PropertiesService:{getScriptProperties:()=>({getProperty:()=>key,setProperty:(_,k)=>key=k})},
  SpreadsheetApp:{openById:()=>book,flush(){}}, Utilities:{getUuid:()=>'random'},
  LockService:{getScriptLock:()=>({waitLock(){},releaseLock(){}})},
  ContentService:{createTextOutput:s=>({setMimeType:()=>JSON.parse(s)}),MimeType:{JSON:1}}
};
runInNewContext(readFileSync('docs/feedback/Inbox.gs','utf8'),ctx);
const request = data => ctx.doPost({postData:{contents:JSON.stringify(data),length:100}});
assert.equal(request({action:'read'}).ok,false);
ctx.setupInbox();
ctx.setupInbox();
assert.equal(request({key:'bad',action:'read'}).ok,false);
assert.deepEqual(request({key,action:'read'}).source,[['1','text','v','page',true]]);
const row = ['Triage','0123456789abcdef',2,'review','location',''];
const update = () => request({key,action:'update',updates:[row]}).ok;
assert.equal(request({key,action:'update',updates:[row,['BadQueue']]}).ok,false);
assert.equal(tabs.Triage.rows.length,1);
assert.equal(update(),true);
tabs.Triage.rows[1][5] = 'archive';
assert.equal(update(),true);
assert.equal(tabs.Triage.rows.length,2);
assert.equal(tabs.Triage.rows[1][5],'archive');
row[4]='=1+1';
assert.equal(update(),false);
assert.equal(tabs.StopReview.rows.length,1);

const issue = 'https://github.com/angelospk/staseis-map/issues/12';
const target = {action:'decide', queue:'Triage', id:row[1]};
const decision = {...target, decision:'create ' + row[1], area:'web', title:'Title', body:'Body', issue};
const current = tabs.Triage.rows[1];
current[10] = issue;
const before = current.slice();
assert.equal(request(decision).ok, false);
assert.deepEqual(current, before);
assert.equal(request({key,...decision}).ok, true);
assert.deepEqual(current, [...before.slice(0,5), decision.decision,'web','Title','Body',issue,issue]);
assert.equal(request({key,...target,issue:''}).ok, true);
const human = [decision.decision,'web','Title','Body',''];
assert.deepEqual(current.slice(5,10), human);
row[4] = 'queued';
assert.equal(request({key,action:'update',updates:[[...row,'archive','rt','bad','bad',issue]]}).ok,true);
assert.deepEqual(current.slice(5,10), human);
const unchanged = JSON.stringify(tabs.Triage.rows);
for (const bad of [{queue:'Feedback'}, {id:'bad'}, {id:'a'.repeat(16)}, {area:'bad'},
                   {decision:'x'.repeat(201)}, {title:'x'.repeat(301)}, {body:'x'.repeat(10001)},
                   {issue:issue+'?bad'}, {body:null}, {status:'done'}, {title:'=1'}, {body:' +1'},
                   {decision:'-1'}, {body:'@bad'}]) {
  assert.equal(request({key,...decision,decision:'archive',...bad}).ok,false);
  assert.equal(JSON.stringify(tabs.Triage.rows), unchanged);
}
assert.equal(request({key,action:'update',updates:[['StopReview',...row.slice(1)]]}).ok,true);
assert.equal(request({key,...target,queue:'StopReview',decision:'done'}).ok,true);
assert.equal(tabs.StopReview.rows[1][5],'done');

const image = {action:'image',row:2};
const url = 'https://drive.google.com/file/d/synthetic_id-123/view?usp=drivesdk';
const bytes = Buffer.from('synthetic image');
let mime = 'image/png', size = bytes.length, reads = 0;
ctx.DriveApp = {getFileById(id) {
  assert.equal(id,'synthetic_id-123');
  return {getMimeType:()=>mime, getSize:()=>size, getBlob:()=>{reads++;return {getBytes:()=>bytes}}};
}};
ctx.Utilities.base64Encode = b => b.toString('base64');
tabs.Feedback.rows[1][5] = url;
assert.equal(request(image).ok,false);
for (const row of [1,3,2.1,'2']) assert.equal(request({key,...image,row}).ok,false);
assert.equal(reads,0);
assert.deepEqual(request({key,...image}),{ok:true,image:{type:mime,url,data:bytes.toString('base64')}});
mime = 'text/html';
assert.equal(request({key,...image}).ok,false);
mime = 'image/jpeg';
size = 2*1024*1024+1;
assert.equal(request({key,...image}).ok,false);
assert.equal(reads,1);
size = bytes.length;
tabs.Feedback.rows[1][5] = 'https://drive.google.com/file/d/!/view';
assert.equal(request({key,...image}).ok,false);
tabs.Feedback.rows[1][5] = '';
assert.deepEqual(request({key,...image}),{ok:true,image:null});
console.log('Apps Script inbox checks passed');
