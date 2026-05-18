/**
 * Ücretsiz AppYorum USDT Ödeme Geçidi & Finansal Backend (Cloudflare Worker)
 * 
 * Kurulum:
 * 1. Cloudflare hesabı açın (Tamamen Ücretsizdir).
 * 2. Yeni bir "Worker" oluşturun ve bu kodu içine yapıştırın.
 * 3. Settings > Variables kısmına şu değişkenleri ekleyin:
 *    - FIREBASE_DB_URL  => (Örn: https://appyorum-xxxxx.firebaseio.com)
 *    - FIREBASE_SECRET  => (Database Secret veya Service Account Key)
 *    - BSCSCAN_API_KEY  => (bscscan.com'dan alınan ücretsiz API Key)
 *    - MASTER_WALLET    => (Sizin şirket USDT BEP20 cüzdan adresiniz)
 */

export default {
  async fetch(request, env, ctx) {
    // Fallback: env variable'lar deploy'da silinirse diye sabit değerler
    env.FIREBASE_DB_URL = env.FIREBASE_DB_URL || 'https://appyorum-70f8d-default-rtdb.firebaseio.com';
    env.MASTER_WALLET = env.MASTER_WALLET || '0xa7cc464e8f3e82919b4a3bea8ee3df56ec265634';

    const url = new URL(request.url);

    // CORS Preflight
    if (request.method === "OPTIONS") {
      return new Response(null, {
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET, POST, PATCH, OPTIONS",
          "Access-Control-Allow-Headers": "Content-Type, Authorization"
        }
      });
    }

    const headers = {
      "Access-Control-Allow-Origin": "*",
      "Content-Type": "application/json"
    };

    try {
      // Endpoint 1: Process Blockchain Streams (Cron Job equivalent)
      if (request.method === "GET" && url.pathname.includes("/process-chain")) {
        const depResult = await processPendingDeposits(env);
        const withResult = await processPendingWithdrawals(env);
        const cleanupResult = await cleanupExpiredReviews(env);
        const reminderResult = await sendDeadlineReminders(env);
        return new Response(JSON.stringify({ status: 'success', depositData: depResult, withdrawData: withResult, cleanupData: cleanupResult, reminderData: reminderResult }), { headers });
      }

      // Endpoint 2: USDT/TRY Live Rate
      if (request.method === "GET" && url.pathname.includes("/usdt-rate")) {
        const rate = await fetchUsdtTryRate();
        return new Response(JSON.stringify({ rate }), { headers });
      }

      // Endpoint 3: Withdraw Request (Secure)
      if (request.method === "POST" && url.pathname.endsWith("/withdraw")) {
        return await handleWithdraw(request, env, headers);
      }

      // Endpoint 4: Manual Admin Withdrawal Completion (Secure)
      if (request.method === "POST" && url.pathname.endsWith("/admin/complete-withdrawal")) {
        return await handleAdminCompleteWithdrawal(request, env, headers);
      }

      // Endpoint 4.5: Trigger Store Review Monitor (Secure)
      if (request.method === "POST" && url.pathname.endsWith("/admin/store-review-monitor")) {
        return await handleAdminStoreReviewMonitor(request, env, headers);
      }

      // Endpoint 5: Approve Review (Secure)
      if (request.method === "POST" && url.pathname.endsWith("/approve-review")) {
        return await handleApproveReview(request, env, headers);
      }

      // Endpoint 6: Reject Review (Secure)
      if (request.method === "POST" && url.pathname.endsWith("/reject-review")) {
        return await handleRejectReview(request, env, headers);
      }

      // Fallback: If it's not an API request, serve the static Flutter Web app!
      return env.ASSETS.fetch(request);
    } catch (error) {
      return new Response(JSON.stringify({
        success: false,
        status: 'error',
        error: error.message || 'Bilinmeyen sunucu hatası',
        message: error.message || 'Bilinmeyen sunucu hatası',
      }), {
        status: 500,
        headers
      });
    }
  },

  // CRON JOB (Zamanlanmış Görev) Tetikleyici
  async scheduled(event, env, ctx) {
    // Fallback: env variable'lar deploy'da silinirse diye sabit değerler
    env.FIREBASE_DB_URL = env.FIREBASE_DB_URL || 'https://appyorum-70f8d-default-rtdb.firebaseio.com';
    env.MASTER_WALLET = env.MASTER_WALLET || '0xa7cc464e8f3e82919b4a3bea8ee3df56ec265634';

    ctx.waitUntil((async () => {
      try {
        if (!env.FIREBASE_DB_URL || !env.FIREBASE_SECRET) {
           console.error("KRITIK HATA: FIREBASE_SECRET eksik!");
           return;
        }
        await processPendingDeposits(env);
        await processPendingWithdrawals(env);
        await cleanupExpiredReviews(env);
        await sendDeadlineReminders(env);
        await runStoreReviewMonitor(env);
      } catch (err) {
        console.error("Cron Hatasi:", err.message);
      }
    })());
  }
};

// ------ USDT/TRY KUR SORGULAMA (Binance API - Ücretsiz) ------

async function fetchUsdtTryRate() {
  const FALLBACK_RATE = 44.63;
  try {
    const res = await fetch('https://api.binance.com/api/v3/ticker/price?symbol=USDTTRY', {
      headers: { 'User-Agent': 'AppYorum-Worker/1.0' },
    });
    if (!res.ok) return FALLBACK_RATE;
    const data = await res.json();
    const rate = parseFloat(data.price);
    return isNaN(rate) ? FALLBACK_RATE : rate;
  } catch {
    return FALLBACK_RATE;
  }
}

// ------ GÜVENLİ KİMLİK DOĞRULAMA ------

async function verifyAuthToken(request, env) {
  const authHeader = request.headers.get("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    throw new Error("Missing or invalid Authorization header");
  }
  
  const idToken = authHeader.split("Bearer ")[1];
  
  // JWT Decode (No signature verification here, we let Firebase do it)
  const payloadBase64 = idToken.split(".")[1];
  const payloadStr = atob(payloadBase64.replace(/-/g, "+").replace(/_/g, "/"));
  const payload = JSON.parse(payloadStr);
  const uid = payload.user_id;

  if (!uid) throw new Error("Invalid token payload");

  // Verify the token officially by asking Firebase RTDB with user's own token
  // If the token is forged or expired, this will return 401 Unauthorized from Google
  const checkUrl = `${env.FIREBASE_DB_URL}/users/${uid}/uid.json?auth=${idToken}`;
  const checkRes = await fetch(checkUrl);
  if (!checkRes.ok) {
    throw new Error("Token validation failed with Firebase");
  }

  return uid;
}

