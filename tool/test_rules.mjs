// Lightweight Firebase RTDB rules simulator + regression tests.
// Run: node tool/test_rules.mjs   (no npm install needed)
// It evaluates the expressions in firebase/database.rules.json against a fake
// database, with cascading (OR) semantics like Realtime Database.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const RULES = JSON.parse(
  fs.readFileSync(path.join(here, '..', 'firebase', 'database.rules.json'), 'utf8'),
).rules;

class Snap {
  constructor(v) { this.v = v === undefined ? null : v; }
  child(k) { return new Snap(this.v && typeof this.v === 'object' ? this.v[k] : null); }
  val() { return this.v; }
  exists() { return this.v !== null; }
}

const getAt = (tree, segs) => segs.reduce((n, s) => (n && typeof n === 'object' ? n[s] : undefined), tree);
function setAt(tree, segs, value) {
  const out = structuredClone(tree);
  if (segs.length === 0) return value;
  let n = out;
  for (let i = 0; i < segs.length - 1; i++) {
    if (n[segs[i]] === undefined || n[segs[i]] === null) n[segs[i]] = {};
    n = n[segs[i]];
  }
  if (value === null) delete n[segs[segs.length - 1]];
  else n[segs[segs.length - 1]] = value;
  return out;
}

function evaluate(kind, db, segs, auth, newValue, extra = {}) {
  const after = kind === 'write' ? setAt(db, segs, newValue) : db;
  let node = RULES;
  const vars = {};
  const levels = [];
  if (node['.' + kind] !== undefined) levels.push({ rule: node['.' + kind], depth: 0, vars: {} });
  for (let i = 0; i < segs.length; i++) {
    let next = node[segs[i]];
    if (next === undefined) {
      const wild = Object.keys(node).find((k) => k.startsWith('$'));
      if (!wild) break;
      next = node[wild];
      vars[wild] = segs[i];
    }
    node = next;
    if (typeof node['.' + kind] === 'string') levels.push({ rule: node['.' + kind], depth: i + 1, vars: { ...vars } });
  }
  for (const lv of levels) {
    if (lv.rule === false) continue;
    if (lv.rule === true) return true;
    const names = Object.keys(lv.vars);
    const fn = new Function('auth', 'root', 'data', 'newData', 'now', 'query', ...names, `return (${lv.rule});`);
    const sub = segs.slice(0, lv.depth);
    try {
      const r = fn(
        auth, new Snap(db), new Snap(getAt(db, sub)), new Snap(getAt(after, sub)),
        extra.now ?? Date.now(), extra.query ?? {}, ...names.map((n) => lv.vars[n]),
      );
      if (r === true) return true;
    } catch { /* rule error == deny */ }
  }
  return false;
}

const DAY = 86400000;
const now = Date.now();
const base = () => ({
  admins: { admin1: true },
  vendors: {
    vA: { plan: 'plan_4m', isActive: true, expiresAt: now + 30 * DAY },
    vB: { plan: 'plan_4m', isActive: true, expiresAt: now + 30 * DAY },
  },
  users: {
    vA: { role: 'vendor', vendorId: 'vA', active: true },
    vB: { role: 'vendor', vendorId: 'vB', active: true },
    sA: { role: 'staff', vendorId: 'vA', refId: 's1', active: true },
    cA1: { role: 'customer', vendorId: 'vA', refId: 'c1', active: true },
    cA2: { role: 'customer', vendorId: 'vA', refId: 'c2', active: true },
    cB1: { role: 'customer', vendorId: 'vB', refId: 'x1', active: true },
  },
  customers: { vA: { c1: { name: 'one' }, c2: { name: 'two' } } },
  deliveries: { vA: { '2026-12-18': { d1: { customerId: 'c1' }, d2: { customerId: 'c2' } } } },
  customerDeliveries: { vA: { c1: { '2026-12-18': { d1: { customerId: 'c1' } } }, c2: { '2026-12-18': { d2: { customerId: 'c2' } } } } },
  orders: { vA: { o1: { customerId: 'c1' }, o2: { customerId: 'c2' } } },
  bills: { vA: { b1: { customerId: 'c1' }, b2: { customerId: 'c2' } } },
});

let pass = 0, fail = 0;
function t(name, expected, kind, p, uid, value, extra) {
  const db = extra?.db ?? base();
  const auth = uid ? { uid } : null;
  const got = evaluate(kind, db, p.split('/'), auth, value ?? null, extra);
  if (got === expected) pass++;
  else { fail++; console.log(`FAIL  ${name}\n      expected ${expected ? 'ALLOW' : 'DENY'} but got ${got ? 'ALLOW' : 'DENY'}  (${kind} /${p} as ${uid})`); }
}
const ALLOW = true, DENY = false;

