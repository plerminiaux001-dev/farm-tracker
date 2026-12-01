/**
 * FARM TRACKER - Core Application Logic & Planting Engine
 */

// --- Global Application State ---
const State = {
  crops: [],
  cropOverrides: {},
  plans: [],
  logs: [],
  settings: {
    springFrost: '2026-05-15',
    fallFrost: '2026-10-15',
    gasUrl: 'https://script.google.com/macros/s/AKfycbyLKecCYPovUPM_n_eVksbdfvhJoUBCCTMOTuB0R_RpRX96R-PragQHUC2Q-h94lFz8eg/exec',
    theme: 'dark',
    beds: ['Bed 1', 'Bed 2', 'Bed 3', 'Bed 4', 'Bed 5', 'Bed 6', 'Bed 7', 'Bed 8', 'Greenhouse 1', 'Greenhouse 2', 'Row A', 'Row B', 'Row C'],
    bedMeta: {}
  },
  currentView: 'tasks',
  plansViewMode: 'table',
  timelineViewMode: 'gantt',
  activeDetailPlanId: null,
  pendingBedForPlan: null,
  filters: {
    tasksStage: 'active',
    catalogQuery: '',
    catalogCategory: 'all',
    timelineCategory: 'all',
    timelineSort: 'start_date',
    logsQuery: '',
    logsType: 'all',
    logsBed: 'all'
  }
};

// --- Storage & Initialization ---
document.addEventListener('DOMContentLoaded', () => {
  initApp();
});

function initApp() {
  loadStoredData();
  applyTheme(State.settings.theme);
  bindEvents();
  renderAllViews();
  setupServiceWorker();
}

function loadStoredData() {
  // Load Settings
  const savedSettings = localStorage.getItem('ft_settings');
  if (savedSettings) {
    State.settings = { ...State.settings, ...JSON.parse(savedSettings) };
  }
  if (!State.settings.bedMeta || typeof State.settings.bedMeta !== 'object') {
    State.settings.bedMeta = {};
  }

  // Load Crops (Combine catalog.js + saved catalog overrides + custom stored crops)
  State.cropOverrides = JSON.parse(localStorage.getItem('ft_crop_overrides') || '{}');
  const baseCatalog = (window.FARM_CATALOG || []).map(c => {
    const ov = State.cropOverrides[String(c.id)];
    return ov ? { ...c, ...ov, is_edited: true } : { ...c };
  });
  const customCrops = JSON.parse(localStorage.getItem('ft_custom_crops') || '[]');
  State.crops = [...customCrops, ...baseCatalog];

  // Load User Logs
  const savedLogs = localStorage.getItem('ft_logs');
  if (savedLogs) {
    State.logs = JSON.parse(savedLogs);
  } else {
    State.logs = [];
  }

  // Load Plans & Normalize Schema
  const savedPlans = localStorage.getItem('ft_plans');
  if (savedPlans) {
    State.plans = JSON.parse(savedPlans).map(normalizePlan);
    State.plans.forEach(p => {
      const match = State.crops.find(c => String(c.id) === String(p.crop_id))
        || State.crops.find(c => c.category.toLowerCase() === (p.category || '').toLowerCase());
      if (match) {
        if (match.icon) p.icon = match.icon;
        if (!p.dtm && match.dtm) p.dtm = Number(match.dtm);
      }
      // If any logs are linked to this plan, ensure actuals are in sync
      if (State.logs.some(l => l.plan_id === p.id)) {
        recomputePlanFromLogs(p.id);
      }
    });
  } else {
    State.plans = [];
  }
}

function normalizePlan(p) {
  const plan = { ...p };
  if (plan.status === 'harvested') plan.status = 'harvesting';
  if (!plan.status) plan.status = 'planned';
  if (!plan.sow_type) plan.sow_type = plan.indoor_sow_date ? 'indoor' : 'direct';

  // Preserve original planned dates alongside projected dates
  if (plan.planned_indoor_sow_date === undefined) plan.planned_indoor_sow_date = plan.indoor_sow_date || '';
  if (plan.planned_plant_date === undefined) plan.planned_plant_date = plan.plant_date || '';
  if (plan.planned_harvest_start === undefined) plan.planned_harvest_start = plan.harvest_start || '';
  if (plan.planned_harvest_end === undefined) plan.planned_harvest_end = plan.harvest_end || '';

  // Actuals defaults
  if (plan.actual_sow_date === undefined) plan.actual_sow_date = '';
  if (plan.actual_plant_date === undefined) plan.actual_plant_date = '';
  if (plan.first_harvest_date === undefined) plan.first_harvest_date = '';
  if (plan.last_harvest_date === undefined) plan.last_harvest_date = '';
  if (plan.finished_date === undefined) plan.finished_date = '';
  if (plan.harvest_count === undefined) plan.harvest_count = 0;
  if (plan.total_harvest_qty === undefined) plan.total_harvest_qty = 0;
  if (plan.total_harvest_weight === undefined) plan.total_harvest_weight = 0;
  if (plan.notes === undefined) plan.notes = '';
  return plan;
}

function saveLocal() {
  localStorage.setItem('ft_settings', JSON.stringify(State.settings));
  localStorage.setItem('ft_plans', JSON.stringify(State.plans));
  localStorage.setItem('ft_logs', JSON.stringify(State.logs));
  localStorage.setItem('ft_custom_crops', JSON.stringify(State.crops.filter(c => c.is_custom)));
  localStorage.setItem('ft_crop_overrides', JSON.stringify(State.cropOverrides || {}));
}

// --- Bed Length & Plant Capacity Helpers ---
function getDefaultRowsPerBed(crop) {
  if (crop && Number(crop.rows_per_bed) > 0) return Number(crop.rows_per_bed);
  const spacing = (crop && Number(crop.spacing_in)) || 12;
  if (spacing <= 4) return 3;
  if (spacing <= 14) return 2;
  return 1;
}

function getBedLengthFt(bedName) {
  if (!bedName || !State.settings.bedMeta) return 0;
  return Number(State.settings.bedMeta[bedName]?.lengthFt) || 0;
}

function calculateBedCapacity(lengthFt, spacingIn, rowsPerBed) {
  const len = Number(lengthFt) || 0;
  const sp = Math.max(1, Number(spacingIn) || 12);
  const rows = Math.max(1, Number(rowsPerBed) || 1);
  if (len <= 0) return { plantsPerRow: 0, maxPlants: 0 };
  const plantsPerRow = Math.floor((len * 12) / sp);
  return { plantsPerRow, maxPlants: plantsPerRow * rows };
}

function calculateBedFeetUsed(qty, spacingIn, rowsPerBed) {
  const q = Number(qty) || 0;
  const sp = Math.max(1, Number(spacingIn) || 12);
  const rows = Math.max(1, Number(rowsPerBed) || 1);
  if (q <= 0) return 0;
  return Math.round(((q / rows) * (sp / 12)) * 10) / 10;
}

// --- Data Management Utilities ---
function clearAllPlans() {
  if (!confirm('Are you sure you want to clear all planting plans from your schedule? This action cannot be undone.')) {
    return;
  }
  State.plans = [];
  saveLocal();
  showToast('All planting plans cleared. Clean slate ready!', 'success');
  renderAllViews();
}

function clearAllLogs() {
  if (!confirm('Are you sure you want to clear all logged user actions (sowings, plantings, harvests)? This action cannot be undone.')) {
    return;
  }
  State.logs = [];
  State.plans.forEach(p => recomputePlanFromLogs(p.id));
  saveLocal();
  showToast('All user activity logs cleared.', 'success');
  renderAllViews();
}

function resetAllAppData() {
  if (!confirm('Are you sure you want to reset all data (plans, logs, and custom crops) to a clean start? This cannot be undone.')) {
    return;
  }
  State.plans = [];
  State.logs = [];
  localStorage.removeItem('ft_plans');
  localStorage.removeItem('ft_logs');
  localStorage.removeItem('ft_custom_crops');
  saveLocal();
  showToast('Application reset to clean state!', 'success');
  renderAllViews();
}

// --- Planting Calculation Engine ---
function calculateCropDates(crop, springFrostStr, fallFrostStr, overrideMethod = null) {
  const springFrost = new Date(springFrostStr + 'T12:00:00');
  const dtm = Number(crop.dtm) || 60;
  const method = overrideMethod || (crop.sow_method === 'direct' ? 'direct' : (crop.sow_method === 'indoor' || (crop.sow_method === 'both' && crop.indoor_weeks) ? 'indoor' : 'direct'));

  let indoorSowDate = null;
  let plantDate = null;
  let harvestStartDate = null;
  let harvestEndDate = null;

  if (method === 'indoor') {
    const indoorLeadDays = (Number(crop.indoor_weeks) || 6) * 7;
    indoorSowDate = addDays(springFrost, -indoorLeadDays);

    const transplantOffsetDays = (Number(crop.transplant_weeks) || 0) * 7;
    plantDate = addDays(springFrost, transplantOffsetDays);
  } else {
    const directOffsetDays = (Number(crop.direct_sow_weeks) || Number(crop.transplant_weeks) || 0) * 7;
    plantDate = addDays(springFrost, directOffsetDays);
    indoorSowDate = null;
  }

  if (plantDate) {
    harvestStartDate = addDays(plantDate, dtm);
    harvestEndDate = addDays(harvestStartDate, 21);
  }

  return {
    indoorSowDate: formatDate(indoorSowDate),
    plantDate: formatDate(plantDate),
    harvestStartDate: formatDate(harvestStartDate),
    harvestEndDate: formatDate(harvestEndDate)
  };
}

function addDays(date, days) {
  if (!date) return null;
  const result = new Date(date);
  result.setDate(result.getDate() + days);
  return result;
}

function diffDays(dateStrA, dateStrB) {
  const a = parseDate(dateStrA);
  const b = parseDate(dateStrB);
  if (!a || !b) return null;
  return Math.round((b - a) / (1000 * 60 * 60 * 24));
}