// ------ FİNANSAL İŞLEMLER ------

async function handleWithdraw(request, env, headers) {
  const uid = await verifyAuthToken(request, env);
  const {
    amount,
    address,
    payoutMethod = "crypto",
    ibanFullName = "",
    iban = "",
    cryptoCurrency = "USDT",
    cryptoNetwork = "BEP20",
    cryptoAmountUsdt = null,
    cryptoRateTry = null,
  } = await request.json();

  if (!amount || amount <= 0) {
    return new Response(JSON.stringify({ error: "Geçersiz parametreler" }), { status: 400, headers });
  }

  if (payoutMethod === "crypto" && !address) {
    return new Response(JSON.stringify({ error: "Kripto adresi gerekli" }), { status: 400, headers });
  }

  if (payoutMethod === "iban" && (!ibanFullName || !iban || !iban.startsWith("TR") || iban.length !== 26)) {
    return new Response(JSON.stringify({ error: "Geçerli ad soyad ve IBAN gerekli" }), { status: 400, headers });
  }

  // Kullanıcının güncel bakiyesini yetkili (admin) olarak kontrol et
  const userUrl = `${env.FIREBASE_DB_URL}/users/${uid}.json?auth=${env.FIREBASE_SECRET}`;
  const userRes = await fetch(userUrl);
  const user = await userRes.json();

  if (!user || (user.walletBalance || 0) < amount) {
    return new Response(JSON.stringify({ error: "Yetersiz bakiye" }), { status: 400, headers });
  }

  // 1. Bakiyeyi düşür ve bekleyen çekimleri artır
  const newBalance = user.walletBalance - amount;
  const newPending = (user.pendingWithdrawals || 0) + amount;
  await fetch(userUrl, {
    method: "PATCH",
    body: JSON.stringify({ 
        walletBalance: newBalance,
        pendingWithdrawals: newPending
    }),
    headers: { "Content-Type": "application/json" }
  });

  const txId = "tx_" + Date.now(); // Pre-generate so they link together
  const mailStatus = await sendWithdrawalMail(env, {
    userEmail: user.email || "Bilinmeyen E-posta",
    amount,
    address,
    payoutMethod,
    ibanFullName,
    iban,
    cryptoCurrency,
    cryptoNetwork,
    cryptoAmountUsdt,
    cryptoRateTry,
  });

  // 2. Çekim talebini kaydet
  const reqId = "req_" + Date.now();
  const reqUrl = `${env.FIREBASE_DB_URL}/withdraw_requests/${reqId}.json?auth=${env.FIREBASE_SECRET}`;
  await fetch(reqUrl, {
    method: "PUT",
    body: JSON.stringify({
      id: reqId,
      userId: uid,
      userEmail: user.email || "",
      amount: amount,
      address: payoutMethod === "crypto" ? address : iban,
      payoutMethod: payoutMethod,
      cryptoCurrency: payoutMethod === "crypto" ? cryptoCurrency : "",
      cryptoNetwork: payoutMethod === "crypto" ? cryptoNetwork : "",
      cryptoAmountUsdt: payoutMethod === "crypto" ? cryptoAmountUsdt : null,
      cryptoRateTry: payoutMethod === "crypto" ? cryptoRateTry : null,
      ibanFullName: payoutMethod === "iban" ? ibanFullName : "",
      iban: payoutMethod === "iban" ? iban : "",
      status: "pending",
      mailStatus: mailStatus,
      createdAt: Date.now(),
      txId: txId // Kaydedilen işlem idsini saklıyoruz
    }),
    headers: { "Content-Type": "application/json" }
  });

  // 3. İşlem geçmişi (Transaction) ekle (Withdrawal için)
  await fetch(`${env.FIREBASE_DB_URL}/transactions/${txId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PUT",
    body: JSON.stringify({
      id: txId,
      userId: uid,
      amount: -amount,
      balanceAfter: newBalance,
      type: "withdrawal",
      createdAt: Date.now(),
      description: "Çekim Talebi Alındı",
      relatedId: reqId
    }),
    headers: { "Content-Type": "application/json" }
  });

  return new Response(JSON.stringify({ success: true, newBalance }), { headers });
}

async function requireAdmin(request, env) {
  const uid = await verifyAuthToken(request, env);
  const userRes = await fetch(`${env.FIREBASE_DB_URL}/users/${uid}.json?auth=${env.FIREBASE_SECRET}`);
  const user = await userRes.json();
  const email = (user && user.email ? user.email : "").toLowerCase();

  if (email !== "colorsnative@gmail.com") {
    throw new Error("Bu işlem için admin yetkisi gerekli");
  }

  return { uid, user };
}

async function handleAdminCompleteWithdrawal(request, env, headers) {
  await requireAdmin(request, env);
  const { requestId } = await request.json();

  if (!requestId) {
    return new Response(JSON.stringify({ error: "Eksik requestId" }), { status: 400, headers });
  }

  const reqUrl = `${env.FIREBASE_DB_URL}/withdraw_requests/${requestId}.json?auth=${env.FIREBASE_SECRET}`;
  const reqRes = await fetch(reqUrl);
  const withdrawRequest = await reqRes.json();

  if (!withdrawRequest) {
    return new Response(JSON.stringify({ error: "Çekim talebi bulunamadı" }), { status: 404, headers });
  }

  if (withdrawRequest.status === "completed") {
    return new Response(JSON.stringify({ success: true, alreadyCompleted: true }), { headers });
  }

  const userUrl = `${env.FIREBASE_DB_URL}/users/${withdrawRequest.userId}.json?auth=${env.FIREBASE_SECRET}`;
  const userRes = await fetch(userUrl);
  const targetUser = await userRes.json();

  if (!targetUser) {
    return new Response(JSON.stringify({ error: "Kullanıcı bulunamadı" }), { status: 404, headers });
  }

  const currentPending = targetUser.pendingWithdrawals || 0;
  const requestAmount = withdrawRequest.amount || 0;
  const newPending = Math.max(0, currentPending - requestAmount);

  await fetch(userUrl, {
    method: "PATCH",
    body: JSON.stringify({
      walletBalance: 0,
      pendingWithdrawals: newPending,
    }),
    headers: { "Content-Type": "application/json" },
  });

  await fetch(reqUrl, {
    method: "PATCH",
    body: JSON.stringify({
      status: "completed",
      completedManually: true,
      updatedAt: Date.now(),
    }),
    headers: { "Content-Type": "application/json" },
  });

  if (withdrawRequest.txId) {
    await fetch(`${env.FIREBASE_DB_URL}/transactions/${withdrawRequest.txId}.json?auth=${env.FIREBASE_SECRET}`, {
      method: "PATCH",
      body: JSON.stringify({
        description: "Çekim Tamamlandı (Manuel)",
        balanceAfter: 0,
      }),
      headers: { "Content-Type": "application/json" },
    });
  }

  return new Response(JSON.stringify({ success: true }), { headers });
}

async function handleAdminStoreReviewMonitor(request, env, headers) {
  try {
    await requireAdmin(request, env);
  } catch (error) {
    return new Response(JSON.stringify({
      success: false,
      error: error.message || "Admin doğrulaması başarısız",
    }), { status: 403, headers });
  }

  const result = await runStoreReviewMonitor(env);
  return new Response(JSON.stringify({ success: true, ...result }), { headers });
}

async function runStoreReviewMonitor(env) {
  const reviewsRes = await fetch(`${env.FIREBASE_DB_URL}/reviews.json?auth=${env.FIREBASE_SECRET}`);
  const reviews = await reviewsRes.json();
  if (!reviews || typeof reviews !== "object") {
    return { submitted: 0, checked: 0, matched: 0, uncertain: 0, notFound: 0, errors: 0, skipped: 0 };
  }

  const now = Date.now();
  const recheckAfterMs = Number(env.STORE_RECHECK_AFTER_MINUTES || 30) * 60 * 1000;
  const maxReviewsPerRun = Number(env.STORE_MAX_REVIEWS_PER_RUN || 80);
  const maxStoreAppsPerRun = Number(env.STORE_MAX_APPS_PER_RUN || 8);
  const submitted = Object.entries(reviews)
    .filter(([, review]) => {
      if (!review || review.status !== "submitted") return false;
      const lastChecked = Number(review.lastStoreCheckedAt || 0);
      return !lastChecked || now - lastChecked >= recheckAfterMs;
    })
    .sort(([, a], [, b]) => Number(a.lastStoreCheckedAt || a.submittedAt || a.createdAt || 0) - Number(b.lastStoreCheckedAt || b.submittedAt || b.createdAt || 0))
    .slice(0, maxReviewsPerRun);

  const listingsRes = await fetch(`${env.FIREBASE_DB_URL}/listings.json?auth=${env.FIREBASE_SECRET}`);
  const listings = await listingsRes.json() || {};
  const storeCache = new Map();
  const touchedStoreApps = new Set();
  const reviewUpdates = {};
  const counters = {
    submitted: Object.values(reviews).filter((review) => review && review.status === "submitted").length,
    eligible: submitted.length,
    checked: 0,
    matched: 0,
    uncertain: 0,
    notFound: 0,
    errors: 0,
    skipped: 0,
  };

  for (const [reviewId, review] of submitted) {
    try {
      const listingId = review.listingId;
      if (!listingId) throw new Error("Review listingId icermiyor");

      const listing = listings[listingId];
      if (!listing) throw new Error("Listing bulunamadi");

      const cacheKey = `${listing.platform}:${listing.appUrl}`;
      if (!storeCache.has(cacheKey)) {
        if (!touchedStoreApps.has(cacheKey) && touchedStoreApps.size >= maxStoreAppsPerRun) {
          counters.skipped++;
          continue;
        }
        touchedStoreApps.add(cacheKey);

        if (listing.platform === "googlePlay") {
          const packageName = extractGooglePackage(listing.appUrl || "");
          storeCache.set(cacheKey, packageName ? await fetchGooglePlayReviews(packageName, env) : []);
        } else if (listing.platform === "appStore") {
          const appId = extractAppStoreId(listing.appUrl || "");
          storeCache.set(cacheKey, appId ? await fetchAppStoreReviews(appId, env) : []);
        } else {
          storeCache.set(cacheKey, []);
        }
      }

      const storeReviews = storeCache.get(cacheKey) || [];
      const best = findBestStoreReviewMatch(review, listing, storeReviews, env);
      const update = buildStoreCheckUpdate(best, env);
      addReviewUpdate(reviewUpdates, reviewId, update);

      counters.checked++;
      if (update.storeCheckStatus === "matched") counters.matched++;
      if (update.storeCheckStatus === "uncertain") counters.uncertain++;
      if (update.storeCheckStatus === "notFound") counters.notFound++;
    } catch (error) {
      counters.errors++;
      addReviewUpdate(reviewUpdates, reviewId, {
        storeCheckStatus: "error",
        storeCheckReason: `Kontrol hatasi: ${error.message}`,
        lastStoreCheckedAt: Date.now(),
      });
    }
  }

  if (Object.keys(reviewUpdates).length) {
    await fetch(`${env.FIREBASE_DB_URL}/reviews.json?auth=${env.FIREBASE_SECRET}`, {
      method: "PATCH",
      body: JSON.stringify(reviewUpdates),
      headers: { "Content-Type": "application/json" },
    });
  }

  return counters;
}

function addReviewUpdate(target, reviewId, update) {
  for (const [key, value] of Object.entries(update)) {
    if (value !== undefined) target[`${reviewId}/${key}`] = value;
  }
}

function buildStoreCheckUpdate(best, env) {
  const matchThreshold = Number(env.STORE_MATCH_THRESHOLD || 80);
  const uncertainThreshold = Number(env.STORE_UNCERTAIN_THRESHOLD || 55);
  const now = Date.now();

  if (!best.review) {
    return {
      storeCheckStatus: "notFound",
      storeCheckScore: 0,
      storeCheckReason: best.reason || "Magazada public yorum bulunamadi",
      lastStoreCheckedAt: now,
    };
  }

  const status = best.score >= matchThreshold
    ? "matched"
    : best.score >= uncertainThreshold
      ? "uncertain"
      : "notFound";

  return {
    storeCheckStatus: status,
    storeCheckScore: best.score,
    storeCheckReason: best.reason,
    matchedStoreReviewId: best.review.reviewId,
    matchedStoreUserName: best.review.userName,
    matchedStoreRating: best.review.score,
    matchedStoreReviewText: best.review.content,
    lastStoreCheckedAt: now,
  };
}

function findBestStoreReviewMatch(review, listing, storeReviews) {
  if (!storeReviews.length) {
    return { review: null, score: 0, reason: "Magazada public yorum bulunamadi" };
  }

  let best = { review: null, score: -1, reason: "" };
  for (const storeReview of storeReviews) {
    const scored = scoreStoreReviewCandidate(review, listing, storeReview);
    if (scored.score > best.score) {
      best = { review: storeReview, ...scored };
    }
  }
  return best;
}

function scoreStoreReviewCandidate(review, listing, storeReview) {
  const minStars = Number(listing.minStars || 4);
  const submittedAt = Number(review.submittedAt || review.createdAt || 0);
  const storeAt = Number(storeReview.atMs || 0);
  const storeScore = Number(storeReview.score || 0);

  const nameScore = Math.max(
    textSimilarity(review.reviewerName || "", storeReview.userName || ""),
    textSimilarity(review.platformProfileName || "", storeReview.userName || "")
  );
  const ratingScore = storeScore >= minStars ? 25 : 0;
  const timeScore = storeAt && storeAt >= submittedAt - 2 * 60 * 60 * 1000 ? 20 : 0;
  const content = normalizeText(storeReview.content || "");
  const appName = normalizeText(listing.appName || "");
  let contentScore = content.length >= 12 ? 5 : 0;
  if (appName.split(" ").some((word) => word.length >= 4 && content.includes(word))) {
    contentScore += 5;
  }

  const total = Math.min(100, Math.round(nameScore * 0.5 + ratingScore + timeScore + contentScore));
  return {
    score: total,
    reason: `isim skoru ${nameScore}, ${storeScore} yildiz, ${timeScore ? "zaman uygun" : "zaman belirsiz"}`,
  };
}

async function fetchGooglePlayReviews(packageName, env) {
  const locales = (env.STORE_REVIEW_LOCALES || "tr:tr,tr:us,en:tr,en:us")
    .split(",")
    .map((item) => item.trim())
    .filter(Boolean);
  const collected = new Map();

  for (const locale of locales) {
    const [lang, country] = locale.split(":");
    if (!lang || !country) continue;

    const url = `https://play.google.com/_/PlayStoreUi/data/batchexecute?hl=${encodeURIComponent(lang)}&gl=${encodeURIComponent(country)}`;
    const body = buildGooglePlayReviewsBody(packageName, 2, 100);
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body,
    });
    if (!res.ok) continue;

    const text = await res.text();
    const reviews = parseGooglePlayReviewsResponse(text, locale);
    for (const review of reviews) {
      if (review.reviewId) collected.set(review.reviewId, review);
    }
  }

  return [...collected.values()];
}