// ---- BUG-01 users/$uid
t('customer cannot promote self to staff', DENY, 'write', 'users/cA1', 'cA1', { role: 'staff', vendorId: 'vA', refId: 'c1', active: true });
t('customer cannot switch to another vendor', DENY, 'write', 'users/cA1', 'cA1', { role: 'customer', vendorId: 'vB', refId: 'c1', active: true });
t('customer cannot change refId', DENY, 'write', 'users/cA1', 'cA1', { role: 'customer', vendorId: 'vA', refId: 'c2', active: true });
t('deactivated customer cannot re-activate self', DENY, 'write', 'users/cA1/active', 'cA1', true, { db: (() => { const d = base(); d.users.cA1.active = false; return d; })() });
t('staff cannot become vendor', DENY, 'write', 'users/sA', 'sA', { role: 'vendor', vendorId: 'sA', active: true });
t('new vendor can self-register profile', ALLOW, 'write', 'users/vNew', 'vNew', { role: 'vendor', vendorId: 'vNew', active: true });
t('new user cannot self-register as admin', DENY, 'write', 'users/zz', 'zz', { role: 'admin', vendorId: 'zz', active: true });
t('new user cannot self-register as staff of vA', DENY, 'write', 'users/zz', 'zz', { role: 'staff', vendorId: 'vA', active: true });
t('vendor can create staff profile', ALLOW, 'write', 'users/newStaff', 'vA', { role: 'staff', vendorId: 'vA', refId: 's2', active: true });
t('vendor can create customer profile', ALLOW, 'write', 'users/newCust', 'vA', { role: 'customer', vendorId: 'vA', refId: 'c9', active: true });
t('vendor cannot create profile for another plant', DENY, 'write', 'users/newCust', 'vA', { role: 'customer', vendorId: 'vB', refId: 'c9', active: true });
t('vendor cannot create admin profile', DENY, 'write', 'users/newAdm', 'vA', { role: 'admin', vendorId: 'vA', active: true });
t('customer cannot create profiles for others', DENY, 'write', 'users/newCust', 'cA1', { role: 'customer', vendorId: 'vA', refId: 'c9', active: true });
t('staff can create a customer profile', ALLOW, 'write', 'users/newCust', 'sA', { role: 'customer', vendorId: 'vA', refId: 'c9', active: true });
t('staff cannot create a staff profile', DENY, 'write', 'users/newStaff', 'sA', { role: 'staff', vendorId: 'vA', refId: 's9', active: true });
t('vendor can deactivate own customer', ALLOW, 'write', 'users/cA1', 'vA', { role: 'customer', vendorId: 'vA', refId: 'c1', active: false });
t('vendor cannot change role of own user', DENY, 'write', 'users/cA1', 'vA', { role: 'staff', vendorId: 'vA', refId: 'c1', active: true });
t('vendor can delete own customer profile', ALLOW, 'write', 'users/cA1', 'vA', null);
t('admin can write any profile', ALLOW, 'write', 'users/cA1', 'admin1', { role: 'staff', vendorId: 'vA', active: true });

// ---- BUG-02 cross-plant takeover
t('vendor B cannot overwrite plant A customer profile', DENY, 'write', 'users/cA1', 'vB', { role: 'customer', vendorId: 'vB', refId: 'c1', active: true });
t('vendor B cannot read plant A customer profile', DENY, 'read', 'users/cA1', 'vB');
t('vendor B CAN read a non-existing profile (null)', ALLOW, 'read', 'users/nobody', 'vB');
t('vendor A can read own customer profile', ALLOW, 'read', 'users/cA1', 'vA');
t('staff of A can read customer profile of A', ALLOW, 'read', 'users/cA1', 'sA');
t('staff of A cannot read vendor profile', DENY, 'read', 'users/vA', 'sA');
t('customer cannot read another customer profile', DENY, 'read', 'users/cA2', 'cA1');
t('user can read own profile', ALLOW, 'read', 'users/cA1', 'cA1');
t('staff of A can update customer profile of A', ALLOW, 'write', 'users/cA1', 'sA', { role: 'customer', vendorId: 'vA', refId: 'c1', active: false });
t('staff of A cannot steal customer into other vendor', DENY, 'write', 'users/cA1', 'sA', { role: 'customer', vendorId: 'vB', refId: 'c1', active: true });

