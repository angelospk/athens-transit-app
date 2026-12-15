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
console.log('Apps Script inbox checks passed');
