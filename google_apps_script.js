/**
 * FARM TRACKER - Google Apps Script Web App Backend
 * 
 * Deployment Instructions:
 * 1. Open Google Sheet > Extensions > Apps Script.
 * 2. Paste this entire code into Code.gs.
 * 3. Click 'Deploy' > 'Manage deployments' > Edit ✏️ (or 'New deployment').
 * 4. IMPORTANT: Set 'Execute as' to 'Me', and set 'Who has access' to 'ANYONE'.
 * 5. Copy the Web App URL and paste into Farm Tracker Settings!
 */

function doGet(e) {
  try {
    var ss = SpreadsheetApp.getActiveSpreadsheet();
    var action = (e.parameter && e.parameter.action) || 'getAll';
    
    var responseData = {
      crops: findAndReadSheet(ss, ['Crops', 'crops_and_varieties', 'plant', 'plants']),
      plans: findAndReadSheet(ss, ['Planting Plans', 'Plans', 'planting_plans']),
      beds: findAndReadSheet(ss, ['Beds', 'beds', 'Garden Beds']),
      logs: findAndReadSheet(ss, ['Logs', 'Planting Logs', 'planting_lifecycle_logs', 'plant_lifecycle']),
      settings: findAndReadSheet(ss, ['Settings', 'Farm Settings', 'settings'])
    };
    
    return ContentService.createTextOutput(JSON.stringify({
      status: 'success',
      data: responseData
    })).setMimeType(ContentService.MimeType.JSON);
  } catch (err) {
    return ContentService.createTextOutput(JSON.stringify({
      status: 'error',
      message: err.toString()
    })).setMimeType(ContentService.MimeType.JSON);
  }
}

