export const doseStatuses = ['taken', 'skipped'];

export const injectionSites = [
  'Abdomen (left)',
  'Abdomen (right)',
  'Thigh (left)',
  'Thigh (right)',
  'Upper arm (left)',
  'Upper arm (right)',
  'Glute (left)',
  'Glute (right)',
];

// Clearly marked fictional sample entries shown only in the interactive preview
// to illustrate layout. Never counted as personal logs or presented as dosing advice.
export const samplePreviewSlots = [
  { id: 'sample-morning', peptide: 'Sample entry A', amount: 'Entered by user', timeLabel: '08:00', sample: true },
  { id: 'sample-evening', peptide: 'Sample entry B', amount: 'Entered by user', timeLabel: '20:00', sample: true },
];

export function todayKey(date = new Date()) {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
}

export function createDoseLog({
  id = '',
  date,
  peptide,
  amount = '',
  status = 'taken',
  site = '',
  note = '',
}) {
  if (
    !/^\d{4}-\d{2}-\d{2}$/.test(date || '') ||
    Number.isNaN(Date.parse(`${date}T12:00:00Z`)) ||
    new Date(`${date}T12:00:00Z`).toISOString().slice(0, 10) !== date
  ) {
    throw new Error('Choose a valid calendar day.');
  }
  const cleanPeptide = String(peptide || '').trim();
  if (!cleanPeptide || cleanPeptide.length > 60) {
    throw new Error('Enter a peptide or compound name (up to 60 characters).');
  }
  const cleanAmount = String(amount || '').trim();
  if (cleanAmount.length > 40) {
    throw new Error('Keep the entered amount to 40 characters.');
  }
  if (!doseStatuses.includes(status)) {
    throw new Error('Choose Taken or Skipped.');
  }
  const cleanSite = String(site || '').trim();
  if (cleanSite && !injectionSites.includes(cleanSite)) {
    throw new Error('Choose a listed injection site or leave it blank.');
  }
  if (typeof note !== 'string' || note.length > 500) {
    throw new Error('Keep your note to 500 characters.');
  }
  const entryId = String(id || '').trim() || `${date}:${cleanPeptide.toLowerCase()}`;
  return {
    id: entryId,
    date,
    peptide: cleanPeptide,
    amount: cleanAmount,
    status,
    site: cleanSite,
    note: note.trim(),
    sample: false,
  };
}

export function saveDoseLog(entries, entry) {
  return [...entries.filter(item => item.id !== entry.id), entry].sort((a, b) =>
    b.date.localeCompare(a.date) || a.peptide.localeCompare(b.peptide)
  );
}

export function summarizeProtocol(entries, day = todayKey()) {
  const personal = entries.filter(entry => !entry.sample);
  const todayEntries = personal.filter(entry => entry.date === day);
  return {
    totalPersonalLogs: personal.length,
    takenToday: todayEntries.filter(entry => entry.status === 'taken').length,
    skippedToday: todayEntries.filter(entry => entry.status === 'skipped').length,
    sitesRecorded: personal.filter(entry => Boolean(entry.site)).length,
  };
}

export function cleanEmail(value) {
  const email = String(value || '').trim().toLowerCase();
  return email.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ? email : null;
}