function formatDate(date) {
  if (!date) return '';
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function renderCropIcon(icon, sizeClass = 'crop-icon-inline') {
  if (!icon) return '🌱';
  if (typeof icon === 'string' && (icon.startsWith('./') || icon.startsWith('http') || /\.(png|svg|webp|jpg)$/i.test(icon))) {
    return `<img src="${icon}" alt="" class="${sizeClass}" loading="lazy">`;
  }
  return icon;
}

function parseDate(str) {
  if (!str) return null;
  return new Date(str + 'T12:00:00');
}

function getPlanCrop(plan) {
  if (!plan) return null;
  return State.crops.find(c => String(c.id) === String(plan.crop_id)) || null;
}

function getPlanDtm(plan) {
  if (plan && plan.dtm) return Number(plan.dtm);
  const crop = getPlanCrop(plan);
  return (crop && Number(crop.dtm)) || 60;
}

// --- Method-Aware Lifecycle & Plan Recomputation ---
function getStatusDisplay(status) {
  const map = {
    planned: { label: 'Planned', badge: 'badge-indoor' },
    sowed: { label: 'Sowed', badge: 'badge-sow' },
    in_ground: { label: 'In Ground', badge: 'badge-plant' },
    harvesting: { label: 'Harvesting', badge: 'badge-harvesting' },
    finished: { label: 'Finished', badge: 'badge-finished' }
  };
  return map[status] || { label: status || 'Planned', badge: 'badge-secondary' };
}

function getLogTypeDisplay(type, sowType = 'indoor') {
  if (type === 'sow') return { label: 'Sowed Indoors', icon: '🌱', badge: 'badge-sow' };
  if (type === 'plant') {
    return sowType === 'direct'
      ? { label: 'Direct Sowed', icon: '🌱', badge: 'badge-plant' }
      : { label: 'Transplanted', icon: '🌿', badge: 'badge-plant' };
  }
  if (type === 'harvest') return { label: 'Harvested', icon: '🧺', badge: 'badge-harvest' };
  if (type === 'note') return { label: 'Note / Care', icon: '📝', badge: 'badge-note' };
  if (type === 'finish') return { label: 'Finished', icon: '🏁', badge: 'badge-finished' };
  return { label: type || 'Log', icon: '📌', badge: 'badge-secondary' };
}

function getNextActionForPlan(plan) {
  const isDirect = plan.sow_type === 'direct';
  if (plan.status === 'planned') {
    if (isDirect) {
      return {
        type: 'plant',
        label: 'Direct Sow',
        targetDate: plan.plant_date || plan.planned_plant_date,
        cardClass: 'task-plant'
      };
    }
    return {
      type: 'sow',
      label: 'Sow Indoors',
      targetDate: plan.indoor_sow_date || plan.planned_indoor_sow_date || plan.plant_date,
      cardClass: 'task-sow'
    };
  }
  if (plan.status === 'sowed') {
    return {
      type: 'plant',
      label: 'Transplant Out',
      targetDate: plan.plant_date || plan.planned_plant_date,
      cardClass: 'task-plant'
    };
  }
  if (plan.status === 'in_ground') {
    return {
      type: 'harvest',
      label: 'Log Harvest',
      targetDate: plan.harvest_start || plan.planned_harvest_start,
      cardClass: 'task-harvest'
    };
  }
  if (plan.status === 'harvesting') {
    return {
      type: 'harvest',
      label: 'Log Harvest',
      targetDate: plan.harvest_start || plan.planned_harvest_start,
      cardClass: 'task-harvesting'
    };
  }
  return {
    type: 'note',
    label: 'View History',
    targetDate: plan.finished_date || plan.last_harvest_date || '',
    cardClass: 'task-finished'
  };
}

function recomputePlanFromLogs(planId) {
  const plan = State.plans.find(p => p.id === planId);
  if (!plan) return;

  const planLogs = State.logs
    .filter(l => l.plan_id === planId)
    .sort((a, b) => (a.date || '').localeCompare(b.date || ''));

  const sowLogs = planLogs.filter(l => l.lifecycle_type === 'sow');
  const plantLogs = planLogs.filter(l => l.lifecycle_type === 'plant');
  const harvestLogs = planLogs.filter(l => l.lifecycle_type === 'harvest');
  const finishLogs = planLogs.filter(l => l.lifecycle_type === 'finish');

  plan.actual_sow_date = sowLogs.length > 0 ? sowLogs[0].date : '';
  if (plantLogs.length > 0) {
    plan.actual_plant_date = plantLogs[0].date;
  } else if (plan.sow_type === 'direct' && sowLogs.length > 0) {
    plan.actual_plant_date = sowLogs[0].date;
  } else {
    plan.actual_plant_date = '';
  }

  plan.harvest_count = harvestLogs.length;
  plan.first_harvest_date = harvestLogs.length > 0 ? harvestLogs[0].date : '';
  plan.last_harvest_date = harvestLogs.length > 0 ? harvestLogs[harvestLogs.length - 1].date : '';
  plan.total_harvest_qty = harvestLogs.reduce((sum, l) => sum + (Number(l.quantity) || 0), 0);
  plan.total_harvest_weight = Math.round(harvestLogs.reduce((sum, l) => sum + (Number(l.weight) || 0), 0) * 100) / 100;
  plan.finished_date = finishLogs.length > 0 ? finishLogs[finishLogs.length - 1].date : '';

  if (plan.finished_date) {
    plan.status = 'finished';
  } else if (plan.harvest_count > 0) {
    plan.status = 'harvesting';
  } else if (plan.actual_plant_date) {
    plan.status = 'in_ground';
  } else if (plan.actual_sow_date) {
    plan.status = 'sowed';
  } else {
    plan.status = 'planned';
  }
}

function shiftProjectedDatesFromActual(plan, actionType, actualDateStr) {
  if (!plan || !actualDateStr) return;
  const actualDate = parseDate(actualDateStr);
  if (!actualDate) return;
  const dtm = getPlanDtm(plan);

  if (actionType === 'sow' && plan.sow_type === 'indoor') {
    let indoorGapDays = diffDays(plan.planned_indoor_sow_date || plan.indoor_sow_date, plan.planned_plant_date || plan.plant_date);
    if (!indoorGapDays || indoorGapDays <= 0) {
      const crop = getPlanCrop(plan);
      indoorGapDays = crop ? ((Number(crop.indoor_weeks) || 6) + (Number(crop.transplant_weeks) || 0)) * 7 : 42;
      if (indoorGapDays <= 0) indoorGapDays = 42;
    }
    const newPlant = addDays(actualDate, indoorGapDays);
    const newHarvestStart = addDays(newPlant, dtm);
    const newHarvestEnd = addDays(newHarvestStart, 21);
    plan.plant_date = formatDate(newPlant);
    plan.harvest_start = formatDate(newHarvestStart);
    plan.harvest_end = formatDate(newHarvestEnd);
  } else if (actionType === 'plant') {
    const newHarvestStart = addDays(actualDate, dtm);
    const newHarvestEnd = addDays(newHarvestStart, 21);
    plan.harvest_start = formatDate(newHarvestStart);
    plan.harvest_end = formatDate(newHarvestEnd);
  }
}

// --- View Navigation ---
function switchView(viewId) {
  State.currentView = viewId;
  document.querySelectorAll('.view-section').forEach(el => el.classList.remove('active'));
  document.querySelectorAll('.nav-btn, .mob-nav-btn').forEach(el => {
    el.classList.toggle('active', el.dataset.view === viewId);
  });

  const activeSection = document.getElementById(`view-${viewId}`);
  if (activeSection) activeSection.classList.add('active');

  if (viewId === 'tasks') renderTasksView();
  else if (viewId === 'timeline') renderTimelineView();
  else if (viewId === 'logs') renderLogsView();
  else if (viewId === 'catalog') renderCatalogView();
  else if (viewId === 'settings') renderSettingsView();

  window.scrollTo({ top: 0, behavior: 'smooth' });
}

function renderAllViews() {
  updateDashboardStats();
  renderTasksView();
  renderTimelineView();
  renderLogsView();
  renderCatalogView();
  renderSettingsView();
  if (State.activeDetailPlanId && document.getElementById('plan-detail-modal').classList.contains('active')) {
    if (State.plans.some(p => p.id === State.activeDetailPlanId)) {
      openPlanDetailModal(State.activeDetailPlanId);
    } else {
      closeModals();
    }
  }
}

// --- Dashboard & Tasks View ---
function updateDashboardStats() {
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const next7Days = addDays(today, 7);

  let dueCount = 0;
  let activeInGround = 0;
  let activePlansCount = 0;

  State.plans.forEach(plan => {
    if (plan.status !== 'finished') activePlansCount++;
    if (plan.status === 'in_ground' || plan.status === 'harvesting') activeInGround++;

    const next = getNextActionForPlan(plan);
    if (plan.status !== 'finished' && plan.status !== 'harvesting' && next.targetDate) {
      const d = parseDate(next.targetDate);
      if (d && d <= next7Days) dueCount++;
    }
  });

  const statDue = document.getElementById('stat-due-tasks');
  const statActive = document.getElementById('stat-active-crops');
  const statTotalPlans = document.getElementById('stat-total-plans');
  const statHarvested = document.getElementById('stat-harvests');

  if (statDue) statDue.textContent = dueCount;
  if (statActive) statActive.textContent = activeInGround;
  if (statTotalPlans) statTotalPlans.textContent = activePlansCount;
  if (statHarvested) statHarvested.textContent = State.logs.filter(l => l.lifecycle_type === 'harvest').length;
}

function setTasksStageFilter(stage) {
  State.filters.tasksStage = stage;
  renderTasksView();
}

function setPlansViewMode(mode) {
  State.plansViewMode = mode;
  renderTasksView();
}

function getFilteredPlansByStage() {
  const stageFilter = State.filters.tasksStage || 'active';
  const filtered = State.plans.filter(p => {
    if (stageFilter === 'all') return true;
    if (stageFilter === 'active') return p.status !== 'finished';
    return p.status === stageFilter;
  });
  return [...filtered].sort((a, b) => {
    const nextA = getNextActionForPlan(a).targetDate || '9999-12-31';
    const nextB = getNextActionForPlan(b).targetDate || '9999-12-31';
    return nextA.localeCompare(nextB);
  });
}

function renderStageFilterCounts() {
  const counts = {
    active: State.plans.filter(p => p.status !== 'finished').length,
    planned: State.plans.filter(p => p.status === 'planned').length,
    sowed: State.plans.filter(p => p.status === 'sowed').length,
    in_ground: State.plans.filter(p => p.status === 'in_ground').length,
    harvesting: State.plans.filter(p => p.status === 'harvesting').length,
    finished: State.plans.filter(p => p.status === 'finished').length,
    all: State.plans.length
  };

  document.querySelectorAll('#tasks-stage-filters .stage-pill').forEach(btn => {
    const stage = btn.dataset.stage;
    btn.classList.toggle('active', stage === State.filters.tasksStage);
    const labelBase = btn.dataset.label || btn.textContent.replace(/\s*\d+$/, '').trim();
    btn.dataset.label = labelBase;
    btn.innerHTML = `${labelBase} <span class="stage-pill-count">${counts[stage] || 0}</span>`;
  });
}

function renderTasksView() {
  updateDashboardStats();
  renderStageFilterCounts();

  const mode = State.plansViewMode || 'table';
  const tableContainer = document.getElementById('plans-table-container');
  const cardsContainer = document.getElementById('tasks-container');
  const bedsContainer = document.getElementById('beds-container');
  const addBedBtn = document.getElementById('btn-add-bed-inline');

  const btnTable = document.getElementById('btn-plans-table');
  const btnCards = document.getElementById('btn-plans-cards');
  const btnBeds = document.getElementById('btn-plans-beds');
  if (btnTable) btnTable.classList.toggle('active', mode === 'table');
  if (btnCards) btnCards.classList.toggle('active', mode === 'cards');
  if (btnBeds) btnBeds.classList.toggle('active', mode === 'beds');

  if (tableContainer) tableContainer.style.display = mode === 'table' ? 'block' : 'none';
  if (cardsContainer) cardsContainer.style.display = mode === 'cards' ? 'grid' : 'none';
  if (bedsContainer) bedsContainer.style.display = mode === 'beds' ? 'grid' : 'none';
  if (addBedBtn) addBedBtn.style.display = mode === 'beds' ? 'inline-flex' : 'none';

  const sortedPlans = getFilteredPlansByStage();

  if (mode === 'beds') {
    renderBedsView(sortedPlans);
    return;
  }

  if (State.plans.length === 0) {
    const emptyHtml = `
      <div class="empty-state" style="grid-column: 1 / -1;">
        <div class="empty-state-icon">🌱</div>
        <div class="empty-state-title">No Planting Plans Yet</div>
        <p>Create your first planting plan right here or browse the Crop Catalog.</p>
        <div style="display:flex; gap:10px; justify-content:center; margin-top: 14px; flex-wrap:wrap;">
          <button class="btn btn-primary" onclick="openAddPlanModal()">➕ Add Plan</button>
          <button class="btn btn-secondary" onclick="switchView('catalog')">🥕 Open Crop Catalog</button>
        </div>
      </div>
    `;
    if (mode === 'table' && tableContainer) tableContainer.innerHTML = emptyHtml;
    if (mode === 'cards' && cardsContainer) cardsContainer.innerHTML = emptyHtml;
    return;
  }

  if (sortedPlans.length === 0) {
    const stageFilter = State.filters.tasksStage || 'active';
    const emptyFilterHtml = `
      <div class="empty-state" style="grid-column: 1 / -1;">
        <div class="empty-state-icon">📋</div>
        <div class="empty-state-title">No plantings in "${stageFilter.replace('_', ' ')}"</div>
        <p>Switch filter tabs above or add a new planting plan.</p>
      </div>
    `;
    if (mode === 'table' && tableContainer) tableContainer.innerHTML = emptyFilterHtml;
    if (mode === 'cards' && cardsContainer) cardsContainer.innerHTML = emptyFilterHtml;
    return;
  }

  if (mode === 'table' && tableContainer) {
    renderPlansTable(tableContainer, sortedPlans);
  } else if (mode === 'cards' && cardsContainer) {
    renderPlansCards(cardsContainer, sortedPlans);
  }
}

function renderPlansTable(container, plans) {
  container.innerHTML = `
    <table class="plans-table">
      <thead>
        <tr>
          <th>Crop &amp; Variety</th>
          <th>Bed</th>
          <th>Stage</th>
          <th>Target Date</th>
          <th>Qty</th>
          <th style="text-align:right;">Actions</th>
        </tr>
      </thead>
      <tbody>
        ${plans.map(plan => {
          const next = getNextActionForPlan(plan);
          const statusInfo = getStatusDisplay(plan.status);
          const isDirect = plan.sow_type === 'direct';
          const yieldSub = plan.harvest_count > 0
            ? ` • 🧺 ${plan.harvest_count}${plan.total_harvest_weight > 0 ? ` (${plan.total_harvest_weight} lbs)` : ''}`
            : '';

          return `
            <tr>
              <td>
                <div class="plans-table-crop" onclick="openPlanDetailModal('${plan.id}')" title="View Planned vs. Actual & History">
                  <span>${renderCropIcon(plan.icon)}</span>
                  <div>
                    <div class="plans-table-crop-name">${escapeHtml(plan.name)}${plan.succession_label ? ` <span class="badge badge-secondary" style="font-size:0.65rem;">${escapeHtml(plan.succession_label)}</span>` : ''}</div>
                    <div class="plans-table-crop-sub">${isDirect ? 'Direct Sow' : 'Indoor Start'}${yieldSub}</div>
                  </div>
                </div>
              </td>
              <td>${escapeHtml(plan.row_bed || '—')}</td>
              <td><span class="badge ${statusInfo.badge}">${statusInfo.label}</span></td>
              <td><strong>${next.targetDate || 'Flexible'}</strong></td>
              <td>${plan.target_quantity || 1}</td>
              <td>
                <div class="plans-table-actions">
                  ${plan.status === 'finished'
                    ? `<button class="btn btn-secondary btn-sm" onclick="openPlanDetailModal('${plan.id}')">History</button>`
                    : `<button class="btn btn-primary btn-sm" onclick="openQuickLogModal('${plan.id}', '${next.type}')">✓ ${next.label}</button>`
                  }
                  <button class="btn btn-secondary btn-sm" title="Edit Plan" onclick="editPlan('${plan.id}')">✏️</button>
                  <button class="btn btn-secondary btn-sm" title="Delete Plan" onclick="deletePlan('${plan.id}')">🗑️</button>
                </div>
              </td>
            </tr>
          `;
        }).join('')}
      </tbody>
    </table>
  `;
}

function renderPlansCards(container, plans) {
  container.innerHTML = plans.map(plan => {
    const next = getNextActionForPlan(plan);
    const statusInfo = getStatusDisplay(plan.status);

    const primaryBtnHtml = plan.status === 'finished'
      ? `<button class="btn btn-secondary btn-sm" style="flex:1" onclick="openPlanDetailModal('${plan.id}')">📜 History</button>`
      : `<button class="btn btn-primary btn-sm" style="flex:1" onclick="openQuickLogModal('${plan.id}', '${next.type}')">✓ ${next.label}</button>`;

    return `
      <div class="task-card ${next.cardClass}">
        <div class="task-header task-card-clickable" onclick="openPlanDetailModal('${plan.id}')" title="Click for Planned vs. Actual & History">
          <div>
            <div class="task-crop-title">${renderCropIcon(plan.icon)} ${escapeHtml(plan.name)}${plan.succession_label ? ` <span class="badge badge-secondary" style="font-size:0.65rem; vertical-align:middle;">${escapeHtml(plan.succession_label)}</span>` : ''}</div>
            <div class="task-variety">${escapeHtml(plan.row_bed || 'Unassigned')} • Qty ${plan.target_quantity || 1}</div>
          </div>
          <span class="badge ${statusInfo.badge}">${statusInfo.label}</span>
        </div>

        <div class="task-meta-line task-card-clickable" onclick="openPlanDetailModal('${plan.id}')">
          <span>📅 ${plan.status === 'finished' ? 'Finished' : next.label}: <strong>${next.targetDate || 'Flexible'}</strong></span>
          ${plan.harvest_count > 0 ? `<span>• 🧺 <strong>${plan.harvest_count}${plan.total_harvest_weight > 0 ? ` (${plan.total_harvest_weight} lbs)` : ''}</strong></span>` : ''}
        </div>

        <div class="task-actions">
          ${primaryBtnHtml}
          <button class="btn btn-secondary btn-sm" title="Edit Plan" onclick="editPlan('${plan.id}')">✏️</button>
          <button class="btn btn-secondary btn-sm" title="Delete Plan" onclick="deletePlan('${plan.id}')">🗑️</button>
        </div>
      </div>
    `;
  }).join('');
}

// --- Timeline / Gantt View ---
function renderTimelineView() {
  renderTimelineCards();
  const container = document.getElementById('timeline-chart-body');
  if (!container) return;

  const currentYear = new Date(State.settings.springFrost).getFullYear() || 2026;
  const filteredPlans = getSortedTimelinePlans();

  if (filteredPlans.length === 0) {
    container.innerHTML = `<tr><td colspan="13" style="text-align:center; padding: 24px;">No plans matching filter.</td></tr>`;
    return;
  }

  const today = new Date();
  const todayDayOfYear = today.getFullYear() === currentYear
    ? Math.max(0, Math.min(365, (today - new Date(currentYear, 0, 1)) / (1000 * 60 * 60 * 24)))
    : null;
  const todayLineHtml = todayDayOfYear !== null
    ? `<div class="gantt-today-line" style="left: ${(todayDayOfYear / 365) * 100}%" title="Today (${formatDate(today)})"></div>`
    : '';

  container.innerHTML = filteredPlans.map(plan => {
    const dayOfYear = (dateStr) => {
      if (!dateStr) return null;
      const d = parseDate(dateStr);
      if (!d) return null;
      const start = new Date(currentYear, 0, 1);
      return Math.max(0, Math.min(365, (d - start) / (1000 * 60 * 60 * 24)));
    };

    const indoorDate = plan.actual_sow_date || plan.indoor_sow_date;
    const plantDate = plan.actual_plant_date || plan.plant_date;
    const harvestStartDate = plan.first_harvest_date || plan.harvest_start;
    const harvestEndDate = plan.finished_date || plan.harvest_end;

    const indoorStart = plan.sow_type === 'indoor' ? dayOfYear(indoorDate) : null;
    const plantStart = dayOfYear(plantDate);
    const harvestStart = dayOfYear(harvestStartDate);
    const harvestEnd = dayOfYear(harvestEndDate) || (harvestStart ? harvestStart + 21 : null);

    let barsHtml = '';

    if (indoorStart !== null && plantStart !== null && plantStart > indoorStart) {
      const left = (indoorStart / 365) * 100;
      const width = ((plantStart - indoorStart) / 365) * 100;
      barsHtml += `<div class="timeline-bar bar-indoor" style="left: ${left}%; width: ${Math.max(width, 2)}%" title="Indoor Sow: ${indoorDate}">Sow</div>`;
    }

    if (plantStart !== null && harvestStart !== null && harvestStart > plantStart) {
      const left = (plantStart / 365) * 100;
      const width = ((harvestStart - plantStart) / 365) * 100;
      barsHtml += `<div class="timeline-bar bar-ground" style="left: ${left}%; width: ${Math.max(width, 2)}%" title="In Ground: ${plantDate} → ${harvestStartDate}">Grow</div>`;
    }

    if (harvestStart !== null) {
      const end = Math.max(harvestEnd || (harvestStart + 21), harvestStart + 7);
      const left = (harvestStart / 365) * 100;
      const width = ((end - harvestStart) / 365) * 100;
      barsHtml += `<div class="timeline-bar bar-harvest" style="left: ${left}%; width: ${Math.max(width, 2)}%" title="Harvest: ${harvestStartDate} → ${harvestEndDate || ''}">Harv</div>`;
    }

    return `
      <tr style="cursor:pointer;" onclick="openPlanDetailModal('${plan.id}')" title="Click for Planned vs. Actual & History">
        <td class="timeline-crop-label">
          <div class="gantt-row-title">
            <span class="gantt-row-name">${renderCropIcon(plan.icon)} ${escapeHtml(plan.name)}</span>
            ${plan.row_bed ? `<span class="gantt-row-bed">${escapeHtml(plan.row_bed)}</span>` : ''}
          </div>
        </td>
        <td colspan="12">
          <div class="timeline-bar-wrapper">
            ${todayLineHtml}
            ${barsHtml}
          </div>
        </td>
      </tr>
    `;
  }).join('');
}

// --- Activity Log View ---
function renderLogsView() {
  const container = document.getElementById('logs-container');
  const countEl = document.getElementById('logs-results-count');
  const summaryEl = document.getElementById('logs-harvest-summary');
  const bedFilterEl = document.getElementById('logs-bed-filter');
  if (!container) return;

  // Populate bed filter options cleanly while keeping selection
  if (bedFilterEl) {
    const currentBed = State.filters.logsBed || 'all';
    const bedsSet = new Set(State.settings.beds);
    State.logs.forEach(l => { if (l.row_id) bedsSet.add(l.row_id); });
    const sortedBeds = Array.from(bedsSet).sort();
    bedFilterEl.innerHTML = `<option value="all">All Beds</option>` + sortedBeds.map(b => `<option value="${escapeHtml(b)}">${escapeHtml(b)}</option>`).join('');
    bedFilterEl.value = sortedBeds.includes(currentBed) ? currentBed : 'all';
  }

  const q = (State.filters.logsQuery || '').toLowerCase();
  const typeFilter = State.filters.logsType || 'all';
  const bedFilter = State.filters.logsBed || 'all';

  const filtered = [...State.logs]
    .filter(l => {
      const matchType = typeFilter === 'all' || l.lifecycle_type === typeFilter;
      const matchBed = bedFilter === 'all' || (l.row_id || '') === bedFilter;
      const text = `${l.crop_name || ''} ${l.vegetable || ''} ${l.variety || ''} ${l.category || ''} ${l.notes || ''} ${l.row_id || ''}`.toLowerCase();
      const matchQuery = !q || text.includes(q);
      return matchType && matchBed && matchQuery;
    })
    .sort((a, b) => (b.date || '').localeCompare(a.date || '') || String(b.id).localeCompare(String(a.id)));

  if (countEl) countEl.textContent = `${filtered.length} ${filtered.length === 1 ? 'entry' : 'entries'}`;

  const totalLbs = Math.round(filtered.filter(l => l.lifecycle_type === 'harvest').reduce((s, l) => s + (Number(l.weight) || 0), 0) * 100) / 100;
  const harvestEvents = filtered.filter(l => l.lifecycle_type === 'harvest').length;
  if (summaryEl) {
    if (harvestEvents > 0) {
      summaryEl.style.display = 'inline-block';
      summaryEl.textContent = `🧺 ${harvestEvents} harvest${harvestEvents === 1 ? '' : 's'}${totalLbs > 0 ? ` • ${totalLbs} lbs` : ''}`;
    } else {
      summaryEl.style.display = 'none';
    }
  }

  if (filtered.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <div class="empty-state-icon">📝</div>
        <div class="empty-state-title">${State.logs.length === 0 ? 'No Activity Logged Yet' : 'No matching log entries'}</div>
        <p>${State.logs.length === 0 ? 'Record sowings, transplants, harvests, or notes from any planting plan.' : 'Try adjusting your search or filters.'}</p>
      </div>
    `;
    return;
  }

  container.innerHTML = filtered.map(log => {
    const linkedPlan = log.plan_id ? State.plans.find(p => p.id === log.plan_id) : null;
    const typeInfo = getLogTypeDisplay(log.lifecycle_type, linkedPlan ? linkedPlan.sow_type : 'indoor');
    const displayName = log.crop_name || (linkedPlan ? linkedPlan.name : `${log.vegetable || log.category || 'Crop'}${log.variety ? ' (' + log.variety + ')' : ''}`);
    const icon = linkedPlan ? linkedPlan.icon : (log.icon || '');

    const metrics = [];
    if (log.quantity && Number(log.quantity) > 0 && log.lifecycle_type !== 'note' && log.lifecycle_type !== 'finish') {
      metrics.push(`Qty: <strong>${log.quantity}</strong>`);
    }
    if (log.weight && Number(log.weight) > 0 && log.lifecycle_type === 'harvest') {
      metrics.push(`Weight: <strong>${log.weight} lbs</strong>`);
    }
    if (log.row_id) {
      metrics.push(`📍 <strong>${escapeHtml(log.row_id)}</strong>`);
    }

    return `
      <div class="activity-log-row">
        <div class="activity-log-main">
          <div class="activity-log-top">
            <span class="activity-log-date">${escapeHtml(log.date || 'No date')}</span>
            <span class="badge ${typeInfo.badge}">${typeInfo.icon} ${typeInfo.label}</span>
            <span class="activity-log-crop ${linkedPlan ? 'clickable' : ''}" ${linkedPlan ? `onclick="openPlanDetailModal('${linkedPlan.id}')"` : ''}>
              ${icon ? renderCropIcon(icon) : ''} ${escapeHtml(displayName)}
            </span>
          </div>
          ${metrics.length > 0 ? `<div class="activity-log-metrics">${metrics.join('<span>•</span>')}</div>` : ''}
          ${log.notes ? `<div class="activity-log-notes">💬 ${escapeHtml(log.notes)}</div>` : ''}
        </div>
        <div class="activity-log-actions">
          ${linkedPlan ? `<button class="btn btn-secondary btn-sm" title="Edit Log" onclick="openQuickLogModal('${linkedPlan.id}', '${log.lifecycle_type}', '${log.id}')">✏️</button>` : ''}
          <button class="btn btn-secondary btn-sm" title="Delete Log" onclick="deleteLogEntry('${log.id}')">🗑️</button>
        </div>
      </div>
    `;
  }).join('');
}

// --- Crop Catalog View ---
function renderCatalogView() {
  const container = document.getElementById('catalog-grid');
  const catSelect = document.getElementById('catalog-category-filter');
  if (!container) return;

  if (catSelect && catSelect.options.length <= 1) {
    const categories = Array.from(new Set(State.crops.map(c => c.category))).sort();
    categories.forEach(cat => {
      const opt = document.createElement('option');
      opt.value = cat;
      opt.textContent = cat;
      catSelect.appendChild(opt);
    });
  }

  const q = State.filters.catalogQuery.toLowerCase();
  const catFilter = State.filters.catalogCategory;

  const filtered = State.crops.filter(crop => {
    const matchQuery = !q || crop.name.toLowerCase().includes(q) || crop.category.toLowerCase().includes(q) || (crop.variety && crop.variety.toLowerCase().includes(q));
    const matchCat = catFilter === 'all' || crop.category === catFilter;
    return matchQuery && matchCat;
  });

  const countBadge = document.getElementById('catalog-results-count');
  if (countBadge) countBadge.textContent = `${filtered.length} varieties`;

  if (filtered.length === 0) {
    container.innerHTML = `<div class="empty-state" style="grid-column: 1/-1;"><div class="empty-state-icon">🔍</div><div class="empty-state-title">No crops found</div><p>Try searching for a different vegetable or variety.</p></div>`;
    return;
  }

  container.innerHTML = filtered.slice(0, 100).map(crop => {
    const rowsPerBed = getDefaultRowsPerBed(crop);
    return `
    <div class="catalog-card">
      <div>
        <div class="catalog-header">
          <div class="catalog-icon">${renderCropIcon(crop.icon, 'crop-icon-img')}</div>
          <div>
            <div class="catalog-title">${escapeHtml(crop.vegetable)}${crop.is_edited ? ' <span class="badge badge-secondary" style="font-size:0.62rem; vertical-align:middle;">Edited</span>' : ''}</div>
            <div class="catalog-category">${escapeHtml(crop.category)} ${crop.variety ? '• ' + escapeHtml(crop.variety) : ''}</div>
          </div>
        </div>
        
        <div class="catalog-specs" style="margin-top: 12px;">
          <div class="spec-item">
            <span class="spec-label">Sow Method</span>
            <span class="spec-val">${crop.sow_method === 'indoor' ? 'Indoor Start' : (crop.sow_method === 'direct' ? 'Direct Sow' : (crop.sow_method === 'perennial' ? 'Perennial' : 'Indoor/Direct'))}</span>
          </div>
          <div class="spec-item">
            <span class="spec-label">Days to Maturity</span>
            <span class="spec-val">${crop.dtm || 60} days</span>
          </div>
          <div class="spec-item">
            <span class="spec-label">Spacing &amp; Rows</span>
            <span class="spec-val">${crop.spacing_in || 12}" • ${rowsPerBed} row${rowsPerBed === 1 ? '' : 's'}/bed</span>
          </div>
          <div class="spec-item">
            <span class="spec-label">Frost Tolerance</span>
            <span class="spec-val">${crop.frost_hardy ? 'Frost Hardy' : 'Tender'}</span>
          </div>
        </div>
      </div>

      <div style="display:flex; gap: 8px;">
        <button class="btn btn-primary btn-sm" style="flex:1" onclick="openAddPlanModal('${escapeJs(crop.id)}')">
          ➕ Plan Sowing
        </button>
        <button class="btn btn-secondary btn-sm" title="Edit Crop Details" onclick="openEditCropModal('${escapeJs(crop.id)}')">
          ✏️ Edit
        </button>
      </div>
    </div>
  `;
  }).join('');
}

// --- Beds & Field View (inside Plans & Beds) ---
function renderBedsView(filteredPlans = null) {
  const container = document.getElementById('beds-container');
  if (!container) return;

  const sourcePlans = filteredPlans || getFilteredPlansByStage();

  if (State.settings.beds.length === 0 && sourcePlans.length === 0) {
    container.innerHTML = `
      <div style="grid-column: 1 / -1; text-align: center; padding: 48px 20px; background: var(--bg-card); border-radius: var(--radius-lg); border: 1px dashed var(--border-color);">
        <div style="font-size: 2.5rem; margin-bottom: 12px;">📍</div>
        <h3 style="margin-bottom: 8px; color: var(--text-main);">No Garden Beds Configured</h3>
        <p style="color: var(--text-muted); max-width: 440px; margin: 0 auto 18px auto; font-size: 0.9rem;">
          Create beds, rows, high tunnels, or cold frames to organize your plantings and track where crops grow.
        </p>
        <button class="btn btn-primary" onclick="openAddBedModal()">➕ Add Your First Bed</button>
      </div>
    `;
    return;
  }

  const unassignedPlans = sourcePlans.filter(p => !p.row_bed || !State.settings.beds.includes(p.row_bed));

  const bedCardsHtml = State.settings.beds.map(bedName => {
    const bedPlans = sourcePlans.filter(p => p.row_bed === bedName);
    const safeBedName = escapeHtml(bedName);
    const jsBedName = escapeJs(bedName);
    const lengthFt = getBedLengthFt(bedName);
    const usedFt = Math.round(bedPlans.reduce((sum, p) => {
      const crop = getPlanCrop(p);
      const sp = Number(p.spacing_in) || (crop && Number(crop.spacing_in)) || 12;
      const rows = Number(p.rows_per_bed) || getDefaultRowsPerBed(crop);
      return sum + calculateBedFeetUsed(p.target_quantity || 0, sp, rows);
    }, 0) * 10) / 10;

    return `
      <div class="bed-card">
        <div>
          <div class="bed-card-header">
            <div class="bed-title-wrap">
              <div class="bed-title">📍 ${safeBedName}</div>
              <div class="bed-length-meta">
                <span class="badge ${bedPlans.length > 0 ? 'badge-plant' : 'badge-secondary'}">
                  ${bedPlans.length} ${bedPlans.length === 1 ? 'Planting' : 'Plantings'}
                </span>
                ${lengthFt > 0
                  ? `<span>📏 <strong>${lengthFt} ft</strong>${usedFt > 0 ? ` (~${usedFt} ft used)` : ''}</span>`
                  : `<span style="cursor:pointer; text-decoration:underline;" onclick="openEditBedModal('${jsBedName}')">📏 Set length</span>`
                }
              </div>
            </div>
            <div class="bed-card-actions">
              <button class="btn btn-secondary btn-icon-only btn-sm" title="Edit Bed & Length" onclick="openEditBedModal('${jsBedName}')">
                ✏️
              </button>
              <button class="btn btn-secondary btn-icon-only btn-sm" title="Delete Bed" onclick="deleteBed('${jsBedName}')">
                🗑️
              </button>
            </div>
          </div>

          <div class="bed-plantings-list">
            ${bedPlans.length === 0 ? '<div style="color:var(--text-muted); font-size:0.85rem; padding: 8px 0;">No plantings in this stage.</div>' : ''}
            ${bedPlans.map(p => {
              const next = getNextActionForPlan(p);
              const statusInfo = getStatusDisplay(p.status);
              return `
                <div class="bed-planting-item">
                  <div style="cursor:pointer; flex:1;" onclick="openPlanDetailModal('${p.id}')">
                    <strong>${renderCropIcon(p.icon)} ${escapeHtml(p.name)}</strong>
                    <div style="font-size:0.75rem; color:var(--text-muted)">${statusInfo.label} • ${next.targetDate || 'Flexible'} • Qty ${p.target_quantity}</div>
                  </div>
                  ${p.status !== 'finished'
                    ? `<button class="btn btn-secondary btn-sm" style="padding:4px 8px; min-height:28px" onclick="openQuickLogModal('${p.id}', '${next.type}')">${next.label}</button>`
                    : `<button class="btn btn-secondary btn-sm" style="padding:4px 8px; min-height:28px" onclick="openPlanDetailModal('${p.id}')">History</button>`
                  }
                </div>
              `;
            }).join('')}
          </div>
        </div>

        <div class="bed-card-footer">
          <button class="btn btn-secondary btn-sm" onclick="openAddPlanModal(null, '${jsBedName}')">
            ➕ Plan in Bed
          </button>
        </div>
      </div>
    `;
  }).join('');

  const unassignedHtml = unassignedPlans.length > 0 ? `
    <div class="bed-card" style="border-style: dashed;">
      <div>
        <div class="bed-card-header">
          <div class="bed-title-wrap">
            <div class="bed-title">📦 Unassigned</div>
            <span class="badge badge-secondary">${unassignedPlans.length} ${unassignedPlans.length === 1 ? 'Planting' : 'Plantings'}</span>
          </div>
        </div>
        <div class="bed-plantings-list">
          ${unassignedPlans.map(p => {
            const next = getNextActionForPlan(p);
            const statusInfo = getStatusDisplay(p.status);
            return `
              <div class="bed-planting-item">
                <div style="cursor:pointer; flex:1;" onclick="openPlanDetailModal('${p.id}')">
                  <strong>${renderCropIcon(p.icon)} ${escapeHtml(p.name)}</strong>
                  <div style="font-size:0.75rem; color:var(--text-muted)">${statusInfo.label} • ${next.targetDate || 'Flexible'}</div>
                </div>
                <button class="btn btn-secondary btn-sm" style="padding:4px 8px; min-height:28px" onclick="editPlan('${p.id}')">Assign</button>
              </div>
            `;
          }).join('')}
        </div>
      </div>
    </div>
  ` : '';

  container.innerHTML = bedCardsHtml + unassignedHtml;
}

// --- Bed Management Handlers ---
function openAddBedModal() {
  document.getElementById('bed-modal-original-name').value = '';
  document.getElementById('bed-modal-title').textContent = '➕ Add Garden Bed / Row';
  document.getElementById('bed-modal-submit-btn').textContent = 'Add Bed';
  const nameInput = document.getElementById('bed-modal-name');
  nameInput.value = '';
  document.getElementById('bed-modal-length').value = '50';
  document.getElementById('bed-modal').classList.add('active');
  setTimeout(() => nameInput.focus(), 50);
}

function openEditBedModal(bedName) {
  document.getElementById('bed-modal-original-name').value = bedName;
  document.getElementById('bed-modal-title').textContent = `✏️ Edit Bed: ${bedName}`;
  document.getElementById('bed-modal-submit-btn').textContent = 'Save Changes';
  const nameInput = document.getElementById('bed-modal-name');
  nameInput.value = bedName;
  const existingLen = getBedLengthFt(bedName);
  document.getElementById('bed-modal-length').value = existingLen > 0 ? existingLen : '';
  document.getElementById('bed-modal').classList.add('active');
  setTimeout(() => {
    nameInput.focus();
    nameInput.select();
  }, 50);
}

function submitBedModal() {
  const nameInput = document.getElementById('bed-modal-name');
  const newName = nameInput.value.trim();
  const origName = document.getElementById('bed-modal-original-name').value.trim();
  const lengthVal = Number(document.getElementById('bed-modal-length').value) || 0;

  if (!newName) {
    showToast('Please enter a bed name.', 'error');
    nameInput.focus();
    return;
  }

  if (!State.settings.bedMeta || typeof State.settings.bedMeta !== 'object') {
    State.settings.bedMeta = {};
  }

  if (!origName) {
    if (State.settings.beds.some(b => b.toLowerCase() === newName.toLowerCase())) {
      showToast(`A bed named "${newName}" already exists.`, 'error');
      nameInput.focus();
      return;
    }
    State.settings.beds.push(newName);
    if (lengthVal > 0) State.settings.bedMeta[newName] = { lengthFt: lengthVal };
    showToast(`Added bed "${newName}"${lengthVal > 0 ? ` (${lengthVal} ft)` : ''}`, 'success');
  } else {
    if (origName.toLowerCase() !== newName.toLowerCase() && State.settings.beds.some(b => b.toLowerCase() === newName.toLowerCase())) {
      showToast(`A bed named "${newName}" already exists.`, 'error');
      nameInput.focus();
      return;
    }
    State.settings.beds = State.settings.beds.map(b => b === origName ? newName : b);
    if (origName !== newName && State.settings.bedMeta[origName]) {
      delete State.settings.bedMeta[origName];
    }
    if (lengthVal > 0) {
      State.settings.bedMeta[newName] = { lengthFt: lengthVal };
    } else {
      delete State.settings.bedMeta[newName];
    }
    State.plans.forEach(plan => {
      if (plan.row_bed === origName) plan.row_bed = newName;
    });
    State.logs.forEach(log => {
      if (log.row_id === origName) log.row_id = newName;
    });
    showToast(`Saved "${newName}"${lengthVal > 0 ? ` (${lengthVal} ft)` : ''}`, 'success');
  }

  saveLocal();
  closeModals();
  renderAllViews();
}

function deleteBed(bedName) {
  const assignedPlans = State.plans.filter(p => p.row_bed === bedName);
  if (assignedPlans.length > 0) {
    if (!confirm(`"${bedName}" has ${assignedPlans.length} planting plan(s) assigned to it. Deleting this bed will set their bed to Unassigned. Proceed?`)) {
      return;
    }
    State.plans.forEach(plan => {
      if (plan.row_bed === bedName) plan.row_bed = '';
    });
  } else {
    if (!confirm(`Are you sure you want to delete "${bedName}"?`)) {
      return;
    }
  }

  State.settings.beds = State.settings.beds.filter(b => b !== bedName);
  saveLocal();
  showToast(`Bed "${bedName}" deleted`, 'success');
  renderAllViews();
}

// --- Settings & Google Sheets View ---
function renderSettingsView() {
  const springInput = document.getElementById('setting-spring-frost');
  const fallInput = document.getElementById('setting-fall-frost');
  const gasInput = document.getElementById('setting-gas-url');
  const bedsInput = document.getElementById('setting-beds-list');

  if (springInput) springInput.value = State.settings.springFrost;
  if (fallInput) fallInput.value = State.settings.fallFrost;
  if (gasInput) gasInput.value = State.settings.gasUrl || '';
  if (bedsInput) bedsInput.value = State.settings.beds.join(', ');
}

function saveSettingsFromForm() {
  const springVal = document.getElementById('setting-spring-frost').value;
  const fallVal = document.getElementById('setting-fall-frost').value;
  const gasVal = document.getElementById('setting-gas-url').value.trim();
  const bedsVal = document.getElementById('setting-beds-list').value;

  State.settings.springFrost = springVal || '2026-05-15';
  State.settings.fallFrost = fallVal || '2026-10-15';
  State.settings.gasUrl = gasVal;
  State.settings.beds = bedsVal.split(',').map(b => b.trim()).filter(Boolean);

  saveLocal();
  showToast('Settings saved successfully!', 'success');
  renderAllViews();
}

// --- Google Sheets Sync ---
async function syncWithGoogleSheets() {
  const url = State.settings.gasUrl;
  if (!url) {
    showToast('Please enter your Google Apps Script Web App URL first in Settings.', 'error');
    switchView('settings');
    return;
  }

  showToast('Syncing with Google Sheets...', 'success');

  try {
    const payload = {
      action: 'syncBulk',
      logs: State.logs,
      plans: State.plans
    };

    await fetch(url, {
      method: 'POST',
      mode: 'no-cors',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    });

    showToast('Data synced to Google Sheets!', 'success');
  } catch (err) {
    console.error('GAS Sync Error:', err);
    showToast('Sync failed: ' + err.message, 'error');
  }
}

// --- Export / Import ---
function exportDataJson() {
  const exportBlob = new Blob([JSON.stringify({
    settings: State.settings,
    plans: State.plans,
    logs: State.logs,
    custom_crops: State.crops.filter(c => c.is_custom),
    crop_overrides: State.cropOverrides || {}
  }, null, 2)], { type: 'application/json' });

  const url = URL.createObjectURL(exportBlob);
  const a = document.createElement('a');
  a.href = url;
  a.download = `farm_tracker_backup_${new Date().toISOString().split('T')[0]}.json`;
  a.click();
  URL.revokeObjectURL(url);
  showToast('Backup JSON downloaded!', 'success');
}

function importDataJson(event) {
  const file = event.target.files[0];
  if (!file) return;

  const reader = new FileReader();
  reader.onload = (e) => {
    try {
      const data = JSON.parse(e.target.result);
      if (data.settings) State.settings = { ...State.settings, ...data.settings };
      if (data.crop_overrides) State.cropOverrides = data.crop_overrides;
      if (data.custom_crops) {
        localStorage.setItem('ft_custom_crops', JSON.stringify(data.custom_crops));
      }
      if (data.logs) State.logs = data.logs;
      if (data.plans) {
        State.plans = data.plans.map(normalizePlan);
        State.plans.forEach(p => {
          if (State.logs.some(l => l.plan_id === p.id)) recomputePlanFromLogs(p.id);
        });
      }
      saveLocal();
      loadStoredData();
      renderAllViews();
      showToast('Data imported successfully!', 'success');
    } catch (err) {
      showToast('Error importing file: ' + err.message, 'error');
    }
  };
  reader.readAsText(file);
}

// --- Quick Log Modal (Record Actuals & Edit Existing Logs) ---
function populateBedSelect(selectId, currentVal = '') {
  const el = document.getElementById(selectId);
  if (!el) return;
  const beds = [...State.settings.beds];
  if (currentVal && !beds.includes(currentVal)) beds.unshift(currentVal);
  el.innerHTML = `<option value="">Unassigned</option>` + beds.map(b => {
    const len = getBedLengthFt(b);
    const label = len > 0 ? `${b} (${len} ft)` : b;
    return `<option value="${escapeHtml(b)}">${escapeHtml(label)}</option>`;
  }).join('');
  el.value = currentVal || '';
}

function openQuickLogModal(planId, defaultType, editLogId = null) {
  const plan = State.plans.find(p => p.id === planId);
  if (!plan) return;

  const editLog = editLogId ? State.logs.find(l => l.id === editLogId) : null;
  const isDirect = plan.sow_type === 'direct';

  document.getElementById('log-plan-id').value = plan.id;
  document.getElementById('log-edit-id').value = editLog ? editLog.id : '';
  document.getElementById('log-crop-title').innerHTML = `${renderCropIcon(plan.icon)} ${editLog ? 'Edit Activity: ' : ''}${escapeHtml(plan.name)}`;
  document.getElementById('log-submit-btn').textContent = editLog ? 'Save Changes' : 'Save Activity';

  // Build method-aware event options
  const typeSelect = document.getElementById('log-type');
  const options = [];
  if (!isDirect || (editLog && editLog.lifecycle_type === 'sow')) {
    options.push(`<option value="sow">🌱 Sowed Indoors</option>`);
  }
  options.push(`<option value="plant">${isDirect ? '🌱 Direct Sowed (In Ground)' : '🌿 Transplanted Out'}</option>`);
  options.push(`<option value="harvest">🧺 Logged Harvest</option>`);
  options.push(`<option value="note">📝 Note / Care (Germination, Pests, etc.)</option>`);
  options.push(`<option value="finish">🏁 Finished / Cleared Crop</option>`);
  typeSelect.innerHTML = options.join('');

  let chosenType = editLog ? editLog.lifecycle_type : (defaultType || getNextActionForPlan(plan).type);
  if (isDirect && chosenType === 'sow' && !editLog) chosenType = 'plant';
  typeSelect.value = chosenType;

  document.getElementById('log-date').value = editLog ? editLog.date : formatDate(new Date());
  document.getElementById('log-qty').value = editLog ? (editLog.quantity || 0) : (chosenType === 'harvest' ? 1 : (plan.target_quantity || 1));
  document.getElementById('log-weight').value = editLog ? (editLog.weight || 0) : 0;
  populateBedSelect('log-bed', editLog ? editLog.row_id : (plan.row_bed || ''));
  document.getElementById('log-notes').value = editLog ? (editLog.notes || '') : '';
  document.getElementById('log-recalc-dates').checked = !editLog;

  updateLogModalFields();
  document.getElementById('quick-log-modal').classList.add('active');
}

function updateLogModalFields() {
  const type = document.getElementById('log-type').value;
  const planId = document.getElementById('log-plan-id').value;
  const plan = State.plans.find(p => p.id === planId);
  const isDirect = plan && plan.sow_type === 'direct';

  const groupQty = document.getElementById('log-group-qty');
  const qtyLabel = document.getElementById('log-qty-label');
  const rowWeightBed = document.getElementById('log-row-weight-bed');
  const groupWeight = document.getElementById('log-group-weight');
  const groupBed = document.getElementById('log-group-bed');
  const recalcWrap = document.getElementById('log-recalc-wrapper');

  if (type === 'sow') {
    groupQty.style.display = 'flex';
    qtyLabel.textContent = 'Seeds / Cells Sowed';
    rowWeightBed.style.display = 'none';
    recalcWrap.style.display = 'flex';
  } else if (type === 'plant') {
    groupQty.style.display = 'flex';
    qtyLabel.textContent = isDirect ? 'Seeds / Row Ft' : 'Plants Transplanted';
    rowWeightBed.style.display = 'grid';
    groupWeight.style.display = 'none';
    groupBed.style.display = 'flex';
    recalcWrap.style.display = 'flex';
  } else if (type === 'harvest') {
    groupQty.style.display = 'flex';
    qtyLabel.textContent = 'Quantity / Bunches';
    rowWeightBed.style.display = 'grid';
    groupWeight.style.display = 'flex';
    groupBed.style.display = 'flex';
    recalcWrap.style.display = 'none';
  } else {
    // note or finish
    groupQty.style.display = 'none';
    rowWeightBed.style.display = 'none';
    recalcWrap.style.display = 'none';
  }
}

function submitQuickLog() {
  const planId = document.getElementById('log-plan-id').value;
  const editLogId = document.getElementById('log-edit-id').value;
  const plan = State.plans.find(p => p.id === planId);
  if (!plan) return;

  const type = document.getElementById('log-type').value;
  const date = document.getElementById('log-date').value || formatDate(new Date());
  const qty = (type === 'note' || type === 'finish') ? 0 : (Number(document.getElementById('log-qty').value) || 0);
  const weight = type === 'harvest' ? (Number(document.getElementById('log-weight').value) || 0) : 0;
  const bed = (type === 'plant' || type === 'harvest') ? document.getElementById('log-bed').value : (plan.row_bed || '');
  const notes = document.getElementById('log-notes').value.trim();
  const shouldRecalc = document.getElementById('log-recalc-dates').checked && (type === 'sow' || type === 'plant');

  if (editLogId) {
    const existing = State.logs.find(l => l.id === editLogId);
    if (existing) {
      existing.date = date;
      existing.lifecycle_type = type;
      existing.row_id = bed;
      existing.quantity = qty;
      existing.weight = weight;
      existing.notes = notes;
    }
  } else {
    const newLog = {
      id: 'log_' + Date.now() + '_' + Math.floor(Math.random() * 1000),
      plan_id: plan.id,
      date: date,
      lifecycle_type: type,
      category: plan.category || '',
      vegetable: plan.vegetable || '',
      variety: plan.variety || '',
      crop_name: plan.name || '',
      icon: plan.icon || '',
      row_id: bed,
      quantity: qty,
      weight: weight,
      notes: notes,
      plant_id: plan.crop_id || ''
    };
    State.logs.unshift(newLog);
  }

  // Update bed on plan if planting into a bed
  if (type === 'plant' && bed) {
    plan.row_bed = bed;
  }

  recomputePlanFromLogs(plan.id);

  if (shouldRecalc) {
    shiftProjectedDatesFromActual(plan, type, date);
  }

  saveLocal();
  document.getElementById('quick-log-modal').classList.remove('active');
  const typeInfo = getLogTypeDisplay(type, plan.sow_type);
  showToast(`${editLogId ? 'Updated' : 'Recorded'} ${typeInfo.label} for ${plan.name}!`, 'success');
  renderAllViews();
}

function deleteLogEntry(logId) {
  const log = State.logs.find(l => l.id === logId);
  if (!log) return;
  if (!confirm('Delete this activity log entry? If linked to a planting, its actual dates and status will automatically update.')) {
    return;
  }
  const linkedPlanId = log.plan_id;
  State.logs = State.logs.filter(l => l.id !== logId);
  if (linkedPlanId) {
    recomputePlanFromLogs(linkedPlanId);
  }
  saveLocal();
  showToast('Log entry deleted.', 'success');
  renderAllViews();
}

// --- Planting Detail & History Modal ---
function formatDeltaText(plannedStr, actualStr) {
  if (!plannedStr || !actualStr) return '';
  const d = diffDays(plannedStr, actualStr);
  if (d === null) return '';
  if (d === 0) return `<span class="pva-delta ontime">On time</span>`;
  if (d < 0) return `<span class="pva-delta early">${Math.abs(d)}d early</span>`;
  return `<span class="pva-delta late">${d}d late</span>`;
}

function openPlanDetailModal(planId) {
  const plan = State.plans.find(p => p.id === planId);
  if (!plan) return;
  State.activeDetailPlanId = planId;

  const isDirect = plan.sow_type === 'direct';
  const statusInfo = getStatusDisplay(plan.status);
  const next = getNextActionForPlan(plan);
  const planLogs = State.logs
    .filter(l => l.plan_id === plan.id)
    .sort((a, b) => (b.date || '').localeCompare(a.date || '') || String(b.id).localeCompare(String(a.id)));

  document.getElementById('detail-modal-title').innerHTML = `${renderCropIcon(plan.icon)} ${escapeHtml(plan.name)}`;

  const plannedIndoor = plan.planned_indoor_sow_date || plan.indoor_sow_date;
  const plannedPlant = plan.planned_plant_date || plan.plant_date;
  const plannedHarvest = plan.planned_harvest_start || plan.harvest_start;

  const pvaCards = [];
  if (!isDirect) {
    pvaCards.push(`
      <div class="pva-card ${plan.actual_sow_date ? 'completed' : ''}">
        <span class="pva-card-title">🌱 1. Indoor Sow</span>
        <span class="pva-planned">Planned: ${plannedIndoor || '—'}</span>
        <span class="pva-actual ${plan.actual_sow_date ? 'done' : ''}">${plan.actual_sow_date ? 'Actual: ' + plan.actual_sow_date : 'Not sowed yet'}</span>
        ${formatDeltaText(plannedIndoor, plan.actual_sow_date)}
      </div>
    `);
  }

  const plantProjNote = (!plan.actual_plant_date && plan.plant_date && plan.plant_date !== plannedPlant)
    ? `<span class="pva-delta early">Projected: ${plan.plant_date}</span>`
    : '';
  pvaCards.push(`
    <div class="pva-card ${plan.actual_plant_date ? 'completed' : ''}">
      <span class="pva-card-title">🌿 ${isDirect ? '1. Direct Sow' : '2. Transplant Out'}</span>
      <span class="pva-planned">Planned: ${plannedPlant || '—'}</span>
      <span class="pva-actual ${plan.actual_plant_date ? 'done' : ''}">${plan.actual_plant_date ? 'Actual: ' + plan.actual_plant_date : 'Not planted yet'}</span>
      ${plan.actual_plant_date ? formatDeltaText(plannedPlant, plan.actual_plant_date) : plantProjNote}
    </div>
  `);

  const harvestProjNote = (!plan.first_harvest_date && plan.harvest_start && plan.harvest_start !== plannedHarvest)
    ? `<span class="pva-delta early">Projected: ${plan.harvest_start}</span>`
    : '';
  const harvestTotals = plan.harvest_count > 0
    ? `${plan.harvest_count} harvest${plan.harvest_count === 1 ? '' : 's'}${plan.total_harvest_weight > 0 ? ` • ${plan.total_harvest_weight} lbs` : ''}${plan.total_harvest_qty > 0 ? ` • ${plan.total_harvest_qty} qty` : ''}`
    : 'No harvests yet';
  pvaCards.push(`
    <div class="pva-card ${plan.harvest_count > 0 ? 'completed' : ''}">
      <span class="pva-card-title">🧺 ${isDirect ? '2. Harvest' : '3. Harvest'}</span>
      <span class="pva-planned">Planned: ${plannedHarvest || '—'}</span>
      <span class="pva-actual ${plan.harvest_count > 0 ? 'done' : ''}">${harvestTotals}</span>
      ${plan.first_harvest_date ? `<span class="pva-delta">First: ${plan.first_harvest_date}${plan.last_harvest_date && plan.last_harvest_date !== plan.first_harvest_date ? ' • Last: ' + plan.last_harvest_date : ''}</span>` : harvestProjNote}
    </div>
  `);

  if (plan.finished_date) {
    pvaCards.push(`
      <div class="pva-card completed">
        <span class="pva-card-title">🏁 Finished</span>
        <span class="pva-actual done">${plan.finished_date}</span>
        <span class="pva-delta">Crop cleared / ended</span>
      </div>
    `);
  }

  const historyHtml = planLogs.length === 0
    ? `<div style="color:var(--text-muted); font-size:0.88rem; padding: 12px 0;">No activity recorded for this planting yet.</div>`
    : planLogs.map(log => {
        const typeInfo = getLogTypeDisplay(log.lifecycle_type, plan.sow_type);
        const metrics = [];
        if (log.quantity && Number(log.quantity) > 0 && log.lifecycle_type !== 'note' && log.lifecycle_type !== 'finish') {
          metrics.push(`Qty: <strong>${log.quantity}</strong>`);
        }
        if (log.weight && Number(log.weight) > 0 && log.lifecycle_type === 'harvest') {
          metrics.push(`Weight: <strong>${log.weight} lbs</strong>`);
        }
        if (log.row_id) metrics.push(`📍 <strong>${escapeHtml(log.row_id)}</strong>`);

        return `
          <div class="history-item">
            <div class="activity-log-main">
              <div class="activity-log-top">
                <span class="activity-log-date">${escapeHtml(log.date)}</span>
                <span class="badge ${typeInfo.badge}">${typeInfo.icon} ${typeInfo.label}</span>
              </div>
              ${metrics.length > 0 ? `<div class="activity-log-metrics">${metrics.join('<span>•</span>')}</div>` : ''}
              ${log.notes ? `<div class="activity-log-notes">💬 ${escapeHtml(log.notes)}</div>` : ''}
            </div>
            <div class="activity-log-actions">
              <button class="btn btn-secondary btn-sm" title="Edit Log" onclick="openQuickLogModal('${plan.id}', '${log.lifecycle_type}', '${log.id}')">✏️</button>
              <button class="btn btn-secondary btn-sm" title="Delete Log" onclick="deleteLogEntry('${log.id}')">🗑️</button>
            </div>
          </div>
        `;
      }).join('');

  document.getElementById('detail-modal-body').innerHTML = `
    <div class="detail-meta-bar">
      <span class="badge ${statusInfo.badge}">${statusInfo.label}</span>
      <span class="task-detail-item">📍 <strong>${escapeHtml(plan.row_bed || 'Unassigned')}</strong></span>
      <span class="task-detail-item">🎯 Target: <strong>${plan.target_quantity || 1}</strong></span>
      <span class="task-detail-item">⏱️ DTM: <strong>${getPlanDtm(plan)}d</strong></span>
      ${plan.succession_label ? `<span class="task-detail-item">🔁 Batch <strong>${escapeHtml(plan.succession_label)}</strong></span>` : ''}
    </div>

    ${plan.notes ? `<div style="font-size:0.86rem; color:var(--text-muted); background:var(--bg-input); padding:8px 12px; border-radius:var(--radius-sm);">📋 <strong>Plan Notes:</strong> ${escapeHtml(plan.notes)}</div>` : ''}

    <div class="detail-section-title">Planned vs. Actual Milestones</div>
    <div class="pva-grid">${pvaCards.join('')}</div>

    <div class="detail-quick-actions">
      ${plan.status !== 'finished' ? `<button class="btn btn-primary btn-sm" onclick="openQuickLogModal('${plan.id}', '${next.type}')">✓ ${next.label}</button>` : ''}
      <button class="btn btn-secondary btn-sm" onclick="openQuickLogModal('${plan.id}', 'note')">📝 Add Note / Care</button>
      ${plan.status !== 'finished' ? `<button class="btn btn-secondary btn-sm" onclick="openQuickLogModal('${plan.id}', 'finish')">🏁 Mark Finished</button>` : ''}
      <button class="btn btn-secondary btn-sm" onclick="editPlan('${plan.id}')">✏️ Edit Plan</button>
    </div>

    <div class="detail-section-title">Recorded Activity History (${planLogs.length})</div>
    <div class="history-list">${historyHtml}</div>
  `;

  document.getElementById('plan-detail-modal').classList.add('active');
}

// --- Add / Edit Plan Modal (Searchable Picker, Smart Date Math, Successions) ---
function openAddPlanModal(cropId = null, defaultBed = null) {
  document.getElementById('plan-modal-plan-id').value = '';
  document.getElementById('plan-modal-title').textContent = '➕ New Planting Plan';
  document.getElementById('plan-submit-btn').textContent = 'Add to Schedule';
  document.getElementById('plan-save-another-btn').style.display = 'inline-flex';
  document.getElementById('plan-succession-section').style.display = 'block';
  document.getElementById('plan-succession-toggle').checked = false;
  document.getElementById('plan-succession-controls').style.display = 'none';
  document.getElementById('plan-succession-interval').value = '14';
  document.getElementById('plan-succession-count').value = '3';
  document.getElementById('plan-modal-qty').value = 24;
  document.getElementById('plan-modal-notes').value = '';

  const targetBed = defaultBed || State.pendingBedForPlan || (State.settings.beds[0] || '');
  populateBedSelect('plan-modal-bed', targetBed);
  State.pendingBedForPlan = null;

  document.getElementById('plan-change-crop-btn').style.display = 'inline-flex';

  if (cropId) {
    selectPlanCrop(cropId);
  } else {
    clearPlanSelectedCrop();
    document.getElementById('plan-modal-type').value = 'indoor';
    document.getElementById('plan-modal-indoor-date').value = '';
    document.getElementById('plan-modal-plant-date').value = '';
    document.getElementById('plan-modal-harvest-date').value = '';
    document.getElementById('plan-modal-rows').value = 1;
    document.getElementById('plan-modal-spacing').value = 12;
    syncPlanMethodFieldsUI();
    updatePlanCapacityCalculator();
  }

  document.getElementById('add-plan-modal').classList.add('active');
  if (!cropId) {
    setTimeout(() => document.getElementById('plan-crop-search').focus(), 50);
  }
}

function editPlan(planId) {
  const plan = State.plans.find(p => p.id === planId);
  if (!plan) return;
  const crop = getPlanCrop(plan);

  closeModals();
  document.getElementById('plan-modal-plan-id').value = plan.id;
  document.getElementById('plan-modal-crop-id').value = plan.crop_id;
  document.getElementById('plan-modal-title').textContent = `✏️ Edit Plan: ${plan.name}`;
  document.getElementById('plan-submit-btn').textContent = 'Save Changes';
  document.getElementById('plan-save-another-btn').style.display = 'none';
  document.getElementById('plan-succession-section').style.display = 'none';

  // Show locked crop pill in edit mode
  document.getElementById('plan-selected-crop-text').innerHTML = `${renderCropIcon(plan.icon)} ${escapeHtml(plan.name)}`;
  document.getElementById('plan-selected-crop-pill').style.display = 'flex';
  document.getElementById('plan-change-crop-btn').style.display = 'none';
  document.getElementById('plan-crop-search-wrap').style.display = 'none';

  document.getElementById('plan-modal-type').value = plan.sow_type || 'indoor';
  document.getElementById('plan-modal-indoor-date').value = plan.planned_indoor_sow_date || plan.indoor_sow_date || '';
  document.getElementById('plan-modal-plant-date').value = plan.planned_plant_date || plan.plant_date || '';
  document.getElementById('plan-modal-harvest-date').value = plan.planned_harvest_start || plan.harvest_start || '';
  document.getElementById('plan-modal-qty').value = plan.target_quantity || 24;
  document.getElementById('plan-modal-rows').value = Number(plan.rows_per_bed) || getDefaultRowsPerBed(crop);
  document.getElementById('plan-modal-spacing').value = Number(plan.spacing_in) || (crop && Number(crop.spacing_in)) || 12;
  document.getElementById('plan-modal-notes').value = plan.notes || '';
  populateBedSelect('plan-modal-bed', plan.row_bed || '');

  syncPlanMethodFieldsUI();
  updatePlanCapacityCalculator();
  document.getElementById('add-plan-modal').classList.add('active');
}

function clearPlanSelectedCrop() {
  document.getElementById('plan-modal-crop-id').value = '';
  document.getElementById('plan-selected-crop-pill').style.display = 'none';
  document.getElementById('plan-crop-search-wrap').style.display = 'block';
  const searchInput = document.getElementById('plan-crop-search');
  searchInput.value = '';
  renderPlanCropPickerResults('');
}

function renderPlanCropPickerResults(query) {
  const resultsEl = document.getElementById('plan-crop-results');
  if (!resultsEl) return;
  const q = (query || '').trim().toLowerCase();
  const matches = State.crops.filter(c =>
    !q ||
    (c.name && c.name.toLowerCase().includes(q)) ||
    (c.vegetable && c.vegetable.toLowerCase().includes(q)) ||
    (c.variety && c.variety.toLowerCase().includes(q)) ||
    (c.category && c.category.toLowerCase().includes(q))
  ).slice(0, 12);

  if (matches.length === 0) {
    resultsEl.innerHTML = `<div class="crop-picker-item" style="color:var(--text-muted); cursor:default;">No matching crops found.</div>`;
    resultsEl.style.display = 'block';
    return;
  }

  resultsEl.innerHTML = matches.map(c => `
    <div class="crop-picker-item" onclick="selectPlanCrop('${escapeJs(c.id)}')">
      <span>${renderCropIcon(c.icon)} <strong>${escapeHtml(c.vegetable)}</strong>${c.variety ? ' — ' + escapeHtml(c.variety) : ''}</span>
      <span class="crop-picker-meta">${c.sow_method === 'direct' ? 'Direct' : 'Indoor'} • ${c.dtm || 60}d</span>
    </div>
  `).join('');
  resultsEl.style.display = 'block';
}

function selectPlanCrop(cropId) {
  const crop = State.crops.find(c => String(c.id) === String(cropId));
  if (!crop) return;

  document.getElementById('plan-modal-crop-id').value = crop.id;
  document.getElementById('plan-selected-crop-text').innerHTML = `${renderCropIcon(crop.icon)} ${escapeHtml(crop.name)} <span style="color:var(--text-muted); font-weight:500;">(${crop.dtm || 60}d DTM)</span>`;
  document.getElementById('plan-selected-crop-pill').style.display = 'flex';
  document.getElementById('plan-crop-search-wrap').style.display = 'none';
  document.getElementById('plan-crop-results').style.display = 'none';

  const defaultMethod = crop.sow_method === 'direct' ? 'direct' : 'indoor';
  document.getElementById('plan-modal-type').value = defaultMethod;
  document.getElementById('plan-modal-rows').value = getDefaultRowsPerBed(crop);
  document.getElementById('plan-modal-spacing').value = Number(crop.spacing_in) || 12;
  applyCalculatedDatesToPlanModal(crop, defaultMethod);
  updatePlanCapacityCalculator();
}

function updatePlanCapacityCalculator() {
  const banner = document.getElementById('plan-capacity-banner');
  if (!banner) return;

  const bedName = document.getElementById('plan-modal-bed').value;
  const spacingIn = Math.max(1, Number(document.getElementById('plan-modal-spacing').value) || 12);
  const rows = Math.max(1, Number(document.getElementById('plan-modal-rows').value) || 1);
  const qty = Math.max(0, Number(document.getElementById('plan-modal-qty').value) || 0);
  const lengthFt = getBedLengthFt(bedName);

  banner.style.display = 'flex';
  banner.classList.remove('warning', 'muted');

  const feetUsed = calculateBedFeetUsed(qty, spacingIn, rows);

  if (!bedName) {
    banner.classList.add('muted');
    banner.innerHTML = `<span>📏 Select a bed to see capacity • ${qty} plants @ ${rows} row${rows === 1 ? '' : 's'}, ${spacingIn}" spacing ≈ <strong>${feetUsed} ft</strong></span>`;
    return;
  }

  if (lengthFt <= 0) {
    banner.classList.add('muted');
    banner.innerHTML = `
      <span>📏 <strong>${escapeHtml(bedName)}</strong> has no length set yet (${qty} plants @ ${rows} row${rows === 1 ? '' : 's'}, ${spacingIn}" ≈ <strong>${feetUsed} ft</strong>)</span>
    `;
    return;
  }

  const { maxPlants } = calculateBedCapacity(lengthFt, spacingIn, rows);
  const isOver = qty > maxPlants;
  if (isOver) banner.classList.add('warning');

  banner.innerHTML = `
    <div>
      <div>${isOver ? '⚠️' : '📏'} <strong>${escapeHtml(bedName)} (${lengthFt} ft)</strong> • ${rows} row${rows === 1 ? '' : 's'} @ ${spacingIn}" = <strong>${maxPlants} plants max</strong></div>
      <div style="font-size:0.78rem; color:var(--text-muted); margin-top:2px;">
        Target ${qty} uses <strong>~${feetUsed} ft</strong> of ${lengthFt} ft${isOver ? ' (exceeds bed length!)' : ''}
      </div>
    </div>
    <button type="button" class="btn btn-secondary btn-sm" style="min-height:30px; padding:4px 10px;" onclick="applyMaxBedCapacity(${maxPlants})">
      Fill Max (${maxPlants})
    </button>
  `;
}

function applyMaxBedCapacity(maxPlants) {
  const qtyInput = document.getElementById('plan-modal-qty');
  if (qtyInput && maxPlants > 0) {
    qtyInput.value = maxPlants;
    updatePlanCapacityCalculator();
  }
}

function applyCalculatedDatesToPlanModal(crop, method) {
  const dates = calculateCropDates(crop, State.settings.springFrost, State.settings.fallFrost, method);
  document.getElementById('plan-modal-indoor-date').value = method === 'indoor' ? (dates.indoorSowDate || '') : '';
  document.getElementById('plan-modal-plant-date').value = dates.plantDate || '';
  document.getElementById('plan-modal-harvest-date').value = dates.harvestStartDate || '';
  syncPlanMethodFieldsUI();
  updateSuccessionPreview();
}

function syncPlanMethodFieldsUI() {
  const method = document.getElementById('plan-modal-type').value;
  const indoorGroup = document.getElementById('plan-group-indoor-date');
  const plantLabel = document.getElementById('plan-plant-date-label');
  if (method === 'direct') {
    if (indoorGroup) indoorGroup.style.display = 'none';
    if (plantLabel) plantLabel.textContent = 'Planned Direct Sow Date';
  } else {
    if (indoorGroup) indoorGroup.style.display = 'flex';
    if (plantLabel) plantLabel.textContent = 'Planned Transplant Out';
  }
}

function onPlanMethodChange() {
  const method = document.getElementById('plan-modal-type').value;
  syncPlanMethodFieldsUI();
  const isEditing = !!document.getElementById('plan-modal-plan-id').value;
  const cropId = document.getElementById('plan-modal-crop-id').value;
  const crop = State.crops.find(c => String(c.id) === String(cropId));
  if (crop && !isEditing) {
    applyCalculatedDatesToPlanModal(crop, method);
  } else if (method === 'direct') {
    document.getElementById('plan-modal-indoor-date').value = '';
  }
  updateSuccessionPreview();
}

function onPlanIndoorDateChange() {
  const indoorStr = document.getElementById('plan-modal-indoor-date').value;
  if (!indoorStr) return;
  const cropId = document.getElementById('plan-modal-crop-id').value;
  const crop = State.crops.find(c => String(c.id) === String(cropId));
  const indoorWeeks = (crop && Number(crop.indoor_weeks)) || 6;
  const transplantWeeks = (crop && Number(crop.transplant_weeks)) || 0;
  let gapDays = (indoorWeeks + transplantWeeks) * 7;
  if (gapDays <= 0) gapDays = 42;
  const dtm = (crop && Number(crop.dtm)) || 60;

  const newPlant = addDays(parseDate(indoorStr), gapDays);
  const newHarvest = addDays(newPlant, dtm);
  document.getElementById('plan-modal-plant-date').value = formatDate(newPlant);
  document.getElementById('plan-modal-harvest-date').value = formatDate(newHarvest);
  updateSuccessionPreview();
}

function onPlanPlantDateChange() {
  const plantStr = document.getElementById('plan-modal-plant-date').value;
  if (!plantStr) return;
  const cropId = document.getElementById('plan-modal-crop-id').value;
  const crop = State.crops.find(c => String(c.id) === String(cropId));
  const dtm = (crop && Number(crop.dtm)) || 60;
  const newHarvest = addDays(parseDate(plantStr), dtm);
  document.getElementById('plan-modal-harvest-date').value = formatDate(newHarvest);
  updateSuccessionPreview();
}

function updateSuccessionPreview() {
  const toggle = document.getElementById('plan-succession-toggle');
  const controls = document.getElementById('plan-succession-controls');
  const preview = document.getElementById('plan-succession-preview');
  if (!toggle || !controls || !preview) return;

  controls.style.display = toggle.checked ? 'block' : 'none';
  if (!toggle.checked) return;

  const interval = Math.max(1, Number(document.getElementById('plan-succession-interval').value) || 14);
  const count = Math.min(12, Math.max(2, Number(document.getElementById('plan-succession-count').value) || 3));
  const method = document.getElementById('plan-modal-type').value;
  const baseStart = method === 'indoor'
    ? (document.getElementById('plan-modal-indoor-date').value || document.getElementById('plan-modal-plant-date').value)
    : document.getElementById('plan-modal-plant-date').value;

  if (!baseStart) {
    preview.innerHTML = `<span>Select a crop and start date to preview staggered batches.</span>`;
    return;
  }

  const lines = [];
  for (let i = 0; i < count; i++) {
    const d = formatDate(addDays(parseDate(baseStart), i * interval));
    lines.push(`<span>• Batch ${i + 1} of ${count}: ${method === 'indoor' ? 'Sow' : 'Direct Sow'} <strong>${d}</strong></span>`);
  }
  preview.innerHTML = lines.join('');
}

function submitAddPlan(addAnother = false) {
  const editPlanId = document.getElementById('plan-modal-plan-id').value;
  const cropId = document.getElementById('plan-modal-crop-id').value;
  const crop = State.crops.find(c => String(c.id) === String(cropId));
  if (!crop) {
    showToast('Please select a crop & variety first.', 'error');
    const searchInput = document.getElementById('plan-crop-search');
    if (searchInput) searchInput.focus();
    return;
  }

  const sowType = document.getElementById('plan-modal-type').value;
  const indoorDate = sowType === 'indoor' ? document.getElementById('plan-modal-indoor-date').value : '';
  const plantDate = document.getElementById('plan-modal-plant-date').value;
  const harvestStart = document.getElementById('plan-modal-harvest-date').value;
  const harvestEnd = harvestStart ? formatDate(addDays(parseDate(harvestStart), 21)) : '';
  const bed = document.getElementById('plan-modal-bed').value;
  const qty = Number(document.getElementById('plan-modal-qty').value) || 24;
  const rowsPerBed = Math.max(1, Number(document.getElementById('plan-modal-rows').value) || 1);
  const spacingIn = Math.max(1, Number(document.getElementById('plan-modal-spacing').value) || 12);
  const notes = document.getElementById('plan-modal-notes').value.trim();

  if (editPlanId) {
    const plan = State.plans.find(p => p.id === editPlanId);
    if (plan) {
      plan.sow_type = sowType;
      plan.planned_indoor_sow_date = indoorDate;
      plan.planned_plant_date = plantDate;
      plan.planned_harvest_start = harvestStart;
      plan.planned_harvest_end = harvestEnd;
      plan.indoor_sow_date = indoorDate;
      plan.plant_date = plantDate;
      plan.harvest_start = harvestStart;
      plan.harvest_end = harvestEnd;
      plan.row_bed = bed;
      plan.target_quantity = qty;
      plan.rows_per_bed = rowsPerBed;
      plan.spacing_in = spacingIn;
      plan.notes = notes;
      recomputePlanFromLogs(plan.id);
    }
    saveLocal();
    closeModals();
    showToast(`Updated plan for ${crop.name}!`, 'success');
    renderAllViews();
    return;
  }

  const useSuccession = document.getElementById('plan-succession-toggle').checked;
  const interval = Math.max(1, Number(document.getElementById('plan-succession-interval').value) || 14);
  const count = useSuccession ? Math.min(12, Math.max(2, Number(document.getElementById('plan-succession-count').value) || 3)) : 1;

  for (let i = 0; i < count; i++) {
    const offset = i * interval;
    const batchIndoor = indoorDate ? formatDate(addDays(parseDate(indoorDate), offset)) : '';
    const batchPlant = plantDate ? formatDate(addDays(parseDate(plantDate), offset)) : '';
    const batchHarvestStart = harvestStart ? formatDate(addDays(parseDate(harvestStart), offset)) : '';
    const batchHarvestEnd = batchHarvestStart ? formatDate(addDays(parseDate(batchHarvestStart), 21)) : '';

    const newPlan = normalizePlan({
      id: 'plan_' + Date.now() + '_' + i + '_' + Math.floor(Math.random() * 1000),
      crop_id: crop.id,
      category: crop.category,
      vegetable: crop.vegetable,
      variety: crop.variety || '',
      name: crop.name,
      icon: crop.icon || '🌱',
      dtm: Number(crop.dtm) || 60,
      sow_type: sowType,
      planned_indoor_sow_date: batchIndoor,
      planned_plant_date: batchPlant,
      planned_harvest_start: batchHarvestStart,
      planned_harvest_end: batchHarvestEnd,
      indoor_sow_date: batchIndoor,
      plant_date: batchPlant,
      harvest_start: batchHarvestStart,
      harvest_end: batchHarvestEnd,
      row_bed: bed,
      target_quantity: qty,
      rows_per_bed: rowsPerBed,
      spacing_in: spacingIn,
      notes: notes,
      succession_label: count > 1 ? `${i + 1} of ${count}` : '',
      status: 'planned'
    });

    State.plans.push(newPlan);
  }

  saveLocal();
  renderAllViews();

  if (count > 1) {
    showToast(`Added ${count} succession plans for ${crop.name}!`, 'success');
  } else {
    showToast(`Added ${crop.name} to Planting Schedule!`, 'success');
  }

  if (addAnother) {
    clearPlanSelectedCrop();
    document.getElementById('plan-modal-indoor-date').value = '';
    document.getElementById('plan-modal-plant-date').value = '';
    document.getElementById('plan-modal-harvest-date').value = '';
    document.getElementById('plan-modal-notes').value = '';
    document.getElementById('plan-succession-toggle').checked = false;
    document.getElementById('plan-succession-controls').style.display = 'none';
    setTimeout(() => document.getElementById('plan-crop-search').focus(), 50);
  } else {
    closeModals();
  }
}

function deletePlan(planId) {
  if (confirm('Are you sure you want to remove this planting plan?')) {
    State.plans = State.plans.filter(p => p.id !== planId);
    saveLocal();
    showToast('Plan removed', 'success');
    renderAllViews();
  }
}

function closeModals() {
  document.querySelectorAll('.modal-overlay').forEach(el => el.classList.remove('active'));
  State.activeDetailPlanId = null;
}

// --- Theme Management ---
function applyTheme(theme) {
  document.documentElement.setAttribute('data-theme', theme);
  State.settings.theme = theme;
  const btn = document.getElementById('theme-toggle-btn');
  if (btn) btn.textContent = theme === 'dark' ? '☀️' : '🌙';
}

function toggleTheme() {
  const newTheme = State.settings.theme === 'dark' ? 'light' : 'dark';
  applyTheme(newTheme);
  saveLocal();
}

// --- Toast Messages ---
function showToast(msg, type = 'success') {
  const container = document.getElementById('toast-container');
  if (!container) return;

  const toast = document.createElement('div');
  toast.className = `toast toast-${type}`;
  toast.innerHTML = `<span>${type === 'success' ? '✅' : '⚠️'}</span><span>${escapeHtml(msg)}</span>`;

  container.appendChild(toast);
  setTimeout(() => {
    toast.style.opacity = '0';
    setTimeout(() => toast.remove(), 200);
  }, 3500);
}

// --- Event Binding ---
function bindEvents() {
  // Navigation
  document.querySelectorAll('.nav-btn, .mob-nav-btn').forEach(btn => {
    btn.addEventListener('click', () => switchView(btn.dataset.view));
  });

  // Timeline Sort
  const tlSort = document.getElementById('timeline-sort-select');
  if (tlSort) {
    tlSort.addEventListener('change', (e) => {
      State.filters.timelineSort = e.target.value;
      renderTimelineView();
    });
  }

  // Theme Toggle
  const themeBtn = document.getElementById('theme-toggle-btn');
  if (themeBtn) themeBtn.addEventListener('click', toggleTheme);

  // Catalog search & filter
  const catSearch = document.getElementById('catalog-search-input');
  if (catSearch) {
    catSearch.addEventListener('input', (e) => {
      State.filters.catalogQuery = e.target.value;
      renderCatalogView();
    });
  }

  const catFilter = document.getElementById('catalog-category-filter');
  if (catFilter) {
    catFilter.addEventListener('change', (e) => {
      State.filters.catalogCategory = e.target.value;
      renderCatalogView();
    });
  }

  // Activity Log search & filters
  const logsSearch = document.getElementById('logs-search-input');
  if (logsSearch) {
    logsSearch.addEventListener('input', (e) => {
      State.filters.logsQuery = e.target.value;
      renderLogsView();
    });
  }
  const logsType = document.getElementById('logs-type-filter');
  if (logsType) {
    logsType.addEventListener('change', (e) => {
      State.filters.logsType = e.target.value;
      renderLogsView();
    });
  }
  const logsBed = document.getElementById('logs-bed-filter');
  if (logsBed) {
    logsBed.addEventListener('change', (e) => {
      State.filters.logsBed = e.target.value;
      renderLogsView();
    });
  }

  // Plan modal searchable crop picker
  const planCropSearch = document.getElementById('plan-crop-search');
  if (planCropSearch) {
    planCropSearch.addEventListener('focus', (e) => renderPlanCropPickerResults(e.target.value));
    planCropSearch.addEventListener('input', (e) => renderPlanCropPickerResults(e.target.value));
  }
  document.addEventListener('click', (e) => {
    const wrap = document.getElementById('plan-crop-search-wrap');
    const results = document.getElementById('plan-crop-results');
    if (wrap && results && !wrap.contains(e.target)) {
      results.style.display = 'none';
    }
  });

  // Bed modal Enter key submit
  const bedModalInput = document.getElementById('bed-modal-name');
  if (bedModalInput) {
    bedModalInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        submitBedModal();
      }
    });
  }

  // Close modals on backdrop click (only close the clicked modal so nested log modal returns to detail modal)
  document.querySelectorAll('.modal-overlay').forEach(overlay => {
    overlay.addEventListener('click', (e) => {
      if (e.target === overlay) {
        overlay.classList.remove('active');
        if (overlay.id === 'plan-detail-modal') State.activeDetailPlanId = null;
      }
    });
  });

  // Close modals on Escape key
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      const quickLog = document.getElementById('quick-log-modal');
      if (quickLog && quickLog.classList.contains('active')) {
        quickLog.classList.remove('active');
        return;
      }
      closeModals();
    }
  });
}

