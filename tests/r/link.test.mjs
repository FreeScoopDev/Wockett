// The race link page's rules (docs/r/link.js).
// Run from the repo root: node --test tests/r/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { raceID, readRace, readEntries, describe, wording, isOneEmoji, DAY_MS } from '../../docs/r/link.js';

const ID = '6F1C2B9E-0D3A-4E57-9B1A-2C7D8E9F0A1B';
const START = Date.UTC(2026, 11, 12, 14); // Sat 12 Dec 2026, 14:00 UTC
const fieldsOf = (f) => Object.fromEntries(Object.entries(f).map(([k, v]) => [k, { value: v }]));
const race = (over = {}, recordType = 'Race') => ({
  recordName: ID, recordType,
  created: { userRecordName: '_author' },
  fields: fieldsOf({
    title: 'Office step-off', emoji: '🏃', targetSteps: 50_000,
    startDate: START, endDate: START + 7 * DAY_MS, authorName: 'Swift Otter', ...over,
  }),
});
let n = 0;
const entry = (over = {}, account = `_racer${++n}`) => ({
  recordName: `e${n}`, recordType: 'RaceEntry', created: { userRecordName: account },
  fields: fieldsOf({ raceRecordName: ID, displayName: 'Racer', emoji: '🐶', steps: 0, ...over }),
});
const entries = (k, over) => Array.from({ length: k }, () => entry(over));

test('raceID reads one well-formed id, the challenge rule', () => {
  assert.equal(raceID(`?id=${ID}`), ID);
  assert.equal(raceID(`?id=${ID}&utm_source=x`), ID);
  assert.equal(raceID(`?id=${'a'.repeat(100)}`), 'a'.repeat(100));
});

test('raceID rejects missing, repeated, long and hostile ids', () => {
  for (const search of ['', '?', '?id=', `?race=${ID}`, `?id=${ID}&id=x`, `?id=${'a'.repeat(101)}`,
    '?id=a%2Fb', '?id=%3Cscript%3Ealert(1)%3C%2Fscript%3E', '?id=%22onload%3D', '?id=abc.', '?id=..%2F..%2Fstaff',
    '?id=%E2%80%AEabc', '?id=a%20b', '?id=%00', '?id=%F0%9F%8F%81', undefined]) {
    assert.equal(raceID(search), null, String(search));
  }
});

test('readRace keeps a race inside the app\'s bounds', () => {
  assert.deepEqual(readRace(race()), {
    title: 'Office step-off', emoji: '🏃', targetSteps: 50_000, startDate: START, endDate: START + 7 * DAY_MS,
  });
  for (const ok of [{ targetSteps: 5_000 }, { targetSteps: 500_000 }, { endDate: START + DAY_MS },
    { endDate: START + 30 * DAY_MS }, { endDate: START + DAY_MS - 3_600_000 }, // a day short by a clock change
    { title: 'x'.repeat(40) }, { emoji: '👨‍👩‍👧' }, { emoji: '🇬🇧' }]) {
    assert.ok(readRace(race(ok)), JSON.stringify(ok));
  }
});

test('readRace refuses records outside the bounds or missing a field', () => {
  for (const bad of [{ targetSteps: 4_999 }, { targetSteps: 500_001 }, { targetSteps: 50_000.5 }, { targetSteps: '50000' },
    { targetSteps: undefined }, { endDate: START }, { endDate: START - DAY_MS }, { endDate: START + 2 * 3_600_000 },
    { endDate: START + 31 * DAY_MS }, { endDate: START + 30 * DAY_MS + 3_600_001 }, { authorName: undefined }, { authorName: ' ' }, { startDate: undefined }, { endDate: 'soon' }, { title: '' }, { title: '​‮' },
    { title: 'x'.repeat(41) }, { title: undefined }, { emoji: '' }, { emoji: 'A' }, { emoji: '1' }, { emoji: '🏃🏃' },
    { emoji: undefined }]) {
    assert.equal(readRace(race(bad)), null, JSON.stringify(bad));
  }
  assert.equal(readRace(race({}, 'Challenge')), null);
  assert.equal(readRace(undefined), null);
  assert.equal(readRace({ recordName: ID, serverErrorCode: 'NOT_FOUND' }), null);
});

test('isOneEmoji wants exactly one emoji grapheme', () => {
  assert.equal(isOneEmoji('🔥'), true);
  assert.equal(isOneEmoji('🔥 '), false);
  assert.equal(isOneEmoji('#'), false);
  assert.equal(isOneEmoji(7), false);
});

test('readEntries drops tampered, foreign and repeated entries', () => {
  const r = readRace(race());
  const now = START + 2 * DAY_MS + 1; // 3 days, rounded up
  const kept = readEntries([
    entry({ steps: 0 }), entry({ steps: 300_000 }), entry({ steps: undefined }),
    entry({ steps: 300_001 }), entry({ steps: -1 }), entry({ steps: 1.5 }), entry({ steps: '10' }),
    entry({ raceRecordName: 'other' }), { ...entry(), recordType: 'ChallengeEntry' },
    entry({}, '_twice'), entry({}, '_twice'), null,
  ], ID, r, now);
  assert.equal(kept.length, 3); // 0, 300,000 and one of the pair; an entry with no steps is dropped
  assert.equal(readEntries([entry({ displayName: undefined }), entry({ displayName: ' ' }), entry()], ID, r, now).length, 1);
  // After the deadline the limit stops growing: 7 days' worth, however late the page is read.
  assert.equal(readEntries([entry({ steps: 700_000 }), entry({ steps: 700_001 }), entry({ steps: 3_000_000 })], ID, r, START + 40 * DAY_MS).length, 1);
  // Before the start a day is still allowed: at least 1.
  assert.equal(readEntries([entry({ steps: 100_000 }), entry({ steps: 100_001 })], ID, r, START - DAY_MS).length, 1);
});

