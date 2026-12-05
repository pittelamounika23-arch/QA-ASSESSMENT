-- Algohire QA assessment - Part 5. PostgreSQL 16. 'Now' = 2026-03-01 00:00.
-- Load setup.sql (the dataset from the brief) first. Every output below was produced by running the query.

-- ===== Q1 Rooms with confirmed-booking count and value =====
-- Why: LEFT JOIN keeps rooms with no bookings; status filter is case-insensitive because booking 8 is stored as 'Confirmed' (see audit A4). Note: bookings 3 and 4 have invalid dates but are still 'confirmed' so they are counted; see audit A1.
SELECT r.id, r.room_number, r.room_type, COUNT(b.id) AS confirmed_bookings, COALESCE(SUM(b.totalprice),0) AS total_booked_value
FROM rooms r LEFT JOIN bookings b ON b.room_id=r.id AND LOWER(b.status)='confirmed'
GROUP BY r.id, r.room_number, r.room_type ORDER BY r.id;
-- Output:
--    id | room_number | room_type | confirmed_bookings | total_booked_value 
--   ----+-------------+-----------+--------------------+--------------------
--     1 | 101         | Single    |                  2 |              17500
--     2 | 102         | Double    |                  3 |              28000
--     3 | 103         | Twin      |                  1 |               3800
--     4 | 201         | Family    |                  2 |              40500
--     5 | 202         | Suite     |                  0 |                  0
--     6 | 101         | Double    |                  1 |               4000
--     7 | 203         | Single    |                  0 |                  0
--   (7 rows)

-- ===== Q2 Guests with more than one booking =====
-- Why: GROUP BY guest then HAVING COUNT(*)>1. Counts guest rows (ids 1,2,6); guest 4 is a duplicate of guest 1 (same email, different case), so by person Rahul Verma really has 3 bookings (second query).
SELECT g.id, g.firstname, g.lastname, COUNT(*) AS bookings
FROM guests g JOIN bookings b ON b.guest_id=g.id
GROUP BY g.id, g.firstname, g.lastname HAVING COUNT(*)>1 ORDER BY g.id;
SELECT LOWER(g.email) AS email, COUNT(*) AS bookings, array_agg(DISTINCT g.id) AS guest_ids
FROM guests g JOIN bookings b ON b.guest_id=g.id GROUP BY LOWER(g.email) HAVING COUNT(*)>1;
-- Output:
--    id | firstname | lastname | bookings 
--   ----+-----------+----------+----------
--     1 | Rahul     | Verma    |        2
--     2 | Meera     | Nair     |        2
--     6 | Daniel    | Joseph   |        2
--   (3 rows)
--   
--              email           | bookings | guest_ids 
--   ---------------------------+----------+-----------
--    daniel.joseph@example.com |        2 | {6}
--    meera.nair@example.com    |        2 | {2}
--    rahul.verma@example.com   |        3 | {1,4}
--   (3 rows)

-- ===== Q3 Rooms free every night 2026-03-12 and 2026-03-13 =====
-- Why: Stay [checkin, checkout) overlaps the window [12 Mar, 14 Mar) when checkin < 14 Mar AND checkout > 12 Mar; strict < / > means a guest leaving on the 12th frees the room. Cancelled bookings ignored. Rooms 5 (NULL price) and 7 (price 0) are 'free' but not sellable until their price is fixed.
SELECT r.id, r.room_number, r.room_type FROM rooms r
WHERE NOT EXISTS (SELECT 1 FROM bookings b WHERE b.room_id=r.id AND LOWER(b.status)<>'cancelled'
  AND b.checkin < DATE '2026-03-14' AND b.checkout > DATE '2026-03-12')
ORDER BY r.id;
-- Output:
--    id | room_number | room_type 
--   ----+-------------+-----------
--     2 | 102         | Double
--     3 | 103         | Twin
--     4 | 201         | Family
--     5 | 202         | Suite
--     7 | 203         | Single
--   (5 rows)