// --- PWA Service Worker ---
function setupServiceWorker() {
  if ('serviceWorker' in navigator && location.protocol.startsWith('http')) {
    navigator.serviceWorker.register('./sw.js').catch(err => {
      console.log('SW registration skipped:', err);
    });
  }
}

// --- Add / Edit Crop Modal Handlers ---
function populateCategoryDatalist() {
  const datalist = document.getElementById('category-datalist');
  if (datalist) {
    const categories = Array.from(new Set(State.crops.map(c => c.category))).sort();
    datalist.innerHTML = categories.map(cat => `<option value="${escapeHtml(cat)}">`).join('');
  }
}

function openAddCropModal() {
  populateCategoryDatalist();
  document.getElementById('crop-modal-id').value = '';
  document.getElementById('crop-modal-title').textContent = '➕ Add New Crop / Variety';
  document.getElementById('crop-modal-submit-btn').textContent = 'Save Variety';
  document.getElementById('crop-modal-reset-btn').style.display = 'none';

  document.getElementById('crop-modal-category').value = '';
  document.getElementById('crop-modal-vegetable').value = '';
  document.getElementById('crop-modal-variety').value = '';
  document.getElementById('crop-modal-icon').value = '🌱';
  document.getElementById('crop-modal-sow-method').value = 'indoor';
  document.getElementById('crop-modal-dtm').value = '65';
  document.getElementById('crop-modal-indoor-weeks').value = '6';
  document.getElementById('crop-modal-transplant-weeks').value = '2';
  document.getElementById('crop-modal-spacing').value = '12';
  document.getElementById('crop-modal-rows-per-bed').value = '2';
  document.getElementById('crop-modal-frost-hardy').value = 'tender';
  updateCropModalOffsets();

  document.getElementById('add-crop-modal').classList.add('active');
}

