import json
import re
import sys
from datetime import date
from pathlib import Path

YUKSEK = r"y[üu]ksek\s*lisans|lisans[üu]st[üu]|doktora"
ONLISANS = r"[öo]n\s*lisans|meslek\s*y[üu]ksek\s*okul"
LISANS = r"lisans|fak[üu]lte"
LISE = r"\blise|orta[öo][ğg]retim"
ILKOGRETIM = r"ilk[öo][ğg]retim|ortaokul|ilkokul"

KOMBINE_CINSIYET = (
    r"kad[ıi]n\s*/\s*erkek|erkek\s*/\s*kad[ıi]n|kad[ıi]n\s+ve\s+erkek|"
    r"erkek\s+ve\s+kad[ıi]n|fark\s*etmez"
)

AYLAR = {
    "ocak": 1, "şubat": 2, "mart": 3, "nisan": 4, "mayıs": 5, "haziran": 6,
    "temmuz": 7, "ağustos": 8, "eylül": 9, "ekim": 10, "kasım": 11, "aralık": 12,
}


def norm(s: str) -> str:
    # Türkçe İ/I dönüşümü; uzunluk korunur, indeksler orijinalle aynı kalır
    return s.replace("İ", "i").replace("I", "ı").lower()


# ---------- Ortak yardımcılar ----------

def _ogrenimler(n: str) -> list[str]:
    bulunan = []
    if re.search(YUKSEK, n):
        bulunan.append("yuksekLisans")
    tmp = re.sub(YUKSEK, " ", n)
    if re.search(ONLISANS, tmp):
        bulunan.append("onlisans")
    tmp = re.sub(ONLISANS, " ", tmp)
    if re.search(LISANS, tmp):
        bulunan.append("lisans")
    if re.search(LISE, n):
        bulunan.append("lise")
    if re.search(ILKOGRETIM, n):
        bulunan.append("ilkogretim")
    return bulunan


def _cinsiyet(n: str):
    kombine = re.search(KOMBINE_CINSIYET, n)
    kalan = re.sub(KOMBINE_CINSIYET, " ", n)
    erkek = re.search(r"\berkek\b", kalan)
    kadin = re.search(r"\bkad[ıi]n\b", kalan)
    if kombine and not erkek and not kadin:
        return "farketmez"
    if not kombine and erkek and not kadin:
        return "erkek"
    if not kombine and kadin and not erkek:
        return "kadin"
    return None


def _surucu_belgeleri(n: str) -> list[str]:
    sonuc = []
    for sinif in re.findall(
        r"\(?\b([a-e])\b\)?\s+s[ıi]n[ıi]f[ıi]\s+s[üu]r[üu]c[üu]\s+belge", n
    ):
        ad = f"Sürücü belgesi ({sinif.upper()})"
        if ad not in sonuc:
            sonuc.append(ad)
    return sonuc


def _sertifikalar(n: str) -> list[str]:
    sonuc = _surucu_belgeleri(n)
    if re.search(r"avukatl[ıi]k\s+ruhsatname", n):
        sonuc.append("Avukatlık ruhsatnamesi")
    if re.search(r"[öo]zel\s+g[üu]venlik\s+g[öo]revlisi\s+kimlik", n):
        sonuc.append("Güvenlik görevlisi sertifikası")
    return sonuc


def _basvuru_tarihleri(metin: str):
    m = re.search(
        r"(\d{1,2})[/.](\d{1,2})[/.](\d{4})\s*[-–]\s*(\d{1,2})[/.](\d{1,2})[/.](\d{4})",
        metin,
    )
    if not m:
        return None, None
    g1, a1, y1, g2, a2, y2 = map(int, m.groups())
    try:
        return date(y1, a1, g1).isoformat(), date(y2, a2, g2).isoformat()
    except ValueError:
        return None, None


def _temiz_metin(ham: str) -> str:
    return " ".join(ham.split())


def _tur_sirala(turler) -> list[str]:
    return [f"P{t}" for t in sorted(set(turler), key=int)]


