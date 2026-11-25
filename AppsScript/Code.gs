/**
 * Timeline — Google Apps Script web app that keeps tasks and notes in sync across devices.
 *
 * SETUP (one time):
 *   1. Create a Google Sheet (any name) → Extensions → Apps Script. Replace Code.gs with this file.
 *   2. Change SECRET_TOKEN below to a long random string (letters, digits, dashes). You paste it into the app.
 *   3. Deploy → New deployment → type "Web app"
 *        Execute as: Me      Who has access: Anyone
 *      Authorize when prompted (it needs Sheets and Drive), then copy the Web app URL (ends in /exec).
 *   4. In Timeline: Settings → Google Sheet sync → paste URL and token → Connect.
 *   After editing this script later: Deploy → Manage deployments → Edit → Version: New version.
 *
 * The script creates a "Tasks" tab (one row per task), a "Notes" tab (one row per note) and a
 * Drive folder "Timeline Drawings" for handwriting and note pages (note-<id>.json). Rows with deleted = TRUE are deletions waiting to reach every device; they are
 * purged after 30 days. Editing a row by hand stamps its updatedAt, so your edit wins the next sync.
 */

const SECRET_TOKEN = 'CHANGE-ME-to-a-long-random-string';
const SHEET_NAME = 'Tasks';
const DRAWINGS_FOLDER = 'Timeline Drawings';
const TOMBSTONE_DAYS = 30;

const HEADERS = ['id', 'title', 'notes', 'kind', 'category', 'priority', 'start', 'isAllDay',
  'durationMinutes', 'reminderEnabled', 'repeat', 'location', 'subtasks', 'completedKeys',
  'createdAt', 'updatedAt', 'deleted', 'drawingUpdatedAt'];
const COL = HEADERS.reduce((m, h, i) => (m[h] = i, m), {});

const NOTES_SHEET = 'Notes';
const NOTE_HEADERS = ['id', 'title', 'text', 'pinned', 'pages', 'createdAt', 'updatedAt', 'deleted'];

const TASKS = { name: SHEET_NAME, headers: HEADERS };
const NOTES = { name: NOTES_SHEET, headers: NOTE_HEADERS };

// MARK: - Entry points

function doGet(e) {
  return handle_(e && e.parameter && e.parameter.token, () => {
    const action = e.parameter.action || 'ping';
    if (action === 'ping') return { taskCount: readRows_().filter(r => r.deleted !== 'TRUE').length };
    if (action === 'drawing') return { data: readDrawing_(e.parameter.id) };
    if (action === 'noteContent') return { data: readFile_('note-' + e.parameter.id + '.json') };
    throw new Error('Unknown action');
  });
}

function doPost(e) {
  let body = {};
  try { body = JSON.parse(e.postData.contents || '{}'); } catch (err) { return json_({ ok: false, error: 'Bad JSON' }); }
  return handle_(body.token, () => {
    if (body.action === 'sync') return withLock_(() => sync_(body.changes || [], body.deletes || []));
    if (body.action === 'syncNotes') return withLock_(() => syncNotes_(body.changes || [], body.deletes || []));
    if (body.action === 'putDrawing') return withLock_(() => putDrawing_(body.id, body.data || '', body.updatedAt));
    throw new Error('Unknown action');
  });
}

/** Simple trigger: a hand edit in the sheet makes that row the newest version. */
function onEdit(e) {
  const sh = e.range.getSheet();
  const table = [TASKS, NOTES].find(t => t.name === sh.getName());
  if (!table || e.range.getRow() < 2) return;
  const firstCol = e.range.getColumn(), lastCol = e.range.getLastColumn();
  const updatedCol = table.headers.indexOf('updatedAt') + 1;
  if (firstCol === updatedCol && lastCol === updatedCol) return;
  const now = new Date().toISOString();
  const rows = e.range.getNumRows();
  sh.getRange(e.range.getRow(), updatedCol, rows, 1).setValues(Array.from({ length: rows }, () => [now]));
}