-- ===== Q4 Nights booked per room in March 2026 =====
-- Why: Clips each stay to [1 Mar, 1 Apr) with LEAST/GREATEST; GREATEST(0,..) neutralises the reversed-date booking 3. The CASE is essential: in PostgreSQL LEAST/GREATEST ignore NULLs, so a room with no bookings would wrongly get 31 nights without it. Overlapping bookings on room 1 (A5) are double counted on 12-13 Mar.
SELECT r.id, r.room_number,
  COALESCE(SUM(CASE WHEN b.id IS NULL THEN 0
       ELSE GREATEST(0, LEAST(b.checkout, DATE '2026-04-01') - GREATEST(b.checkin, DATE '2026-03-01')) END),0) AS march_nights
FROM rooms r LEFT JOIN bookings b ON b.room_id=r.id AND LOWER(b.status)='confirmed'
  AND b.checkin < DATE '2026-04-01' AND b.checkout > DATE '2026-03-01'
GROUP BY r.id, r.room_number ORDER BY r.id;
-- Output:
--    id | room_number | march_nights 
--   ----+-------------+--------------
--     1 | 101         |            7
--     2 | 102         |            3
--     3 | 103         |            0
--     4 | 201         |            3
--     5 | 202         |            0
--     6 | 101         |            1
--     7 | 203         |            0
--   (7 rows)

-- ===== 2. DATA AUDIT =====

-- ---- A1 Checkout on/before check-in (bookings 3, 4)
-- Likely application bug: Date validation missing in API/UI (or only checked client-side; or form swaps fields).
-- Preventing constraint: ALTER TABLE bookings ADD CONSTRAINT chk_dates CHECK (checkout > checkin);
SELECT id, room_id, checkin, checkout, totalprice FROM bookings WHERE checkout <= checkin;
-- Output:
--    id | room_id |  checkin   |  checkout  | totalprice 
--   ----+---------+------------+------------+------------
--     3 |       2 | 2026-03-05 | 2026-03-03 |       8000
--     4 |       3 | 2026-03-20 | 2026-03-20 |       3800
--   (2 rows)

-- ---- A2 Booking points to missing room (booking 6 -> room 9)
-- Likely application bug: Room deleted without checking bookings, or insert with unvalidated room id.
-- Preventing constraint: ALTER TABLE bookings ADD CONSTRAINT fk_room FOREIGN KEY (room_id) REFERENCES rooms(id);
SELECT b.id, b.room_id FROM bookings b LEFT JOIN rooms r ON r.id=b.room_id WHERE r.id IS NULL;
-- Output:
--    id | room_id 
--   ----+---------
--     6 |       9
--   (1 row)

-- ---- A3 Booking points to missing guest (booking 7 -> guest 42)
-- Likely application bug: Guest deleted/merged without cascade rules; id typo accepted.
-- Preventing constraint: ALTER TABLE bookings ADD CONSTRAINT fk_guest FOREIGN KEY (guest_id) REFERENCES guests(id);
SELECT b.id, b.guest_id FROM bookings b LEFT JOIN guests g ON g.id=b.guest_id WHERE g.id IS NULL;
-- Output:
--    id | guest_id 
--   ----+----------
--     7 |       42
--   (1 row)

-- ---- A4 Inconsistent status casing (booking 8 'Confirmed')
-- Likely application bug: A different code path writes its own literal; any case-sensitive report silently drops it.
-- Preventing constraint: ALTER TABLE bookings ADD CONSTRAINT chk_status CHECK (status IN ('confirmed','cancelled','pending'));  -- or a status enum
SELECT status, COUNT(*) FROM bookings GROUP BY status;
-- Output:
--     status   | count 
--   -----------+-------
--    confirmed |     9
--    cancelled |     1
--    Confirmed |     1
--   (3 rows)

-- ---- A5 Double booking: room 1, bookings 1 (10-14 Mar) and 2 (12-15 Mar)
-- Likely application bug: Availability check not done or race condition between two simultaneous requests (check-then-insert not atomic).
-- Preventing constraint: CREATE EXTENSION btree_gist;
--   ALTER TABLE bookings ADD CONSTRAINT no_overlap EXCLUDE USING gist (room_id WITH =, daterange(checkin,checkout) WITH &&) WHERE (status <> 'cancelled');
SELECT a.id AS booking_a, b.id AS booking_b, a.room_id, a.checkin, a.checkout, b.checkin AS b_in, b.checkout AS b_out
FROM bookings a JOIN bookings b ON a.room_id=b.room_id AND a.id<b.id AND a.checkin<b.checkout AND b.checkin<a.checkout
WHERE LOWER(a.status)<>'cancelled' AND LOWER(b.status)<>'cancelled' AND a.checkout>a.checkin AND b.checkout>b.checkin;
-- Output:
--    booking_a | booking_b | room_id |  checkin   |  checkout  |    b_in    |   b_out    
--   -----------+-----------+---------+------------+------------+------------+------------
--            1 |         2 |       1 | 2026-03-10 | 2026-03-14 | 2026-03-12 | 2026-03-15
--   (1 row)

