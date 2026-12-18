// One-time migration for V9-A (BUG-04): copies every existing delivery into the
// per-customer mirror  customerDeliveries/{vendorId}/{customerId}/{dateKey}/{id}
// so Customers can still see their OLD deliveries after the new rules are live.
//
// Setup (on your PC, once):
//   1. Firebase Console -> Project settings -> Service accounts -> "Generate new
//      private key" -> save as service-account.json (NEVER commit this file).
//   2. npm install firebase-admin        (in any empty folder, or in this repo's tool/ folder)
//   3. Dry run first:
//        node tool/backfill_customer_deliveries.mjs --key service-account.json --db-url https://<project>-default-rtdb.firebaseio.com --dry-run
//   4. Real run (same command without --dry-run). It is safe to run twice.
import fs from 'node:fs';
import { pathToFileURL } from 'node:url';

/** Pure function: deliveries tree -> multi-path update map (exported for tests). */
export function buildMirrorUpdates(deliveriesTree) {
  const updates = {};
  let skipped = 0;
  for (const [vendorId, days] of Object.entries(deliveriesTree ?? {})) {
    if (!days || typeof days !== 'object') continue;
    for (const [dateKey, items] of Object.entries(days)) {
      if (!items || typeof items !== 'object') continue;
      for (const [id, d] of Object.entries(items)) {
        const customerId = d && typeof d === 'object' ? String(d.customerId ?? '').trim() : '';
        if (!customerId || /[.#$\[\]\/]/.test(customerId)) { skipped++; continue; }
        updates[`customerDeliveries/${vendorId}/${customerId}/${dateKey}/${id}`] = d;
      }
    }
  }
  return { updates, skipped };
}

async function main() {
  const args = process.argv.slice(2);
  const arg = (n) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : undefined; };
  const key = arg('--key');
  const dbUrl = arg('--db-url');
  const dry = args.includes('--dry-run');
  if (!key || !dbUrl) {
    console.error('Usage: node backfill_customer_deliveries.mjs --key service-account.json --db-url <rtdb url> [--dry-run]');
    process.exit(2);
  }
  const { default: admin } = await import('firebase-admin');
  admin.initializeApp({ credential: admin.credential.cert(JSON.parse(fs.readFileSync(key, 'utf8'))), databaseURL: dbUrl });
  const db = admin.database();
  const tree = (await db.ref('deliveries').get()).val();
  const { updates, skipped } = buildMirrorUpdates(tree);
  const paths = Object.keys(updates);
  console.log(`Deliveries to mirror: ${paths.length}  (skipped without valid customerId: ${skipped})`);
  if (dry) { console.log('Dry run - nothing written.'); process.exit(0); }
  const CHUNK = 500;
  for (let i = 0; i < paths.length; i += CHUNK) {
    const part = {};
    for (const p of paths.slice(i, i + CHUNK)) part[p] = updates[p];
    await db.ref().update(part);
    console.log(`Written ${Math.min(i + CHUNK, paths.length)} / ${paths.length}`);
  }
  console.log('Done.');
  process.exit(0);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
