import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import requests
from bs4 import BeautifulSoup
from urllib.parse import urljoin
from kamuilan import BASE
from main import UA, pdf_metni

# Kullanım: python scraper/pdf_dok.py "GELİR İDARESİ" "HİZMETLİ"
aranan = [a.upper() for a in sys.argv[1:]]
if not aranan:
    raise SystemExit('Kullanım: python scraper/pdf_dok.py "kurum" "başlıkta geçen kelime"')

s = requests.Session()
s.headers.update({"User-Agent": UA, "Accept-Language": "tr-TR,tr;q=0.9"})
r = s.get(BASE, timeout=30)
soup = BeautifulSoup(r.text, "html.parser")

for a in soup.select("ul#nav2 a.xx"):
    yazi = a.get_text(" ", strip=True).upper()
    if all(k in yazi for k in aranan):
        d = s.get(urljoin(BASE, a["href"]), headers={"Referer": BASE}, timeout=45)
        if d.content[:4] != b"%PDF":
            print("PDF değil:", yazi[:60]); continue
        ad = re.sub(r"\W+", "_", yazi)[:40]
        cikti = Path(__file__).parent / "ornekler" / f"{ad}.txt"
        cikti.parent.mkdir(exist_ok=True)
        cikti.write_text(pdf_metni(d.content), encoding="utf-8")
        print("Yazıldı:", cikti)
        break
else:
    print("Eşleşen ilan bulunamadı")