// MARK: - Sync

/**
 * Applies the device's changes (last writer wins by updatedAt) and returns every row.
 * changes: [{id, title, ..., updatedAt}], deletes: [{id, deletedAt}]
 */
function sync_(changes, deletes) {
  const sh = sheet_();
  const rows = readRows_();
  const index = {};
  rows.forEach((r, i) => index[r.id] = i);

  changes.forEach(c => {
    if (!c.id) return;
    const i = index[c.id];
    if (i === undefined) {
      const row = Object.assign(blankRow_(), c, { deleted: 'FALSE' });
      index[c.id] = rows.push(row) - 1;
    } else if (time_(c.updatedAt) > time_(rows[i].updatedAt)) {
      // Keep the drawing stamp: it is owned by putDrawing.
      rows[i] = Object.assign(blankRow_(), c, { deleted: 'FALSE', drawingUpdatedAt: rows[i].drawingUpdatedAt });
    }
  });

  deletes.forEach(d => {
    const i = index[d.id];
    if (i === undefined) {
      index[d.id] = rows.push(Object.assign(blankRow_(), { id: d.id, updatedAt: d.deletedAt, deleted: 'TRUE' })) - 1;
    } else if (time_(d.deletedAt) >= time_(rows[i].updatedAt)) {
      rows[i].deleted = 'TRUE';
      rows[i].updatedAt = d.deletedAt;
      deleteDrawingFile_(d.id);
    }
  });

  // Purge old tombstones.
  const cutoff = Date.now() - TOMBSTONE_DAYS * 86400000;
  const kept = rows.filter(r => !(r.deleted === 'TRUE' && time_(r.updatedAt) < cutoff));

  writeRows_(sh, kept);
  return { rows: kept, serverTime: new Date().toISOString() };
}

/**
 * Notes: same rules as tasks. Each accepted change's `content` (the whole note, base64 JSON) is
 * stored in Drive as note-<id>.json; the sheet keeps the readable columns.
 */
function syncNotes_(changes, deletes) {
  const sh = sheet_(NOTES);
  const rows = readRows_(NOTES);
  const index = {};
  rows.forEach((r, i) => index[r.id] = i);

  changes.forEach(c => {
    if (!c.id) return;
    const i = index[c.id];
    const row = Object.assign(blankRow_(NOTES), pick_(c, NOTE_HEADERS), { deleted: 'FALSE' });
    if (i === undefined) {
      index[c.id] = rows.push(row) - 1;
    } else if (time_(c.updatedAt) > time_(rows[i].updatedAt)) {
      rows[i] = row;
    } else {
      return;
    }
    if (c.content) writeFile_('note-' + c.id + '.json', c.content);
  });

  deletes.forEach(d => {
    const i = index[d.id];
    if (i === undefined) {
      index[d.id] = rows.push(Object.assign(blankRow_(NOTES), { id: d.id, updatedAt: d.deletedAt, deleted: 'TRUE' })) - 1;
    } else if (time_(d.deletedAt) >= time_(rows[i].updatedAt)) {
      rows[i].deleted = 'TRUE';
      rows[i].updatedAt = d.deletedAt;
      writeFile_('note-' + d.id + '.json', '');
    }
  });

  const cutoff = Date.now() - TOMBSTONE_DAYS * 86400000;
  const kept = rows.filter(r => !(r.deleted === 'TRUE' && time_(r.updatedAt) < cutoff));
  writeRows_(sh, kept, NOTES);
  return { rows: kept, serverTime: new Date().toISOString() };
}

function pick_(obj, keys) {
  return keys.reduce((o, k) => (obj[k] !== undefined && (o[k] = obj[k]), o), {});
}

// MARK: - Drawings (Drive)

