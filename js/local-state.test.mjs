import assert from 'node:assert/strict';
globalThis.window = { supabase: { createClient: () => ({}) } };
let storage = new Map();
globalThis.localStorage = {
  setItem: (k,v) => storage.set(k,v), getItem: k => storage.get(k)
};
const db = await import('./db.js');
const row = { id: 7, read: true, starred: true };
db.persistReadState([row.id]);
db.persistStarredState(row.id, true);
const first = [{id:7}];
db.applyLocalState(first);
assert.deepEqual(first, [row]);
storage = new Map();
db.applyLocalState(first);
assert.deepEqual(first, [{id:7, read:false, starred:false}]);
assert.match(db.freshness([{ts:1}], 90000000), /逾 24/);
assert.doesNotMatch(db.freshness([{ts:1},{ts:90000000}],90000000), /逾 24/);
assert.equal(db.freshness([]), '無新聞時間');

// Two stale views must never write back each other's unedited articles.
storage.set("ns-star-ids", "[3]");
storage.set("ns-read-ids", "[3]");
const a = [{id:1}, {id:2}, {id:3}, {id:4}];
const b = structuredClone(a);
db.applyLocalState(a);
db.applyLocalState(b);
assert.equal(a[2].starred, true);
db.persistStarredState(a[0].id, true);
db.persistStarredState(b[1].id, true);
db.persistReadState([a[0].id]);
db.persistReadState([b[1].id, b[2].id]);
db.persistStarredState(b[2].id, false);
db.applyLocalState(a);
assert.deepEqual(a.map(x => x.starred), [true,true,false,false]);
assert.deepEqual(a.map(x => x.read), [true,true,true,false]);
assert.equal(db.isReadingKey("ns-star-ids:2"), true);
assert.equal(db.isReadingKey(null), true);
assert.equal(db.isReadingKey("theme"), false);
