// The staff dashboard's rules, with no network and no page: grouping reports
// by item, open versus resolved, the removal snapshot, the activity counts and
// the route line. Tested by `node --test tests/staff/*.test.mjs` from the repo root.
//
// A record here is the adapter's plain shape (ck.js `plain`):
//   { recordName, recordType, created (ms since 1970), fields: { name: value },
//     creator (community items only: the author's account) }
// Who created a report is never part of it: the dashboard never shows who
// reported something.

import { WALKER_FACTS } from './walker-facts.js';
import { CONTRIBUTION_KINDS, STATUS_RECORD_PREFIX, SUGGESTION_STATUS_TRAIL_KEY } from './contribution-status.js';

export { WALKER_FACTS, CONTRIBUTION_KINDS, STATUS_RECORD_PREFIX, SUGGESTION_STATUS_TRAIL_KEY };

/** The community types a moderator acts on, keyed by the app's `targetType`. */
export const TYPES = {
  route:     { recordType: 'SharedRoute',       label: 'Route' },
  post:      { recordType: 'WocketAchievement', label: 'Post' },
  challenge: { recordType: 'Challenge',         label: 'Challenge' },
  name:      { recordType: 'CommunityName',     label: 'Community name' },
  // Races (the app's `CommunityReport.Kind.race` / `.racer`, targetType
  // "race" / "raceEntry"). Not in the Production schema until the races
  // release deploys it: until then a query for them fails "did not find
  // record type", which callers treat as none. Neither can be browsed: the
  // app opens a race only by its link, so Race has no sort index and its
  // authorName isn't queryable, and an entry has no authorName at all. Both
  // are reached from a report (an entry also from its race's card).
  race:      { recordType: 'Race',              label: 'Race', browse: false },
  raceEntry: { recordType: 'RaceEntry',         label: 'Race entry', browse: false },
};

/**
 * Types whose owner can ask the Wockett team to delete them (reason
 * "ownerRequest"): a challenge or a race others have joined. On any other
 * type that reason counts as an ordinary report (ck.js onePerReporter).
 */
export const OWNER_REQUEST_TYPES = ['challenge', 'race'];

/** `targetType` for a record type, or undefined. */
export function typeOfRecordType(recordType) {
  return Object.keys(TYPES).find((k) => TYPES[k].recordType === recordType);
}

/** `targetType` if it names one of TYPES, else undefined. Reports are written
 * by any iCloud user, so their text is never trusted as a key ("toString"). */
export function knownType(type) {
  return typeof type === 'string' && Object.hasOwn(TYPES, type) ? type : undefined;
}

/**
 * What a reported item really is: the fetched record's own type, never the
 * report's say-so. Undefined when it isn't community content (a crafted
 * report can name any record): such an item can only be dismissed.
 */
export function effectiveType(group, record) {
  if (record) return typeOfRecordType(record.recordType);
  return knownType(group?.type);
}

/** The app's report reasons (`CommunityReportReason` raw values). */
export const REASONS = {
  spam: 'Spam',
  offensive: 'Offensive',
  unsafe: 'Unsafe, or a place that shouldn\'t be shared',
  personalInfo: 'Shares someone\'s personal info',
  other: 'Something else',
};

/**
 * Reasons that aren't a user's report: they read in the queue but are never
 * offered as a removal reason. "ownerRequest" is the app's "ask to delete"
 * for a challenge or race others have joined.
 */
export const REQUEST_REASONS = {
  ownerRequest: 'Owner asked to delete it',
};

export function reasonLabel(reason) {
  if (typeof reason === 'string' && Object.hasOwn(REASONS, reason)) return REASONS[reason];
  if (typeof reason === 'string' && Object.hasOwn(REQUEST_REASONS, reason)) return REQUEST_REASONS[reason];
  return reason ? String(reason) : 'No reason given';
}

// MARK: - Reports queue

/**
 * Reports grouped by the item they name, with each item's latest moderation
 * action. An item is open while it has a report newer than its latest action:
 * a dismissed item that is reported again comes back.
 */
export function groupReports(reports, actions = []) {
  const lastAction = new Map();
  for (const a of actions) {
    const t = a.fields.targetRecordName;
    // Only actions on community items close reports: a trail or account
    // action under the same name must not (a nominator picks the trail key).
    if (!t || NON_ITEM_TARGETS.includes(a.fields.targetType)) continue;
    const prev = lastAction.get(t);
    if (!prev || a.created > prev.created) lastAction.set(t, a);
  }
  const groups = new Map();
  for (const r of reports) {
    const target = r.fields.targetRecordName;
    if (!target) continue;
    let g = groups.get(target);
    if (!g) {
      g = { target, type: r.fields.targetType ?? 'post', reports: [], firstAt: r.created, latestAt: r.created,
            authorName: '', summary: '' };
      groups.set(target, g);
    }
    g.reports.push(r);
    g.firstAt = Math.min(g.firstAt, r.created);
    // What the newest report saw: the item may have changed since the first.
    if (r.created >= g.latestAt) {
      g.latestAt = r.created;
      g.authorName = r.fields.targetAuthorName ?? g.authorName;
      g.summary = r.fields.targetSummary ?? g.summary;
    }
  }
  return [...groups.values()].map((g) => {
    const action = lastAction.get(g.target) ?? null;
    // Reasons and notes are the ones since the last action: a dismissed item
    // reported again is judged on what is new.
    const fresh = action ? g.reports.filter((r) => r.created > action.created) : g.reports;
    const counts = new Map();
    for (const r of fresh) {
      const reason = r.fields.reason ?? 'other';
      counts.set(reason, (counts.get(reason) ?? 0) + 1);
    }
    const reasons = [...counts.entries()]
      .map(([reason, count]) => ({ reason, count }))
      .sort((a, b) => b.count - a.count || a.reason.localeCompare(b.reason));
    const notes = fresh
      .filter((r) => (r.fields.note ?? '').trim() !== '')
      .sort((a, b) => b.created - a.created)
      .map((r) => ({ note: r.fields.note.trim(), reason: r.fields.reason ?? 'other', at: r.created }));
    const sinceAction = fresh.length;
    return {
      ...g,
      count: g.reports.length,
      newCount: sinceAction,
      reasons,
      notes,
      lastAction: action,
      fresh,
      open: sinceAction > 0,
    };
  });
}

/**
 * A group whose last action was a removal but whose item still exists: the
 * delete failed after the action was written. Back in the queue, flagged.
 */
/** Which targets to look up: open items, and items whose last action was a
 * removal while they still have reports (to catch a removal that failed). */
export function targetsToCheck(groups, max = 1000) {
  return groups
    .filter((g) => g.open || g.lastAction?.fields?.action === 'removed')
    .sort((a, b) => Number(b.open) - Number(a.open) || b.latestAt - a.latestAt)
    .slice(0, max)
    .map((g) => g.target);
}

/** A string CloudKit could accept as a record name: 1-255 printable ASCII. */
export function isValidRecordName(name) {
  return typeof name === 'string' && /^[\x21-\x7e]{1,255}$/.test(name);
}

export function reopenFailedRemovals(groups, live) {
  return groups.map((g) => (!g.open && g.lastAction?.fields?.action === 'removed' && live.has(g.target)
    ? { ...g, open: true, removalFailed: true }
    : g));
}

/** Action targets that aren't community items, so never close reports. */
export const NON_ITEM_TARGETS = ['trail', 'account', 'trailFact', 'walkerReports', 'contribution', 'suggestion', 'trailSuggestions'];

/**
 * Open groups, newest report first, or most reported first (ties: newest).
 * `actedAt` maps targets acted on in this session to when: kept out while
 * CloudKit's index catches up with the action, but back as soon as a report
 * newer than the action arrives.
 */
export function queue(groups, order = 'newest', actedAt = new Map()) {
  const open = groups.filter((g) => g.open && !(actedAt.has(g.target) && g.latestAt <= actedAt.get(g.target)));
  return open.sort(order === 'most'
    ? (a, b) => b.newCount - a.newCount || b.latestAt - a.latestAt
    : (a, b) => b.latestAt - a.latestAt);
}

/** The reason a removal is filed under by default: the commonest one reported. */
export function topReason(group) {
  // Only a reason a moderator can file a removal under: an owner's request
  // isn't one, and a removal must never default to "Spam" for it.
  return group?.reasons?.find((r) => Object.hasOwn(REASONS, r.reason))?.reason ?? 'other';
}

/**
 * A reason's label on a report card. An owner's request is called that only
 * when one of the reports since the last action was filed by the item's
 * author (`filedByAuthor(reportRecordName, authorAccount)`, answered inside
 * ck.js); a request from someone else says so, and with no author to check
 * against it says it couldn't check. Older, already-handled reports never
 * vouch for a new one.
 */
export function reasonLabelFor(reason, group, record, filedByAuthor) {
  if (!Object.hasOwn(REQUEST_REASONS, reason)) return reasonLabel(reason);
  if (!record?.creator) return 'Says the owner asked (couldn\'t check)';
  const recent = group.fresh ?? group.reports;
  const fromOwner = recent.some((r) => r.fields.reason === reason && filedByAuthor(r.recordName, record.creator));
  return fromOwner ? reasonLabel(reason) : 'Says the owner asked (not from the owner\'s account)';
}

/** Every report on the item is an owner's request to delete it. */
export function isOwnerRequestOnly(group) {
  return Boolean(group?.reasons?.length) && group.reasons.every((r) => Object.hasOwn(REQUEST_REASONS, r.reason));
}

// MARK: - Removal

/**
 * What removing an item deletes, in order: the item, then what hangs off it
 * (a challenge's or race's entries; the votes on a post or route). A race
 * entry alone has nothing hanging off it. Related records are
 * found by query, so they are described here, not listed.
 */
export function removalPlan(type, recordName) {
  const t = TYPES[type];
  if (!t) throw new Error(`Unknown item type: ${type}`);
  const related = [];
  if (type === 'challenge') related.push({ recordType: 'ChallengeEntry', field: 'challengeRecordName', value: recordName });
  if (type === 'race') related.push({ recordType: 'RaceEntry', field: 'raceRecordName', value: recordName });
  if (type === 'route' || type === 'post') related.push({ recordType: 'CommunityVote', field: 'targetRecordName', value: recordName });
  return { item: { recordType: t.recordType, recordName }, related };
}

export const SNAPSHOT_LIMIT = 4096;
const CUT = '…[cut]';

function utf8Length(s) {
  return new TextEncoder().encode(s).length;
}

/**
 * The removed item as JSON, at most `limit` bytes of UTF-8, so a removal can
 * be explained later. When too big, the longest text fields are shortened
 * (a route's waypoints first, being the bulk) and named in `cut`.
 */