# ---------- Biçim A: tablolu ilan (belediye memur ilanları) ----------

def _bolge(metin: str):
    """Tablo bölgesi: 'Niteliği' başlığından 'BAŞVURU GENEL'e kadar."""
    n = norm(metin)
    b = re.search(r"niteli[ğg]i", n)
    if not b:
        return None, None
    s = b.end()
    e = re.search(r"ba[şs]vuru\s+genel", n[s:])
    if not e:
        return None, None  # bitişi bulamazsak tahmin etme
    e = s + e.start()
    return n[s:e], metin[s:e]


def _kpss_tablo(n: str):
    """Tablo satırlarındaki (tür, puan) çiftleri. 'P3 55' ve 'P3 En az 60 puan'."""
    onek = r"(?<![a-zçğıöşü])(?:kpss\s*)?p\s?\(?(\d{1,3})\)?"
    ciftler = re.findall(
        onek + r"\s+(?:en\s+az\s+)?(\d{2,3}(?:[.,]\d+)?)(?!\d)", n
    )
    return [(t, float(p.replace(",", "."))) for t, p in ciftler]


def _kpss_ozet(ciftler):
    """-> (kpss_turu, taban_puan, kpss_turleri, kadro_cesitli)"""
    turler = {t for t, _ in ciftler}
    if not turler:
        return None, None, [], False
    liste = _tur_sirala(turler)
    puanlar = {p for _, p in ciftler}
    taban = next(iter(puanlar)) if len(puanlar) == 1 else None
    if len(turler) > 1:
        return None, taban, liste, True
    return liste[0], taban, liste, len(puanlar) > 1


# ---------- Biçim B: giriş sınavı duyurusu (Gelir İdaresi) ----------

def _duyuru_bolge(metin: str):
    n = norm(metin)
    b = re.search(r"s[ıi]nav\s+ba[şs]vuru\s+[şs]artlar[ıi]", n)
    if not b:
        return None, None
    s = b.end()
    e = re.search(r"s[ıi]nav\s+ba[şs]vurusu", n[s:])
    if not e:
        return None, None
    e = s + e.start()
    return n[s:e], metin[s:e]


def _kpss_duyuru(n: str):
    turler = set(re.findall(
        r"(?<![a-zçğıöşü0-9])p\s?(\d{1,3})\s+puan\s+t[üu]r[üu]", n))
    puanlar = set(re.findall(r"en\s+az\s+(\d{2,3}(?:[.,]\d+)?)\s+puan", n))
    if len(turler) != 1:
        return None, None
    tur = f"P{next(iter(turler))}"
    puan = float(next(iter(puanlar)).replace(",", ".")) if len(puanlar) == 1 else None
    return tur, puan


def _en_erken_dogum(n: str):
    m = re.search(
        r"(\d{2})\.(\d{2})\.(\d{4})\s+tarih\s+ve\s+sonraki\s+do[ğg]umlular", n)
    return int(m.group(3)) if m else None


def _basvuru_duyuru(n: str):
    m = re.search(
        r"ba[şs]vurular[^.]{0,80}?(\d{1,2})\s+([a-zçğıöşü]+)\s+(\d{4})"
        r"[^.]{0,40}?ba[şs]lay[ıi]p,?\s*(\d{1,2})\s+([a-zçğıöşü]+)\s+(\d{4})", n)
    if not m:
        return None, None
    g1, a1, y1, g2, a2, y2 = m.groups()
    ay1, ay2 = AYLAR.get(a1), AYLAR.get(a2)
    if not ay1 or not ay2:
        return None, None
    try:
        return (date(int(y1), ay1, int(g1)).isoformat(),
                date(int(y2), ay2, int(g2)).isoformat())
    except ValueError:
        return None, None


def _baslik_yaz(s: str) -> str:
    s = s.replace("İ", "i").replace("I", "ı").lower()
    ilk = "İ" if s[0] == "i" else s[0].upper()
    return ilk + s[1:]