test('a finish counts only at the target and inside the race', () => {
  const r = readRace(race());
  const now = START + 3 * DAY_MS;
  const f = (steps, at) => readEntries([entry({ steps, finishedAt: at })], ID, r, now)[0].finished;
  assert.equal(f(50_000, START + DAY_MS), true);
  assert.equal(f(49_999, START + DAY_MS), false);
  assert.equal(f(50_000, START - 1), false);
  assert.equal(f(50_000, START + 8 * DAY_MS), false);
  assert.equal(f(50_000, undefined), false);
});

test('describe: phases, racer count and the join window', () => {
  const R = race();
  const half = START + 3.5 * DAY_MS;
  let d = describe(R, entries(1), null, START - DAY_MS);
  assert.deepEqual([d.state, d.phase, d.racers, d.join], ['race', 'upcoming', 1, 'open']);
  d = describe(R, entries(3), null, half - 1);
  assert.deepEqual([d.phase, d.racers, d.join], ['running', 3, 'open']);
  d = describe(R, entries(3), null, half);
  assert.deepEqual([d.phase, d.join], ['running', 'closed']);
  d = describe(R, entries(8), null, START - DAY_MS);
  assert.deepEqual([d.phase, d.racers, d.join], ['upcoming', 8, 'full']);
  d = describe(R, entries(9), null, START + DAY_MS);
  assert.deepEqual([d.racers, d.join], [8, 'full']);
  d = describe(R, entries(3), null, START + 7 * DAY_MS);
  assert.deepEqual([d.phase, d.join, d.nobodyJoined], ['over', 'over', false]);
});

test('describe: alone at halfway is over, "nobody joined"', () => {
  const half = START + 3.5 * DAY_MS;
  const d = describe(race(), entries(1), null, half);
  assert.deepEqual([d.phase, d.nobodyJoined, d.join], ['over', true, 'over']);
  assert.equal(describe(race(), entries(1), null, half - 1).phase, 'running');
  assert.equal(describe(race(), entries(2), null, half).phase, 'running');
});

test('describe: everyone finished is over before the deadline', () => {
  const now = START + 4 * DAY_MS;
  const done = { steps: 50_000, finishedAt: START + 3 * DAY_MS };
  assert.equal(describe(race(), entries(2, done), null, now).phase, 'over');
  assert.equal(describe(race(), [...entries(1, done), ...entries(1)], null, now).phase, 'running');
});

test('describe: bad records, suspended authors and failed fetches stay generic', () => {
  const now = START + DAY_MS;
  assert.deepEqual(describe(undefined, [], null, now), { state: 'unknown' });
  assert.deepEqual(describe(race({ targetSteps: 1 }), entries(2), null, now), { state: 'unknown' });
  assert.deepEqual(describe(race({}, 'Challenge'), entries(2), null, now), { state: 'unknown' });
  const suspension = (until) => ({ recordType: 'Suspension', fields: until === undefined ? {} : { until: { value: until } } });
  assert.deepEqual(describe(race(), entries(2), suspension(), now), { state: 'unknown' });
  assert.deepEqual(describe(race(), entries(2), suspension(now + 1), now), { state: 'unknown' });
  assert.equal(describe(race(), entries(2), suspension(now - 1), now).state, 'race');
  // Entries that never arrived count as none.
  assert.equal(describe(race(), undefined, null, START - 1).racers, 0);
});

const opts = { locale: 'en-US', timeZone: 'UTC' };

test('wording: upcoming, open', () => {
  const w = wording(describe(race(), entries(3), null, START - DAY_MS), opts);
  assert.equal(w.target, 'First to 50,000 steps');
  assert.equal(w.when, 'Starts Sat, Dec 12, 2:00 PM');
  assert.equal(w.racers, '3 racers in');
  assert.equal(w.lead, 'Joining is open until Wed, Dec 16, 2:00 AM. Get Wockett, then open this link again to join.');
});

test('wording: under way, one racer, closed, full, over', () => {
  let w = wording(describe(race(), entries(1), null, START + DAY_MS), opts);
  assert.equal(w.when, 'Under way, ends Sat, Dec 19, 2:00 PM');
  assert.equal(w.racers, '1 racer in');
  w = wording(describe(race(), entries(3), null, START + 4 * DAY_MS), opts);
  assert.equal(w.lead, 'Joining has closed for this race. Get Wockett to start a race of your own.');
  w = wording(describe(race(), entries(8), null, START + DAY_MS), opts);
  assert.equal(w.racers, '8 racers in, full');
  assert.equal(w.lead, 'This race is full. Get Wockett to start a race of your own.');
  w = wording(describe(race(), entries(3), null, START + 8 * DAY_MS), opts);
  assert.equal(w.when, 'This race is over');
  assert.equal(w.lead, 'This race is over. Get Wockett to start a race of your own.');
  w = wording(describe(race(), entries(1), null, START + 4 * DAY_MS), opts);
  assert.equal(w.when, 'Over: nobody joined');
});

test('wording never carries a racer\'s name or total', () => {
  const recs = entries(3, { displayName: 'Secret Name', steps: 12_345 });
  const w = wording(describe(race(), recs, null, START + DAY_MS), opts);
  const text = Object.values(w).join(' ');
  assert.ok(!text.includes('Secret Name'));
  assert.ok(!text.includes('12,345') && !text.includes('12345'));
});