function doPost(e) {
  try {
    var ss = SpreadsheetApp.getActiveSpreadsheet();
    initSheets(ss);
    
    var payload = JSON.parse(e.postData.contents);
    var action = payload.action;
    
    if (action === 'syncBulk') {
      // 1. Sync Crops
      if (payload.crops && payload.crops.length > 0) {
        var cropSheet = getOrCreateSheet(ss, 'Crops', ['ID', 'Category', 'Vegetable', 'Variety', 'POS Description', 'Sow Method', 'DTM', 'Spacing (in)', 'Updated At']);
        var existingData = cropSheet.getDataRange().getValues();
        var rawHeaders = existingData.length > 0 ? existingData[0] : [];
        var normHeaders = rawHeaders.map(function(h) {
          return String(h).toLowerCase().replace(/[^a-z0-9]/g, '_');
        });
        var existingNames = {};
        for (var i = 1; i < existingData.length; i++) {
          existingNames[String(existingData[i][1]).toLowerCase() + '_' + String(existingData[i][2]).toLowerCase() + '_' + String(existingData[i][3]).toLowerCase()] = true;
        }
        payload.crops.forEach(function(c) {
          var key = (c.category || '').toLowerCase() + '_' + (c.vegetable || '').toLowerCase() + '_' + (c.variety || '').toLowerCase();
          if (!existingNames[key]) {
            var fullName = c.full_name || c.name || (
              (c.category ? c.category + ' - ' : '') +
              (c.vegetable || '') +
              (c.variety ? ' (' + c.variety + ')' : '')
            );
            var fieldMap = {
              id: c.id || Utilities.getUuid(),
              category: c.category || '',
              vegetable: c.vegetable || '',
              vegetable___crop: c.vegetable || '',
              variety: c.variety || '',
              pos_description: c.pos_description || c.variety || '',
              full_name: fullName,
              sow_method: c.sow_method || 'indoor',
              dtm: c.dtm || 65,
              spacing_in: c.spacing_in || 12,
              spacing__in_: c.spacing_in || 12,
              created_date: new Date(),
              updated_at: new Date()
            };
            var row = normHeaders.map(function(h) {
              return Object.prototype.hasOwnProperty.call(fieldMap, h) ? fieldMap[h] : '';
            });
            cropSheet.appendRow(row);
            existingNames[key] = true;
          }
        });
        var lastRow = cropSheet.getLastRow();
        var lastCol = cropSheet.getLastColumn();
        if (lastRow > 2 && lastCol >= 4) {
          cropSheet.getRange(2, 1, lastRow - 1, lastCol).sort([
            { column: 2, ascending: true },
            { column: 3, ascending: true },
            { column: 4, ascending: true }
          ]);
        }
      }

      // 2. Sync Plans (Planned vs. Actual)
      if (payload.plans) {
        var planHeaders = [
          'Plan ID', 'Crop ID', 'Category', 'Vegetable', 'Variety', 'Sow Type',
          'Planned Indoor Sow', 'Planned Plant Date', 'Planned Harvest Start',
          'Projected Indoor Sow', 'Projected Plant Date', 'Projected Harvest Start', 'Harvest End',
          'Actual Sow Date', 'Actual Plant Date', 'First Harvest Date', 'Finished Date',
          'Harvest Count', 'Total Harvest Weight (lbs)',
          'Bed/Row', 'Target Qty', 'Status', 'Notes', 'Updated At'
        ];
        var planSheet = getOrCreateSheet(ss, 'Planting Plans', planHeaders);
        planSheet.clearContents();
        planSheet.appendRow(planHeaders);
        planSheet.getRange(1, 1, 1, planHeaders.length).setFontWeight('bold').setBackground('#E2F0D9');
        payload.plans.forEach(function(plan) {
          planSheet.appendRow([
            plan.id || Utilities.getUuid(),
            plan.crop_id || '',
            plan.category || '',
            plan.vegetable || '',
            plan.variety || '',
            plan.sow_type || 'indoor',
            plan.planned_indoor_sow_date || plan.indoor_sow_date || '',
            plan.planned_plant_date || plan.plant_date || '',
            plan.planned_harvest_start || plan.harvest_start || '',
            plan.indoor_sow_date || '',
            plan.plant_date || '',
            plan.harvest_start || '',
            plan.harvest_end || '',
            plan.actual_sow_date || '',
            plan.actual_plant_date || '',
            plan.first_harvest_date || '',
            plan.finished_date || '',
            plan.harvest_count || 0,
            plan.total_harvest_weight || 0,
            plan.row_bed || '',
            plan.target_quantity || 0,
            plan.status || 'planned',
            plan.notes || '',
            new Date()
          ]);
        });
      }

      // 3. Sync User Logs (deduplicated/updated by Log ID)
      if (payload.logs && payload.logs.length > 0) {
        var logHeaders = ['Log ID', 'Plan ID', 'Date', 'Lifecycle Type', 'Category', 'Vegetable', 'Variety', 'Bed/Row', 'Quantity', 'Weight (lbs)', 'Notes', 'Plant ID', 'Logged At'];
        var logSheet = getOrCreateSheet(ss, 'Logs', logHeaders);
        var existingLogs = logSheet.getDataRange().getValues();
        var logRowIndexById = {};
        for (var r = 1; r < existingLogs.length; r++) {
          var existingId = String(existingLogs[r][0] || '');
          if (existingId) logRowIndexById[existingId] = r + 1; // 1-based sheet row
        }
        payload.logs.forEach(function(l) {
          var logId = String(l.id || Utilities.getUuid());
          var rowVals = [
            logId,
            l.plan_id || '',
            l.date || '',
            l.lifecycle_type || '',
            l.category || '',
            l.vegetable || '',
            l.variety || '',
            l.row_id || '',
            l.quantity || 0,
            l.weight || 0,
            l.notes || '',
            l.plant_id || '',
            new Date()
          ];
          if (logRowIndexById[logId]) {
            logSheet.getRange(logRowIndexById[logId], 1, 1, rowVals.length).setValues([rowVals]);
          } else {
            logSheet.appendRow(rowVals);
            logRowIndexById[logId] = logSheet.getLastRow();
          }
        });
      }

      // 4. Sync Beds
      if (payload.beds) {
        var bedHeaders = ['Name', 'Length (ft)', 'Updated At'];
        var bedSheet = getOrCreateSheet(ss, 'Beds', bedHeaders);
        bedSheet.clearContents();
        bedSheet.appendRow(bedHeaders);
        bedSheet.getRange(1, 1, 1, bedHeaders.length).setFontWeight('bold').setBackground('#E2F0D9');
        payload.beds.forEach(function(b) {
          bedSheet.appendRow([
            b.name || '',
            b.length_ft || b.lengthFt || 50,
            new Date()
          ]);
        });
      }

      // 5. Sync Settings
      if (payload.settings) {
        var settingsHeaders = ['Key', 'Value', 'Updated At'];
        var settingsSheet = getOrCreateSheet(ss, 'Settings', settingsHeaders);
        settingsSheet.clearContents();
        settingsSheet.appendRow(settingsHeaders);
        settingsSheet.getRange(1, 1, 1, settingsHeaders.length).setFontWeight('bold').setBackground('#E2F0D9');
        Object.keys(payload.settings).forEach(function(k) {
          settingsSheet.appendRow([k, String(payload.settings[k]), new Date()]);
        });
      }

      return jsonResponse({ status: 'success', message: 'Bulk sync completed successfully' });
    }

    return jsonResponse({ status: 'error', message: 'Unknown action: ' + action });
  } catch (err) {
    return jsonResponse({ status: 'error', message: err.toString() });
  }
}