function openEditCropModal(cropId) {
  const crop = State.crops.find(c => String(c.id) === String(cropId));
  if (!crop) return;

  populateCategoryDatalist();
  document.getElementById('crop-modal-id').value = String(crop.id);
  document.getElementById('crop-modal-title').textContent = `✏️ Edit Crop: ${crop.vegetable}${crop.variety ? ' (' + crop.variety + ')' : ''}`;
  document.getElementById('crop-modal-submit-btn').textContent = 'Save Changes';

  const resetBtn = document.getElementById('crop-modal-reset-btn');
  if (crop.is_custom) {
    resetBtn.style.display = 'inline-flex';
    resetBtn.textContent = '🗑️ Delete Crop';
  } else if (State.cropOverrides && State.cropOverrides[String(crop.id)]) {
    resetBtn.style.display = 'inline-flex';
    resetBtn.textContent = '↩️ Reset to Default';
  } else {
    resetBtn.style.display = 'none';
  }

  document.getElementById('crop-modal-category').value = crop.category || '';
  document.getElementById('crop-modal-vegetable').value = crop.vegetable || '';
  document.getElementById('crop-modal-variety').value = crop.variety || '';
  document.getElementById('crop-modal-icon').value = crop.icon || '🌱';
  document.getElementById('crop-modal-sow-method').value = crop.sow_method || 'indoor';
  document.getElementById('crop-modal-dtm').value = crop.dtm || 60;
  document.getElementById('crop-modal-indoor-weeks').value = crop.indoor_weeks ?? 6;
  document.getElementById('crop-modal-transplant-weeks').value = crop.sow_method === 'direct' ? (crop.direct_sow_weeks ?? 0) : (crop.transplant_weeks ?? 0);
  document.getElementById('crop-modal-spacing').value = crop.spacing_in || 12;
  document.getElementById('crop-modal-rows-per-bed').value = getDefaultRowsPerBed(crop);
  document.getElementById('crop-modal-frost-hardy').value = crop.frost_hardy ? 'hardy' : 'tender';
  updateCropModalOffsets();

  document.getElementById('add-crop-modal').classList.add('active');
}