export function buildSnapshot(item, limit = SNAPSHOT_LIMIT) {
  const snap = {
    recordType: item.recordType,
    recordName: item.recordName,
    created: item.created ?? null,
    fields: { ...(item.fields ?? {}) },
  };
  let json = JSON.stringify(snap);
  if (utf8Length(json) <= limit) return json;
  snap.cut = [];
  // Shorten the longest string field until it fits, a field at a time.
  for (let guard = 0; guard < 64 && utf8Length(json) > limit; guard += 1) {
    const longest = Object.entries(snap.fields)
      .filter(([, v]) => typeof v === 'string' && v.length > CUT.length)
      .sort((a, b) => b[1].length - a[1].length)[0];
    if (!longest) {
      // Nothing left to shorten (many small fields): keep only the identity.
      snap.fields = {};
      snap.cut = ['all fields'];
      return JSON.stringify(snap);
    }
    const [key, value] = longest;
    const over = utf8Length(json) - limit;
    // Cut by characters, at least the overflow plus the marker, at least half.
    const keep = Math.max(0, Math.min(value.length - over - CUT.length - 8, Math.floor(value.length / 2)));
    snap.fields[key] = [...value].slice(0, keep).join('') + CUT;
    if (!snap.cut.includes(key)) snap.cut.push(key);
    json = JSON.stringify(snap);
  }
  if (utf8Length(json) > limit) {
    // Too many fields to shorten in time: keep only the identity.
    snap.fields = {};
    snap.cut = ['all fields'];
    json = JSON.stringify(snap);
  }
  return json;
}

export const ACTIONS = ['removed', 'dismissed', 'suspended', 'lifted', 'featured', 'unfeatured', 'published', 'unpublished', 'expired', 'erased',
  'statusPublished', 'statusWithdrawn', 'accepted', 'declined'];

/** The fields of a `ModerationAction` record. */
export function actionFields({ target, type, action, reason = '', note = '', reportCount = 0, snapshot = '' }) {
  if (!ACTIONS.includes(action)) throw new Error(`Unknown action: ${action}`);
  if (action === 'removed' && !snapshot) throw new Error('A removal needs its snapshot first.');
  return {
    targetRecordName: target,
    targetType: type,
    action,
    reason,
    note: note.trim().slice(0, 1000),
    reportCount,
    snapshot,
  };
}

// MARK: - Browse

/** The display name a record shows for its author. */
export function authorOf(record) {
  const f = record.fields ?? {};
  return f.authorName ?? f.displayName ?? f.name ?? '';
}

/** Records whose author contains `query`, ignoring case and outer spaces. */
export function filterByAuthor(records, query) {
  const q = (query ?? '').trim().toLowerCase();
  if (!q) return records;
  return records.filter((r) => authorOf(r).toLowerCase().includes(q));
}

// MARK: - Activity

export const DAY = 86_400_000;

/** How many records were created in the last 7 and 30 days before `now`. */
export function countRecent(records, now) {
  let d7 = 0;
  let d30 = 0;
  for (const r of records) {
    const age = now - r.created;
    if (age < 0) continue;            // a clock ahead of ours: not "recent" yet
    if (age < 30 * DAY) d30 += 1;
    if (age < 7 * DAY) d7 += 1;
  }
  return { d7, d30 };
}

/** The Activity table: one row per kind, in a fixed order. */
export const ACTIVITY_KINDS = [
  { key: 'post', label: 'Posts', recordType: 'WocketAchievement' },
  { key: 'route', label: 'Shared routes', recordType: 'SharedRoute' },
  { key: 'challenge', label: 'Challenges', recordType: 'Challenge' },
  { key: 'entry', label: 'Challenge joins', recordType: 'ChallengeEntry' },
  { key: 'vote', label: 'Wocketts given', recordType: 'CommunityVote' },
  { key: 'name', label: 'New community names', recordType: 'CommunityName' },
  { key: 'report', label: 'Reports', recordType: 'CommunityReport' },
  { key: 'nomination', label: 'Trail nominations', recordType: 'TrailNomination' },
  { key: 'walkerReport', label: 'Walker reports', recordType: 'TrailFactReport' },
  { key: 'suggestion', label: 'Trail suggestions', recordType: 'TrailSuggestion' },
  { key: 'action', label: 'Moderation actions', recordType: 'ModerationAction' },
];

export function activity(recordsByType, now) {
  return ACTIVITY_KINDS.map((k) => ({ ...k, ...countRecent(recordsByType[k.recordType] ?? [], now) }));
}

// MARK: - Route line

/** A shared route's waypoints, or [] for anything that isn't a list of points. */
export function parseWaypoints(json) {
  try {
    const list = JSON.parse(json ?? '[]');
    if (!Array.isArray(list)) return [];
    return list.filter((p) => p && Number.isFinite(p.latitude) && Number.isFinite(p.longitude));
  } catch {
    return [];
  }
}

/**
 * An SVG path for `points` inside a `width` x `height` box with `pad` around
 * it, north up, keeping the route's shape: longitude is scaled by the cosine
 * of the latitude, and the longer side fills the box. Empty for fewer than
 * two points.
 */
export function routePath(points, width = 160, height = 120, pad = 8) {
  return routePaths([points], width, height, pad).paths[0];
}

/**
 * `routePath` for several lines drawn in one box at one scale, so lines that
 * overlap on the ground overlap in the drawing (a group of suggestions of one
 * path). `paths[i]` is line i's path ('' for one with fewer than two points);
 * `at(point)` places any point in the same box, or is null when nothing can
 * be drawn.
 */
export function routePaths(lines, width = 160, height = 120, pad = 8) {
  const usable = lines.map((points) => (Array.isArray(points) && points.length >= 2 ? points : null));
  const all = usable.filter(Boolean).flat();
  const none = { paths: lines.map(() => ''), at: null };
  if (!all.length) return none;
  const lat0 = all.reduce((s, p) => s + p.latitude, 0) / all.length;
  const k = Math.cos((lat0 * Math.PI) / 180);
  const xOf = (p) => p.longitude * k;
  const yOf = (p) => -p.latitude;
  // A loop, not Math.min(...xs): a spread of 100,000+ points throws in V8.
  let minX = Infinity; let maxX = -Infinity; let minY = Infinity; let maxY = -Infinity;
  for (const p of all) {
    const x = xOf(p);
    const y = yOf(p);
    minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y);
  }
  const spanX = maxX - minX;
  const spanY = maxY - minY;
  const span = Math.max(spanX, spanY);
  if (span === 0) return none;
  const scale = Math.min((width - 2 * pad) / (spanX || span), (height - 2 * pad) / (spanY || span));
  const offX = pad + ((width - 2 * pad) - spanX * scale) / 2;
  const offY = pad + ((height - 2 * pad) - spanY * scale) / 2;
  const at = (p) => ({ x: (offX + (xOf(p) - minX) * scale).toFixed(1), y: (offY + (yOf(p) - minY) * scale).toFixed(1) });
  const paths = usable.map((points) => (points ? points.map((p, i) => {
    const { x, y } = at(p);
    return `${i === 0 ? 'M' : 'L'}${x} ${y}`;
  }).join(' ') : ''));
  return { paths, at };
}

// MARK: - Text

export function formatDistance(meters) {
  if (!Number.isFinite(meters)) return '';
  const km = meters / 1000;
  const mi = meters / 1609.344;
  return `${km.toFixed(km < 10 ? 1 : 0)} km (${mi.toFixed(mi < 10 ? 1 : 0)} mi)`;
}

/** A challenge's goal in words. */
export function challengeGoal(f) {
  switch (f.goalType) {
    case 'distance': return `${formatDistance(f.goalDistanceMeters)} total`;
    case 'sessions': return `${f.goalSessionCount ?? '?'} sessions`;
    case 'pace': return `pace under ${Math.round((f.goalPaceSecsPerKm ?? 0) / 60)} min/km`;
    default: return `${Number(f.goalSteps ?? 0).toLocaleString('en-US')} steps a day`;
  }
}

/** A CloudKit timestamp (ms) as YYYY-MM-DD, or '?'. */
function isoDay(ms) {
  const d = new Date(ms);
  return ms && Number.isFinite(d.getTime()) ? d.toISOString().slice(0, 10) : '?';
}

function steps(n) {
  const count = Number(n ?? 0);
  return `${count.toLocaleString('en-US')} step${count === 1 ? '' : 's'}`;
}

/** A race's entries, most steps first (ties: name), as its standings read. */
export function sortRaceEntries(records) {
  return [...records].sort((a, b) => (Number(b.fields?.steps) || 0) - (Number(a.fields?.steps) || 0)
    || String(a.fields?.displayName ?? '').localeCompare(String(b.fields?.displayName ?? '')));
}

/** The item as users see it: a title and lines under it. */
export function describeItem(type, record) {
  const f = record.fields ?? {};
  switch (type) {
    case 'post':
      return { title: `${f.badgeEmoji ?? ''} ${f.badgeName ?? 'Post'}`.trim(), lines: f.message ? [f.message] : [] };
    case 'route':
      return {
        title: f.name ?? 'Route',
        lines: [[formatDistance(f.distanceMeters), f.difficultyTag, f.isLoop ? 'loop' : 'one way'].filter(Boolean).join(' · ')],
      };
    case 'challenge':
      return {
        title: `${f.emoji ?? ''} ${f.title ?? 'Challenge'}`.trim(),
        lines: [`${isoDay(f.startDate)} to ${isoDay(f.endDate)}`, challengeGoal(f)],
      };
    case 'race':
      return {
        title: `${f.emoji ?? ''} ${f.title ?? 'Race'}`.trim(),
        lines: [`${isoDay(f.startDate)} to ${isoDay(f.endDate)}`, `First to ${steps(f.targetSteps)}`],
      };
    case 'raceEntry': {
      const status = f.leftAt ? `left ${isoDay(f.leftAt)}` : f.finishedAt ? `finished ${isoDay(f.finishedAt)}` : '';
      return {
        title: `${f.emoji ?? ''} ${f.displayName ?? 'Racer'}`.trim(),
        lines: [[steps(f.steps), status].filter(Boolean).join(' · '), `In race ${f.raceRecordName ?? '?'}`],
      };
    }
    case 'name':
      return { title: f.name ?? record.recordName, lines: [] };
    default:
      return { title: record.recordName, lines: [] };
  }
}

/**
 * A CloudKit JS error as a sentence a moderator can act on. `isGone` errors
 * (the record no longer exists) are treated as done by the callers.
 */
export function describeError(error) {
  const code = error?.ckErrorCode ?? error?.serverErrorCode ?? '';
  switch (code) {
    case 'AUTHENTICATION_REQUIRED':
    case 'AUTHENTICATION_FAILED':
      return 'You are signed out. Sign in with your Apple ID again.';
    case 'NOT_AUTHORIZED':
    case 'ACCESS_DENIED':
      return 'This Apple ID isn\'t allowed to do that. Is it a Wockett moderator in this environment?';
    case 'NETWORK_ERROR':
      return 'Couldn\'t reach iCloud. Check the connection and try again.';
    case 'THROTTLED':
    case 'TRY_AGAIN_LATER':
    case 'SERVICE_UNAVAILABLE':
      return `iCloud asked us to slow down (${code}). Wait a minute and try again.`;
    case 'QUOTA_EXCEEDED':
      return 'The iCloud container is over its quota (QUOTA_EXCEEDED).';
    case 'UNKNOWN_ITEM':
    case 'NOT_FOUND':
      return 'That record no longer exists.';
    default: {
      const reason = error?.reason ?? error?.message ?? String(error ?? 'Unknown error');
      return code ? `CloudKit error ${code}: ${reason}` : reason;
    }
  }
}

