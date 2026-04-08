/**
 * Ücretsiz AppYorum USDT Ödeme Geçidi (Cloudflare Worker)
 * 
 * Kurulum:
 * 1. Cloudflare hesabı açın (Tamamen Ücretsizdir).
 * 2. Yeni bir "Worker" oluşturun ve bu kodu içine yapıştırın.
 * 3. Settings > Variables kısmına şu değişkenleri ekleyin:
 *    - FIREBASE_DB_URL  => (Örn: https://appyorum-xxxxx.firebaseio.com)
 *    - FIREBASE_SECRET  => (Database Secret veya Service Account Key)
 *    - BSCSCAN_API_KEY  => (bscscan.com'dan alınan ücretsiz API Key)
 *    - MASTER_WALLET    => (Sizin şirket USDT BEP20 cüzdan adresiniz)
 * 
 * 4. BscScan API'si üzerinden cüzdanınızı okur, benzersiz küsürata (örneğin 10.1234 USDT) 
 *    sahip transferleri Firebase'deki "deposit_intents" tablosunda eşleştirir 
 *    ve eşleşirse "completed" yapar, ardından kullanıcının "walletBalance" değerini artırır.
 */

export default {
  async fetch(request, env, ctx) {
    // 1. Gelen GET/POST isteğine göre basit bir tetikleme yapacağız.
    // İleride bu worker'ı Cron Triggers ile (her 1 dakikada bir otomatik) çalıştırabilirsiniz.
    
    try {
      const result = await processPendingDeposits(env);
      return new Response(JSON.stringify({ status: 'success', data: result }), {
        headers: { 'Content-Type': 'application/json' },
      });
    } catch (error) {
      return new Response(JSON.stringify({ status: 'error', message: error.message }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      });
    }
  },
};

// ------ ÇEKİRDEK İŞ MANTIĞI ------

async function processPendingDeposits(env) {
  const MASTER_WALLET = env.MASTER_WALLET;
  const USDT_CONTRACT = '0x55d398326f99059ff775485246999027b3197955'; // BSC ağındaki standart Tether (USDT) sözleşme adresi
  
  // 1. Firebase'den "bekleyen" (pending) ödeme niyetlerini çek
  const intentsUrl = `${env.FIREBASE_DB_URL}/deposit_intents.json?orderBy="status"&equalTo="pending"&auth=${env.FIREBASE_SECRET}`;
  const intentsResponse = await fetch(intentsUrl);
  const intentsData = await intentsResponse.json();
  
  if (!intentsData) {
    return "Bekleyen ödeme emri yok.";
  }

  // 2. BSCScan'den Ana şirketin hesabına gelen SON (örn. son 20) USDT işlemlerini çek
  const bscScanUrl = `https://api.bscscan.com/api?module=account&action=tokentx&contractaddress=${USDT_CONTRACT}&address=${MASTER_WALLET}&page=1&offset=20&sort=desc&apikey=${env.BSCSCAN_API_KEY}`;
  const txResponse = await fetch(bscScanUrl);
  const txData = await txResponse.json();

  if (txData.status !== "1" || !txData.result) {
    return "BscScan listesinde yeni transfer yok veya API sınırı dolu.";
  }

  const transactions = txData.result;
  let matchedCount = 0;

  // 3. Eşleştirme Motoru (Fractional Matching)
  for (const [intentId, intent] of Object.entries(intentsData)) {
    // intent.exactAmountUsdt -> 10.1234
    
    // İşlemleri dön: Bize gelen (to === MASTER_WALLET) ve değer olarak eşleşen var mı?
    for (const tx of transactions) {
      if (tx.to.toLowerCase() === MASTER_WALLET.toLowerCase()) {
        
        // BscScan'de USDT 18 küsüratlıdır (decimals=18).
        // Örnek: "10123400000000000000" => 10.1234
        const receivedUsdtValueStr = tx.value;
        const receivedUsdtParsed = parseFloat(receivedUsdtValueStr) / 1e18;
        
        // Eğer 10.1234 === 10.1234 ise: (Float hassasiyetini korumak için epsilon sınaması)
        if (Math.abs(receivedUsdtParsed - intent.exactAmountUsdt) < 0.00001) {
            
          // EŞLEŞME BAŞARILI!
          await completeDeposit(env, intentId, intent, tx.hash);
          matchedCount++;
          break; // O intent eşleşti, bir sonraki intent'e geç.
        }
      }
    }
  }

  return `Tarama Bitti. Onaylanan Fatura Sayısı: ${matchedCount}`;
}

async function completeDeposit(env, intentId, intentData, txHash) {
  // A) Intent statutüsünü "completed" yap.
  const updateIntentUrl = `${env.FIREBASE_DB_URL}/deposit_intents/${intentId}.json?auth=${env.FIREBASE_SECRET}`;
  await fetch(updateIntentUrl, {
    method: 'PATCH',
    body: JSON.stringify({ 
      status: 'completed',
      txHash: txHash,
      updatedAt: Date.now()
    }),
    headers: { 'Content-Type': 'application/json' }
  });

  // B) Kullanıcının hesabındaki walletBalance değerini çek ve üstüne ekle
  const userUrl = `${env.FIREBASE_DB_URL}/users/${intentData.userId}.json?auth=${env.FIREBASE_SECRET}`;
  const userRes = await fetch(userUrl);
  const user = await userRes.json();
  
  if(user) {
    const newBalance = (user.walletBalance || 0) + intentData.amountTry;
    await fetch(userUrl, {
      method: 'PATCH',
      body: JSON.stringify({ walletBalance: newBalance }),
      headers: { 'Content-Type': 'application/json' }
    });
  }
}