function updateCropModalOffsets() {
  const method = document.getElementById('crop-modal-sow-method').value;
  const groupIndoor = document.getElementById('group-indoor-weeks');
  const groupTransplant = document.getElementById('group-transplant-weeks');

  if (method === 'direct') {
    if (groupIndoor) groupIndoor.style.display = 'none';
    if (groupTransplant) {
      groupTransplant.querySelector('.form-label').textContent = 'Weeks Direct Sow (Relative to Frost)';
    }
  } else {
    if (groupIndoor) groupIndoor.style.display = 'flex';
    if (groupTransplant) {
      groupTransplant.querySelector('.form-label').textContent = 'Weeks to Plant (After Frost)';
    }
  }
}

function submitAddCrop() {
  const veg = document.getElementById('crop-modal-vegetable').value.trim();
  if (!veg) {
    showToast('Please enter a vegetable name.', 'error');
    return;
  }

  const editId = document.getElementById('crop-modal-id').value.trim();
  const cat = document.getElementById('crop-modal-category').value.trim() || veg;
  const varName = document.getElementById('crop-modal-variety').value.trim();
  const icon = document.getElementById('crop-modal-icon').value.trim() || '🌱';
  const sowMethod = document.getElementById('crop-modal-sow-method').value;
  const dtm = Number(document.getElementById('crop-modal-dtm').value) || 60;
  const indoorWeeks = Number(document.getElementById('crop-modal-indoor-weeks').value);
  const transplantWeeks = Number(document.getElementById('crop-modal-transplant-weeks').value);
  const spacing = Math.max(1, Number(document.getElementById('crop-modal-spacing').value) || 12);
  const rowsPerBed = Math.max(1, Number(document.getElementById('crop-modal-rows-per-bed').value) || 1);
  const isFrostHardy = document.getElementById('crop-modal-frost-hardy').value === 'hardy';

  const updatedFields = {
    category: cat,
    vegetable: veg,
    variety: varName,
    pos_description: varName || veg,
    name: varName ? `${cat} - ${veg} (${varName})` : `${cat} - ${veg}`,
    short_name: varName ? `${veg} (${varName})` : veg,
    sow_method: sowMethod,
    indoor_weeks: sowMethod === 'direct' ? null : (isNaN(indoorWeeks) ? 6 : indoorWeeks),
    transplant_weeks: sowMethod === 'direct' ? null : (isNaN(transplantWeeks) ? 0 : transplantWeeks),
    direct_sow_weeks: sowMethod === 'direct' ? (isNaN(transplantWeeks) ? 0 : transplantWeeks) : null,
    dtm: dtm,
    spacing_in: spacing,
    rows_per_bed: rowsPerBed,
    row_spacing_in: spacing * 1.5,
    frost_hardy: isFrostHardy,
    icon: icon
  };

  if (editId) {
    const existing = State.crops.find(c => String(c.id) === editId);
    if (existing) {
      Object.assign(existing, updatedFields);
      if (!existing.is_custom) {
        existing.is_edited = true;
        State.cropOverrides[editId] = { ...updatedFields };
      }
      // Keep any existing plans for this crop synced with updated DTM / spacing / icon
      State.plans.forEach(p => {
        if (String(p.crop_id) === editId) {
          p.dtm = dtm;
          p.icon = icon;
        }
      });
      saveLocal();
      closeModals();
      showToast(`Saved changes to ${existing.name}!`, 'success');
      renderAllViews();
      return;
    }
  }

  const newCrop = {
    id: 'custom_' + Date.now(),
    ...updatedFields,
    is_custom: true
  };

  State.crops.unshift(newCrop);
  saveLocal();
  closeModals();
  showToast(`Added ${newCrop.name} to catalog!`, 'success');
  renderCatalogView();
}