/** The record is already gone: removing it again is done, not a failure. */
export function isGone(error) {
  const code = error?.ckErrorCode ?? error?.serverErrorCode;
  return code === 'UNKNOWN_ITEM' || code === 'NOT_FOUND';
}

/** "Not allowed": the signal that this Apple ID isn't a moderator. */
export function isNotAllowed(error) {
  const code = error?.ckErrorCode ?? error?.serverErrorCode;
  return code === 'NOT_AUTHORIZED' || code === 'ACCESS_DENIED';
}

/** "3 hours ago", "2 days ago", or the date. */
export function ago(ms, now = Date.now()) {
  const s = Math.round((now - ms) / 1000);
  if (s < 60) return 'just now';
  const m = Math.round(s / 60);
  if (m < 60) return `${m} min ago`;
  const h = Math.round(m / 60);
  if (h < 48) return `${h} hour${h === 1 ? '' : 's'} ago`;
  const d = Math.round(h / 24);
  if (d < 30) return `${d} days ago`;
  return new Date(ms).toISOString().slice(0, 10);
}

// MARK: - Suspensions

export const SUSPENSION_LENGTHS = {
  '7d': { label: '7 days', days: 7 },
  '30d': { label: '30 days', days: 30 },
  permanent: { label: 'Permanent', days: null },
};

/** When a suspension of `length` starting `now` ends, in ms; null for permanent. */
export function suspensionUntil(length, now) {
  if (!Object.hasOwn(SUSPENSION_LENGTHS, length)) throw new Error(`Unknown length: ${length}`);
  const { days } = SUSPENSION_LENGTHS[length];
  return days === null ? null : now + days * DAY;
}

/** One Suspension record per account, so suspending again replaces it. */
export function suspensionRecordName(account) {
  if (!isValidRecordName(account)) throw new Error('Not an account.');
  return `suspension.${account}`;
}

/**
 * The Suspension record's fields: the account and, unless permanent, the end
 * as a typed TIMESTAMP (the app reads it as a Date). Nothing else.
 */
export function suspensionFields(account, until) {
  return until === null
    ? { accountRecordName: account }
    : { accountRecordName: account, until: { value: until, type: 'TIMESTAMP' } };
}

/**
 * Accounts that can't be suspended: the signed-in moderator's own, and
 * CloudKit's placeholder for "your own records" (`__defaultOwner__`), which
 * would match everyone's own content on their own phone.
 */
export function canSuspend(account, moderator) {
  return isValidRecordName(account) && !account.startsWith('__') && account !== moderator;
}

/** Records the account itself created: never another account's item that uses the same name. */
export function ownedBy(records, account) {
  return records.filter((r) => account && r.creator === account);
}

/** `_87331bb1…` for showing an account without the whole ID. */
export function shortAccount(account) {
  return account && account.length > 10 ? `${account.slice(0, 9)}…` : (account ?? '');
}

/**
 * The Suspensions tab's rows, newest first: each suspension with the author
 * name from its latest "suspended" action, and whether it has ended.
 */
export function suspensionRows(suspensions, actions, now) {
  const names = new Map();
  const latest = new Map();
  for (const a of [...actions].sort((x, y) => x.created - y.created)) {
    if (a.fields.action !== 'suspended') continue;
    latest.set(a.fields.targetRecordName, a.created);
    try {
      const snap = JSON.parse(a.fields.snapshot ?? '{}');
      if (snap.authorName) names.set(a.fields.targetRecordName, snap.authorName);
    } catch { /* an unreadable snapshot names no one */ }
  }
  return suspensions
    .map((s) => {
      const until = s.fields.until ?? null;
      const account = s.fields.accountRecordName;
      return {
        account,
        recordName: s.recordName,
        until,
        ended: until !== null && until <= now,
        authorName: names.get(account) ?? '',
        // The latest suspension of the account, which a re-suspend replaces.
        created: Math.max(s.created, latest.get(account) ?? 0),
      };
    })
    .sort((a, b) => b.created - a.created);
}

// MARK: - Trail nominations and featured trails

/** The latest trail action per trail key. Only `targetType` "trail" counts. */
function latestActions(actions) {
  const last = new Map();
  for (const a of actions) {
    const t = a.fields.targetRecordName;
    if (!t || a.fields.targetType !== 'trail') continue;
    const prev = last.get(t);
    if (!prev || a.created > prev.created) last.set(t, a);
  }
  return last;
}

/**
 * A trail key as the pack builder makes it: a two-letter region, a colon,
 * then the source ref. Nominations are written by any iCloud user, so
 * anything else is ignored.
 */
export function isTrailKey(key) {
  return typeof key === 'string' && /^[a-z]{2}:[A-Za-z0-9/_.:-]{1,80}$/.test(key);
}

/** A nomination's trail, or null when its key, name or point isn't usable. */
function trailOf(n) {
  const f = n.fields;
  if (!isTrailKey(f.trailKey) || typeof f.trailName !== 'string' || !f.trailName.trim()) return null;
  if (!mapsLink(f.latitude, f.longitude, f.trailName)) return null;
  return { trailKey: f.trailKey, trailName: f.trailName.trim(), region: f.trailKey.slice(0, 2),
           latitude: f.latitude, longitude: f.longitude, lengthMeters: Number.isFinite(f.lengthMeters) ? f.lengthMeters : 0 };
}

/**
 * Nominations grouped by trail (`trailKey`). The trail is described as most
 * nominations describe it (name, and point to ~100 m), not by the newest:
 * one crafted nomination can't rename or move it. `names` lists every name
 * used, and `disagree` says they differ. A trail is open while it has a
 * nomination newer than its latest trail action; count, notes and order use
 * only those.
 */
export function groupNominations(nominations, actions = []) {
  const last = latestActions(actions);
  const groups = new Map();
  for (const n of nominations) {
    const trail = trailOf(n);
    if (!trail) continue;
    let g = groups.get(trail.trailKey);
    if (!g) {
      g = { trailKey: trail.trailKey, nominations: [], latestAt: n.created, votes: new Map() };
      groups.set(trail.trailKey, g);
    }
    g.nominations.push(n);
    g.latestAt = Math.max(g.latestAt, n.created);
    const id = `${trail.trailName.toLowerCase()}|${trail.latitude.toFixed(3)}|${trail.longitude.toFixed(3)}`;
    const v = g.votes.get(id) ?? { trail, count: 0, first: n.created };
    v.count += 1;
    v.first = Math.min(v.first, n.created);
    g.votes.set(id, v);
  }
  return [...groups.values()].map(({ votes, ...rest }) => {
    // Most nominations first; on a tie, the description that came first.
    const ranked = [...votes.values()].sort((a, b) => b.count - a.count || a.first - b.first);
    return {
      ...rest,
      trail: ranked[0].trail,
      names: [...new Set(ranked.map((v) => v.trail.trailName))],
      // Every description given, with how many gave it, so a moved point
      // shows even when the names agree.
      variants: ranked.map((v) => ({ trail: v.trail, count: v.count })),
      disagree: ranked.length > 1,
    };
  }).map((g) => {
    const action = last.get(g.trailKey) ?? null;
    const fresh = action ? g.nominations.filter((n) => n.created > action.created) : g.nominations;
    const notes = fresh
      .filter((n) => (n.fields.note ?? '').trim() !== '')
      .sort((a, b) => b.created - a.created)
      .map((n) => ({ note: n.fields.note.trim(), at: n.created }));
    return { ...g, count: g.nominations.length, newCount: fresh.length, notes, lastAction: action, open: fresh.length > 0 };
  });
}

/** Open trails, most nominated first (ties: newest), or newest first. */
export function nominationQueue(groups, order = 'most', actedAt = new Map()) {
  const open = groups.filter((g) => g.open && !(actedAt.has(g.trailKey) && g.latestAt <= actedAt.get(g.trailKey)));
  return open.sort(order === 'newest'
    ? (a, b) => b.latestAt - a.latestAt
    : (a, b) => b.newCount - a.newCount || b.latestAt - a.latestAt);
}

export const BLURB_LIMIT = 200;

export const FEATURE_LENGTHS = {
  '30d': { label: '30 days', days: 30 },
  '90d': { label: '90 days', days: 90 },
  open: { label: 'Until I unfeature it', days: null },
};

export function featureUntil(length, now) {
  if (!Object.hasOwn(FEATURE_LENGTHS, length)) throw new Error(`Unknown length: ${length}`);
  const { days } = FEATURE_LENGTHS[length];
  return days === null ? null : now + days * DAY;
}

/** `featured.nc.w123`: one record per trail. */
export function featuredRecordName(trailKey) {
  const name = `featured.${String(trailKey ?? '').replace(/:/g, '.')}`;
  if (!trailKey || !isValidRecordName(name)) throw new Error('Not a trail.');
  return name;
}

/** The FeaturedTrail record's fields; `until` typed, absent when open-ended. */
export function featuredFields(trail, blurb, until) {
  const text = String(blurb ?? '').trim().slice(0, BLURB_LIMIT);
  if (!text) throw new Error('A featured trail needs a note.');
  if (!isTrailKey(trail?.trailKey) || !String(trail.trailName ?? '').trim()
      || !mapsLink(trail.latitude, trail.longitude, trail.trailName)) {
    throw new Error('This trail has no usable name or location, so phones couldn\'t show it.');
  }
  const fields = {
    trailKey: trail.trailKey,
    trailName: trail.trailName,
    region: trail.region ?? '',
    latitude: trail.latitude,
    longitude: trail.longitude,
    lengthMeters: trail.lengthMeters ?? 0,
    blurb: text,
  };
  if (until !== null) fields.until = { value: until, type: 'TIMESTAMP' };
  return fields;
}

/**
 * An Apple Maps link to a point, or null. Built only from the two numbers
 * and the encoded name, so no user text can become a URL of its own.
 */
export function mapsLink(latitude, longitude, name) {
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
  if (Math.abs(latitude) > 90 || Math.abs(longitude) > 180) return null;
  return `https://maps.apple.com/?ll=${latitude.toFixed(5)},${longitude.toFixed(5)}&q=${encodeURIComponent(String(name ?? 'Trail'))}`;
}

/** The Featured tab's rows, newest first, with whether each has ended. */
export function featuredRows(records, now) {
  return records
    .map((r) => {
      const until = r.fields.until ?? null;
      return {
        recordName: r.recordName,
        trail: { trailKey: r.fields.trailKey, trailName: r.fields.trailName ?? r.fields.trailKey, region: r.fields.region ?? '',
                 latitude: r.fields.latitude, longitude: r.fields.longitude, lengthMeters: r.fields.lengthMeters ?? 0 },
        blurb: r.fields.blurb ?? '',
        until,
        ended: until !== null && until <= now,
        created: r.created,
      };
    })
    .sort((a, b) => b.created - a.created);
}