function jsonResponse(data) {
  return ContentService.createTextOutput(JSON.stringify(data)).setMimeType(ContentService.MimeType.JSON);
}

function findAndReadSheet(ss, candidateNames) {
  for (var i = 0; i < candidateNames.length; i++) {
    var sheet = ss.getSheetByName(candidateNames[i]);
    if (sheet) {
      return readSheet(sheet);
    }
  }
  return [];
}

function getOrCreateSheet(ss, name, headers) {
  var s = ss.getSheetByName(name);
  if (!s) {
    s = ss.insertSheet(name);
    s.appendRow(headers);
    s.getRange(1, 1, 1, headers.length).setFontWeight('bold').setBackground('#E2F0D9');
    s.setFrozenRows(1);
  }
  return s;
}

function initSheets(ss) {
  getOrCreateSheet(ss, 'Crops', ['ID', 'Category', 'Vegetable', 'Variety', 'POS Description', 'Sow Method', 'DTM', 'Spacing (in)', 'Updated At']);
  getOrCreateSheet(ss, 'Planting Plans', [
    'Plan ID', 'Crop ID', 'Category', 'Vegetable', 'Variety', 'Sow Type',
    'Planned Indoor Sow', 'Planned Plant Date', 'Planned Harvest Start',
    'Projected Indoor Sow', 'Projected Plant Date', 'Projected Harvest Start', 'Harvest End',
    'Actual Sow Date', 'Actual Plant Date', 'First Harvest Date', 'Finished Date',
    'Harvest Count', 'Total Harvest Weight (lbs)',
    'Bed/Row', 'Target Qty', 'Status', 'Notes', 'Updated At'
  ]);
  getOrCreateSheet(ss, 'Beds', ['Name', 'Length (ft)', 'Updated At']);
  getOrCreateSheet(ss, 'Logs', ['Log ID', 'Plan ID', 'Date', 'Lifecycle Type', 'Category', 'Vegetable', 'Variety', 'Bed/Row', 'Quantity', 'Weight (lbs)', 'Notes', 'Plant ID', 'Logged At']);
  getOrCreateSheet(ss, 'Settings', ['Key', 'Value', 'Updated At']);
}

function readSheet(sheet) {
  if (!sheet) return [];
  var data = sheet.getDataRange().getValues();
  if (data.length <= 1) return [];
  var headers = data[0];
  var rows = [];
  for (var i = 1; i < data.length; i++) {
    var obj = {};
    for (var j = 0; j < headers.length; j++) {
      var key = String(headers[j]).toLowerCase().replace(/[^a-z0-9]/g, '_');
      obj[key] = data[i][j];
    }
    rows.push(obj);
  }
  return rows;
}
