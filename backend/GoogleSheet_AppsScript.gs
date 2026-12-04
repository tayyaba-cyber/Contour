/**
 * Contour - admin user registration log.
 * Paste into the Apps Script editor of your Google Sheet (Extensions > Apps Script).
 * Set SECRET to the same value you put in the GitHub secret SHEET_SECRET.
 * Columns: Timestamp | User ID | Name | Email | Daily Calorie Goal | Water Goal | Sign-Up Method / Device
 * One row per user: a later "profile update" updates that user's row instead of adding a new one.
 */
var SECRET = 'CHANGE_ME_TO_A_LONG_RANDOM_TEXT';
var SHEET_NAME = 'Users';

function doPost(e) {
  try {
    var data = JSON.parse(e.postData.contents);
    if (data.secret !== SECRET) return out_({ ok: false, error: 'unauthorized' });
    var ss = SpreadsheetApp.getActiveSpreadsheet();
    var sh = ss.getSheetByName(SHEET_NAME) || ss.insertSheet(SHEET_NAME);
    if (sh.getLastRow() === 0) {
      sh.appendRow(['Timestamp', 'User ID', 'Name', 'Email', 'Daily Calorie Goal', 'Water Goal', 'Sign-Up Method / Device']);
      sh.setFrozenRows(1);
    }
    var lock = LockService.getScriptLock();
    lock.waitLock(20000);
    try {
      var row = [data.timestamp || new Date().toISOString(), data.uid || '', data.name || '', data.email || '',
                 data.calorieGoal || '', data.waterGoal || '', data.method || ''];
      var last = sh.getLastRow(), found = -1;
      if (data.uid && last > 1) {
        var ids = sh.getRange(2, 2, last - 1, 1).getValues();
        for (var i = 0; i < ids.length; i++) { if (ids[i][0] === data.uid) { found = i + 2; break; } }
      }
      if (found > 0) {
        // keep the original sign-up time and method; refresh name/email/goals
        sh.getRange(found, 3, 1, 4).setValues([[row[2], row[3], row[4], row[5]]]);
      } else {
        sh.appendRow(row);
      }
    } finally { lock.releaseLock(); }
    return out_({ ok: true });
  } catch (err) {
    return out_({ ok: false, error: String(err) });
  }
}

function doGet() { return out_({ ok: true, service: 'contour-user-log' }); }
function out_(o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); }