function resetOrDeleteCrop() {
  const editId = document.getElementById('crop-modal-id').value.trim();
  const crop = State.crops.find(c => String(c.id) === editId);
  if (!crop) return;

  if (crop.is_custom) {
    if (!confirm(`Delete custom crop "${crop.name}" from your catalog?`)) return;
    State.crops = State.crops.filter(c => String(c.id) !== editId);
    saveLocal();
    closeModals();
    showToast(`Deleted "${crop.name}"`, 'success');
    renderCatalogView();
  } else if (State.cropOverrides && State.cropOverrides[editId]) {
    if (!confirm(`Reset "${crop.name}" back to its default catalog values?`)) return;
    delete State.cropOverrides[editId];
    saveLocal();
    loadStoredData();
    closeModals();
    showToast(`Reset "${crop.name}" to catalog defaults`, 'success');
    renderAllViews();
  }
}

// --- Timeline View Switcher & Mobile Milestone Cards ---
function setTimelineViewMode(mode) {
  State.timelineViewMode = mode;
  const btnCards = document.getElementById('btn-timeline-cards');
  const btnGantt = document.getElementById('btn-timeline-gantt');
  const containerCards = document.getElementById('timeline-cards-container');
  const containerGantt = document.getElementById('timeline-gantt-container');

  if (btnCards) btnCards.classList.toggle('active', mode === 'cards');
  if (btnGantt) btnGantt.classList.toggle('active', mode === 'gantt');

  if (containerCards) containerCards.style.display = mode === 'cards' ? 'block' : 'none';
  if (containerGantt) containerGantt.style.display = mode === 'gantt' ? 'block' : 'none';

  renderTimelineView();
}