-- ---- A6 totalprice <> nights x room price (bookings 3, 4, 8)
-- Likely application bug: Price computed in the browser and trusted by the server; booking 8 is 21000 vs 3 x 6500 = 19500 (price changed later, or manual override). Bookings 3/4 are a knock-on of A1.
-- Preventing constraint: Compute totalprice server-side (generated column or trigger), or CHECK (totalprice >= 0) plus a reconciliation job.
SELECT b.id, b.totalprice, r.price_per_night, (b.checkout-b.checkin) AS nights, (b.checkout-b.checkin)*r.price_per_night AS expected
FROM bookings b JOIN rooms r ON r.id=b.room_id
WHERE b.totalprice IS DISTINCT FROM (b.checkout-b.checkin)*r.price_per_night;
-- Output:
--    id | totalprice | price_per_night | nights | expected 
--   ----+------------+-----------------+--------+----------
--     3 |       8000 |            4000 |     -2 |    -8000
--     4 |       3800 |            3800 |      0 |        0
--     8 |      21000 |            6500 |      3 |    19500
--   (3 rows)

-- ---- A7 Payment for non-existent booking (payment 7 -> booking 15)
-- Likely application bug: Payment webhook/insert not tied to a booking; booking deleted afterwards.
-- Preventing constraint: ALTER TABLE payments ADD CONSTRAINT fk_booking FOREIGN KEY (booking_id) REFERENCES bookings(id);
SELECT p.* FROM payments p LEFT JOIN bookings b ON b.id=p.booking_id WHERE b.id IS NULL;
-- Output:
--    id | booking_id | amount |  kind  |  status  |       paid_at       
--   ----+------------+--------+--------+----------+---------------------
--     7 |         15 |   4000 | charge | captured | 2026-02-24 13:00:00
--   (1 row)

-- ---- A8 Duplicate charge (payments 2 and 3, booking 2, same second)
-- Likely application bug: Double click / client retry / webhook replay with no idempotency key. Guest charged 15000 for a 7500 booking.
-- Preventing constraint: ALTER TABLE payments ADD COLUMN idempotency_key TEXT;
--   CREATE UNIQUE INDEX uq_payment_idem ON payments(booking_id, idempotency_key);
SELECT booking_id, amount, paid_at, COUNT(*) AS copies FROM payments GROUP BY booking_id, amount, paid_at HAVING COUNT(*)>1;
-- Output:
--    booking_id | amount |       paid_at       | copies 
--   ------------+--------+---------------------+--------
--             2 |   7500 | 2026-02-03 11:31:00 |      2
--   (1 row)

-- ---- A9 Money does not reconcile with deposit flag/total (bookings 2, 7, 8, 11)
-- Likely application bug: 2: overcharged (dup). 7: deposit flag true but no payment. 8: captured 25000 vs total 21000. 11: flag true but the only payment FAILED. depositpaid is set from the request, not from the payment result.
-- Preventing constraint: Derive depositpaid from payments (view), not a free column; add reconciliation check in a nightly job.
SELECT b.id, b.status, b.depositpaid, b.totalprice,
  COALESCE(SUM(p.amount) FILTER (WHERE p.status='captured'),0) AS captured
FROM bookings b LEFT JOIN payments p ON p.booking_id=b.id
GROUP BY b.id, b.status, b.depositpaid, b.totalprice
HAVING (b.depositpaid AND COALESCE(SUM(p.amount) FILTER (WHERE p.status='captured'),0) = 0)
    OR COALESCE(SUM(p.amount) FILTER (WHERE p.status='captured'),0) > b.totalprice
