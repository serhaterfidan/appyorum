#!/usr/bin/env python3
import argparse
import json
import os
import re
import sys
import tempfile
import unicodedata
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from difflib import SequenceMatcher
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import firebase_admin
from firebase_admin import credentials, db
from google_play_scraper import Sort, reviews as google_play_reviews


DEFAULT_DATABASE_URL = "https://appyorum-70f8d-default-rtdb.firebaseio.com"
DEFAULT_GOOGLE_LOCALES = "tr:tr,tr:us,en:tr,en:us"
DEFAULT_APPLE_COUNTRIES = "tr,us"


def now_ms():
    return int(datetime.now(timezone.utc).timestamp() * 1000)


def normalize(text):
    if not text:
        return ""
    text = unicodedata.normalize("NFKD", str(text).casefold())
    text = "".join(ch for ch in text if not unicodedata.combining(ch))
    return re.sub(r"[^a-z0-9]+", " ", text).strip()


def similarity(left, right):
    left_norm = normalize(left)
    right_norm = normalize(right)
    if not left_norm or not right_norm:
        return 0

    direct = SequenceMatcher(None, left_norm, right_norm).ratio()
    left_words = set(left_norm.split())
    right_words = set(right_norm.split())
    overlap = len(left_words & right_words) / max(1, min(len(left_words), len(right_words)))
    return round(max(direct, overlap) * 100)


def parse_ms(value):
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def datetime_to_ms(value):
    if not value:
        return None
    if isinstance(value, datetime):
        if value.tzinfo is None:
            value = value.replace(tzinfo=timezone.utc)
        return int(value.timestamp() * 1000)
    return None


def iso_to_ms(value):
    if not value:
        return None
    try:
        cleaned = value.replace("Z", "+00:00")
        return int(datetime.fromisoformat(cleaned).timestamp() * 1000)
    except ValueError:
        return None


def extract_google_package(app_url):
    parsed = urllib.parse.urlparse(app_url or "")
    query_id = urllib.parse.parse_qs(parsed.query).get("id", [None])[0]
    if query_id:
        return query_id
    match = re.search(r"([a-zA-Z][\w]*(?:\.[a-zA-Z][\w]*){2,})", app_url or "")
    return match.group(1) if match else None


def extract_app_store_id(app_url):
    match = re.search(r"/id(\d+)", app_url or "")
    if match:
        return match.group(1)
    match = re.search(r"\bid=(\d+)", app_url or "")
    return match.group(1) if match else None


def get_google_reviews(package_name):
    locales = os.getenv("STORE_REVIEW_LOCALES", DEFAULT_GOOGLE_LOCALES).split(",")
    collected = {}
    for locale in locales:
        parts = locale.strip().split(":")
        if len(parts) != 2:
            continue
        lang, country = parts
        result, _ = google_play_reviews(
            package_name,
            lang=lang,
            country=country,
            sort=Sort.NEWEST,
            count=100,
        )
        for item in result:
            review_id = item.get("reviewId")
            if not review_id:
                continue
            collected[review_id] = {
                "store": "googlePlay",
                "reviewId": review_id,
                "userName": item.get("userName"),
                "score": item.get("score"),
                "atMs": datetime_to_ms(item.get("at")),
                "content": item.get("content"),
                "locale": locale,
            }
    return list(collected.values())