function buildGooglePlayReviewsBody(appId, sort, count) {
  const inner = JSON.stringify([
    null,
    [2, sort, [count], null, [null, null, null, null, null, null, null, null, null]],
    [appId, 7],
  ]);
  return `f.req=${encodeURIComponent(JSON.stringify([[
    ["oCPfdb", inner, null, "generic"],
  ]]))}%0A`;
}

function parseGooglePlayReviewsResponse(text, locale) {
  const marker = ")]}'\n\n";
  const index = text.indexOf(marker);
  if (index < 0) return [];
  const outer = JSON.parse(text.slice(index + marker.length));
  const payload = JSON.parse(outer[0][2]);
  const items = payload && payload[0] ? payload[0] : [];

  return items.map((item) => ({
    store: "googlePlay",
    reviewId: item?.[0],
    userName: item?.[1]?.[0],
    score: item?.[2],
    atMs: item?.[5]?.[0] ? item[5][0] * 1000 : null,
    content: item?.[4],
    appVersion: item?.[10],
    locale,
  })).filter((item) => item.reviewId);
}

async function fetchAppStoreReviews(appId, env) {
  const countries = (env.APP_STORE_COUNTRIES || "tr,us")
    .split(",")
    .map((item) => item.trim().toLowerCase())
    .filter(Boolean);
  const collected = new Map();

  for (const country of countries) {
    const url = `https://itunes.apple.com/${country}/rss/customerreviews/id=${encodeURIComponent(appId)}/sortBy=mostRecent/json`;
    const res = await fetch(url);
    if (!res.ok) continue;
    const payload = await res.json();
    const entries = payload?.feed?.entry ? (Array.isArray(payload.feed.entry) ? payload.feed.entry : [payload.feed.entry]) : [];
    for (const entry of entries) {
      const reviewId = entry?.id?.label;
      const rating = Number(entry?.["im:rating"]?.label || 0);
      const content = entry?.content?.label;
      if (!reviewId || !rating || !content) continue;
      collected.set(reviewId, {
        store: "appStore",
        reviewId,
        userName: entry?.author?.name?.label,
        score: rating,
        atMs: entry?.updated?.label ? Date.parse(entry.updated.label) : null,
        content,
        locale: country,
      });
    }
  }

  return [...collected.values()];
}