function putDrawing_(id, data, updatedAt) {
  if (!id) throw new Error('Missing id');
  const folder = folder_();
  const name = id + '.drawing';
  const existing = folder.getFilesByName(name);
  while (existing.hasNext()) existing.next().setTrashed(true);
  if (data) folder.createFile(name, data, MimeType.PLAIN_TEXT);

  const sh = sheet_();
  const rows = readRows_();
  const i = rows.findIndex(r => r.id === id);
  if (i >= 0) {
    sh.getRange(i + 2, COL.drawingUpdatedAt + 1).setValue(updatedAt || new Date().toISOString());
  }
  return {};
}

function readDrawing_(id) {
  return readFile_(id + '.drawing');
}

function readFile_(name) {
  const files = folder_().getFilesByName(name);
  return files.hasNext() ? files.next().getBlob().getDataAsString() : '';
}

/** Replaces the file; empty data just removes it. */
function writeFile_(name, data) {
  const folder = folder_();
  const existing = folder.getFilesByName(name);
  while (existing.hasNext()) existing.next().setTrashed(true);
  if (data) folder.createFile(name, data, MimeType.PLAIN_TEXT);
}

function deleteDrawingFile_(id) {
  const files = folder_().getFilesByName(id + '.drawing');
  while (files.hasNext()) files.next().setTrashed(true);
}

function folder_() {
  const props = PropertiesService.getScriptProperties();
  const savedId = props.getProperty('drawingsFolderId');
  if (savedId) {
    try { return DriveApp.getFolderById(savedId); } catch (err) { /* deleted: make a new one */ }
  }
  const folder = DriveApp.createFolder(DRAWINGS_FOLDER);
  props.setProperty('drawingsFolderId', folder.getId());
  return folder;
}

// MARK: - Sheet helpers

function sheet_(table) {
  table = table || TASKS;
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  let sh = ss.getSheetByName(table.name);
  if (!sh) {
    sh = ss.insertSheet(table.name);
    sh.getRange(1, 1, 1, table.headers.length).setValues([table.headers]).setFontWeight('bold');
    sh.setFrozenRows(1);
    // Plain text everywhere, so Sheets never turns ids, dates or TRUE/FALSE into other types.
    sh.getRange(1, 1, sh.getMaxRows(), table.headers.length).setNumberFormat('@');
  }
  return sh;
}

function readRows_(table) {
  table = table || TASKS;
  const sh = sheet_(table);
  const last = sh.getLastRow();
  if (last < 2) return [];
  return sh.getRange(2, 1, last - 1, table.headers.length).getDisplayValues()
    .filter(v => String(v[0]).trim() !== '')
    .map(v => table.headers.reduce((o, h, i) => (o[h] = String(v[i]), o), {}));
}

function writeRows_(sh, rows, table) {
  const headers = (table || TASKS).headers;
  const last = sh.getLastRow();
  if (last >= 2) sh.getRange(2, 1, last - 1, headers.length).clearContent();
  if (!rows.length) return;
  if (sh.getMaxRows() < rows.length + 1) sh.insertRowsAfter(sh.getMaxRows(), rows.length + 1 - sh.getMaxRows());
  const range = sh.getRange(2, 1, rows.length, headers.length);
  range.setNumberFormat('@');
  range.setValues(rows.map(r => headers.map(h => r[h] === undefined || r[h] === null ? '' : String(r[h]))));
}

function blankRow_(table) {
  return (table || TASKS).headers.reduce((o, h) => (o[h] = '', o), {});
}

function time_(iso) {
  const t = new Date(iso).getTime();
  return isNaN(t) ? 0 : t;
}

function withLock_(fn) {
  const lock = LockService.getScriptLock();
  lock.waitLock(30000);
  try { return fn(); } finally { lock.releaseLock(); }
}

function handle_(token, fn) {
  if (token !== SECRET_TOKEN) return json_({ ok: false, error: 'Unauthorized: check the token in the app.' });
  try { return json_(Object.assign({ ok: true }, fn())); }
  catch (err) { return json_({ ok: false, error: String(err && err.message || err) }); }
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON);
}
