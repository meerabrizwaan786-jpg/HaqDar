// A tiny in-memory Firestore, enough to run the business logic in tests.
'use strict';
const clone = (x) => structuredClone(x);
class Fake {
  constructor() { this.data = {}; this.queue = Promise.resolve(); }
  collection(name) {
    const store = (this.data[name] ||= new Map());
    const snap = (id) => ({ id, exists: store.has(id), data: () => (store.has(id) ? clone(store.get(id)) : undefined) });
    const check = (v) => { for (const [k, x] of Object.entries(v)) if (x === undefined) throw new Error(`undefined value in ${name}.${k}`); return clone(v); };
    const query = (filters) => ({
      where: (f, op, v) => { if (op !== '==') throw new Error('only =='); return query([...filters, [f, v]]); },
      get: async () => ({ docs: [...store.keys()].filter((k) => filters.every(([f, v]) => store.get(k)[f] === v)).map(snap) }),
    });
    return { ...query([]), doc: (id) => ({
      id, get: async () => snap(id), set: async (v) => { store.set(id, check(v)); },
      update: async (v) => { if (!store.has(id)) throw new Error(`no ${name}/${id}`); store.set(id, { ...store.get(id), ...check(v) }); },
      delete: async () => { store.delete(id); },
    }) };
  }
  /** One transaction at a time, because Firestore also never lets two of them overlap on the same records. */
  runTransaction(fn) {
    const run = this.queue.then(() => this.oneTransaction(fn));
    this.queue = run.catch(() => {});
    return run;
  }
  async oneTransaction(fn) {
    const writes = [];
    const r = await fn({ get: (ref) => { if (writes.length) throw new Error('read after write'); return ref.get(); },
      set: (ref, v) => writes.push(() => ref.set(v)), update: (ref, v) => writes.push(() => ref.update(v)) });
    for (const w of writes) await w();
    return r;
  }
  all(name) { return [...(this.data[name] || new Map()).values()]; }
  get(name, id) { return this.data[name].get(id); }
}
module.exports = { Fake };