def _iller(metin: str) -> list[str]:
    n = norm(metin)
    b = re.search(r"g[öo]rev\s+yeri\s+say[ıi]", n)
    if not b:
        return []
    e = re.search(r"s[öo]zl[üu]\s+s[ıi]nava\s+kat[ıi]lma", n[b.end():])
    if not e:
        return []
    blok = metin[b.end(): b.end() + e.start()]
    sonuc = []
    for satir in blok.splitlines():
        m = re.match(r"^\s*([A-ZÇĞİÖŞÜ][^\d]*?)\s+(\d+)\s*$", satir)
        if not m:
            continue
        ad = m.group(1).strip()
        if "MERKEZ" in ad.upper():
            ad = "ANKARA"
        ad = _baslik_yaz(ad)
        if ad not in sonuc:
            sonuc.append(ad)
    return sonuc


# ---------- Biçim C: genel ilan, kadrolar farklı olabilir ----------
# AB Başkanlığı, TÜRKAK, HSK, İçişleri, Adli Tıp gibi. Burada hiçbir şeyi
# kesin şart saymıyoruz: öğrenim ve KPSS türleri birleşim olarak alınır,
# ilan "kadro_cesitli" işaretlenir ve en fazla "Kontrol et" gösterilir.

def _kpss_turleri_genel(n: str) -> list[str]:
    turler = set()
    # "KPSS P12, P14, P24 ve P29" gibi listeler ve "KPSSP(3)" yazımı
    for m in re.finditer(
        r"kpss\s*-?\s*(p\s*\(?\s*\d{1,3}\s*\)?"
        r"(?:\s*(?:,|ve|veya|/)\s*p\s*\(?\s*\d{1,3}\s*\)?)*)", n
    ):
        turler |= set(re.findall(r"p\s*\(?\s*(\d{1,3})", m.group(1)))
    turler |= set(re.findall(
        r"(?<![a-zçğıöşü0-9])p\s?(\d{1,3})\s+puan\s+t[üu]r", n))
    return _tur_sirala(turler)


def _taban_genel(n: str):
    kaynak = r"kpss|kamu\s+personeli?\s+se[çc]me"
    kaliplar = (
        r"(?:en\s+az|asgari)\s+(\d{2,3})\s*(?:\([^)]*\)\s*)?"
        r"(?:ve\s+[üu]zeri(?:nde)?\s+)?(?:kpss\s+)?puan",
        r"(\d{2,3})\s*(?:\([^)]*\)\s*)?ve\s+[üu]zeri(?:nde)?\s+(?:kpss\s+)?puan",
    )
    degerler = set()
    for kalip in kaliplar:
        for m in re.finditer(kalip, n):
            onceki = n[max(0, m.start() - 250): m.end()]
            if re.search(kaynak, onceki):  # sözlü sınav barajı gibi eşikleri alma
                degerler.add(float(m.group(1)))
    return next(iter(degerler)) if len(degerler) == 1 else None


# ---------- Ana fonksiyon ----------

