# Supabase relational runtime

`20261019_runtime.sql` is a privileged, transactional migration for the existing
Indonesian relational schema. It has **not been applied to the hosted project**.
The available tools do not provide privileged Supabase SQL access. A project
owner must review and execute the complete file in Supabase Dashboard > SQL
Editor. Browser cloud writes cannot work until this step succeeds.

Do not run `schema.sql` again as a prerequisite: its legacy seed statements can
overwrite business configuration. This migration adds `profiles.status` (active
value `aktif`), `app_data` extensions, catalog keys, order versions, user state,
upload metadata and a private bucket. It never imports local/demo orders or
rewrites historical business rows. The card catalog is explicitly upgraded once
to pricing version 2; other existing prices are preserved. Existing photographs
remain application assets (including `assets/product-kartu-nama.png`).

## Deployment

1. Back up the database and inspect the live table definitions. Required business
   columns follow `schema.sql`; the migration checks key columns and aborts on a
   different schema. A partially applied installation may need additional
   reviewed, additive column/default repairs. SQL failure rolls back the entire
   migration; do not execute isolated sections to bypass a failure.
2. Run `20261019_runtime.sql` as the database owner, including its final `commit`.
3. Check Auth > Users for `adminSP@gmail.com`. Only an existing Auth user with that
   email receives the initial admin role. No password is stored or reset by SQL.
   Invalid login credentials still require an Auth password reset.
4. If that account is absent, create it through the trusted Auth dashboard first.
   Then run the following privileged SQL, or rerun the migration. New signups are
   always customers, even when their name/email/metadata claims administrator.

```sql
update public.profiles set role = 'admin', status = 'aktif'
where id in (select id from auth.users where lower(email) = 'adminsp@gmail.com');
```

5. Configure real manual payment destinations before enabling them. No imaginary
   gateway account, stock balance, paid order or testimonial is seeded. Use the
   project's public anon key in the browser; never ship a service-role key.
6. Reload the app and sign in again. Verify both customer and staff workflows.

## Transport Contract

All RPCs use Supabase Auth's `auth.uid()` and the active `profiles.role`:

| RPC | Arguments | Result |
| --- | --- | --- |
| `solo_get_state` | none | JSON object mapping runtime keys to values |
| `solo_put_state` | `p_key text`, `p_value jsonb` | refreshed state object |
| `solo_update_profile` | `p_changes jsonb` | own updated profile |
| `solo_record_material_usage` | `p_stock_id text`, `p_order_id text`, `p_qty integer` | usage record |
| `solo_submit_testimonial` | `p_order_id text`, `p_rating integer`, `p_comment text` | hidden review pending moderation |

State keys retain the exact UI names: `solo_percetakan_products`,
`solo_percetakan_customer_orders`, `solo_percetakan_cart`,
`solo_percetakan_favorites`, `solo_percetakan_notifications`,
`solo_percetakan_payment_gateways`, `solo_percetakan_testimonials`,
`solo_percetakan_stock`, `solo_percetakan_material_usage`,
`solo_percetakan_reports`, `solo_percetakan_demo_users`,
`solo_percetakan_admin_users`, and `solo_sidebar_collapsed`.
`demo_users` is a historical UI key only, not a separate datastore. Orders use
`solo_percetakan_customer_orders`; the old `demo_orders` key is rejected.

Anonymous readers receive public catalog, configured gateway information and
visible reviews. Customers additionally receive their own orders, cart,
favorites, notifications and sidebar setting. Operators see orders and
stock/usage; administrators also see users, report archives and moderation data.
Unauthorized keys are omitted. Gateway secrets are never returned.

Order arrays are merge submissions: omission never deletes an existing order.
Send complete order objects from the last returned state, including `version`.
Unchanged objects are skipped; stale modified objects fail. IDs are UI order
codes (maximum 30 characters); relational IDs remain UUIDs. New orders calculate
all line prices, total, zero discount and a 50% rounded-up DP on the server.
Client `paidAmount` and calculated prices are ignored on creation. Existing
totals, item designs, ownership, timestamps and history are immutable.

