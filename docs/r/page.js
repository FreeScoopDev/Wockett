// Fills in docs/r/index.html. The only part of the page that talks to
// CloudKit: anonymous reads of the public database, no sign-in, no write.
// Any failure (no such record type yet, offline, CloudKit down) leaves the
// generic "a Wockett race" page as it is.
import { raceID, describe, suspensionRecordName, wording } from './link.js';
import { CONFIG } from '../staff/config.js';

const $ = (id) => document.getElementById(id);

function check(response) {
  if (!response || response.hasErrors) throw new Error('CloudKit');
  return response;
}

function line(id, text) {
  $(id).textContent = text;
  $(id).hidden = false;
}

function show(d) {
  if (d.state !== 'race') return; // the generic page already there
  const words = wording(d);
  // textContent only: the title and emoji are someone's typing, never markup.
  $('title').textContent = `“${d.title}”`;
  $('title').hidden = false;
  $('emoji').textContent = d.emoji;
  line('target', words.target);
  line('when', words.when);
  line('racers', words.racers);
  $('lead').textContent = words.lead;
  document.title = `${d.title} · Wockett race`;
}

async function load() {
  const id = raceID(location.search);
  if (!id || !window.CloudKit) return;
  try {
    window.CloudKit.configure({
      containers: [{
        containerIdentifier: CONFIG.containerIdentifier,
        environment: 'production',
        apiTokenAuth: { apiToken: CONFIG.apiTokens.production, persist: false },
      }],
    });
    const db = window.CloudKit.getDefaultContainer().publicCloudDatabase;
    const record = check(await db.fetchRecords([id])).records?.[0];
    if (!record || record.recordType !== 'Race') return;
    // Only the count of entries is used: no name or total reaches the page.
    const entries = check(await db.performQuery({
      recordType: 'RaceEntry',
      filterBy: [{ fieldName: 'raceRecordName', comparator: 'EQUALS', fieldValue: { value: id } }],
    }, { resultsLimit: 50 })).records;
    // A suspended author's race stays generic, as the app hides it.
    // Suspension records are public; a missing one is no suspension.
    const name = suspensionRecordName(record);
    const suspension = name ? (await db.fetchRecords([name]))?.records?.[0] : null;
    show(describe(record, entries, suspension));
  } catch {
    // The generic invitation stands.
  }
}

load();