// MARK: - Walker reports (spec feat/trail-walker-reports)
//
// After a hike, walkers answer a few chips about the trail (walker-facts.js).
// Each answer is a `TrailFactReport` that only a Moderator can read: grouped
// by creator, world-readable reports would be a list of the trails one
// account walked. Here they are counted per trail and fact, Joe's rule says
// whether the walkers agree, and Publish writes a `TrailFactSummary` that
// everyone reads. A summary holds the trail key, its region, the fact, the
// winning value, the number of walkers and when it was computed. Nothing
// about who reported.
//
// A report record here carries `reporter`: an opaque token ck.js gives each
// creator for this page load (`walker-1`, …), never the account itself. It
// is used only to count each walker once.

/**
 * Joe's rule (approved 2026-10-15): at least this many distinct walkers gave
 * the same answer… (it is also the smallest number a summary can state, so
 * "Dogs on leash (3 walkers)" always means 3 walkers said so)
 */
export const MIN_AGREEING = 3;
/** …and they are at least this share of everyone who answered the fact (2/3, kept as a fraction so 2 of 3 is exact). */
export const AGREEMENT = Object.freeze({ numerator: 2, denominator: 3 });
/** Reports older than this many months are deleted from the dashboard (Joe, 2026-10-15). */
export const RETENTION_MONTHS = 12;

/** Whether `fact` is one of the closed vocabulary's facts. */
export function knownFact(fact) {
  return typeof fact === 'string' && Object.hasOwn(WALKER_FACTS, fact);
}

/** Whether `value` is one of `fact`'s values. */
export function knownValue(fact, value) {
  return knownFact(fact) && typeof value === 'string' && Object.hasOwn(WALKER_FACTS[fact].values, value);
}

/** Whether a summary may ever be published for `fact` (`liked` may not). */
export function isPublishableFact(fact) {
  return knownFact(fact) && WALKER_FACTS[fact].publish === true;
}

export function factLabel(fact) {
  return knownFact(fact) ? WALKER_FACTS[fact].label : String(fact ?? '');
}

export function valueLabel(fact, value) {
  return knownValue(fact, value) ? WALKER_FACTS[fact].values[value] : String(value ?? '');
}

/**
 * The verdict for one trail and fact from how many distinct walkers gave each
 * value (`{ value: walkers }`). Pure, and the whole of Joe's rule:
 * - `countedOnly`: the fact is never published (`liked`);
 * - `tie`: two values share the most walkers (nothing wins a tie);
 * - `tooFew`: fewer than MIN_AGREEING walkers gave the most given answer;
 * - `split`: those walkers are less than AGREEMENT of everyone who answered;
 * - `ready`: publishable, with `value` and `agreeing`.
 * `walkers` is everyone who answered the fact; `agreeing` is how many gave
 * the most given answer, and is the number a summary states.
 */
export function walkerVerdict(fact, counts) {
  const entries = Object.entries(counts ?? {})
    .filter(([value, n]) => knownValue(fact, value) && Number.isInteger(n) && n > 0)
    .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const walkers = entries.reduce((sum, [, n]) => sum + n, 0);
  const base = { walkers, value: null, agreeing: entries[0]?.[1] ?? 0 };
  if (!isPublishableFact(fact)) return { ...base, status: 'countedOnly', publish: false };
  if (entries.length > 1 && entries[0][1] === entries[1][1]) return { ...base, status: 'tie', publish: false };
  if (base.agreeing < MIN_AGREEING) return { ...base, status: 'tooFew', publish: false };
  const [value, agreeing] = entries[0];
  // agreeing / walkers >= numerator / denominator, in whole numbers.
  if (agreeing * AGREEMENT.denominator < walkers * AGREEMENT.numerator) return { ...base, status: 'split', publish: false };
  return { walkers, value, agreeing, status: 'ready', publish: true };
}

/** The verdict in words, for the dashboard. */
export function verdictText(fact, verdict) {
  switch (verdict.status) {
    case 'ready':
      return `Ready to publish: ${valueLabel(fact, verdict.value)} (${verdict.agreeing} of ${verdict.walkers} walkers agree)`;
    case 'countedOnly':
      return 'Counted only. No summary is published for this (Joe\'s decision, 2026-10-15); the app doesn\'t show it.';
    case 'tooFew':
      return `Not enough walkers agree yet: ${verdict.agreeing} gave the same answer, ${MIN_AGREEING} needed`;
    case 'tie':
      return 'Walkers are tied, so nothing is published';
    case 'split':
      return `Walkers disagree: the most given answer has ${verdict.agreeing} of ${verdict.walkers}, under ${AGREEMENT.numerator} in ${AGREEMENT.denominator}`;
    default:
      return '';
  }
}

/**
 * Reports counted per trail and fact. Each walker counts once per trail and
 * fact, with their newest answer. Nothing on CloudKit's side stops a second:
 * the app names each report with a random UUID, so a walker can leave more
 * than one (another device, a reinstall), and any client can create records
 * under names of its choosing. Reports with
 * an unknown fact or value, or an impossible trail key, are ignored and
 * counted in `ignored`; reports whose walker is unknown can't be counted once
 * each, so they are left out and counted in `unattributed`.
 * The region is the key's, never the report's own say-so.
 */
export function tallyWalkerReports(reports) {
  const newest = new Map();
  let ignored = 0;
  let unattributed = 0;
  for (const r of reports) {
    const f = r.fields ?? {};
    if (!isTrailKey(f.trailKey) || !knownValue(f.fact, f.value)) { ignored += 1; continue; }
    if (typeof r.reporter !== 'string' || !r.reporter) { unattributed += 1; continue; }
    const id = `${r.reporter}\n${f.trailKey}\n${f.fact}`;
    const prev = newest.get(id);
    if (!prev || r.created > prev.created) newest.set(id, r);
  }
  const trails = new Map();
  for (const r of newest.values()) {
    const { trailKey, fact, value } = r.fields;
    let t = trails.get(trailKey);
    if (!t) {
      t = { trailKey, region: trailKey.slice(0, 2), latestAt: r.created, reports: 0, facts: new Map() };
      trails.set(trailKey, t);
    }
    t.latestAt = Math.max(t.latestAt, r.created);
    t.reports += 1;
    const counts = t.facts.get(fact) ?? {};
    counts[value] = (counts[value] ?? 0) + 1;
    t.facts.set(fact, counts);
  }
  const factOrder = Object.keys(WALKER_FACTS);
  return {
    ignored,
    unattributed,
    trails: [...trails.values()].map((t) => ({
      trailKey: t.trailKey,
      region: t.region,
      latestAt: t.latestAt,
      reports: t.reports,
      facts: [...t.facts.entries()]
        .sort((a, b) => factOrder.indexOf(a[0]) - factOrder.indexOf(b[0]))
        .map(([fact, counts]) => ({
          fact,
          counts: Object.keys(WALKER_FACTS[fact].values).map((value) => ({ value, walkers: counts[value] ?? 0 })),
          verdict: walkerVerdict(fact, counts),
        })),
    })).sort((a, b) => b.latestAt - a.latestAt),
  };
}

/**
 * A trail key a summary can be named after: the region, a colon and a plain
 * ref (`nc:w123`), so turning the colon into a dot can't make two keys one
 * name. A key with dots, slashes or a second colon is refused, not guessed.
 */
export function isSummaryKey(key) {
  return typeof key === 'string' && /^[a-z]{2}:[A-Za-z0-9_-]{1,80}$/.test(key);
}

/**
 * `factsummary.dogs.nc.w123`: one record per trail and fact, so publishing
 * again replaces it and Un-publish knows what to delete. The app can name it
 * the same way.
 */
export function summaryRecordName(trailKey, fact) {
  if (!isSummaryKey(trailKey)) throw new Error(`Can't name a summary for the trail key "${trailKey}".`);
  if (!knownFact(fact)) throw new Error(`Unknown fact: ${fact}`);
  const name = `factsummary.${fact}.${trailKey.replace(':', '.')}`;
  if (!isValidRecordName(name)) throw new Error('Not a valid record name.');
  return name;
}

/**
 * The `TrailFactSummary` record's fields from one trail's counts for one
 * fact (`{ value: walkers }`). The rule is applied here, never trusted from a
 * caller, and the fields are built only from the key and the verdict:
 * nothing else can reach them. Refuses anything the rule doesn't allow,
 * including any `liked` summary.
 */
export function summaryFields(trailKey, fact, counts, now) {
  if (!isSummaryKey(trailKey)) throw new Error(`Can't publish for the trail key "${trailKey}".`);
  if (!isPublishableFact(fact)) throw new Error(`No summary is published for "${factLabel(fact)}".`);
  const verdict = walkerVerdict(fact, counts);
  if (!verdict.publish) throw new Error(`Not publishable: ${verdictText(fact, verdict)}.`);
  if (!Number.isFinite(now)) throw new Error('Not a time.');
  return {
    trailKey,
    region: trailKey.slice(0, 2),
    fact,
    value: verdict.value,
    // How many gave this answer (never fewer than MIN_AGREEING), not everyone who answered.
    walkers: verdict.agreeing,
    computedAt: { value: now, type: 'TIMESTAMP' },
  };
}

/** `{ value: walkers }` from a tallied fact's `counts` list. */
export function countsOf(factRow) {
  return Object.fromEntries((factRow?.counts ?? []).map((c) => [c.value, c.walkers]));
}

/** The published summaries, as plain rows keyed by record name. Unknown facts or values are kept, flagged. */
export function summaryRows(records) {
  return records.map((r) => ({
    recordName: r.recordName,
    trailKey: r.fields.trailKey,
    fact: r.fields.fact,
    value: r.fields.value,
    walkers: r.fields.walkers,
    computedAt: r.fields.computedAt ?? null,
    created: r.created,
    known: knownValue(r.fields.fact, r.fields.value),
  }));
}

/**
 * How a published summary stands against the reports now:
 * `current` (same value and walkers), `outdated` (still ready, but a different
 * value or count: Publish updates it), `unsupported` (the reports no longer
 * clear the rule, or it's for a fact that is never published: Un-publish it).
 */
export function summaryStanding(summary, verdict) {
  if (!summary) return null;
  if (!verdict || !verdict.publish || !summary.known) return 'unsupported';
  return summary.value === verdict.value && summary.walkers === verdict.agreeing ? 'current' : 'outdated';
}

/**
 * When the retention window starts: `months` calendar months before `now`,
 * in UTC. A day the earlier month lacks rolls over (29 Feb 2028 → 1 Mar 2027).
 */
export function retentionCutoff(now, months = RETENTION_MONTHS) {
  const d = new Date(now);
  if (!Number.isFinite(d.getTime())) throw new Error('Not a time.');
  d.setUTCMonth(d.getUTCMonth() - months);
  return d.getTime();
}

/** Reports created strictly before `cutoff`: the ones to delete. */
export function expiredReports(reports, cutoff) {
  return reports.filter((r) => Number.isFinite(r.created) && r.created < cutoff);
}

/**
 * The identifier a walker gives when asking for their reports to be deleted:
 * their CloudKit user record name (`_` and letters and digits), the same id
 * CloudKit stamps as each report's creator, which the app shows them. Spaces
 * around it are ignored. CloudKit's own-records placeholder
 * (`__defaultOwner__`) is refused: it is no one's id.
 */
export function walkerId(input) {
  const id = String(input ?? '').trim();
  return /^_[A-Za-z0-9]{16,128}$/.test(id) ? id : null;
}