def get_app_store_reviews(app_id):
    countries = os.getenv("APP_STORE_COUNTRIES", DEFAULT_APPLE_COUNTRIES).split(",")
    collected = {}
    for country in countries:
        country = country.strip().lower()
        if not country:
            continue
        url = f"https://itunes.apple.com/{country}/rss/customerreviews/id={app_id}/sortBy=mostRecent/json"
        with urllib.request.urlopen(url, timeout=20) as response:
            payload = json.loads(response.read().decode("utf-8"))
        entries = payload.get("feed", {}).get("entry", [])
        if isinstance(entries, dict):
            entries = [entries]
        for entry in entries:
            rating = entry.get("im:rating", {}).get("label")
            content = entry.get("content", {}).get("label")
            review_id = entry.get("id", {}).get("label")
            if not rating or not content or not review_id:
                continue
            collected[review_id] = {
                "store": "appStore",
                "reviewId": review_id,
                "userName": entry.get("author", {}).get("name", {}).get("label"),
                "score": int(rating),
                "atMs": iso_to_ms(entry.get("updated", {}).get("label")),
                "content": content,
                "locale": country,
            }
    return list(collected.values())


def score_candidate(review, listing, store_review):
    min_stars = int(listing.get("minStars") or 4)
    submitted_at = parse_ms(review.get("submittedAt")) or parse_ms(review.get("createdAt")) or 0
    store_at = store_review.get("atMs") or 0
    store_score = int(store_review.get("score") or 0)

    names = [
        review.get("reviewerName"),
        review.get("platformProfileName"),
    ]
    name_score = max(similarity(name, store_review.get("userName")) for name in names)
    rating_score = 25 if store_score >= min_stars else 0
    time_score = 20 if store_at and store_at >= submitted_at - 2 * 60 * 60 * 1000 else 0

    content = normalize(store_review.get("content"))
    app_name = normalize(listing.get("appName"))
    content_score = 0
    if len(content) >= 12:
        content_score += 5
    if app_name and any(word in content for word in app_name.split() if len(word) >= 4):
        content_score += 5

    total = min(100, round(name_score * 0.5 + rating_score + time_score + content_score))
    reasons = [
        f"isim skoru {name_score}",
        f"{store_score} yıldız",
        "zaman uygun" if time_score else "zaman belirsiz",
    ]
    return total, ", ".join(reasons)


def best_match(review, listing, store_reviews):
    if not store_reviews:
        return None, 0, "Mağazada public yorum bulunamadı"
    scored = []
    for store_review in store_reviews:
        score, reason = score_candidate(review, listing, store_review)
        scored.append((score, reason, store_review))
    scored.sort(key=lambda item: item[0], reverse=True)
    score, reason, store_review = scored[0]
    return store_review, score, reason


def init_firebase():
    database_url = os.getenv("FIREBASE_DATABASE_URL", DEFAULT_DATABASE_URL)
    service_account_path = os.getenv("FIREBASE_SERVICE_ACCOUNT_PATH")
    service_account_json = os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON")

    if not service_account_path and service_account_json:
        handle, service_account_path = tempfile.mkstemp(prefix="firebase-service-account-", suffix=".json")
        with os.fdopen(handle, "w") as file:
            file.write(service_account_json)

    if not service_account_path:
        raise RuntimeError("FIREBASE_SERVICE_ACCOUNT_PATH or FIREBASE_SERVICE_ACCOUNT_JSON is required")

    cred = credentials.Certificate(service_account_path)
    firebase_admin.initialize_app(cred, {"databaseURL": database_url})


def update_review(review_id, payload, dry_run):
    if dry_run:
        print(json.dumps({"reviewId": review_id, "update": payload}, ensure_ascii=False, default=str))
        return
    db.reference(f"reviews/{review_id}").update(payload)


