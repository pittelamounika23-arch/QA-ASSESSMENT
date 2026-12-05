# QA Assessment Report: Algohire QA Engineer

> **Status of this draft.** Parts 1 and 7 are complete. Part 5 is complete and was run on PostgreSQL 16. Sections marked **[YOU RUN THIS]** need your own testing in a browser or Postman; I have left the plan, heuristics and pre-filled hypotheses, but **no invented results**. Replace every `______` with what you observe, and delete this box.

Environment (fill in): browser ______, OS ______, device ______, date/time ______, site used: automationintesting.online / local restful-booker-platform.

## Part 1: Product brief

**Users and goals**
| User | Main goals |
|---|---|
| Guest (leisure traveller) | Browse rooms, check price and availability, book quickly, get confirmation |
| Guest with a question | Contact the owner (late check-in, parking, accessibility) and get an answer |
| Owner / admin | Manage rooms (add, edit price, images), see and edit bookings, read and answer messages, avoid double booking |
| Support or ops person (assumed) | Fix wrong bookings, handle cancellations and refunds |
| Programme / platform team (Algohire context) | Trust that reports and data match what the screen shows |

**Core flows**
1. Browse: home page, room list, room details, price per night.
2. Book: pick room, pick dates on calendar, enter name, email, phone, submit, confirmation, dates become blocked.
3. Contact: fill form (name, email, phone, subject, message), submit, success message, appears in admin inbox.
4. Admin: log in, then Rooms (create / edit / delete), Report / calendar (bookings), Messages (read / delete), log out.

**Top 5 risks (ranked)**
1. **Double booking / overlapping stays.** The guest arrives to no room; direct revenue and reputation loss. (SQL audit A5 shows this exact defect.)
2. **Wrong money: price, deposit, duplicate charge.** Guest overcharged or owner underpaid. (SQL A6, A8, A9.)
3. **Admin access control.** Unauthenticated access to bookings or personal data is a privacy breach.
4. **Admin changes not reaching the public site** (price, room deleted, booking cancelled): guests see stale prices or unavailable rooms.
5. **Weak validation (dates, email, phone, lengths).** Bad data enters the DB and breaks reports, as the audit showed (reversed dates, invalid email).

**Assumptions:** payment is simulated; one admin account; dates are nights, checkout day is free; email is not actually sent; data resets regularly.
**Questions for the owner:** Is checkout day bookable by a new guest? What are the name, phone and message length rules? Should cancelled bookings free dates? Is a deposit required, and who sets depositpaid? Can a room with bookings be deleted? What is the expected response time to messages? Is the admin area single-user?

## Part 2: Exploratory sessions **[YOU RUN THIS]**
Run each for 45-60 minutes and fill the table with what you really saw.

| | Session 1: Admin | Session 2: Public booking + DevTools | Session 3: Contact + states |
|---|---|---|---|
| Charter | Explore the admin area to discover whether room/booking/message changes behave correctly and reach the public site | Explore the booking flow with DevTools Network open to discover whether screen, request and response agree | Explore the contact form and error/empty states to discover how the product handles bad input and failure |
| Heuristic | State-based thinking + CRUD tour | SFDIPOT (Data, Interfaces, Time) + boundary analysis | Boundary + error-guessing, "back button" tour |
| Ideas to try | Create room with price 0/negative/blank; delete a room with a booking; edit price then check public page; cancel a booking and check calendar; unread counts | Compare room price on screen vs JSON; select 1 night, same-day, reversed dates; book same room twice; double click; resize window; read booking payload for fields the UI hides | Empty form, max lengths, emoji, HTML in text; go offline mid-submit; refresh after submit; keyboard-only |
| Saw / surprised | ______ | ______ | ______ |
| Bugs / questions raised | ______ | ______ | ______ |
| Covered / skipped (and why) | ______ | ______ | ______ |

## Part 4: API findings **[YOU RUN THIS: collection in `api/collection.json`]**

**Authentication notes to verify (record the real status/body for each):**
| Claim to test | Request | Observed |
|---|---|---|
| Valid login returns a token | POST /auth with the credentials in the API docs | ______ |
| Wrong password: status code and body | POST /auth wrong pwd (request A1) | ______ (check whether it is 200 or 4xx) |
| PUT/PATCH/DELETE with no credentials | A3, A6 | ______ (docs say 403) |
| Token in Cookie vs Basic auth header | 04 vs A5 | ______ |
| Garbage token | A4 | ______ |
| Token on a public GET | A7 | ______ |

**Doc mismatch candidates to confirm or discard** (compare with `/apidoc/index.html`, paste request + response as evidence; only report what you actually reproduce):
1. Status code on DELETE (docs vs actual).
2. Response when auth fails (HTTP status vs body).
3. Validation: does POST /booking accept reversed dates, negative price, wrong types (C1, C2, C4)? Docs imply a valid schema.
4. Accept header handling (D1), `/ping` status code (D2), 404 vs 405 vs 500 for malformed ids (B5).

**Website vs API (E1):** do one booking in the UI, copy the request from DevTools, replay it in Postman, then vary it (reversed dates, short/long names). Report what the API accepts that the UI blocks.

## Part 6: Bug reports

