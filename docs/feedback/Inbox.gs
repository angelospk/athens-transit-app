// Standalone Apps Script project. Never replace the form's Code.gs.
const BOOK = '1t0OIZ7bz-C6XjuJHWlGcQD86PrAkIVLf-gdoBkJ5hw8';
const QUEUES = ['Triage', 'StopReview'];
const ISSUE_URL = /^https:\/\/github\.com\/angelospk\/(athens-transit-app|staseis-map|staseis-rt)\/issues\/\d+$/;
const HEAD = ['ID', 'Feedback row', 'Status', 'Suggestion', 'Last checked',
              'Decision', 'Repo', 'Public title', 'Public description', 'Existing issue', 'Created issue'];

function setupInbox() {
  const book = SpreadsheetApp.openById(BOOK);
  source_(book);
  for (const name of QUEUES) {
    const sheet = book.getSheetByName(name) || book.insertSheet(name);
    if (!sheet.getLastRow()) {
      sheet.appendRow(HEAD);
      sheet.setFrozenRows(1);
    }
    queue_(book, name);
  }
  const props = PropertiesService.getScriptProperties();
  if (!props.getProperty('INBOX_KEY')) {
    props.setProperty('INBOX_KEY', Utilities.getUuid() + Utilities.getUuid());
  }
}

function source_(book) {
  const sheet = book.getSheetByName('Feedback');
  const head = sheet.getRange(1, 1, 1, 8).getDisplayValues()[0];
  if (head.slice(0, 4).join('|') !== 'Ώρα|Κείμενο|Έκδοση|Σελίδα' || head[7] !== 'Verified') {
    throw Error('Unexpected Feedback headers');
  }
  const n = sheet.getLastRow() - 1;
  if (!n) return [];
  const values = sheet.getRange(2, 1, n, 4).getDisplayValues();
  const verified = sheet.getRange(2, 8, n, 1).getValues();
  return values.map((r, i) => [...r, verified[i][0] === true]);
}

function queue_(book, name) {
  if (!QUEUES.includes(name)) throw Error('Unknown queue');
  const sheet = book.getSheetByName(name);
  const rows = sheet.getDataRange().getDisplayValues();
  if (rows.shift().join('|') !== HEAD.join('|')) throw Error('Unexpected queue headers');
  return {sheet, rows};
}

function decide_(book, req) {
  const fields = ['decision','area','title','body','issue'];
  const supplied = fields.filter(f => Object.prototype.hasOwnProperty.call(req, f));
  if (!supplied.length || Object.keys(req).some(k => !['action','key','queue','id',...fields].includes(k)) ||
      typeof req.id !== 'string' || !/^[a-f0-9]{16}$/.test(req.id)) throw Error('Bad decision');
  for (const field of supplied) {
    const value = req[field];
    if (typeof value !== 'string' || /^\s*[=+@-]/.test(value) ||
        (field === 'decision' && !/^[A-Za-z0-9 .:#_()-]{0,200}$/.test(value)) ||
        (field === 'area' && !['','app','web','rt'].includes(value)) ||
        (field === 'title' && value.length > 300) ||
        (field === 'body' && value.length > 10000) ||
        (field === 'issue' && value && !ISSUE_URL.test(value))) throw Error('Bad field');
  }
  const {sheet, rows} = queue_(book, req.queue);
  const ids = rows.map(r => r[0]);
  const index = ids.indexOf(req.id);
  if (index < 0 || index !== ids.lastIndexOf(req.id)) throw Error('Missing or ambiguous ID');
  // Write approval last, after all supplied public fields.
  for (const field of supplied.reverse()) {
    const cell = sheet.getRange(index + 2, 6 + fields.indexOf(field));
    cell.setNumberFormat('@');
    cell.setValue(req[field]);
  }
  SpreadsheetApp.flush();
}

function image_(book, row) {
  const sheet = book.getSheetByName('Feedback');
  if (!Number.isInteger(row) || row < 2 || row > sheet.getLastRow()) throw Error('Bad row');
  const url = sheet.getRange(row, 6).getDisplayValues()[0][0];
  if (!url) return null;
  const match = /^https:\/\/drive\.google\.com\/(?:file\/d\/|open\?id=)([\w-]{10,})(?:\/view)?(?:[?&][^\s]*)?$/.exec(url);
  if (!match) throw Error('Bad Drive URL');
  const file = DriveApp.getFileById(match[1]);
  const type = file.getMimeType();
  const limit = 2 * 1024 * 1024;
  if (!['image/jpeg','image/png','image/webp'].includes(type) || file.getSize() > limit) {
    throw Error('Bad image');
  }
  const bytes = file.getBlob().getBytes();
  if (bytes.length > limit) throw Error('Bad size');
  return {type, url, data:Utilities.base64Encode(bytes)};
}

function doPost(e) {
  const json = x => ContentService.createTextOutput(JSON.stringify(x))
    .setMimeType(ContentService.MimeType.JSON);
  try {
    if (e.postData.length > 200000) return json({ok:false});
    const req = JSON.parse(e.postData.contents);
    const key = PropertiesService.getScriptProperties().getProperty('INBOX_KEY');
    if (!key || req.key !== key) return json({ok:false});
    const lock = LockService.getScriptLock();
    lock.waitLock(10000);
    try {
      const book = SpreadsheetApp.openById(BOOK);
      if (req.action === 'read') {
        return json({ok:true, source:source_(book), queues:QUEUES.map(n => queue_(book,n).rows)});
      }
      if (req.action === 'decide') {
        decide_(book, req);
        return json({ok:true});
      }
      if (req.action === 'image') return json({ok:true, image:image_(book, req.row)});
      if (req.action !== 'update') throw Error('Unknown action');
      for (const [queue,id,row,status,note,linked] of req.updates) {
        if (!QUEUES.includes(queue)) throw Error('Unknown queue');
        if (linked && !ISSUE_URL.test(linked)) throw Error('Bad link');
        if (!/^[a-f0-9]{16}$/.test(id) || !Number.isInteger(row) ||
            !/^[a-z_]+$/.test(status) || !/^[A-Za-z0-9 .:#_()-]{1,200}$/.test(note)) {
          throw Error('Invalid update');
        }
      }
      for (const name of QUEUES) {
        const {sheet, rows} = queue_(book, name);
        const index = new Map(rows.map((r,i) => [r[0], i+2]));
        if (index.size !== rows.length) throw Error('Duplicate queue ID');
        for (const [queue,id,row,status,note,linked] of req.updates) {
          if (queue !== name) continue;
          // F:J are exclusively human input. Never overwrite an approval.
          const at = index.get(id) || sheet.getLastRow()+1;
          if (at > sheet.getMaxRows()) sheet.insertRowsAfter(sheet.getMaxRows(), 100);
          sheet.getRange(at,1).setNumberFormat('@');
          sheet.getRange(at,1,1,5).setValues([[id,row,status,note,new Date()]]);
          if (linked) sheet.getRange(at,11).setValue(linked);
          index.set(id,at);
        }
      }
      SpreadsheetApp.flush();
      return json({ok:true});
    } finally { lock.releaseLock(); }
  } catch (_) { return json({ok:false}); }
}
