import assert from 'node:assert/strict';
globalThis.window = { supabase: { createClient: () => ({}) } };
let storage = new Map();
globalThis.localStorage = {
  setItem: (k,v) => storage.set(k,v), getItem: k => storage.get(k)
};
const db = await import('./db.js');
const row = { id: 7, read: true, starred: true };
db.persistReadState([row]);
db.persistStarredState([row]);
const first = [{id:7}];
db.applyLocalState(first);
assert.deepEqual(first, [row]);
storage = new Map();
db.applyLocalState(first);
assert.deepEqual(first, [{id:7, read:false, starred:false}]);
assert.match(db.freshness([{ts:1}], 90000000), /逾 24/);
assert.doesNotMatch(db.freshness([{ts:1},{ts:90000000}],90000000), /逾 24/);
assert.equal(db.freshness([]), '無新聞時間');