| ID | Kind | Title | Sev / Pri | Status |
|---|---|---|---|---|
| BUG-DATA-01 | Data problem | Guest charged twice for one booking | Critical / P0 | **Complete, evidence from SQL** |
| BUG-DATA-02 | Data problem | Room 1 double booked: bookings 1 and 2 overlap on 12-14 Mar | Critical / P0 | Complete (below) |
| BUG-DATA-03 | Data problem | Bookings with checkout on or before checkin (3, 4) | High / P1 | Complete (below) |
| BUG-API-01 | API | Reversed dates accepted by POST /booking? | High / P1 | **[YOU RUN]** request C1 |
| BUG-API-02 | API / doc mismatch | DELETE or auth-failure status differs from docs? | Medium / P2 | **[YOU RUN]** requests 06, A1 |
| BUG-UI-01..04 | from your Sessions 1-3 | state change / admin-to-public / website-vs-API / accessibility | ______ | **[YOU RUN]** |

**BUG-DATA-01** (Data problem). *Environment:* PostgreSQL 16.15, dataset from the brief, now = 2026-03-01. *Steps:* run `SELECT booking_id, amount, status, paid_at, COUNT(*) FROM payments WHERE status='captured' GROUP BY 1,2,3,4 HAVING COUNT(*)>1;` *Actual:* booking 2 has payments 2 and 3, both 7500 captured at 2026-02-03 11:31; booking total is 7500, so 15000 was taken. *Expected:* one captured charge per attempt; captured total never above totalprice (payment integrity). *Severity:* Critical, real money taken wrongly. *Priority:* P0, refund and fix now. *Likely cause:* double click or retry with no idempotency key. *Evidence:* `sql/queries.sql`, audit A8 and A9.

**BUG-DATA-02** (Data problem). Query: audit A5. Actual: room 1 booked 10-14 Mar (booking 1) and 12-15 Mar (booking 2), both confirmed. Expected: no overlap in one room (a guest can't have a room that is occupied). Severity Critical: two guests, one room. Priority P0. Cause: no availability check or race condition. Fix: exclusion constraint (in the SQL file).

**BUG-DATA-03** (Data problem). Query: audit A1. Booking 3 has checkin 2026-03-05, checkout 2026-03-03 (negative nights, price 8000); booking 4 has zero nights. Expected: checkout later than checkin. Severity High, corrupts revenue and availability reports; Priority P1. Fix: `CHECK (checkout > checkin)`, server-side validation.

*(Write BUG-API and BUG-UI reports in the same format, each with: title, environment, steps, actual, expected + source, severity/priority + reason, evidence file named after the ID, e.g. `evidence/BUG-API-01.png`.)*

## Part 7: Test strategy

**Pyramid for this product** (a small CRUD app where most risk is rules and data):
- **Unit (~50%)**: date/overlap logic, price calculation, validators. Fast, finds the cause. This is where double booking should really be caught.
- **API (~30%)**: booking rules, auth, validation, status codes, schema. Quick, stable, no UI flakiness; best value for this product.
- **UI end-to-end (~10%)**: only the 5-8 critical journeys (book, contact, admin login, admin edits visible on public site). Slow and brittle, so keep few.
- **Manual exploratory (~10%)**: usability, accessibility, odd states, cross-layer disagreement; things scripts don't think of.

**Smoke suite (<5 min, every deploy):** home page loads with rooms; admin login; create booking via API and see it in admin; contact message arrives; /ping.
**Regression suite (nightly):** all booking-rule and validation tests (dates, overlap, boundaries), auth and permission matrix, admin CRUD and admin-to-public propagation, duplicate-submit tests, UI-vs-API consistency.
**Release checklist:** smoke green; regression green; no open P0/P1; DB migrations reviewed with constraints; manual pass on mobile + one other browser; accessibility keyboard pass; rollback plan; monitor errors for 30 minutes after release.

**Test data and flakiness in a shared, resetting environment:** each test creates its own data with a unique prefix (e.g. `qa_<timestamp>`), uses far-future dates picked randomly to avoid collisions with other testers, and cleans up after itself; never depend on pre-existing rows; read credentials from env vars; keep request volume low. For flakiness: wait for conditions not time, use stable locators (`data-testid`/roles), retry only the idempotent setup step (never assertions), quarantine a flaky test with a ticket and a deadline, and fall back to a local restful-booker-platform in Docker when the shared one is down.

**3 quality measures first:** (1) Escaped defects per release (bugs found in production vs before): shows if testing finds the right things. (2) Booking data integrity violations found by nightly SQL checks (e.g. the audit queries): directly tracks the biggest risk. (3) Regression suite pass rate and flaky rate: tells if the safety net can be trusted.

**5 improvements (prioritised)**
| # | Problem | Change | Effort | Value |
|---|---|---|---|---|
| 1 | Overlapping / double bookings in DB | Exclusion constraint + atomic check in a transaction | M | Very high |
| 2 | Duplicate charges | Idempotency keys + disable button after click | M | Very high |
| 3 | Bad data (dates, email, price) reaches DB | Server-side validation + CHECK/FK constraints from the audit | S | High |
| 4 | Admin-to-public staleness, silent failures | API contract tests + UI-vs-API consistency checks in CI | M | High |
| 5 | No data monitoring | Nightly job running the audit queries, alert on any row | S | High |