function extractGooglePackage(appUrl) {
  try {
    const url = new URL(appUrl);
    const id = url.searchParams.get("id");
    if (id) return id;
  } catch (_) {}
  const match = String(appUrl).match(/([a-zA-Z][\w]*(?:\.[a-zA-Z][\w]*){2,})/);
  return match ? match[1] : null;
}

function extractAppStoreId(appUrl) {
  const match = String(appUrl).match(/\/id(\d+)|[?&]id=(\d+)/);
  return match ? (match[1] || match[2]) : null;
}

function normalizeText(value) {
  return String(value || "")
    .toLocaleLowerCase("tr")
    .replaceAll("ı", "i")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
}

function textSimilarity(left, right) {
  const a = normalizeText(left);
  const b = normalizeText(right);
  if (!a || !b) return 0;
  const aWords = new Set(a.split(" ").filter(Boolean));
  const bWords = new Set(b.split(" ").filter(Boolean));
  const overlap = [...aWords].filter((word) => bWords.has(word)).length / Math.max(1, Math.min(aWords.size, bWords.size));
  const ratio = levenshteinRatio(a, b);
  return Math.round(Math.max(overlap, ratio) * 100);
}

function levenshteinRatio(a, b) {
  const rows = a.length + 1;
  const cols = b.length + 1;
  const dp = Array.from({ length: rows }, () => Array(cols).fill(0));
  for (let i = 0; i < rows; i++) dp[i][0] = i;
  for (let j = 0; j < cols; j++) dp[0][j] = j;
  for (let i = 1; i < rows; i++) {
    for (let j = 1; j < cols; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      dp[i][j] = Math.min(dp[i - 1][j] + 1, dp[i][j - 1] + 1, dp[i - 1][j - 1] + cost);
    }
  }
  const distance = dp[a.length][b.length];
  return 1 - distance / Math.max(a.length, b.length, 1);
}