// ---- BUG-03 vendors/$vendorId
const trial = (over = {}) => ({ plan: 'trial', isActive: true, expiresAt: now + 30 * DAY, ...over });
t('new vendor can create 30-day trial', ALLOW, 'write', 'vendors/vNew', 'vNew', trial());
t('new vendor cannot create plan_12m', DENY, 'write', 'vendors/vNew', 'vNew', trial({ plan: 'plan_12m' }));
t('new vendor cannot set forever expiry', DENY, 'write', 'vendors/vNew', 'vNew', trial({ expiresAt: 9999999999999 }));
t('new vendor cannot set expiresAt 0', DENY, 'write', 'vendors/vNew', 'vNew', trial({ expiresAt: 0 }));
t('new vendor cannot create an inactive vendor record', DENY, 'write', 'vendors/vNew', 'vNew', trial({ isActive: false }));
t('customer cannot create a vendor record', DENY, 'write', 'vendors/cA1', 'cA1', trial());
t('staff cannot create a vendor record', DENY, 'write', 'vendors/sA', 'sA', trial());
t('vendor cannot extend own plan', DENY, 'write', 'vendors/vA', 'vA', { plan: 'plan_12m', isActive: true, expiresAt: now + 999 * DAY });
t('vendor can edit own profile fields', ALLOW, 'write', 'vendors/vA', 'vA', { plan: 'plan_4m', isActive: true, expiresAt: base().vendors.vA.expiresAt, upiId: 'x@upi' });
t('admin can set any plan', ALLOW, 'write', 'vendors/vA', 'admin1', { plan: 'plan_12m', isActive: true, expiresAt: now + 999 * DAY });

// ---- BUG-04 deliveries / mirror
t('customer cannot read all deliveries', DENY, 'read', 'deliveries/vA', 'cA1');
t('customer cannot read deliveries of one day', DENY, 'read', 'deliveries/vA/2026-12-18', 'cA1');
t('staff can read deliveries', ALLOW, 'read', 'deliveries/vA', 'sA');
t('vendor can read deliveries', ALLOW, 'read', 'deliveries/vA', 'vA');
t('customer reads own mirror', ALLOW, 'read', 'customerDeliveries/vA/c1', 'cA1');
t('customer cannot read other customer mirror', DENY, 'read', 'customerDeliveries/vA/c2', 'cA1');
t('customer cannot read whole mirror', DENY, 'read', 'customerDeliveries/vA', 'cA1');
t('other plant customer cannot read mirror', DENY, 'read', 'customerDeliveries/vA/c1', 'cB1');
t('vendor can read a customer mirror', ALLOW, 'read', 'customerDeliveries/vA/c1', 'vA');
t('customer cannot write mirror', DENY, 'write', 'customerDeliveries/vA/c1/2026-12-18/dX', 'cA1', { customerId: 'c1' });
t('staff can write mirror', ALLOW, 'write', 'customerDeliveries/vA/c1/2026-12-18/dX', 'sA', { customerId: 'c1' });
t('vendor can write delivery', ALLOW, 'write', 'deliveries/vA/2026-12-18/dX', 'vA', { customerId: 'c1' });
t('customer cannot write delivery', DENY, 'write', 'deliveries/vA/2026-12-18/dX', 'cA1', { customerId: 'c1' });
t('vendor B cannot write delivery of A', DENY, 'write', 'deliveries/vA/2026-12-18/dX', 'vB', { customerId: 'c1' });
t('expired vendor blocks customer mirror read', DENY, 'read', 'customerDeliveries/vA/c1', 'cA1', null, { db: (() => { const d = base(); d.vendors.vA.expiresAt = now - DAY; return d; })() });

// ---- BUG-04 orders & bills
t('customer can place own order', ALLOW, 'write', 'orders/vA/oNew', 'cA1', { customerId: 'c1' });
t('customer of plant B cannot inject order into A', DENY, 'write', 'orders/vA/oNew', 'cB1', { customerId: 'x1' });
t('customer cannot place order for other customer', DENY, 'write', 'orders/vA/oNew', 'cA1', { customerId: 'c2' });
t('customer cannot edit existing order', DENY, 'write', 'orders/vA/o1', 'cA1', { customerId: 'c1', status: 'delivered' });
t('customer reads own order', ALLOW, 'read', 'orders/vA/o1', 'cA1');
t('customer cannot read other order', DENY, 'read', 'orders/vA/o2', 'cA1');
t('plant B customer cannot read A order', DENY, 'read', 'orders/vA/o1', 'cB1');
t('deactivated customer cannot read own order', DENY, 'read', 'orders/vA/o1', 'cA1', null, { db: (() => { const d = base(); d.users.cA1.active = false; return d; })() });
t('staff can write orders', ALLOW, 'write', 'orders/vA/o1', 'sA', { customerId: 'c1', status: 'delivered' });
t('customer reads own bill', ALLOW, 'read', 'bills/vA/b1', 'cA1');
t('customer cannot read other bill', DENY, 'read', 'bills/vA/b2', 'cA1');
t('plant B customer cannot read A bill', DENY, 'read', 'bills/vA/b1', 'cB1');
t('customer cannot write bills', DENY, 'write', 'bills/vA/b1', 'cA1', { customerId: 'c1', status: 'paid' });

