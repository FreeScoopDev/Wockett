// The race link page's rules. The id rule is the challenge link's
// (docs/c/link.js, ChallengeLink.swift); the record bounds follow the app's
// Race and RaceEntry reading (spec Wockett/feat/races-core.md, criteria 1
// and 2). Change one, change the other.
// Pure, so tests/r/link.test.mjs runs them without a browser or a network.
import { challengeID, clean, isSuspended, suspensionRecordName } from '../c/link.js';

export { isSuspended, suspensionRecordName };

export const DAY_MS = 24 * 60 * 60 * 1000;
export const MIN_TARGET_STEPS = 5_000;
export const MAX_TARGET_STEPS = 500_000;
export const MIN_LENGTH_DAYS = 1;
export const MAX_LENGTH_DAYS = 30;
/** A day of a race may be an hour short or long across a clock change. */
export const LENGTH_SLACK_MS = 60 * 60 * 1000;
export const MAX_TITLE_LENGTH = 40;
export const MAX_RACERS = 8;
/** An entry above this many steps per day since the start is tampered. */
export const MAX_STEPS_PER_DAY = 100_000;

/** The race id in a page's query string ("?id=…"), or null: the challenge rule. */
export const raceID = challengeID;

const graphemes = (s) => [...new Intl.Segmenter('en', { granularity: 'grapheme' }).segment(s)].map((g) => g.segment);

/** Exactly one emoji grapheme (a digit or letter on its own is not one). */
export function isOneEmoji(value) {
  if (typeof value !== 'string') return false;
  const parts = graphemes(value);
  return parts.length === 1 && /\p{Extended_Pictographic}|\p{Regional_Indicator}|⃣/u.test(parts[0]);
}

const isInt = (v) => typeof v === 'number' && Number.isSafeInteger(v);
const isTime = (v) => typeof v === 'number' && Number.isFinite(v);

/**
 * A CloudKit JS `Race` record as { title, emoji, targetSteps, startDate,
 * endDate } (times in ms), or null when it is not a race the app would read:
 * a field missing, a target outside 5,000 to 500,000, a length outside 1 to 30
 * days or an end before the start, a title empty or over 40 characters after
 * cleaning, or an emoji that is not exactly one emoji.
 */
export function readRace(record) {
  if (!record || record.recordType !== 'Race' || !record.fields) return null;
  const f = record.fields;
  const title = clean(f.title?.value, Number.MAX_SAFE_INTEGER);
  if (!title || graphemes(title).length > MAX_TITLE_LENGTH) return null;
  const emoji = typeof f.emoji?.value === 'string' ? f.emoji.value.trim() : null;
  if (!isOneEmoji(emoji)) return null;
  const targetSteps = f.targetSteps?.value;
  if (!isInt(targetSteps) || targetSteps < MIN_TARGET_STEPS || targetSteps > MAX_TARGET_STEPS) return null;
  const startDate = f.startDate?.value;
  const endDate = f.endDate?.value;
  if (!isTime(startDate) || !isTime(endDate) || endDate <= startDate) return null;
  const length = endDate - startDate;
  if (length < MIN_LENGTH_DAYS * DAY_MS - LENGTH_SLACK_MS || length > MAX_LENGTH_DAYS * DAY_MS + LENGTH_SLACK_MS) return null;
  // The app's reader needs an author name too; a race it would not show is not shown here.
  const author = f.authorName?.value;
  if (typeof author !== 'string' || !author.trim()) return null;
  return { title, emoji, targetSteps, startDate, endDate };
}

/** The instant joining closes: halfway between the start and the deadline. */
export const halfway = (race) => race.startDate + (race.endDate - race.startDate) / 2;

/**
 * The entries that count as racers: `RaceEntry` records of this race whose
 * steps are not tampered (negative, not a whole number, or above 100,000 a day
 * from the start to now or the deadline, whichever is first, rounded up to
 * whole days, at least 1) and that carry steps and a display name. One
 * per account. Each as { finished }, nothing per-person beyond that.
 * A `finishedAt` counts only with steps at the target, between start and deadline.
 */
