# Store Review Monitor

Checks submitted AppYorum reviews against public store reviews and writes a
non-financial verification result back to Firebase Realtime Database.

The monitor does not approve, reject, or pay reviews. It only updates fields
such as `storeCheckStatus`, `storeCheckScore`, and `matchedStoreReviewText`.

## Local run

```bash
python3 -m pip install -r tools/store_review_monitor/requirements.txt
FIREBASE_SERVICE_ACCOUNT_PATH=/path/to/service-account.json \
FIREBASE_DATABASE_URL=https://appyorum-70f8d-default-rtdb.firebaseio.com \
python3 tools/store_review_monitor/monitor.py --dry-run
```

## HTTP service

Admin panel triggering uses the same monitor in service mode:

```bash
tools/store_review_monitor/run.sh --serve
```

Expose that service behind HTTPS and set these Cloudflare Worker variables:

- `STORE_REVIEW_MONITOR_URL`: the service URL.
- `STORE_REVIEW_MONITOR_SECRET`: shared bearer secret, optional but recommended.

## Environment

- `FIREBASE_SERVICE_ACCOUNT_PATH`: path to a Firebase service account JSON.
- `FIREBASE_SERVICE_ACCOUNT_JSON`: raw service account JSON, useful in CI.
- `FIREBASE_DATABASE_URL`: Realtime Database URL.
- `STORE_REVIEW_LOCALES`: comma-separated Google Play locales, default
  `tr:tr,tr:us,en:tr,en:us`.
- `APP_STORE_COUNTRIES`: comma-separated App Store countries, default `tr,us`.
- `STORE_MATCH_THRESHOLD`: score needed for `matched`, default `80`.
- `STORE_UNCERTAIN_THRESHOLD`: score needed for `uncertain`, default `55`.
- `STORE_REVIEW_MONITOR_SECRET`: bearer token expected in service mode.
- `STORE_MONITOR_HOST`: service bind host, default `0.0.0.0`.
- `STORE_MONITOR_PORT`: service bind port, default `8088`.
