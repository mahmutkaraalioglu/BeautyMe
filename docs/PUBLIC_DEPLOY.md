# CosmeticXAI — Ücretsiz ve Güvenli İnternetten Paylaşım Rehberi

Arkadaşlarınızın ve jüri hocalarınızın kendi telefonlarından (evlerinden veya farklı şehirlerden) uygulamayı kullanabilmesi için **2 adet %100 ücretsiz** seçenek hazırlandı:

---

## Yöntem 1: Anında Cloudflare HTTPS Tüneli (Hesap Gerekmez, 10 Saniyede Hazır)

Bilgisayarınız açıkken arkadaşlarınızın kendi telefonlarından **HTTPS şifreli** bağlanmasını sağlar. Modemde port açılmaz ve ev IP adresiniz gizlenir.

1. Proje klasöründeki **`start_public_tunnel.bat`** dosyasına çift tıklayın.
2. Açılan pencerede şuna benzer bir adres görünecektir:
   ```text
   https://xxxx-yyyy-zzzz.trycloudflare.com
   ```
3. **Arkadaşlarınıza Gönderme (`iPhone + Android + Bilgisayar`):**
   - Oluşan `https://xxxx-yyyy-zzzz.trycloudflare.com` adresini doğrudan arkadaşlarınıza gönderin.
   - **iPhone (Safari):** Linki açın → alt menüden **Paylaş (↑) → "Ana Ekrana Ekle"** diyerek uygulama gibi kullanın.
   - **Android (Chrome):** Linki açın → sağ üst menüden **"Ana ekrana ekle"** diyerek uygulama gibi kullanın (ayrı APK kurmaya gerek yok).

> **Not:** Arayüzde (`mobile_app/`) değişiklik yaparsanız Web sürümünü güncellemek için **`build_web_pwa.bat`** dosyasını çalıştırın.

---

## Yöntem 2: 7/24 Ücretsiz Bulut Sunucu — Hugging Face Spaces (Bilgisayar Kapalıyken Bile Çalışır)

Bilgisayarınız kapalıyken bile sabit bir `https://<kullanici>-cosmeticxai.hf.space` adresiyle hem **iPhone** hem **Android** hem **Bilgisayar** tarayıcılarından kesintisiz çalışması için (**16 GB RAM, 2 vCPU, %100 ücretsiz**):

1. [huggingface.co](https://huggingface.co) üzerinden ücretsiz hesap açın → **New Space** → SDK olarak **Docker (Blank)** seçin (Donanım: **CPU basic • Free**).
2. `backend/` klasöründeki şu dosya ve klasörleri Space'e yükleyin:
   - `Dockerfile`, `.dockerignore`, `requirements.txt`
   - `api/`, `src/`, `models/`, `web_dist/`
   - `data/processed/cosing_dictionary.sqlite`
3. Space "Running" olduğunda sabit Web adresiniz hazır olur:
   - `https://<kullanici>-<space-adi>.hf.space`

---

## Aktif Güvenlik Önlemleri (`backend/src/security.py`)
- **DDoS & Brute-Force Hız Sınırı (Rate Limiting):** Giriş/kayıt için IP başına 5 dakikada en fazla `20` deneme; ağır ML/OCR çağrıları için dakikada `35` istek sınırı (`HTTP 429`).
- **6 MB İstek Boyutu Sınırı:** Aşırı büyük paketlerle bellek taşması engellenir (`HTTP 413`).
- **Swagger / Docs Gizleme (`COSMETICXAI_PUBLIC_MODE=1`):** İnternete açık modda `/docs`, `/redoc` ve `/openapi.json` kapatılır.
- **Opsiyonel Uygulama Anahtarı (`X-App-Key`):** `COSMETICXAI_APP_KEY` tanımlandığında yetkisiz bot/tarayıcı istekleri `403` ile reddedilir.
- **HTTP Güvenlik Başlıkları:** `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Permissions-Policy`.
- **Güçlü Parola & Hash:** Kayıt ve şifre değiştirmede 5 kural + `PBKDF2-HMAC-SHA256` (120.000 iterasyon).