def check_review(review_id, review, listings_cache, dry_run):
    listing_id = review.get("listingId")
    if not listing_id:
        update_review(review_id, {
            "storeCheckStatus": "error",
            "storeCheckReason": "Review listingId içermiyor",
            "lastStoreCheckedAt": now_ms(),
        }, dry_run)
        return

    if listing_id not in listings_cache:
        listings_cache[listing_id] = db.reference(f"listings/{listing_id}").get() or {}
    listing = listings_cache[listing_id]
    platform = listing.get("platform")
    app_url = listing.get("appUrl") or ""

    try:
        if platform == "googlePlay":
            app_key = extract_google_package(app_url)
            store_reviews = get_google_reviews(app_key) if app_key else []
        elif platform == "appStore":
            app_key = extract_app_store_id(app_url)
            store_reviews = get_app_store_reviews(app_key) if app_key else []
        else:
            update_review(review_id, {
                "storeCheckStatus": "uncertain",
                "storeCheckReason": f"{platform or 'Bilinmeyen'} platformu otomatik kontrol edilmiyor",
                "lastStoreCheckedAt": now_ms(),
            }, dry_run)
            return

        match, score, reason = best_match(review, listing, store_reviews)
        match_threshold = int(os.getenv("STORE_MATCH_THRESHOLD", "80"))
        uncertain_threshold = int(os.getenv("STORE_UNCERTAIN_THRESHOLD", "55"))

        if match and score >= match_threshold:
            status = "matched"
            reason = f"Mağaza yorumu eşleşti: {reason}"
        elif match and score >= uncertain_threshold:
            status = "uncertain"
            reason = f"Muhtemel eşleşme manuel kontrol bekliyor: {reason}"
        else:
            status = "notFound"

        update = {
            "storeCheckStatus": status,
            "storeCheckScore": score,
            "storeCheckReason": reason,
            "lastStoreCheckedAt": now_ms(),
        }
        if match:
            update.update({
                "matchedStoreReviewId": match.get("reviewId"),
                "matchedStoreUserName": match.get("userName"),
                "matchedStoreRating": match.get("score"),
                "matchedStoreReviewText": match.get("content"),
            })
        update_review(review_id, update, dry_run)
    except Exception as exc:
        update_review(review_id, {
            "storeCheckStatus": "error",
            "storeCheckReason": f"Kontrol hatası: {type(exc).__name__}",
            "lastStoreCheckedAt": now_ms(),
        }, dry_run)
        print(f"{review_id}: {type(exc).__name__}: {exc}", file=sys.stderr)


def run_once(dry_run=False):
    all_reviews = db.reference("reviews").get() or {}
    submitted = {
        review_id: review
        for review_id, review in all_reviews.items()
        if isinstance(review, dict) and review.get("status") == "submitted"
    }
    listings_cache = {}

    print(f"submitted reviews: {len(submitted)}")
    for review_id, review in submitted.items():
        if isinstance(review, dict):
            check_review(review_id, review, listings_cache, dry_run)
    return {"success": True, "submitted": len(submitted), "dryRun": dry_run}


class MonitorRequestHandler(BaseHTTPRequestHandler):
    def do_POST(self):
        expected_secret = os.getenv("STORE_REVIEW_MONITOR_SECRET", "")
        auth_header = self.headers.get("Authorization", "")
        if expected_secret and auth_header != f"Bearer {expected_secret}":
            self._send_json({"success": False, "error": "Unauthorized"}, status=401)
            return

        try:
            result = run_once(dry_run=False)
            self._send_json(result)
        except Exception as exc:
            self._send_json({
                "success": False,
                "error": str(exc),
                "type": type(exc).__name__,
            }, status=500)

    def do_GET(self):
        self._send_json({"ok": True, "service": "store-review-monitor"})

    def log_message(self, format, *args):
        print(f"{self.address_string()} - {format % args}")

    def _send_json(self, payload, status=200):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def serve(host, port):
    server = ThreadingHTTPServer((host, port), MonitorRequestHandler)
    print(f"store review monitor listening on http://{host}:{port}")
    server.serve_forever()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--serve", action="store_true")
    parser.add_argument("--host", default=os.getenv("STORE_MONITOR_HOST", "0.0.0.0"))
    parser.add_argument("--port", type=int, default=int(os.getenv("STORE_MONITOR_PORT", "8088")))
    args = parser.parse_args()

    init_firebase()

    if args.serve:
        serve(args.host, args.port)
        return

    run_once(dry_run=args.dry_run)


if __name__ == "__main__":
    main()