function renderTimelineCards() {
  const container = document.getElementById('timeline-cards-container');
  if (!container) return;
  const sortedPlans = getSortedTimelinePlans();
  if (sortedPlans.length === 0) {
    container.innerHTML = `<div class="empty-state"><div class="empty-state-icon">🌱</div><div class="empty-state-title">No planting plans yet</div></div>`;
    return;
  }

  container.innerHTML = `
    <table class="plans-table compact-schedule-table">
      <thead>
        <tr>
          <th>Crop &amp; Variety</th>
          <th>Bed</th>
          <th>Stage</th>
          <th>Indoor Sow</th>
          <th>In-Ground</th>
          <th>Harvest</th>
          <th style="text-align:right;">Action</th>
        </tr>
      </thead>
      <tbody>
        ${sortedPlans.map(plan => {
          const isDirect = plan.sow_type === 'direct';
          const statusInfo = getStatusDisplay(plan.status);
          const next = getNextActionForPlan(plan);

          const indoorCell = isDirect
            ? '<span style="color:var(--text-dim)">Direct</span>'
            : `${plan.indoor_sow_date || '—'}${plan.actual_sow_date ? `<span class="compact-actual-tag">✓ ${plan.actual_sow_date}</span>` : ''}`;
          const plantCell = `${plan.plant_date || '—'}${plan.actual_plant_date ? `<span class="compact-actual-tag">✓ ${plan.actual_plant_date}</span>` : ''}`;
          const harvestCell = `${plan.harvest_start || '—'}${plan.harvest_count > 0 ? `<span class="compact-actual-tag">✓ ${plan.harvest_count}${plan.total_harvest_weight > 0 ? ` (${plan.total_harvest_weight}lb)` : ''}</span>` : ''}`;

          return `
            <tr>
              <td>
                <div class="plans-table-crop" onclick="openPlanDetailModal('${plan.id}')" title="View Planned vs. Actual & History">
                  <span>${renderCropIcon(plan.icon)}</span>
                  <span class="plans-table-crop-name">${escapeHtml(plan.name)}</span>
                </div>
              </td>
              <td>${escapeHtml(plan.row_bed || '—')}</td>
              <td><span class="badge ${statusInfo.badge}">${statusInfo.label}</span></td>
              <td class="compact-date-cell">${indoorCell}</td>
              <td class="compact-date-cell">${plantCell}</td>
              <td class="compact-date-cell">${harvestCell}</td>
              <td style="text-align:right; white-space:nowrap;">
                ${plan.status !== 'finished'
                  ? `<button class="btn btn-primary btn-sm" style="min-height:28px; padding:3px 10px; font-size:0.78rem;" onclick="openQuickLogModal('${plan.id}', '${next.type}')">✓ ${next.label}</button>`
                  : `<button class="btn btn-secondary btn-sm" style="min-height:28px; padding:3px 10px; font-size:0.78rem;" onclick="openPlanDetailModal('${plan.id}')">History</button>`
                }
              </td>
            </tr>
          `;
        }).join('')}
      </tbody>
    </table>
  `;
}