// MARK: - Contribution status (spec feat/contribution-status)
//
// When Joe features a nominated trail, each nominator's phone finds out by
// reading a world-readable `ContributionStatus` record named
// `status.<SHA-256 of a claim token>`. The token is a random UUID the phone
// wrote into its own nomination (`claimToken`, readable only by a Moderator),
// so only that phone can work out the name. The record holds the kind, the
// status, the trail's key and name (already public in `FeaturedTrail`) and
// when; never a token, a creator or anything else about the nominator.
//
// The token itself never reaches this file: ck.js turns it into the status
// name (`statusName` on a nomination) and drops it, the same way it keeps
// every nominator's account to itself.

/** A claim token as the app writes one: a UUID, either case. */
export function isClaimToken(token) {
  return typeof token === 'string'
    && /^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$/.test(token);
}

/**
 * `status.<sha256 hex>` for a claim token, hashed exactly as written (UTF-8),
 * as the phone will. Built from the token alone: nothing public (a trail key,
 * an account) goes in, so nothing public can recreate it. Uses the platform's
 * own SHA-256 (Web Crypto, in browsers and in Node). The error never repeats
 * the token.
 */
export async function contributionStatusName(claimToken) {
  if (!isClaimToken(claimToken)) throw new Error('Not a claim token.');
  const digest = await globalThis.crypto.subtle.digest('SHA-256', new TextEncoder().encode(claimToken));
  const hex = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
  return `${STATUS_RECORD_PREFIX}${hex}`;
}

/** A name `contributionStatusName` could have made. */
export function isContributionStatusName(name) {
  return typeof name === 'string' && name.startsWith(STATUS_RECORD_PREFIX)
    && /^[0-9a-f]{64}$/.test(name.slice(STATUS_RECORD_PREFIX.length));
}

/** Whether `kind` and `status` are in the closed vocabulary, and go together. */
export function knownContribution(kind, status) {
  return typeof kind === 'string' && Object.hasOwn(CONTRIBUTION_KINDS, kind)
    && typeof status === 'string' && Object.hasOwn(CONTRIBUTION_KINDS[kind].statuses, status);
}

/**
 * The `ContributionStatus` record's fields: these five and nothing else, each
 * checked, so no other value (a token, a creator, a note) can reach a record
 * everyone can read. A suggestion's has four: no name.
 */
export function contributionStatusFields({ kind, status, trailKey, trailName, decidedAt }) {
  if (!knownContribution(kind, status)) throw new Error(`Unknown contribution status: ${kind} ${status}`);
  if (kind === 'suggestion') {
    // A suggestion has no pack key: its status says `suggestion` there, and
    // only a suggestion's may (contribution-status.js). And no name: until
    // accepted paths are shown to everyone (spec feat/trail-suggestions, PR 4),
    // a suggested path's name stays Moderator-only, and this record is
    // world-readable and queryable by trailKey. The phone doesn't read it.
    if (trailKey !== SUGGESTION_STATUS_TRAIL_KEY) throw new Error(`Not a suggestion's trail key: ${trailKey}`);
    if (!Number.isFinite(decidedAt)) throw new Error('Not a time.');
    return { kind, status, trailKey, decidedAt: { value: decidedAt, type: 'TIMESTAMP' } };
  }
  if (!isTrailKey(trailKey)) throw new Error(`Not a trail key: ${trailKey}`);
  const name = String(trailName ?? '').trim();
  if (!name) throw new Error('A status needs the trail\'s name.');
  if (!Number.isFinite(decidedAt)) throw new Error('Not a time.');
  return { kind, status, trailKey, trailName: name, decidedAt: { value: decidedAt, type: 'TIMESTAMP' } };
}

/**
 * The status records to write when `trailKey` is featured: one per distinct
 * status name among that trail's nominations (sorted, so the order never
 * depends on the query's). Pass every nomination, not one per person: each
 * token is one device's, and a person's other devices are told only through
 * their own. Nominations sent before the app wrote a claim
 * token have none: they are counted in `withoutToken` and get nothing.
 */
export function nominationStatusNames(nominations, trailKey) {
  const names = new Set();
  let withoutToken = 0;
  for (const n of nominations ?? []) {
    if (n?.fields?.trailKey !== trailKey) continue;
    if (isContributionStatusName(n.statusName)) names.add(n.statusName);
    else withoutToken += 1;
  }
  return { names: [...names].sort(), withoutToken };
}

/**
 * When a status says the decision was made. Publishing again (Feature again,
 * Change note or length) keeps the first time if the record already says the
 * same thing (kind, status and trail), so a republish rewrites the same
 * record rather than a newer one.
 */
export function statusDecidedAt(existing, { kind, status, trailKey }, now) {
  const f = existing?.fields;
  if (f && f.kind === kind && f.status === status && f.trailKey === trailKey && Number.isFinite(f.decidedAt)) return f.decidedAt;
  return now;
}

/**
 * Whether a CloudKit error says the record type isn't in this environment's
 * schema (as `ContributionStatus` isn't in Production until it is deployed).
 * Read from the error's text, which is all CloudKit JS gives; unverified
 * against a live container, so anything else counts as a real failure.
 */
export function isUnknownRecordType(error) {
  const text = `${error?.reason ?? ''} ${error?.message ?? ''}`;
  return /did not find record type/i.test(text);
}

/**
 * What Unfeature's confirm offers after looking up the statuses to withdraw
 * (`error` is the lookup's, or null):
 * - `checked`: the count is known; Unfeature withdraws them;
 * - `none`: the type isn't in this environment's schema (Production before
 *   the deploy), so there is nothing to withdraw; Unfeature as before;
 * - `unchecked`: the lookup failed. Unfeaturing could leave statuses that no
 *   screen can withdraw, so only an explicit "Unfeature anyway" is offered,
 *   with that warning. (Not hidden altogether: if CloudKit words the
 *   unknown-type error differently, Production could otherwise not unfeature
 *   at all until the deploy.)
 */
export function unfeatureLookup(error) {
  if (!error) return 'checked';
  return isUnknownRecordType(error) ? 'none' : 'unchecked';
}

/** An error as a clause, without its own full stop. */
export function errorClause(error) {
  return describeError(error).replace(/\.$/, '');
}

/**
 * The Feature confirm's line about nominators. `canTell`: how many
 * nominations can be told (one per claim token, so one per device that sent
 * one, not one per person), or null when unknown.
 */
export function featureTellText(canTell) {
  if (canTell === null || canTell === undefined) {
    return 'Its nominations are told too: each one sent by a version of the app that can hear back shows Featured in My contributions on the device that sent it.';
  }
  if (canTell === 0) return 'None of its nominations can be told yet: they were sent before the app could hear back.';
  return `It also tells ${canTell} nomination${canTell === 1 ? '' : 's'}: each shows Featured in My contributions on the device that sent it, `
    + 'so someone who nominated it from two devices sees it on both.';
}

/** "3 nominations" / "1 nomination": statuses are counted per nomination (one per claim token), not per person. */
export function nominationCount(n) {
  return `${n} nomination${n === 1 ? '' : 's'}`;
}

/** The Unfeature confirm's line about the statuses it withdraws (`n` > 0). */
export function withdrawText(n) {
  return `It also withdraws the Featured status of ${nominationCount(n)} in My contributions, on every device that sent one. They go back to Sent.`;
}

/** After Unfeature: what was withdrawn, as a sentence, or '' for nothing. */
export function withdrawnText(w) {
  return w ? `Withdrew the Featured status of ${nominationCount(w)}.` : '';
}

/** After Unfeature withdrew some statuses and then failed: "Withdrew 1 of 3 nominations' statuses". */
export function partialWithdrawText(deleted, n) {
  return `Withdrew ${deleted} of ${n} nomination${n === 1 ? '\'s status' : 's\' statuses'}`;
}

/** History's summary of a contribution-status action: "3 nominations: Featured", "1 suggestion: Added". */
export function contributionCountText(kind, count) {
  if (kind === 'nomination') return nominationCount(count);
  if (kind === 'suggestion') return suggestionCount(count);
  return `${count} contribution${count === 1 ? '' : 's'}`;
}

/** What telling the nominators did (`featureTrailAndTell`'s `told`), as sentences after "Featured …". */
export function toldText(told) {
  const blocked = told.blocked
    ? ` ${told.blocked} couldn't be told: another record already has that name (a crafted nomination, most likely).` : '';
  if (told.error) {
    const done = told.planned
      ? `Told ${told.written} of ${told.planned} nominations; the rest failed: `
      : 'Couldn\'t tell its nominators: ';
    return `${done}${errorClause(told.error)}. To finish, open Featured, Change note or length, and Feature (Keep).${blocked}`;
  }
  if (!told.written) return blocked.trim();
  return `Told ${told.written} nomination${told.written === 1 ? '' : 's'}.${blocked}`;
}

/**
 * The status records Unfeature withdraws: this trail's, of this kind and
 * status, and only under a name the dashboard makes. A later kind on the
 * same trail (a suggestion that was added) is never touched.
 */
export function statusesToWithdraw(records, trailKey, kind = 'nomination', status = 'featured') {
  return (records ?? []).filter((r) => isContributionStatusName(r?.recordName) && r.fields?.trailKey === trailKey
    && r.fields?.kind === kind && r.fields?.status === status);
}

// MARK: - Trail suggestions (spec feat/trail-suggestions, PR 1)
//
// A walker who walked a path the trail packs don't have can suggest it from
// the app (a later PR). Each suggestion is a `TrailSuggestion` that only a
// Moderator can read: a name, an optional note, a few fact chips, the region
// and the walk's line (trimmed at both ends by the app, simplified, encoded
// as a Google polyline at precision 5). Here suggestions of the same path are
// grouped by their LINES (two walkers rarely name a path alike), checked
// against the caps, and accepted or declined. In this collect-only phase,
// Accept tells the walkers (a `ContributionStatus`, kind `suggestion`, status
// `added`) and publishes nothing else: no line or name is shown to anyone.
//
// A suggestion here carries `submitter`, a token ck.js gives each creator for
// this page load (`suggester-2`), and `statusName`, which ck.js makes from
// the claim token. Never the account, never the token.

/**
 * The size caps the app enforces before sending (spec criterion 1), checked
 * again here: a record over them was made by something other than the app.
 * `name` and `note` are in characters as a person counts them (grapheme
 * clusters, like Swift's `String.count`).
 */
export const SUGGESTION_CAPS = Object.freeze({ points: 2000, meters: 20_000, name: 80, note: 300 });
/**
 * One character can hold any number of combining marks, so a text is also
 * over its cap past 32 UTF-16 units a character (2,560 for a name, 9,600
 * for a note): room for 80 family emoji (11 units each), never a megabyte
 * in one "character" (critic run 5).
 */
export const UNITS_PER_CHARACTER = 32;

/** Whether `text` is over `max` characters, or over `max` x UNITS_PER_CHARACTER UTF-16 units. */
export function overCap(text, max) {
  const s = String(text ?? '');
  return s.length > max * UNITS_PER_CHARACTER || textLength(s, max) > max;
}
/**
 * The longest encoded line the page will decode, in characters. 2,000 points
 * need at most about 24,000 (12 per point in the worst case); anything longer
 * is over the caps whatever it holds, and isn't decoded at all.
 */