def detay_ayristir(metin: str) -> dict:
    sonuc = {
        "ogrenimler": [], "kpss_turu": None, "taban_puan": None,
        "kpss_turleri": [], "kadro_cesitli": False,
        "cinsiyet_sarti": None, "sertifika_sartlari": [], "sertifika_ipucu": [],
        "il": None, "iller": [], "en_erken_dogum_yili": None,
        "nitelik_metni": None, "kpss_disi": False,
    }
    tam = norm(metin)
    kpss_var = re.search(r"kpss|kamu\s+personel\s+se[çc]me", tam) is not None

    n, ham = _bolge(metin)
    if n is not None:
        # Biçim A
        sonuc["ogrenimler"] = _ogrenimler(n)
        tur, taban, liste, cesitli = _kpss_ozet(_kpss_tablo(n))
        sonuc["kpss_turu"], sonuc["taban_puan"] = tur, taban
        sonuc["kpss_turleri"], sonuc["kadro_cesitli"] = liste, cesitli
        sonuc["cinsiyet_sarti"] = _cinsiyet(n)
        sonuc["sertifika_sartlari"] = _sertifikalar(n)
        temiz = _temiz_metin(ham)
        temiz = re.sub(
            r"^\s*Cinsiyeti\s+KPSS\s+Puan\s+Türü\s+KPSS\s+Taban\s+Puanı\s*",
            "", temiz, flags=re.IGNORECASE,
        )
        sonuc["nitelik_metni"] = temiz
        m = re.search(r"([A-ZÇĞİÖŞÜ][a-zçğıöşü]+)\s+ili\b", metin)
        if m:
            sonuc["il"] = m.group(1)
        bas, bit = _basvuru_tarihleri(metin)
        if bas:
            sonuc["basvuru_baslangic"], sonuc["son_basvuru"] = bas, bit
        return sonuc

    dn, dham = _duyuru_bolge(metin)
    if dn is not None:
        # Biçim B
        sonuc["ogrenimler"] = _ogrenimler(dn)
        tur, taban = _kpss_duyuru(dn)
        sonuc["kpss_turu"], sonuc["taban_puan"] = tur, taban
        sonuc["kpss_turleri"] = [tur] if tur else []
        cs = _cinsiyet(dn)
        if cs is None and not re.search(r"\berkek\b|\bkad[ıi]n\b", dn):
            cs = "farketmez"
        sonuc["cinsiyet_sarti"] = cs
        sonuc["sertifika_sartlari"] = _sertifikalar(dn)
        sonuc["en_erken_dogum_yili"] = _en_erken_dogum(dn)
        sonuc["nitelik_metni"] = _temiz_metin(dham)
        sonuc["iller"] = _iller(metin)
        if len(sonuc["iller"]) == 1:
            sonuc["il"] = sonuc["iller"][0]
        bas, bit = _basvuru_duyuru(tam)
        if bas:
            sonuc["basvuru_baslangic"], sonuc["son_basvuru"] = bas, bit
        return sonuc

    if not kpss_var:
        sonuc["kpss_disi"] = True  # tablo yok ve KPSS hiç geçmiyor
        return sonuc

    # Biçim C
    turler = _kpss_turleri_genel(tam)
    sonuc["ogrenimler"] = _ogrenimler(tam)
    sonuc["kpss_turleri"] = turler
    sonuc["kpss_turu"] = turler[0] if len(turler) == 1 else None
    sonuc["taban_puan"] = _taban_genel(tam)
    sonuc["sertifika_ipucu"] = _sertifikalar(tam)  # zorunlu sayma: kadroya göre değişir
    sonuc["kadro_cesitli"] = True
    return sonuc


MUCUR = """Kırşehir ili Mucur Belediye Başkanlığı bünyesinde, 657 sayılı kanuna tabi
Sıra No Kadro Unvanı Hizmet Sınıfı Kadro Derecesi Kadro Adedi Niteliği Cinsiyeti
KPSS Puan Türü KPSS Taban Puanı
1 Memur GİH 10 1
Lisans düzeyinde eğitim veren fakültelerin;
İşletme, İstatistik, İktisat programlarının birinden
mezun olmak-En az (B) sınıfı sürücü belgesine
sahip olmak.
Kadın/Erkek P3 55
BAŞVURU GENEL VE ÖZEL ŞARTLARI
a) Başvurular elektronik ortamda, 18/01/2027 - 20/01/2027 tarihleri arasında"""

ALANLAR = ("ogrenimler", "kpss_turu", "kpss_turleri", "taban_puan", "kadro_cesitli",
           "cinsiyet_sarti", "sertifika_sartlari", "sertifika_ipucu",
           "en_erken_dogum_yili", "kpss_disi")


def _ozet(ad: str, d: dict):
    print(ad)
    for k in ALANLAR:
        print(f"  {k}: {d.get(k)}")
    print(f"  iller ({len(d['iller'])}): {d['iller'][:4]}")


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "ornekler":
        for f in sorted((Path(__file__).parent / "ornekler").glob("*.txt")):
            _ozet(f.name, detay_ayristir(f.read_text(encoding="utf-8")))
            print()
    else:
        print(json.dumps(detay_ayristir(MUCUR), ensure_ascii=False, indent=2))