export function readEntries(records, id, race, now = Date.now()) {
  // Counted to the deadline, not past it: steps stop counting there (the app's rule).
  const days = Math.max(1, Math.ceil((Math.min(now, race.endDate) - race.startDate) / DAY_MS));
  const seen = new Set();
  const out = [];
  for (const r of Array.isArray(records) ? records : []) {
    if (!r || r.recordType !== 'RaceEntry' || !r.fields) continue;
    if (r.fields.raceRecordName?.value !== id) continue;
    // No steps or no name is not an entry the app shows either.
    const steps = r.fields.steps?.value;
    const name = r.fields.displayName?.value;
    if (typeof name !== 'string' || !name.trim()) continue;
    if (!isInt(steps) || steps < 0 || steps > MAX_STEPS_PER_DAY * days) continue;
    const account = r.created?.userRecordName;
    if (account) {
      if (seen.has(account)) continue;
      seen.add(account);
    }
    const at = r.fields.finishedAt?.value;
    const finished = steps >= race.targetSteps && isTime(at) && at >= race.startDate && at <= race.endDate;
    out.push({ finished });
  }
  return out;
}

/**
 * What the page shows, from the Race record (or null), its RaceEntry records,
 * the author's Suspension record (or null) and `now`:
 * { state: 'unknown' } for the generic page, or { state: 'race', title, emoji,
 * targetSteps, startDate, endDate, closesAt, phase: 'upcoming' | 'running' |
 * 'over', nobodyJoined, racers, join: 'open' | 'full' | 'closed' | 'over' }.
 * Over: the deadline passed, every racer finished, or at most one racer at
 * the halfway instant ("nobody joined").
 */
export function describe(record, entryRecords, suspension = null, now = Date.now()) {
  const race = readRace(record);
  if (!race || isSuspended(suspension, now)) return { state: 'unknown' };
  const entries = readEntries(entryRecords, record.recordName, race, now);
  const closesAt = halfway(race);
  const racers = Math.min(entries.length, MAX_RACERS);
  const nobodyJoined = now >= closesAt && now >= race.startDate && entries.length <= 1;
  let phase;
  if (now < race.startDate) phase = 'upcoming';
  else if (now >= race.endDate || nobodyJoined || (entries.length > 0 && entries.every((e) => e.finished))) phase = 'over';
  else phase = 'running';
  let join;
  if (phase === 'over') join = 'over';
  else if (entries.length >= MAX_RACERS) join = 'full';
  else if (now >= closesAt) join = 'closed';
  else join = 'open';
  return { state: 'race', ...race, closesAt, phase, nobodyJoined, racers, join };
}

/** A moment as the reader's own clock shows it: "Sat, Dec 12, 9:00 AM". */
export function formatMoment(ms, { locale, timeZone } = {}) {
  return new Intl.DateTimeFormat(locale, {
    weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit', timeZone,
  }).format(new Date(ms));
}

/**
 * The page's sentences for a described race: { target, when, racers, lead }.
 * No names and no step totals: only the count of racers.
 */
export function wording(d, options = {}) {
  const at = (ms) => formatMoment(ms, options);
  const target = `First to ${d.targetSteps.toLocaleString('en-US')} steps`;
  let when;
  if (d.phase === 'upcoming') when = `Starts ${at(d.startDate)}`;
  else if (d.phase === 'running') when = `Under way, ends ${at(d.endDate)}`;
  else when = d.nobodyJoined ? 'Over: nobody joined' : 'This race is over';
  const racers = `${d.racers} ${d.racers === 1 ? 'racer' : 'racers'} in${d.join === 'full' ? ', full' : ''}`;
  const lead = {
    open: `Joining is open until ${at(d.closesAt)}. Get Wockett, then open this link again to join.`,
    full: 'This race is full. Get Wockett to start a race of your own.',
    closed: 'Joining has closed for this race. Get Wockett to start a race of your own.',
    over: 'This race is over. Get Wockett to start a race of your own.',
  }[d.join];
  return { target, when, racers, lead };
}
