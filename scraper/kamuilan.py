import hashlib
import json
import re
from datetime import date, timedelta
from urllib.parse import urljoin

from bs4 import BeautifulSoup

BASE = "https://kamuilan.sbb.gov.tr/"

AYLAR = {
    "ocak": 1, "şubat": 2, "mart": 3, "nisan": 4, "mayıs": 5, "haziran": 6,
    "temmuz": 7, "ağustos": 8, "eylül": 9, "ekim": 10, "kasım": 11, "aralık": 12,
}


def _norm(s: str) -> str:
    return s.replace("İ", "i").replace("I", "ı").lower()


def _tarih_araligi(metin: str, bugun: date):
    """'( 18 Ocak - 20 Ocak)' -> (baslangic, bitis). Yıl yok, tahmin edilir."""
    m = re.search(
        r"\(\s*(\d{1,2})\s+([^\s\d-]+)\s*-\s*(\d{1,2})\s+([^\s\d)]+)\s*\)", metin
    )
    if not m:
        return None, None
    g1, a1, g2, a2 = m.groups()
    ay1, ay2 = AYLAR.get(_norm(a1)), AYLAR.get(_norm(a2))
    if not ay1 or not ay2:
        return None, None
    try:
        for yil in (bugun.year - 1, bugun.year, bugun.year + 1):
            bitis = date(yil, ay2, int(g2))
            if bitis >= bugun - timedelta(days=60):
                break
        baslangic = date(bitis.year, ay1, int(g1))
        if baslangic > bitis:
            baslangic = date(bitis.year - 1, ay1, int(g1))
    except ValueError:
        return None, None
    return baslangic, bitis


def _yayin_tarihi(li, bugun: date):
    """<time><h4>1</h4><h3>Aralık</h3></time> -> date (yıl bugüne göre tahmin)."""
    t = li.select_one("time.cbp_tmtime")
    if not t or not t.find("h4") or not t.find("h3"):
        return None
    gun = re.sub(r"\D", "", t.find("h4").get_text())
    ay = AYLAR.get(_norm(t.find("h3").get_text(strip=True)))
    if not gun or not ay:
        return None
    try:
        d = date(bugun.year, ay, int(gun))
        if d > bugun:
            d = date(bugun.year - 1, ay, int(gun))
        return d
    except ValueError:
        return None


def kart_ayristir(a_tag, bugun: date, yayin: date | None) -> dict:
    kurum_el = a_tag.select_one("p.alt_p1")
    p2 = a_tag.select_one("p.alt_p2")

    kurum = kurum_el.get_text(strip=True) if kurum_el else ""
    em = p2.find("em") if p2 else None
    tarih_metni = em.get_text(" ", strip=True) if em else ""
    if em:
        em.extract()
    baslik = p2.get_text(" ", strip=True) if p2 else ""

    m = re.match(r"\s*(\d+)\s", baslik)
    kadro = int(m.group(1)) if m else 0

    baslangic, bitis = _tarih_araligi(tarih_metni, bugun)
    href = a_tag.get("href", "")

    return {
        "id": "kamuilan-" + hashlib.sha1(href.encode()).hexdigest()[:12],
        "kurum": kurum,
        "baslik": baslik,
        "kadro_sayisi": kadro,
        "ogrenimler": [],
        "kpss_turu": None,
        "taban_puan": None,
        "cinsiyet_sarti": None,
        "sertifika_sartlari": [],
        "il": None,
        "nitelik_metni": None,
        "basvuru_baslangic": baslangic.isoformat() if baslangic else None,
        "son_basvuru": bitis.isoformat() if bitis else None,
        "yayin_tarihi": (yayin or bugun).isoformat(),
        "kaynak": "kamuilan",
        "kaynak_url": urljoin(BASE, href),
    }


def sayfa_ayristir(html: str, bugun: date | None = None) -> list[dict]:
    bugun = bugun or date.today()
    soup = BeautifulSoup(html, "html.parser")
    liste = soup.select("ul#nav2 > li")
    if not liste:
        # Sessizce boş dönme: site yapısı değişmiş olabilir
        raise RuntimeError("ul#nav2 bulunamadı, sayfa yapısı değişmiş olabilir")

    sonuc = []
    for li in liste:
        yayin = _yayin_tarihi(li, bugun)
        for a in li.select("a.xx"):
            if a.select_one("p.alt_p1"):
                sonuc.append(kart_ayristir(a, bugun, yayin))
    return sonuc


if __name__ == "__main__":
    ornek = """
    <ul id="nav2" class="cbp_tmtimeline">
      <li><time class="cbp_tmtime"><h4>1</h4><h3>Aralık</h3></time>
        <div class="cbp_tmlabel">
          <a href="ilanDetay.aspx?kod=ABC%2fDEF" class="xx " target="_blank"><div>
            <p class="alt_p1">MUCUR BELEDİYE BAŞKANLIĞI</p>
            <p class="alt_p2"> 1 MEMUR ALACAK<em> ( 18 Ocak - 20 Ocak) </em> </p>
          </div></a>
          <a href="ilanDetay.aspx?kod=XYZ" class="xx " target="_blank"><div>
            <p class="alt_p1">MİLLİ EĞİTİM BAKANLIĞI</p>
            <p class="alt_p2"> 450 SÖZLEŞMELİ EĞİTİM PERSONELİ ALACAK<em> ( 1 Aralık - 4 Aralık) </em> </p>
          </div></a>
        </div></li>
      <li><time class="cbp_tmtime"><h4>30</h4><h3>Kasım</h3></time>
        <div class="cbp_tmlabel">
          <a href="ilanDetay.aspx?kod=QQQ" class="xx "><div>
            <p class="alt_p1">KONYA TEKNİK ÜNİVERSİTESİ</p>
            <p class="alt_p2"> 1 ÖĞRETİM ÜYESİ ALACAK<em> ( 30 Kasım - 14 Aralık) </em> </p>
          </div></a>
        </div></li>
    </ul>"""
    for x in sayfa_ayristir(ornek, bugun=date(2026, 12, 1)):
        print(x["yayin_tarihi"], x["kurum"], x["kadro_sayisi"], x["son_basvuru"])