export const LINE_CHAR_LIMIT = 40_000;
/** Shorter than this is "very short": the app's own minimum for a suggestion is about 300 m (spec criterion 6). */
export const SHORT_SUGGESTION_M = 300;
/** Longer than this (and within the 20 km cap) is "very long": worth a second look on the map. */
export const LONG_SUGGESTION_M = 15_000;
/**
 * Two consecutive points further apart than this are a straight stretch:
 * a GPS gap drawn as a chord, or a genuinely straight path (a rail trail). The
 * app simplifies at 5 m, so a real path that bends keeps points closer.
 */
export const STRAIGHT_STRETCH_M = 500;
/**
 * The overlap rule for grouping duplicates: two suggestions are the same path
 * when at least OVERLAP_SHARE of the SHORTER line, sampled every
 * OVERLAP_STEP_M meters, lies within OVERLAP_TOLERANCE_M of the longer line.
 * 30 m is the "on a known trail" distance the app's detector uses (spec
 * criterion 5): GPS on a wooded path wanders 5-20 m. The shorter line decides,
 * so a walker who did half of a path is grouped with one who did all of it;
 * the direction walked doesn't matter. Two paths 50 m apart, or two that
 * only cross, stay apart. A group is built round its longest line (its
 * anchor), and each member must lie along the anchor itself, never only
 * along another member: a short walk on a stretch two paths share joins one
 * of them, never both into one.
 */
export const OVERLAP_TOLERANCE_M = 30;
export const OVERLAP_SHARE = 0.6;
export const OVERLAP_STEP_M = 25;
/**
 * The most work grouping may do in one go, counted in points projected,
 * samples made and distances measured (every one, however many pieces share
 * a grid cell): about 50 ns a unit in node, so about 2 s on the worst shapes
 * the critics built (2026-10-16). Past it, the rest are shown ungrouped,
 * flagged. A few hundred real suggestions in one town fit well within it.
 */
export const GROUPING_BUDGET = 40_000_000;
/**
 * The most index entries alive at once, for memory: about 100 MB (measured
 * at about 81 bytes an entry in node, critic run 4), reached before the work
 * budget. A 5 km walk is about 1,500 entries, so this is several hundred
 * walks indexed at once; past it, the rest are shown ungrouped.
 */
export const MAX_INDEX_ENTRIES = 1_200_000;
/** What building one index entry, or making one sample, costs in budget units (measured: each is about this many distance checks). */
export const INDEX_ENTRY_WORK = 10;
export const SAMPLE_WORK = 5;
/** The fact chips a suggestion may carry: Feature A's vocabulary, without `liked` (spec criterion 1). */
export const SUGGESTION_FACTS = Object.freeze(['dogs', 'stroller', 'wheelchair', 'surface']);
/**
 * Statuses one person can be told for one group: one per device that
 * suggested the path. Anyone can create suggestions with claim tokens of
 * their choosing, so without a cap one account could make Accept write
 * thousands of public statuses (as `TOKENS_PER_NOMINATOR` for nominations).
 */
export const TOKENS_PER_SUGGESTER = 5;

const EARTH_RADIUS_M = 6_371_008.8;
const rad = (deg) => (deg * Math.PI) / 180;

/**
 * Characters as a person counts them (grapheme clusters), where the platform
 * can tell; else code points. With `max`, counting stops past it (the answer
 * is then `max + 1`), so a crafted megabyte costs no more than `max` characters.
 */
export function textLength(text, max = Infinity) {
  const s = String(text ?? '');
  let n = 0;
  const units = typeof Intl !== 'undefined' && typeof Intl.Segmenter === 'function'
    ? new Intl.Segmenter('en', { granularity: 'grapheme' }).segment(s) : s;
  for (const _ of units) {
    n += 1;
    if (n > max) return n;
  }
  return n;
}

/**
 * The points of a Google encoded polyline (precision 5: 1e-5 degrees), or
 * null when the text isn't one: a character outside `?`..`~`, a value cut
 * off at the end, a value of more than six chunks (too long to be a
 * coordinate), or a point off the globe. An empty text is no points.
 * Suggestions are written by any signed-in iCloud user, so nothing about the
 * text is trusted. Arithmetic, not bit operators, so a long run can't wrap
 * round 32 bits into a plausible number. With `maxPoints`, it stops after
 * that many points (a text that holds more is then not checked further).
 */
export function decodePolyline(text, precision = 5, maxPoints = Infinity) {
  if (typeof text !== 'string') return null;
  const factor = 10 ** precision;
  const points = [];
  let i = 0;
  let lat = 0;
  let lng = 0;
  while (i < text.length) {
    const delta = [0, 0];
    for (let k = 0; k < 2; k += 1) {
      let result = 0;
      let shift = 0;
      let chunk;
      do {
        if (i >= text.length) return null;
        chunk = text.charCodeAt(i) - 63;
        i += 1;
        if (chunk < 0 || chunk > 63) return null;
        // Six 5-bit chunks hold any precision-5 coordinate (±360° is 3.6e7,
        // 7.2e7 zig-zagged, under 2^30). A seventh is not a coordinate, and
        // this also keeps every value finite: never NaN, never Infinity.
        if (shift >= 30) return null;
        result += (chunk & 0x1f) * 2 ** shift;
        shift += 5;
      } while (chunk >= 0x20);
      delta[k] = result % 2 === 1 ? -(result + 1) / 2 : result / 2;
    }
    lat += delta[0];
    lng += delta[1];
    const latitude = lat / factor;
    const longitude = lng / factor;
    if (Math.abs(latitude) > 90 || Math.abs(longitude) > 180) return null;
    points.push({ latitude, longitude });
    // Enough to know it is over a cap (and to draw it): the rest isn't read.
    if (points.length >= maxPoints) return points;
  }
  return points;
}

/** Great-circle distance between two points, in meters. */
export function distanceMeters(a, b) {
  const dLat = rad(b.latitude - a.latitude);
  const dLng = rad(b.longitude - a.longitude);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.latitude)) * Math.cos(rad(b.latitude)) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_RADIUS_M * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** A line's length along its points, in meters. */
export function lineLength(points) {
  let total = 0;
  for (let i = 1; i < (points?.length ?? 0); i += 1) total += distanceMeters(points[i - 1], points[i]);
  return total;
}

/** A line's length on the flat map round its first point (as grouping measures it), in meters. */
export function flatLength(points) {
  const xy = project(points, points[0].latitude, points[0].longitude);
  let total = 0;
  for (let i = 1; i < xy.length; i += 1) total += Math.hypot(xy[i].x - xy[i - 1].x, xy[i].y - xy[i - 1].y);
  return total;
}

/** The longest gap between two consecutive points, in meters. */
export function longestStretch(points) {
  let longest = 0;
  for (let i = 1; i < (points?.length ?? 0); i += 1) longest = Math.max(longest, distanceMeters(points[i - 1], points[i]));
  return longest;
}

/** Points as meters on a flat map around `lat0`, `lng0` (fine at the scale of a walk). */
function project(points, lat0, lng0) {
  const k = Math.cos(rad(lat0));
  return points.map((p) => ({ x: EARTH_RADIUS_M * rad(p.longitude - lng0) * k, y: EARTH_RADIUS_M * rad(p.latitude - lat0) }));
}

/** Points every `step` meters along a flat line, both ends included. */
function resample(xy, step) {
  const out = [xy[0]];
  let carried = 0;
  for (let i = 1; i < xy.length; i += 1) {
    const a = xy[i - 1];
    const b = xy[i];
    const len = Math.hypot(b.x - a.x, b.y - a.y);
    let at = step - carried;
    while (at <= len) {
      const t = at / len;
      out.push({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
      at += step;
    }
    carried = len - (at - step);
  }
  const last = xy[xy.length - 1];
  const prev = out[out.length - 1];
  if (prev.x !== last.x || prev.y !== last.y) out.push(last);
  return out;
}

function distanceToSegment(p, a, b) {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const len2 = dx * dx + dy * dy;
  const t = len2 === 0 ? 0 : Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2));
  return Math.hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy));
}

/**
 * A line laid out for "is this point within `tolerance` of it?": projected
 * around its own first point, cut into pieces no longer than the tolerance,
 * each piece filed in a grid of cells twice as wide as the tolerance under
 * every cell its box (grown by the tolerance) covers: at most 3 x 3 cells.
 * A point then checks only the pieces filed under its own cell. The index
 * grows with the line's length (a 20 km line is about 11,000 entries),
 * never with the area a long straight segment spans. `entries` says how many.
 */
const EMPTY = Object.freeze([]);

export function lineIndex(points, tolerance) {
  const lat0 = points[0].latitude;
  const lng0 = points[0].longitude;
  const xy = project(points, lat0, lng0);
  const pieces = [];
  for (let i = 1; i < xy.length; i += 1) {
    const a = xy[i - 1];
    const b = xy[i];
    const n = Math.max(1, Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / tolerance));
    for (let k = 0; k < n; k += 1) {
      pieces.push([{ x: a.x + ((b.x - a.x) * k) / n, y: a.y + ((b.y - a.y) * k) / n },
        { x: a.x + ((b.x - a.x) * (k + 1)) / n, y: a.y + ((b.y - a.y) * (k + 1)) / n }]);
    }
  }
  const cells = new Map();
  // Cells twice the tolerance wide: a piece's grown box (at most 3x the
  // tolerance across) then touches at most 3 x 3 cells, usually 2 x 2.
  const cell = (v) => Math.floor(v / (2 * tolerance));
  // A number, not a string: the lookup is the hot path. Cells within ±2^20
  // of the origin (31,000 km at 30 m) can't collide.
  const keyOf = (cx, cy) => (cx + 1_048_576) * 2_097_152 + (cy + 1_048_576);
  let entries = 0;
  pieces.forEach(([a, b], i) => {
    for (let cx = cell(Math.min(a.x, b.x) - tolerance); cx <= cell(Math.max(a.x, b.x) + tolerance); cx += 1) {
      for (let cy = cell(Math.min(a.y, b.y) - tolerance); cy <= cell(Math.max(a.y, b.y) + tolerance); cy += 1) {
        const key = keyOf(cx, cy);
        let list = cells.get(key);
        if (!list) { list = []; cells.set(key, list); }
        list.push(i);
        entries += 1;
      }
    }
  });
  return {
    lat0, lng0, entries,
    near(p, spend = () => {}) {
      const here = cells.get(keyOf(cell(p.x), cell(p.y))) ?? EMPTY;
      for (let k = 0; k < here.length; k += 1) {
        if (distanceToSegment(p, pieces[here[k]][0], pieces[here[k]][1]) <= tolerance) { spend(k + 1); return true; }
      }
      spend(here.length + 1);
      return false;
    },
  };
}

/**
 * A line's points every `step` meters along it (resampled on its own flat
 * map), as latitude and longitude: made once per line, then placed on any
 * other line's map point by point.
 */
export function samplesOf(points, step = OVERLAP_STEP_M) {
  const lat0 = points[0].latitude;
  const lng0 = points[0].longitude;
  const k = Math.cos(rad(lat0));
  const deg = 180 / Math.PI;
  return resample(project(points, lat0, lng0), step)
    .map((p) => ({ latitude: lat0 + (p.y / EARTH_RADIUS_M) * deg, longitude: lng0 + (p.x / (EARTH_RADIUS_M * k)) * deg }));
}