function getSortedTimelinePlans() {
  let plans = [...State.plans];

  if (State.filters.timelineCategory && State.filters.timelineCategory !== 'all') {
    plans = plans.filter(p => p.category.toLowerCase() === State.filters.timelineCategory.toLowerCase());
  }

  const sortBy = State.filters.timelineSort || 'start_date';
  plans.sort((a, b) => {
    if (sortBy === 'start_date') {
      const dateA = a.indoor_sow_date || a.plant_date || '9999-12-31';
      const dateB = b.indoor_sow_date || b.plant_date || '9999-12-31';
      return dateA.localeCompare(dateB);
    } else if (sortBy === 'harvest_date') {
      const dateA = a.harvest_start || '9999-12-31';
      const dateB = b.harvest_start || '9999-12-31';
      return dateA.localeCompare(dateB);
    } else if (sortBy === 'crop_name') {
      return (a.name || '').localeCompare(b.name || '');
    } else if (sortBy === 'bed') {
      return (a.row_bed || 'zzz').localeCompare(b.row_bed || 'zzz');
    }
    return 0;
  });

  return plans;
}

// --- Utility Helpers ---
function escapeHtml(str) {
  if (str === null || str === undefined) return '';
  return String(str)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#039;');
}

function escapeJs(str) {
  if (str === null || str === undefined) return '';
  return String(str)
    .replace(/\\/g, '\\\\')
    .replace(/'/g, "\\'")
    .replace(/"/g, '\\"');
}