ORDER BY b.id;
-- Output:
--    id |  status   | depositpaid | totalprice | captured 
--   ----+-----------+-------------+------------+----------
--     2 | confirmed | t           |       7500 |    15000
--     7 | confirmed | t           |      12000 |        0
--     8 | Confirmed | t           |      21000 |    25000
--    11 | confirmed | t           |       4000 |        0
--   (4 rows)

-- ---- A10 Cancelled booking keeps captured payment, no refund (booking 9)
-- Likely application bug: Cancel flow changes status but does not trigger a refund row.
-- Preventing constraint: Cancel inside one transaction that also inserts a refund/credit row; add a nightly check.
SELECT b.id, b.status, p.id AS payment_id, p.amount FROM bookings b JOIN payments p ON p.booking_id=b.id
WHERE LOWER(b.status)='cancelled' AND p.status='captured'
AND NOT EXISTS (SELECT 1 FROM payments r WHERE r.booking_id=b.id AND r.kind='refund');
-- Output:
--    id |  status   | payment_id | amount 
--   ----+-----------+------------+--------
--     9 | cancelled |          6 |   7600
--   (1 row)

-- ---- A11 Duplicate room number 101 (rooms 1 and 6)
-- Likely application bug: No uniqueness rule; admin created the room twice, with different types.
-- Preventing constraint: ALTER TABLE rooms ADD CONSTRAINT uq_room_number UNIQUE (room_number);
SELECT room_number, array_agg(id) AS room_ids FROM rooms GROUP BY room_number HAVING COUNT(*)>1;
-- Output:
--    room_number | room_ids 
--   -------------+----------
--    101         | {1,6}
--   (1 row)

-- ---- A12 Room with NULL or 0 price (rooms 5, 7)
-- Likely application bug: Admin form lets price be blank/0.
-- Preventing constraint: ALTER TABLE rooms ALTER COLUMN price_per_night SET NOT NULL;
--   ALTER TABLE rooms ADD CONSTRAINT chk_price CHECK (price_per_night > 0);
SELECT id, room_number, price_per_night FROM rooms WHERE price_per_night IS NULL OR price_per_night <= 0;
-- Output:
--    id | room_number | price_per_night 
--   ----+-------------+-----------------
--     5 | 202         |                
--     7 | 203         |               0
--   (2 rows)

-- ---- A13 Duplicate guest (guests 1 and 4: same email, case differs)
-- Likely application bug: Email compared case-sensitively when matching existing guests.
-- Preventing constraint: CREATE UNIQUE INDEX uq_guest_email ON guests (LOWER(email));
SELECT LOWER(email) AS email, array_agg(id) AS guest_ids FROM guests GROUP BY LOWER(email) HAVING COUNT(*)>1;
-- Output:
--             email          | guest_ids 
--   -------------------------+-----------
--    rahul.verma@example.com | {1,4}
--   (1 row)