/**
 * Whether at least `share` of `samples` (`samplesOf` a line) lie within the
 * tolerance of the indexed line. Stops as soon as the answer is known either
 * way, so a pair that clearly differs costs little; each sample is placed on
 * the index's map only when it is reached.
 */
function sharesAtLeast(samples, index, share, spend = () => {}) {
  const k = Math.cos(rad(index.lat0));
  const need = Math.ceil(share * samples.length - 1e-9);
  let near = 0;
  for (let i = 0; i < samples.length; i += 1) {
    const p = samples[i];
    const xy = { x: EARTH_RADIUS_M * rad(p.longitude - index.lng0) * k, y: EARTH_RADIUS_M * rad(p.latitude - index.lat0) };
    if (index.near(xy, spend)) near += 1;
    if (near >= need) return true;
    if (near + (samples.length - i - 1) < need) return false;
  }
  return near >= need;
}

/**
 * The share (0-1) of line `a`, sampled every `step` meters, that lies within
 * `tolerance` meters of line `b`. Lines of fewer than two points share nothing.
 */
export function overlapShare(a, b, tolerance = OVERLAP_TOLERANCE_M, step = OVERLAP_STEP_M) {
  if (!Array.isArray(a) || !Array.isArray(b) || a.length < 2 || b.length < 2) return 0;
  const index = lineIndex(b, tolerance);
  const samples = resample(project(a, index.lat0, index.lng0), step);
  return samples.filter((p) => index.near(p)).length / samples.length;
}

/** A line's box in degrees, for a cheap "can these be near at all?" test. */
function boxOf(points) {
  let s = Infinity; let n = -Infinity; let w = Infinity; let e = -Infinity;
  for (const p of points) {
    s = Math.min(s, p.latitude); n = Math.max(n, p.latitude); w = Math.min(w, p.longitude); e = Math.max(e, p.longitude);
  }
  return { s, n, w, e };
}

function boxesMeet(A, B, tolerance) {
  const dLat = tolerance / 111_000;
  const dLng = tolerance / (111_000 * Math.max(0.01, Math.cos(rad((A.s + A.n) / 2))));
  return A.s - dLat <= B.n && B.s - dLat <= A.n && A.w - dLng <= B.e && B.w - dLng <= A.e;
}

/** The overlap rule (OVERLAP_TOLERANCE_M): the shorter line lies along the longer, walked any way round, in part or whole. */
export function sameLine(a, b) {
  if (!Array.isArray(a) || !Array.isArray(b) || a.length < 2 || b.length < 2) return false;
  if (!boxesMeet(boxOf(a), boxOf(b), OVERLAP_TOLERANCE_M)) return false;
  const [shorter, longer] = lineLength(a) <= lineLength(b) ? [a, b] : [b, a];
  return sharesAtLeast(samplesOf(shorter), lineIndex(longer, OVERLAP_TOLERANCE_M), OVERLAP_SHARE);
}

/**
 * One suggestion as the dashboard sees it: its text trimmed, its line
 * decoded, its length measured here (never the record's say-so), its facts
 * (only the vocabulary's), and what is wrong with it:
 * - `problems`: why its line can't be the one accepted (unreadable, over the
 *   point or length cap);
 * - `warnings`: what to check (very short, very long, a straight stretch,
 *   name or note over the caps, no name, no region, the record's own counts
 *   disagreeing with its line).
 */
export function suggestionOf(record) {
  const f = record?.fields ?? {};
  const name = typeof f.name === 'string' ? f.name.trim() : '';
  const note = typeof f.note === 'string' ? f.note.trim() : '';
  const region = typeof f.region === 'string' && /^[a-z]{2}$/.test(f.region) ? f.region : '';
  const tooLong = typeof f.line === 'string' && f.line.length > LINE_CHAR_LIMIT;
  // At most one point over the cap is read: a crafted 40,000-character line
  // holds 20,000 points, and only 'over 2,000' matters.
  const points = tooLong ? null : decodePolyline(f.line, 5, SUGGESTION_CAPS.points + 1);
  const line = points && points.length >= 2 ? points : null;
  const lengthMeters = line ? lineLength(line) : 0;
  const stretch = line ? longestStretch(line) : 0;
  const facts = {};
  for (const fact of SUGGESTION_FACTS) if (knownValue(fact, f[fact])) facts[fact] = f[fact];
  const problems = [];
  const warnings = [];
  if (!line) problems.push(tooLong ? 'lineTooLong' : 'unreadable');
  else {
    if (line.length > SUGGESTION_CAPS.points) problems.push('points');
    // Measured on the globe and, as grouping sees it, on the flat map round
    // its first point: a line across the 180th meridian is a few meters on
    // the globe and 40,000 km on the map. Either over the cap is over it.
    if (lengthMeters > SUGGESTION_CAPS.meters || flatLength(line) > SUGGESTION_CAPS.meters * 1.02) problems.push('meters');
    if (lengthMeters < SHORT_SUGGESTION_M) warnings.push('short');
    else if (lengthMeters > LONG_SUGGESTION_M && lengthMeters <= SUGGESTION_CAPS.meters) warnings.push('long');
    if (stretch > STRAIGHT_STRETCH_M) warnings.push('straight');
    const claimedLength = f.lengthMeters;
    // Past the cap only "more than 2,000" is known, so a count says something different only if it is within it.
    const countOff = line.length > SUGGESTION_CAPS.points ? !(f.pointCount > SUGGESTION_CAPS.points) : f.pointCount !== line.length;
    if (countOff || !Number.isFinite(claimedLength)
        || Math.abs(claimedLength - lengthMeters) > Math.max(50, lengthMeters * 0.1)) warnings.push('mismatch');
  }
  if (!name) warnings.push('noName');
  else if (overCap(name, SUGGESTION_CAPS.name)) warnings.push('name');
  if (overCap(note, SUGGESTION_CAPS.note)) warnings.push('note');
  if (!region) warnings.push('region');
  return {
    recordName: record.recordName,
    created: Number.isFinite(record.created) ? record.created : 0,
    submitter: typeof record.submitter === 'string' && record.submitter ? record.submitter : null,
    statusName: isContributionStatusName(record.statusName) ? record.statusName : null,
    name, note, region, facts, line,
    pointCount: line ? line.length : 0,
    lengthMeters,
    longestStretch: stretch,
    problems,
    warnings,
  };
}

/** What a warning or problem code means, in words for the card. */
export function suggestionIssueText(code, s = {}) {
  switch (code) {
    case 'unreadable': return 'Its line can\'t be read (not an encoded polyline of at least two points).';
    case 'lineTooLong': return `Its line is over ${LINE_CHAR_LIMIT.toLocaleString('en-US')} characters, so it is over the caps and wasn't read.`;
    case 'points': return `Over the caps: more than ${SUGGESTION_CAPS.points.toLocaleString('en-US')} points.`;
    case 'meters': return `Over the caps: ${formatDistance(s.lengthMeters)} long (at most ${formatDistance(SUGGESTION_CAPS.meters)}).`;
    case 'short': return `Very short: ${Math.round(s.lengthMeters ?? 0)} m. A path this short is often a sidewalk or a stub the map leaves out on purpose.`;
    case 'long': return `Very long: ${formatDistance(s.lengthMeters)}. Check it is one path, not a walk along several.`;
    case 'straight': return `A straight stretch of ${Math.round(s.longestStretch ?? 0)} m with no points: a GPS gap drawn as a line, or a genuinely straight path. Check it on the map.`;
    case 'mismatch': return 'The record\'s own point count or length disagrees with its line (the page uses the line).';
    case 'noName': return 'No name.';
    case 'name': return `Over the caps: the name is over ${SUGGESTION_CAPS.name} characters.`;
    case 'note': return `Over the caps: the note is over ${SUGGESTION_CAPS.note} characters.`;
    case 'region': return 'No usable region.';
    default: return String(code);
  }
}

/**
 * The latest decision about each suggestion, by record name, from the
 * `accepted` / `declined` actions (targetType `suggestion`), each listing the
 * record names it decided in its snapshot.
 */
export function suggestionDecisions(actions) {
  const out = new Map();
  for (const a of actions ?? []) {
    const f = a?.fields ?? {};
    if (f.targetType !== 'suggestion' || (f.action !== 'accepted' && f.action !== 'declined')) continue;
    let names = [];
    let named = '';
    try {
      const snap = JSON.parse(f.snapshot ?? '{}');
      if (Array.isArray(snap.recordNames)) names = snap.recordNames.filter((n) => typeof n === 'string');
      if (typeof snap.name === 'string') named = snap.name;
    } catch { /* an unreadable snapshot decides nothing */ }
    for (const name of names) {
      const prev = out.get(name);
      if (!prev || a.created > prev.at) out.set(name, { action: f.action, at: a.created, name: named });
    }
  }
  return out;
}

/**
 * Suggestions grouped by line overlap round an anchor (below), with each
 * one's decision. A suggestion is decided by an action newer than itself; a
 * group is `waiting` while any member isn't decided, else `accepted` if any
 * member was, else `declined`. Suggestions whose line can't be read or is
 * over the caps are each their own group. A group carries:
 * - `name`: the name most of its members gave (ties: the first given), and
 *   `names`, every name with how many gave it;
 * - `line`: the member whose line would be accepted: the longest within the
 *   caps (ties: the oldest), or null when none is;
 * - `walkers`: distinct submitters; `facts`: each fact's answers, counted once
 *   per walker (their newest); `notes`, newest first.
 * - `acceptedName`: the name it was last accepted as ('' if never);
 * - `ungrouped`: true when the work budget ran out before it was compared.
 * `meter`, if given, is filled with the work done (`spent`, `indexes`,
 * `entries`), for tests.
 * Waiting groups first (most walkers, then newest), then the rest, newest first.
 */