async function sendWithdrawalMail(env, { userEmail, amount, address, payoutMethod, ibanFullName, iban, cryptoCurrency = "USDT", cryptoNetwork = "BEP20", cryptoAmountUsdt = null, cryptoRateTry = null }) {
  try {
    const apiKey = env.MAILGUN_API_KEY;
    if (!apiKey) return "mail_skipped";

    const domain = env.MAILGUN_DOMAIN || "mail.appyorum.com";
    const targetEmail = env.WITHDRAWAL_TARGET_EMAIL || "colorsnative@gmail.com";
    const isIban = payoutMethod === "iban";
    const cryptoAmountText = cryptoAmountUsdt ? `${Number(cryptoAmountUsdt).toFixed(2)} ${cryptoCurrency}` : "USDT tutarı kaydedilmedi";
    const cryptoRateText = cryptoRateTry ? `1 ${cryptoCurrency} = ₺${Number(cryptoRateTry).toFixed(2)}` : "Kur kaydedilmedi";
    const qrCodeUrl = `https://quickchart.io/qr?text=${encodeURIComponent(address || iban)}`;
    const form = new FormData();

    form.append("from", "AppYorum Sistem <iletisim@mail.appyorum.com>");
    form.append("to", targetEmail);
    form.append("subject", `Sistem Bildirimi: Yeni Cekim Talebi - ${Date.now()}`);
    form.append("text", `Yeni Çekim Talebi (AppYorum Sistem Bildirimi)

Gönderilecek Tutar: ₺${Number(amount).toFixed(2)}
Kullanıcı (E-posta): ${userEmail}
Çekim Yöntemi: ${isIban ? "IBAN" : "Kripto USDT (BEP20)"}
${isIban ? "" : `Gönderilecek Kripto: ${cryptoAmountText}
Ağ: ${cryptoNetwork}
Kur: ${cryptoRateText}`}
${isIban ? `Ad Soyad: ${ibanFullName}
IBAN: ${iban}` : `İstenilen USDT (BEP20) Adresi: ${address}`}

Bu mesaj otomatik olarak oluşturulmuştur.`);
    form.append("html", `
    <div style="font-family: sans-serif; max-width: 500px; margin: auto; padding: 20px; border: 1px solid #ddd; border-radius: 10px;">
      <h2 style="color: #7C3AED;">Sistem Bildirimi: Çekim Talebi</h2>
      <p><strong>Gönderilecek Tutar:</strong> ₺${Number(amount).toFixed(2)}</p>
      <p><strong>Kullanıcı:</strong> ${userEmail}</p>
      <p><strong>Çekim Yöntemi:</strong> ${isIban ? "IBAN" : `Kripto ${cryptoCurrency} (${cryptoNetwork})`}</p>
      ${isIban ? "" : `<p><strong>Gönderilecek Kripto:</strong> ${cryptoAmountText}</p>
      <p><strong>Kur:</strong> ${cryptoRateText}</p>`}
      <hr />
      ${isIban ? `<p style="font-size: 13px; color: #555;">Kullanıcının banka bilgileri:</p>
      <div style="background-color: #f7f7f7; padding: 12px; border-radius: 6px; word-break: break-all; font-family: monospace; font-size: 14px; font-weight: bold;">
        Ad Soyad: ${ibanFullName}<br>
        IBAN: ${iban}
      </div>` : `<p style="font-size: 13px; color: #555;">Kullanıcının talep ettiği USDT (BEP20) Adresi:</p>
      <div style="background-color: #f7f7f7; padding: 12px; border-radius: 6px; word-break: break-all; font-family: monospace; font-size: 14px; font-weight: bold;">
        ${address}
      </div>
      <p style="text-align: center; margin-top: 20px;">
        <strong>Hızlı İşlem İçin QR Kodunu Okutun:</strong><br><br>
        <img src="${qrCodeUrl}" alt="Cüzdan Adresi QR" width="250" height="250" style="border-radius: 10px; width: 250px; height: 250px; border: 2px solid #00D1B2;" />
      </p>`}
    </div>
  `);

    const authToken = btoa(`api:${apiKey}`);
    const response = await fetch(`https://api.mailgun.net/v3/${domain}/messages`, {
      method: "POST",
      headers: { Authorization: `Basic ${authToken}` },
      body: form,
    });

    if (!response.ok) {
      const body = await response.text();
      console.error(`Mailgun gönderimi başarısız: ${response.status} ${body}`);
      return "mail_failed";
    }

    return "mail_sent";
  } catch (error) {
    console.error(`Mailgun gönderimi hata verdi: ${error.message}`);
    return "mail_failed";
  }
}

