import io

import requests
from bs4 import BeautifulSoup
from pypdf import PdfReader

BASE = "https://kamuilan.sbb.gov.tr/"
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130 Safari/537.36"

s = requests.Session()
s.headers.update({"User-Agent": UA, "Accept-Language": "tr-TR,tr;q=0.9"})

# 1) Ana sayfa
r = s.get(BASE, timeout=30)
print("Ana sayfa:", r.status_code, len(r.text), "karakter")
print("Çerezler:", list(s.cookies.keys()))

soup = BeautifulSoup(r.text, "html.parser")
kartlar = soup.select("ul#nav2 a.xx")
print("Bulunan kart sayısı:", len(kartlar))
if not kartlar:
    raise SystemExit("Kart yok. Sayfa beklenen yapıda değil.")

# Mucur kartını bul, yoksa ilkini al
hedef = next(
    (a for a in kartlar if "MUCUR" in a.get_text().upper()), kartlar[0]
)
href = hedef.get("href")
print("Seçilen kart:", hedef.get_text(" ", strip=True)[:80])
print("href (ham):", href[:120], "...")

# 2) Detay isteği (Referer ile)
url = requests.compat.urljoin(BASE, href)
r2 = s.get(url, headers={"Referer": BASE}, timeout=30)
print("Detay durumu:", r2.status_code)
print("Content-Type:", r2.headers.get("Content-Type"))
print("Boyut:", len(r2.content), "bayt")

if r2.content[:4] == b"%PDF":
    okuyucu = PdfReader(io.BytesIO(r2.content))
    metin = "\n".join((p.extract_text() or "") for p in okuyucu.pages)
    print("PDF sayfa sayısı:", len(okuyucu.pages))
    print("Çıkan metin uzunluğu:", len(metin))
    print("--- ilk 500 karakter ---")
    print(metin[:500])
else:
    print("PDF değil. İlk 400 karakter:")
    print(r2.text[:400])