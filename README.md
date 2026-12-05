# Algohire QA Engineer Take-home

## Index
| Deliverable | Path | Status |
|---|---|---|
| Report (Parts 1, 2, 4, 6, 7) | `report/report.md` (export to `report/report.pdf`) | Parts 1, 7 done; 2, 4, 6 need your own test results |
| Test cases (35, 8 marked "automate first") | `test-cases/test-cases.xlsx` | Done |
| API collection (29 requests, chained flow 01-07) | `api/collection.json`, `api/environment.blank.json` | Done, run it and record results |
| SQL (queries + audit + bug report) | `sql/queries.sql`, `sql/setup.sql` | Done, outputs produced on PostgreSQL 16 |
| Automation (Java, bonus) | `automation/` | Written, run `mvn test` yourself |
| Evidence | `evidence/` | Add screenshots named after bug IDs |
| Video (<=3 min) | ______ | Record: run chained flow in Postman, then reproduce your top bug |

## Scope and environment
Site: ______ (automationintesting.online or local). API: restful-booker.herokuapp.com. Browser/OS/date: ______.

## Run the API collection
`npm i -g newman && newman run api/collection.json -e api/environment.blank.json --env-var username=$RB_USER --env-var password=$RB_PASS`
(Credentials from env vars; none are committed. Basic auth value: `export RB_BASIC=$(printf '%s:%s' "$RB_USER" "$RB_PASS" | base64)`.)

## AI usage note
______ (5 lines max: which tool, what for, how you verified, e.g. "SQL outputs re-run on PostgreSQL; API results taken only from my own Postman runs").