async function handleApproveReview(request, env, headers) {
  const uid = await verifyAuthToken(request, env);
  const { reviewId } = await request.json();

  if (!reviewId) {
    return new Response(JSON.stringify({ error: "Eksik parametre" }), { status: 400, headers });
  }

  // 1. Review'u çek
  const reviewRes = await fetch(`${env.FIREBASE_DB_URL}/reviews/${reviewId}.json?auth=${env.FIREBASE_SECRET}`);
  const review = await reviewRes.json();
  if (!review || (review.status !== "pending" && review.status !== "submitted")) {
    throw new Error("Geçersiz veya daha önce onaylanmış yorum");
  }

  // 2. Listing'i çek ve sahibini doğrula
  const listingRes = await fetch(`${env.FIREBASE_DB_URL}/listings/${review.listingId}.json?auth=${env.FIREBASE_SECRET}`);
  const listing = await listingRes.json();
  const actorRes = await fetch(`${env.FIREBASE_DB_URL}/users/${uid}.json?auth=${env.FIREBASE_SECRET}`);
  const actor = await actorRes.json();
  const isAdmin = ((actor && actor.email) || "").toLowerCase() === "colorsnative@gmail.com";
  if (!listing || (listing.ownerId !== uid && !isAdmin)) {
    throw new Error("Bu işlemi yapmak için yetkiniz yok (owner değilsiniz)");
  }
  
  const ownerId = listing.ownerId;
  const pricePerReview = listing.pricePerReview || 0;
  const commissionRate = 0.15; // Sabit komisyon, isterseniz constants içinden taşıyabilirsiniz
  const commissionDeduction = pricePerReview * (1 + commissionRate);

  // 3. İlan Sahibinin Escrow'unu Düşür
  const ownerRes = await fetch(`${env.FIREBASE_DB_URL}/users/${ownerId}.json?auth=${env.FIREBASE_SECRET}`);
  const owner = await ownerRes.json();
  const newEscrow = Math.max(0, (owner.escrowBalance || 0) - commissionDeduction);
  
  // 3.5 Tamamlanan Yorum sayısını (completedReviews) artır
  const currentCompleted = listing.completedReviews || 0;
  await fetch(`${env.FIREBASE_DB_URL}/listings/${review.listingId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({ completedReviews: currentCompleted + 1 }),
    headers: { "Content-Type": "application/json" }
  });
  
  await fetch(`${env.FIREBASE_DB_URL}/users/${ownerId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({ escrowBalance: newEscrow }),
    headers: { "Content-Type": "application/json" }
  });

  // 4. İnceleyenin Cüzdanına Ekle ve Tamamlanan İş Görevini Artır
  const reviewerRes = await fetch(`${env.FIREBASE_DB_URL}/users/${review.reviewerId}.json?auth=${env.FIREBASE_SECRET}`);
  const reviewer = await reviewerRes.json();
  const newWallet = (reviewer.walletBalance || 0) + pricePerReview;
  const newCompleted = (reviewer.completedReviews || 0) + 1;

  await fetch(`${env.FIREBASE_DB_URL}/users/${review.reviewerId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({ walletBalance: newWallet, completedReviews: newCompleted }),
    headers: { "Content-Type": "application/json" }
  });

  // 4.5 Reviewer'ın Trust Score'unu artır (+2)
  const currentTrust = reviewer.trustScore || 0;
  await fetch(`${env.FIREBASE_DB_URL}/users/${review.reviewerId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({ trustScore: currentTrust + 2 }),
    headers: { "Content-Type": "application/json" }
  });

  // 5. Review statüsünü güncelle
  await fetch(`${env.FIREBASE_DB_URL}/reviews/${reviewId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({ status: "approved", reviewedAt: Date.now() }),
    headers: { "Content-Type": "application/json" }
  });

  // 6. İşlem geçmişi (Transaction) ekle (Reviewer için)
  const txId = "tx_" + Date.now();
  await fetch(`${env.FIREBASE_DB_URL}/transactions/${txId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PUT",
    body: JSON.stringify({
      id: txId,
      userId: review.reviewerId,
      amount: pricePerReview,
      type: "review_earnings",
      createdAt: Date.now(),
      listingId: review.listingId,
      description: "Görev Onaylandı"
    }),
    headers: { "Content-Type": "application/json" }
  });

  // 7. Notification Ekle (Reviewer için)
  const notifId = "notif_" + Date.now();
  await fetch(`${env.FIREBASE_DB_URL}/notifications/${notifId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PUT",
    body: JSON.stringify({
      id: notifId,
      userId: review.reviewerId,
      title: "Görev Onaylandı!",
      message: "Tebrikler, teslim ettiğin görev onaylandı ve bakiye hesabına geçti.",
      type: "reviewApproved",
      relatedId: review.listingId,
      isRead: false,
      createdAt: Date.now()
    }),
    headers: { "Content-Type": "application/json" }
  });

  return new Response(JSON.stringify({ success: true }), { headers });
}

async function handleRejectReview(request, env, headers) {
  const uid = await verifyAuthToken(request, env);
  const { reviewId, reason } = await request.json();

  if (!reviewId || !reason) {
    return new Response(JSON.stringify({ error: "Eksik parametre" }), { status: 400, headers });
  }

  // 1. Review'u çek
  const reviewRes = await fetch(`${env.FIREBASE_DB_URL}/reviews/${reviewId}.json?auth=${env.FIREBASE_SECRET}`);
  const review = await reviewRes.json();
  if (!review || (review.status !== "submitted" && review.status !== "pending")) {
    throw new Error("Geçersiz veya daha önce işlenmiş yorum");
  }

  // 2. Listing'i çek ve sahibini doğrula
  const listingRes = await fetch(`${env.FIREBASE_DB_URL}/listings/${review.listingId}.json?auth=${env.FIREBASE_SECRET}`);
  const listing = await listingRes.json();
  const actorRes = await fetch(`${env.FIREBASE_DB_URL}/users/${uid}.json?auth=${env.FIREBASE_SECRET}`);
  const actor = await actorRes.json();
  const isAdmin = ((actor && actor.email) || "").toLowerCase() === "colorsnative@gmail.com";
  if (!listing || (listing.ownerId !== uid && !isAdmin)) {
    throw new Error("Bu işlemi yapmak için yetkiniz yok");
  }

  // 3. Review statüsünü güncelle
  await fetch(`${env.FIREBASE_DB_URL}/reviews/${reviewId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({
      status: "rejected",
      rejectionReason: reason,
      reviewedAt: Date.now(),
    }),
    headers: { "Content-Type": "application/json" },
  });

  // 4. Reviewer'ın Trust Score'unu düşür (-5)
  const reviewerRes = await fetch(`${env.FIREBASE_DB_URL}/users/${review.reviewerId}.json?auth=${env.FIREBASE_SECRET}`);
  const reviewer = await reviewerRes.json();
  const currentTrust = reviewer.trustScore || 0;
  await fetch(`${env.FIREBASE_DB_URL}/users/${review.reviewerId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PATCH",
    body: JSON.stringify({ trustScore: currentTrust - 5 }),
    headers: { "Content-Type": "application/json" },
  });

  // 5. Reviewer'a bildirim gönder
  const notifId = "notif_rej_" + Date.now();
  await fetch(`${env.FIREBASE_DB_URL}/notifications/${notifId}.json?auth=${env.FIREBASE_SECRET}`, {
    method: "PUT",
    body: JSON.stringify({
      id: notifId,
      userId: review.reviewerId,
      title: "Kanıt Reddedildi",
      message: `Gönderdiğiniz görev kanıtı reddedildi. Sebep: ${reason}`,
      type: "reviewRejected",
      relatedId: review.listingId,
      isRead: false,
      createdAt: Date.now(),
    }),
    headers: { "Content-Type": "application/json" },
  });

  return new Response(JSON.stringify({ success: true }), { headers });
}

// ------ SÜRESİ DOLAN REVIEW TEMİZLİĞİ ------

async function cleanupExpiredReviews(env) {
  // Tüm review'ları çek
  const reviewsUrl = `${env.FIREBASE_DB_URL}/reviews.json?auth=${env.FIREBASE_SECRET}`;
  const res = await fetch(reviewsUrl);
  const reviews = await res.json();

  if (!reviews || typeof reviews !== 'object') return 'Temizlenecek review yok.';

  const now = Date.now();
  let expiredCount = 0;

  for (const [reviewId, review] of Object.entries(reviews)) {
    // Sadece pending (kanıt yüklenmemiş) review'ları kontrol et
    if (review.status !== 'pending') continue;

    const deadline = review.deadline || 0;
    if (deadline > 0 && now > deadline) {
      // 1. Süresi dolmuş review'ı sil (kontenjan otomatik açılır)
      await fetch(`${env.FIREBASE_DB_URL}/reviews/${reviewId}.json?auth=${env.FIREBASE_SECRET}`, {
        method: 'DELETE',
      });

      // 2. Reviewer'a bildirim gönder
      const notifId = 'notif_exp_' + Date.now() + '_' + expiredCount;
      await fetch(`${env.FIREBASE_DB_URL}/notifications/${notifId}.json?auth=${env.FIREBASE_SECRET}`, {
        method: 'PUT',
        body: JSON.stringify({
          id: notifId,
          userId: review.reviewerId,
          title: 'Görev Süresi Doldu ⏰',
          message: 'Kabul ettiğiniz görevin 48 saatlik süresi doldu ve görev iptal edildi. Lütfen bir sonraki görevlerinizi zamanında tamamlayın.',
          type: 'reviewExpired',
          relatedId: review.listingId,
          isRead: false,
          createdAt: Date.now(),
        }),
        headers: { 'Content-Type': 'application/json' },
      });

      expiredCount++;
      console.log(`Expired review silindi: ${reviewId} (reviewer: ${review.reviewerId})`);
    }
  }

  return `Temizlenen süresi dolmuş görev: ${expiredCount}`;
}

// ------ DEADLINE HATIRLATMA BİLDİRİMİ ------

async function sendDeadlineReminders(env) {
  const reviewsUrl = `${env.FIREBASE_DB_URL}/reviews.json?auth=${env.FIREBASE_SECRET}`;
  const res = await fetch(reviewsUrl);
  const reviews = await res.json();

  if (!reviews || typeof reviews !== 'object') return 'Hatırlatılacak review yok.';

  const now = Date.now();
  const SIX_HOURS_MS = 6 * 60 * 60 * 1000;
  let reminderCount = 0;

  for (const [reviewId, review] of Object.entries(reviews)) {
    // Sadece pending review'lar ve daha önce hatırlatma gönderilmemişler
    if (review.status !== 'pending') continue;
    if (review.reminderSent) continue;

    const deadline = review.deadline || 0;
    if (deadline <= 0) continue;

    const timeLeft = deadline - now;

    // Deadline'a 6 saat veya daha az kaldıysa hatırlat
    if (timeLeft > 0 && timeLeft <= SIX_HOURS_MS) {
      const hoursLeft = Math.ceil(timeLeft / (60 * 60 * 1000));

      // 1. Hatırlatma bildirimini gönder
      const notifId = 'notif_rem_' + Date.now() + '_' + reminderCount;
      await fetch(`${env.FIREBASE_DB_URL}/notifications/${notifId}.json?auth=${env.FIREBASE_SECRET}`, {
        method: 'PUT',
        body: JSON.stringify({
          id: notifId,
          userId: review.reviewerId,
          title: 'Görev Süreniz Azalıyor ⚠️',
          message: `Kabul ettiğiniz görevin tamamlanması için yaklaşık ${hoursLeft} saat kaldı. Ekran görüntüsünü yükleyerek görevinizi tamamlayın!`,
          type: 'deadlineReminder',
          relatedId: review.listingId,
          isRead: false,
          createdAt: Date.now(),
        }),
        headers: { 'Content-Type': 'application/json' },
      });

      // 2. Review'a reminderSent flag'ini ekle (tekrar göndermesin)
      await fetch(`${env.FIREBASE_DB_URL}/reviews/${reviewId}.json?auth=${env.FIREBASE_SECRET}`, {
        method: 'PATCH',
        body: JSON.stringify({ reminderSent: true }),
        headers: { 'Content-Type': 'application/json' },
      });

      reminderCount++;
    }
  }

  return `Gönderilen hatırlatma: ${reminderCount}`;
}

// ------ MEVCUT (ESKİ) DEPOSIT MANTIĞI ------

async function processPendingDeposits(env) {
  const MASTER_WALLET = env.MASTER_WALLET;
  const USDT_CONTRACT = '0x55d398326f99059ff775485246999027b3197955';
  const TRANSFER_TOPIC = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef';
  const BSC_RPC = 'https://bsc-mainnet.nodereal.io/v1/64a9df0874fb4a93b9d0a3849de012d3';
  
  const intentsUrl = `${env.FIREBASE_DB_URL}/deposit_intents.json?orderBy="status"&equalTo="pending"&auth=${env.FIREBASE_SECRET}`;
  const intentsResponse = await fetch(intentsUrl);
  const intentsData = await intentsResponse.json();

  if (!intentsData || intentsData.error) return "Bekleyen ödeme emri yok.";

  const EXPIRATION_MS = 2 * 60 * 60 * 1000; // 2 hours
  const now = Date.now();
  let expiredCount = 0;

  // Önce süresi dolan faturalari temizle
  for (const [intentId, intent] of Object.entries(intentsData)) {
    if (now - intent.createdAt > EXPIRATION_MS) {
      await fetch(`${env.FIREBASE_DB_URL}/deposit_intents/${intentId}.json?auth=${env.FIREBASE_SECRET}`, {
        method: 'DELETE',
      });
      if (intent.txId) {
        await fetch(`${env.FIREBASE_DB_URL}/transactions/${intent.txId}.json?auth=${env.FIREBASE_SECRET}`, {
          method: 'PATCH',
          body: JSON.stringify({ description: 'Bakiye Yükleme (İptal Edildi - Süre Aşımı)' }),
        });
      }
      delete intentsData[intentId];
      expiredCount++;
    }
  }

  if (Object.keys(intentsData).length === 0) return `Temizlenen eski kayıt: ${expiredCount}. Taranacak yeni işlem yok.`;

  // BSC RPC ile son ~1.5 saatteki USDT transferlerini tara (BSC ~2.3 blok/sn, 10000 blok ≈ 1.2 saat)
  const blockRes = await fetch(BSC_RPC, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', method: 'eth_blockNumber', params: [], id: 1 }),
  });
  const blockData = await blockRes.json();
  if (!blockData.result) return "RPC blok numarasi alinamadi: " + JSON.stringify(blockData);
  const currentBlock = parseInt(blockData.result, 16);
  const fromBlock = '0x' + (currentBlock - 10000).toString(16);

  const toAddressPadded = '0x000000000000000000000000' + MASTER_WALLET.slice(2).toLowerCase();

  const logsRes = await fetch(BSC_RPC, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      jsonrpc: '2.0',
      method: 'eth_getLogs',
      params: [{
        fromBlock: fromBlock,
        toBlock: 'latest',
        address: USDT_CONTRACT,
        topics: [TRANSFER_TOPIC, null, toAddressPadded],
      }],
      id: 1,
    }),
  });
  const logsData = await logsRes.json();

  if (logsData.error) return "RPC hata: " + JSON.stringify(logsData.error);
  if (!logsData.result || logsData.result.length === 0) return "Zincirde yeni transfer yok.";

  let matchedCount = 0;
  const usedTxHashes = new Set();

  for (const [intentId, intent] of Object.entries(intentsData)) {
    for (const log of logsData.result) {
      if (usedTxHashes.has(log.transactionHash)) continue;
      const receivedUsdtParsed = parseInt(log.data, 16) / 1e18;
      if (Math.abs(receivedUsdtParsed - intent.exactAmountUsdt) < 0.00001) {
        usedTxHashes.add(log.transactionHash);
        await completeDeposit(env, intentId, intent, log.transactionHash);
        matchedCount++;
        break;
      }
    }
  }

  return `Tarama Bitti. Onaylanan Fatura Sayısı: ${matchedCount}`;
}

async function completeDeposit(env, intentId, intentData, txHash) {
  const deleteIntentUrl = `${env.FIREBASE_DB_URL}/deposit_intents/${intentId}.json?auth=${env.FIREBASE_SECRET}`;
  // Veriyi kalıcı olarak sil (Kayıt sadece 'transactions' ta saklanacak)
  await fetch(deleteIntentUrl, {
    method: 'DELETE'
  });

  const userUrl = `${env.FIREBASE_DB_URL}/users/${intentData.userId}.json?auth=${env.FIREBASE_SECRET}`;
  const userRes = await fetch(userUrl);
  const user = await userRes.json();

  if (user) {
    const newBalance = (user.walletBalance || 0) + intentData.amountTry;
    await fetch(userUrl, {
      method: 'PATCH',
      body: JSON.stringify({ walletBalance: newBalance }),
      headers: { 'Content-Type': 'application/json' }
    });

    if (intentData.txId) {
      await fetch(`${env.FIREBASE_DB_URL}/transactions/${intentData.txId}.json?auth=${env.FIREBASE_SECRET}`, {
        method: 'PATCH',
        body: JSON.stringify({ 
          description: 'Bakiye Yükleme (Tamamlandı)',
          balanceAfter: newBalance,
          txHash: txHash // blockchain kanıtını kalıcı işleme kaydet
        }),
        headers: { 'Content-Type': 'application/json' }
      });
    }
  }
}

// ------ ÇEKİM İŞLEMLERİNİ (USER WALLET ÜZERİNDEN) OTOMATİK TARAMA ------

async function processPendingWithdrawals(env) {
  const USDT_CONTRACT = '0x55d398326f99059ff775485246999027b3197955';
  const TRANSFER_TOPIC = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef';
  const BSC_RPC = 'https://bsc-mainnet.nodereal.io/v1/64a9df0874fb4a93b9d0a3849de012d3';
  const usdToTryRate = await fetchUsdtTryRate(); // Binance API'den dinamik kur

  const requestsUrl = `${env.FIREBASE_DB_URL}/withdraw_requests.json?orderBy="status"&equalTo="pending"&auth=${env.FIREBASE_SECRET}`;
  const response = await fetch(requestsUrl);
  const requestsData = await response.json();

  if (!requestsData) return "Bekleyen çekim emri yok.";

  // Son blok numarasını al
  const blockRes = await fetch(BSC_RPC, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', method: 'eth_blockNumber', params: [], id: 1 }),
  });
  const blockData = await blockRes.json();
  const currentBlock = parseInt(blockData.result, 16);
  const fromBlock = '0x' + (currentBlock - 10000).toString(16);

  let matchedCount = 0;
  for (const [reqId, request] of Object.entries(requestsData)) {
    if (request.payoutMethod === "iban") continue;
    if (!request.address || !request.amount) continue;

    const fromAddressPadded = '0x000000000000000000000000' + env.MASTER_WALLET.slice(2).toLowerCase();
    const toAddressPadded = '0x000000000000000000000000' + request.address.slice(2).toLowerCase();

    const logsRes = await fetch(BSC_RPC, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        jsonrpc: '2.0',
        method: 'eth_getLogs',
        params: [{
          fromBlock: fromBlock,
          toBlock: 'latest',
          address: USDT_CONTRACT,
          topics: [TRANSFER_TOPIC, null, toAddressPadded], // changed fromAddressPadded to null to allow Admin to send via Binance
        }],
        id: 1,
      }),
    });
    const logsData = await logsRes.json();

    if (!logsData.result || logsData.result.length === 0) continue;

    for (const log of logsData.result) {
      const receivedUsdtParsed = parseInt(log.data, 16) / 1e18;
      const expectedUsdt = request.amount / usdToTryRate;

      if (Math.abs(receivedUsdtParsed - expectedUsdt) < 2.0) {
        await completeWithdrawal(env, reqId, request, log.transactionHash);
        matchedCount++;
        break;
      }
    }

    await new Promise(r => setTimeout(r, 100));
  }
  return `Çekim Tarama Bitti. Onaylanan: ${matchedCount}`;
}

async function completeWithdrawal(env, reqId, requestData, txHash) {
  const updateReqUrl = `${env.FIREBASE_DB_URL}/withdraw_requests/${reqId}.json?auth=${env.FIREBASE_SECRET}`;
  await fetch(updateReqUrl, {
    method: 'PATCH',
    body: JSON.stringify({ status: 'completed', txHash: txHash, updatedAt: Date.now() }),
    headers: { 'Content-Type': 'application/json' }
  });

  if (requestData.txId) {
    const updateTxUrl = `${env.FIREBASE_DB_URL}/transactions/${requestData.txId}.json?auth=${env.FIREBASE_SECRET}`;
    await fetch(updateTxUrl, {
      method: 'PATCH',
      body: JSON.stringify({ description: 'Çekim Tamamlandı' }),
      headers: { 'Content-Type': 'application/json' }
    });
  }
}