-- ---- A14 Invalid email (guest 5) and missing phone (guest 3)
-- Likely application bug: Server-side validation missing; email only checked in the browser, phone optional.
-- Preventing constraint: ALTER TABLE guests ADD CONSTRAINT chk_email CHECK (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$');
--   ALTER TABLE guests ALTER COLUMN phone SET NOT NULL;  -- if business requires it
SELECT id, email, phone FROM guests WHERE email !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' OR phone IS NULL;
-- Output:
--    id |          email          |   phone    
--   ----+-------------------------+------------
--     3 | arjun.mehta@example.com | 
--     5 | fatima.khanexample.com  | 9800000005
--   (2 rows)

-- ---- A15 Message from non-existent guest (message 3 -> guest 99)
-- Likely application bug: Message form accepts any guest id, or guest deleted.
-- Preventing constraint: ALTER TABLE messages ADD CONSTRAINT fk_msg_guest FOREIGN KEY (guest_id) REFERENCES guests(id);
SELECT m.id, m.guest_id, m.subject FROM messages m LEFT JOIN guests g ON g.id=m.guest_id WHERE g.id IS NULL;
-- Output:
--    id | guest_id |    subject     
--   ----+----------+----------------
--     3 |       99 | Refund request
--   (1 row)

-- ---- A16 Booking created before the guest existed (booking 9 on 22 Feb, guest created 25 Feb)
-- Likely application bug: Guest record re-created/merged later, or data imported with wrong timestamps.
-- Preventing constraint: FK + application-set created_at (default now()), no manual timestamps.
SELECT b.id, b.created_at, g.id AS guest_id, g.created_at AS guest_created FROM bookings b JOIN guests g ON g.id=b.guest_id WHERE b.created_at::date < g.created_at;
-- Output:
--    id |     created_at      | guest_id | guest_created 
--   ----+---------------------+----------+---------------
--     9 | 2026-02-22 07:40:00 |        8 | 2026-02-25
--   (1 row)

-- ---- A17 Payment recorded before its booking (payment 9 at 08:40, booking 6 at 08:45)
-- Likely application bug: Payment taken first then booking saved (the booking row is created after the charge); if booking save fails you get money without booking.
-- Preventing constraint: Create booking first (pending), charge, then confirm, in one transaction; CHECK paid_at >= booking.created_at via trigger.
SELECT p.id, p.paid_at, b.id AS booking_id, b.created_at FROM payments p JOIN bookings b ON b.id=p.booking_id WHERE p.paid_at < b.created_at;
-- Output:
--    id |       paid_at       | booking_id |     created_at      
--   ----+---------------------+------------+---------------------
--     9 | 2026-02-15 08:40:00 |          6 | 2026-02-15 08:45:00
--   (1 row)

-- ---- A18 Unanswered old messages (messages 2 and 3 unread, at 'now' = 1 Mar)
-- Likely application bug: Not a corruption but an operational risk: refund request unread for 5+ days.
-- Preventing constraint: n/a - add an alert/SLA on unread messages.
SELECT id, subject, created_at FROM messages WHERE NOT is_read AND created_at < TIMESTAMP '2026-03-01' - INTERVAL '5 days';
-- Output:
--    id |    subject     |     created_at      
--   ----+----------------+---------------------
--     2 | Parking        | 2026-02-02 09:00:00
--     3 | Refund request | 2026-02-23 18:30:00
--   (2 rows)

-- ===== 3. FROM DATA TO API (YOU MUST RUN THIS - results intentionally left blank) =====
-- Problem A1 (checkout before checkin). Restful-booker: https://restful-booker.herokuapp.com
--   POST /booking   Content-Type: application/json   Accept: application/json
--   {"firstname":"Test","lastname":"Qa","totalprice":100,"depositpaid":true,
--    "bookingdates":{"checkin":"2026-03-05","checkout":"2026-03-03"},"additionalneeds":"none"}
--   RESULT (paste status + body here): ______   Verdict: accepted / rejected
-- Problem A5/A8-style (same payload sent twice = duplicate record, no idempotency).
--   Send the identical POST /booking twice, then GET /booking?firstname=Test&lastname=Qa
--   RESULT (how many ids returned?): ______
-- Tip: also try negative totalprice (-100) for the A6 family of problems.

-- ===== 4. BUG REPORT (from data) =====
-- ID: BUG-DATA-01 | Kind: Data problem | Severity: Critical | Priority: P0
-- Title: Guest is charged twice for the same booking (payments 2 and 3, booking 2)
-- Environment: PostgreSQL 16 (dbfiddle / local 16.15), dataset from the assessment, "now" = 2026-03-01.
-- Steps: 1) Load the dataset. 2) Run the query below.
SELECT booking_id, amount, status, paid_at, COUNT(*) AS copies, SUM(amount) AS total_charged
FROM payments WHERE status='captured' GROUP BY booking_id, amount, status, paid_at HAVING COUNT(*)>1;
-- Actual:   booking 2: two identical 7500 'captured' charges in the same minute (11:31) = 15000 taken.
--           booking 2 totalprice is 7500, so the guest is overcharged by 7500.
-- Expected: exactly one captured charge per payment attempt; total captured <= totalprice (source: basic
--           payment integrity; a booking cannot cost more than its totalprice).
-- Likely cause: double click / network retry on pay button, no idempotency key, no unique constraint.
-- Suggested fix: idempotency key + UNIQUE(booking_id, idempotency_key); refund payment 3; disable button after click.
-- Severity reason: real money taken from a guest, financial + trust impact, easy to trigger. Priority P0: fix + refund now.
-- Related (second most serious): room 1 double booked, bookings 1 and 2 overlap 12-14 Mar (audit A5).