Card pricing uses material rates 1500/1800/2000/2500 and finishing 0/200/300.
Custom width/height must each be 3 through 20 cm. Per-piece price is
`ceil(material * max(1, width * height / 49.5) + finishing)`.
Cart validation rejects old card entries without `pricingVersion: 2`.

Customer payment submission creates a pending `pembayaran` child with the server
DP or remaining balance. Only administrators can confirm/reject it. Confirmation
retains its original upload and amount. Cash confirmation is administrator-only
and pickup-only. Production requires the confirmed DP; shipping/receipt/completion
require full confirmed payment. Cancellation is limited to unpaid pending orders.
No refund workflow is implemented. Dedicated stock usage locks order and stock,
deducts inventory and inserts `pemakaian_bahan` in one transaction.

Catalog, stock, gateways and testimonial moderation accept administrator state
writes. Report creation accepts the UI monthly `period` (`YYYY-MM`) and calculates
confirmed revenue from relational payments. Material usage and customer reviews
must use dedicated RPCs. Account provisioning, deletion, password recovery and
role/status administration require Auth dashboard/trusted SQL; bulk writes to
`demo_users`/`admin_users` are deliberately rejected. The transport must surface
that restriction rather than reporting a successful save.

Omitted products are deactivated rather than deleted; existing order details
retain their product names and foreign keys. Deactivated products disappear from
the catalog and cannot be purchased. Submitting them again reactivates them.
Testimonial deletion is explicitly rejected with SQLSTATE `42501`; use
`Disembunyikan` moderation to hide a review while retaining its audit history.
Account role/status state writes also fail explicitly with `42501`.

Profile edits allow only `full_name`, `phone`, `address`, and `preferences`.
Email/password changes use Supabase Auth. Browser profile table access is SELECT
only; the migration removes legacy permissive business policies and column
grants. Legacy order/payment triggers are replaced atomically by RPC validation.
Other trusted database clients/service-role jobs must enforce the same workflow
or use these RPCs; privileged database owners remain trusted.

## Upload Protocol

Upload to bucket `solo-private` with a fresh path `<auth.uid()>/<random-name>`.
Then insert into `solo_uploads` the columns `id`, `owner_id`, `name`, `path`,
`type`, `size`; **path has no bucket prefix**. Use the returned metadata UUID as
item `fileId` or `paymentEvidenceId`/`paymentProof`. Files must exist in Storage
and belong to the order customer. Storage accepts PDF, PNG, JPEG, GIF, WebP, BMP,
TIFF, AI (`application/postscript`), and CDR (`application/vnd.corel-draw`) up to
10 MiB (10,485,760 bytes). Metadata enforces the same MIME/size limits on new rows;
older metadata is preserved when rerunning the migration.
Metadata cannot be updated/deleted by browser clients. Evidence objects cannot be
overwritten/deleted. Own-folder reads and admin reads are allowed; obtain signed
URLs using the authenticated Storage API. Operators cannot read other users'
private files. Cleanup of unused uploads requires trusted administration.

## Isolated SQL Verification

The test uses the table definitions in `schema.sql`, minimal Auth/Storage stubs,
and PGlite's real embedded PostgreSQL engine. It starts with `profiles.status`
missing and executes the migration twice. It does not contact Supabase. Only the
`pgcrypto` extension declaration is removed in the test; PostgreSQL's built-in
`gen_random_uuid()` is used.

```powershell
$env:PGLITE_MODULE_PATH = 'C:\absolute\node_modules\@electric-sql\pglite\dist\index.js'
node tests/runtime-sql.test.mjs
```

The tests check role escalation, direct payment writes, price tampering, custom
card prices, cross-user order/upload access, payment confirmation, production
gates, cancellation, shipping and inventory underflow. They do not replace live
Supabase Auth/Storage integration tests, concurrent-session testing, or review of
the actual hosted schema and pre-existing third-party functions/policies.

Verified locally with PGlite 0.5.10: the migration, idempotent rerun, complete
customer/admin payment lifecycle, profile/preferences, report calculation,
catalog editing, stock deduction and all included access-denial checks pass.
An additional rerun preserves the edited catalog and completed business rows.