export function groupSuggestions(records, actions = [], budget = GROUPING_BUDGET, maxEntries = MAX_INDEX_ENTRIES, meter = {}) {
  const decisions = suggestionDecisions(actions);
  const items = (records ?? []).filter((r) => r && typeof r.recordName === 'string').map((r) => {
    const s = suggestionOf(r);
    const d = decisions.get(s.recordName);
    const current = d && d.at > s.created;
    return {
      ...s,
      decision: current ? d.action : null,
      decidedAt: current ? d.at : null,
      acceptedAs: current && d.action === 'accepted' ? d.name : '',
    };
  });
  // Each group is built round one line, its anchor: the longest line within
  // the caps that no earlier anchor took. Longest first, each suggestion
  // joins the first anchor its line lies along (`sameLine`: the shorter, so
  // it, decides), and only an anchor: never through another member, so a
  // short line on a stretch two paths share can't join those two paths. A
  // line that can't be read or is over the caps is a group of its own and is
  // never compared, which also bounds the work one crafted record can cost.
  const usable = items.filter((s) => s.line && !s.problems.length).sort((a, b) => b.lengthMeters - a.lengthMeters || a.created - b.created);
  // A hard ceiling on the work, whatever the records say (anyone can create
  // them): points projected, samples checked and index entries built. Past it,
  // the rest are shown as groups of their own, marked `ungrouped`.
  // Every line here is within the caps on the flat map too, so one index is
  // at most about 2,700 pieces and one comparison about 820 samples: no
  // single step can blow far past a ceiling before it is checked.
  let spent = 0;
  let entries = 0;
  const spend = (n) => { spent += n; meter.spent = spent; };
  const outOfBudget = () => spent > budget || entries > maxEntries;
  const anchors = [];
  const ungrouped = [];
  for (const s of usable) {
    if (outOfBudget()) { ungrouped.push(s); continue; }
    const box = boxOf(s.line);
    let stopped = false;
    let samples = null;
    const home = anchors.find((g) => {
      if (!boxesMeet(g.box, box, OVERLAP_TOLERANCE_M)) return false;
      if (outOfBudget()) { stopped = true; return false; }
      // Built only when a line first comes near it.
      if (!g.index) {
        g.index = lineIndex(g.members[0].line, OVERLAP_TOLERANCE_M);
        entries += g.index.entries;
        meter.indexes = (meter.indexes ?? 0) + 1;
        meter.entries = entries;
        spend(g.index.entries * INDEX_ENTRY_WORK);
      }
      if (!samples) {
        samples = samplesOf(s.line);
        spend(samples.length * SAMPLE_WORK);
      }
      return sharesAtLeast(samples, g.index, OVERLAP_SHARE, spend);
    });
    if (home) home.members.push(s);
    // Not compared with every anchor it might match: shown ungrouped, not as a path of its own.
    else if (stopped) ungrouped.push(s);
    else anchors.push({ box, index: null, members: [s] });
  }
  const loners = items.filter((s) => !s.line || s.problems.length).map((s) => ({ members: [s] }));
  const groups = [...anchors, ...loners].map((g) => describeGroup(g.members.sort((a, b) => a.created - b.created)))
    .concat(ungrouped.map((s) => ({ ...describeGroup([s]), ungrouped: true })));
  return groups.sort((a, b) => Number(b.state === 'waiting') - Number(a.state === 'waiting')
    || (a.state === 'waiting' ? b.walkers - a.walkers : 0) || b.latestAt - a.latestAt);
}

function describeGroup(members) {
  const pending = members.filter((m) => !m.decision);
  const state = pending.length ? 'waiting' : members.some((m) => m.decision === 'accepted') ? 'accepted' : 'declined';
  const votes = new Map();
  for (const m of members) {
    if (!m.name) continue;
    const key = m.name.toLowerCase();
    const v = votes.get(key) ?? { name: m.name, count: 0, first: m.created };
    v.count += 1;
    votes.set(key, v);
  }
  const names = [...votes.values()].sort((a, b) => b.count - a.count || a.first - b.first);
  const usable = members.filter((m) => m.line && !m.problems.length);
  const line = usable.reduce((best, m) => (!best || m.lengthMeters > best.lengthMeters ? m : best), null);
  const walkers = new Set(members.map((m) => m.submitter ?? `record:${m.recordName}`)).size;
  // The name it was last accepted as, if any member was.
  const lastAccepted = members.filter((m) => m.acceptedAs).sort((a, b) => b.decidedAt - a.decidedAt)[0];
  // Each walker's newest answer per fact.
  const newestFirst = [...members].sort((a, b) => b.created - a.created);
  const facts = {};
  for (const fact of SUGGESTION_FACTS) {
    const seen = new Set();
    const counts = {};
    for (const m of newestFirst) {
      const who = m.submitter ?? `record:${m.recordName}`;
      if (!m.facts[fact] || seen.has(who)) continue;
      seen.add(who);
      counts[m.facts[fact]] = (counts[m.facts[fact]] ?? 0) + 1;
    }
    if (Object.keys(counts).length) facts[fact] = counts;
  }
  return {
    id: members[0].recordName,
    members,
    pending: pending.length,
    state,
    name: names[0]?.name ?? '',
    names: names.map((v) => ({ name: v.name, count: v.count })),
    acceptedName: lastAccepted?.acceptedAs ?? '',
    line,
    walkers,
    facts,
    notes: newestFirst.filter((m) => m.note).map((m) => ({ note: m.note, at: m.created })),
    latestAt: Math.max(...members.map((m) => m.created)),
  };
}

/**
 * The status names Accept writes for a group: one per distinct claim token
 * among ALL its members (pending or decided before: each is a device that
 * sent this path), newest first, at most TOKENS_PER_SUGGESTER distinct
 * tokens (devices) per walker.
 * `withoutToken`: members with none (nothing to write); `capped`: members
 * left out by the cap. Sorted, so the order never depends on the query's.
 */
export function suggestionStatusNames(members, limit = TOKENS_PER_SUGGESTER) {
  const names = new Set();
  const perWalker = new Map();
  let withoutToken = 0;
  let capped = 0;
  for (const m of [...(members ?? [])].sort((a, b) => b.created - a.created)) {
    if (!isContributionStatusName(m?.statusName)) { withoutToken += 1; continue; }
    // A token already counted is the same device again: it uses no more of the walker's allowance.
    if (names.has(m.statusName)) continue;
    if (m.submitter) {
      const n = perWalker.get(m.submitter) ?? 0;
      if (n >= limit) { capped += 1; continue; }
      perWalker.set(m.submitter, n + 1);
    }
    names.add(m.statusName);
  }
  return { names: [...names].sort(), withoutToken, capped };
}

/**
 * What Accept records: the name as Joe accepted it (trimmed, 1-80
 * characters; he may edit what the walkers wrote), the member whose line is
 * accepted (re-checked against the caps here, whatever the page passed), and
 * every member's record name, so each leaves the queue. The snapshot holds
 * the name, region, length, point count and record names: never a claim
 * token, a status name or who sent it.
 */
export function acceptPlan(group, name) {
  const accepted = String(name ?? '').trim();
  if (!accepted) throw new Error('An accepted suggestion needs a name.');
  if (overCap(accepted, SUGGESTION_CAPS.name)) throw new Error(`A trail name is at most ${SUGGESTION_CAPS.name} characters.`);
  const line = group?.line;
  if (!line || !line.line || line.problems?.length || line.pointCount > SUGGESTION_CAPS.points
      || !(line.lengthMeters <= SUGGESTION_CAPS.meters)) {
    throw new Error('None of these suggestions has a line within the caps, so none can be accepted.');
  }
  const recordNames = (group.members ?? []).map((m) => m.recordName);
  return {
    name: accepted,
    recordName: line.recordName,
    recordNames,
    snapshot: {
      name: accepted, region: line.region, lengthMeters: Math.round(line.lengthMeters), pointCount: line.pointCount,
      recordName: line.recordName, recordNames, count: recordNames.length,
    },
  };
}

/** What Decline records: every member's record name and the name shown. Nobody is told: there is no negative status. */
export function declinePlan(group) {
  const recordNames = (group?.members ?? []).map((m) => m.recordName);
  if (!recordNames.length) throw new Error('Nothing to decline.');
  // The name shown, unless it is over the caps (only something other than the app writes one): History keeps no more.
  const name = overCap(group.name, SUGGESTION_CAPS.name) ? '' : (group.name ?? '');
  return { recordName: group.line?.recordName ?? recordNames[0], recordNames, snapshot: { name, recordNames, count: recordNames.length } };
}

/** "1 suggestion" / "3 suggestions". */
export function suggestionCount(n) {
  return `${n} suggestion${n === 1 ? '' : 's'}`;
}

/** The Accept confirm's line about who is told (`n` from `suggestionStatusNames`). */
export function acceptTellText({ names, withoutToken, capped }) {
  const n = names.length;
  const told = n
    ? `It tells ${suggestionCount(n)}: each shows Added in My contributions on the device that sent it.`
    : 'None of these can be told: none carries a claim token.';
  const left = [withoutToken ? `${withoutToken} without a token` : '', capped ? `${capped} over the ${TOKENS_PER_SUGGESTER}-per-walker limit` : '']
    .filter(Boolean).join(', ');
  return left ? `${told} Not told: ${left}.` : told;
}

/** What telling the walkers did after Accept, as sentences (the suggestion twin of `toldText`). */
export function suggestionToldText(told) {
  const blocked = told.blocked
    ? ` ${told.blocked} couldn't be told: another record already has that name (a crafted suggestion, most likely).` : '';
  if (told.error) {
    const done = told.planned
      ? `Told ${told.written} of ${told.planned} suggestions; the rest failed: `
      : 'Couldn\'t tell the walkers: ';
    return `${done}${errorClause(told.error)}. To finish, show Accepted and Accept it again.${blocked}`;
  }
  if (!told.written) return blocked.trim();
  return `Told ${suggestionCount(told.written)}.${blocked}`;
}

/** History's line for a suggestion action: "Lake Path · 3 suggestions", or the count deleted on request. */
export function suggestionHistoryText(f) {
  try {
    const s = JSON.parse(f?.snapshot ?? '{}');
    const count = Number.isInteger(s.count) ? s.count : (f?.reportCount ?? 0);
    if (f?.targetType === 'trailSuggestions') return `${suggestionCount(count)} deleted at the walker's request`;
    return [s.name, suggestionCount(count)].filter(Boolean).join(' · ');
  } catch {
    return '';
  }
}

/** An OpenStreetMap editor link at a point (zoom 18), or null. Built only from the two numbers. */
export function osmEditLink(latitude, longitude) {
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
  if (Math.abs(latitude) > 90 || Math.abs(longitude) > 180) return null;
  return `https://www.openstreetmap.org/edit#map=18/${latitude.toFixed(5)}/${longitude.toFixed(5)}`;
}

function xmlText(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', '\'': '&apos;' }[c]))
    // Characters XML 1.0 can't hold at all.
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g, '');
}

/**
 * A GPX 1.1 file of one line, made on the page (no network): the track is
 * named `name`, and holds the points at the line's own precision (5
 * decimals). Nothing else: no times, no walker, no token.
 */
export function gpxDocument(name, points) {
  if (!Array.isArray(points) || points.length < 2) throw new Error('A GPX track needs a line of at least two points.');
  const title = xmlText(name || 'Trail suggestion');
  const pts = points.map((p) => `      <trkpt lat="${p.latitude.toFixed(5)}" lon="${p.longitude.toFixed(5)}"/>`).join('\n');
  return '<?xml version="1.0" encoding="UTF-8"?>\n'
    + '<gpx version="1.1" creator="Wockett Staff" xmlns="http://www.topografix.com/GPX/1/1">\n'
    + `  <metadata><name>${title}</name></metadata>\n`
    + `  <trk>\n    <name>${title}</name>\n    <trkseg>\n${pts}\n    </trkseg>\n  </trk>\n</gpx>\n`;
}

/** "wockett-suggestion-lake-path.gpx": letters and digits only, so no name can make a path. */
export function gpxFileName(name) {
  const slug = String(name ?? '').normalize('NFKD').replace(/[^\x00-\x7f]/g, '').toLowerCase()
    .replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40).replace(/-+$/, '');
  return `wockett-suggestion${slug ? `-${slug}` : ''}.gpx`;
}