// ---- BUG-11 (rules) customers
t('staff cannot delete a customer', DENY, 'write', 'customers/vA/c1', 'sA', null);
t('staff can add/edit a customer', ALLOW, 'write', 'customers/vA/c1', 'sA', { name: 'edited' });
t('vendor can delete a customer', ALLOW, 'write', 'customers/vA/c1', 'vA', null);
t('customer cannot write customers', DENY, 'write', 'customers/vA/c1', 'cA1', { name: 'x' });
t('vendor B cannot touch plant A customers', DENY, 'write', 'customers/vA/c1', 'vB', { name: 'x' });

// ---- BUG-17 Master Admin cascade delete paths
t('admin can read staff/vA before cascade delete', ALLOW, 'read', 'staff/vA', 'admin1');
t('admin can read customers/vA before cascade delete', ALLOW, 'read', 'customers/vA', 'admin1');
t('admin can read deliveries/vA before cascade delete', ALLOW, 'read', 'deliveries/vA', 'admin1');
t('admin can read orders/vA before cascade delete', ALLOW, 'read', 'orders/vA', 'admin1');
t('admin can read bills/vA before cascade delete', ALLOW, 'read', 'bills/vA', 'admin1');
for (const tree of ['vendors', 'products', 'groups', 'staff', 'deliveries', 'expenses', 'maintenance', 'vehicleLoads']) {
  t(`admin can delete direct subtree ${tree}/vA`, ALLOW, 'write', `${tree}/vA`, 'admin1', null);
}
t('admin cannot delete customers/vA directly (child rule only)', DENY, 'write', 'customers/vA', 'admin1', null);
t('admin can delete customers/vA/c1', ALLOW, 'write', 'customers/vA/c1', 'admin1', null);
t('admin can delete customerDeliveries/vA/c1', ALLOW, 'write', 'customerDeliveries/vA/c1', 'admin1', null);
t('admin can delete orders/vA/o1', ALLOW, 'write', 'orders/vA/o1', 'admin1', null);
t('admin can delete bills/vA/b1', ALLOW, 'write', 'bills/vA/b1', 'admin1', null);
t('admin can delete linked users/sA', ALLOW, 'write', 'users/sA', 'admin1', null);
t('admin can delete usedPhones/919876543210', ALLOW, 'write', 'usedPhones/919876543210', 'admin1', null);

// ---- 7a: trial-phone claims are tied to the claimant's uid and own phone ----
const withVendorPhone = () => {
  const d = base();
  d.vendors.vA.phone = '+919876543210';
  return d;
};
const withClaim = (value) => {
  const d = withVendorPhone();
  d.usedPhones = { '919876543210': value };
  return d;
};
t('vendor claims their own phone with their own uid', ALLOW, 'write', 'usedPhones/919876543210', 'vA', 'vA', { db: withVendorPhone() });
t('claim with the old value true is rejected', DENY, 'write', 'usedPhones/919876543210', 'vA', true, { db: withVendorPhone() });
t("claim with someone else's uid is rejected", DENY, 'write', 'usedPhones/919876543210', 'vA', 'vB', { db: withVendorPhone() });
t("claim of a phone that is not the vendor's own is rejected", DENY, 'write', 'usedPhones/919000000009', 'vA', 'vA', { db: withVendorPhone() });
t('claim without a vendor record is rejected', DENY, 'write', 'usedPhones/919876543210', 'vNew', 'vNew', { db: withVendorPhone() });
t('a customer cannot claim an arbitrary phone', DENY, 'write', 'usedPhones/919000000002', 'cA1', 'cA1', { db: withVendorPhone() });
t('claimant can release their own claim (signup rollback)', ALLOW, 'write', 'usedPhones/919876543210', 'vA', null, { db: withClaim('vA') });
t("another user cannot release someone else's claim", DENY, 'write', 'usedPhones/919876543210', 'vB', null, { db: withClaim('vA') });
t('an existing claim cannot be taken over', DENY, 'write', 'usedPhones/919876543210', 'vB', 'vB', { db: withClaim('vA') });
t('claimant cannot rewrite the value to another uid', DENY, 'write', 'usedPhones/919876543210', 'vA', 'vB', { db: withClaim('vA') });
t('old claims (true) can only be released by an admin', DENY, 'write', 'usedPhones/919876543210', 'vA', null, { db: withClaim(true) });
t('admin can release an old claim (true)', ALLOW, 'write', 'usedPhones/919876543210', 'admin1', null, { db: withClaim(true) });
t('admin can claim any phone (admin-created vendors)', ALLOW, 'write', 'usedPhones/919000000003', 'admin1', 'admin1', { db: withVendorPhone() });

console.log(`\nRules tests: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
