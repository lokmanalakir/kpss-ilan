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
    kaliplar = (
        r"\(?\b([a-e])\b\)?\s+s[ıi]n[ıi]f[ıi]\s+s[üu]r[üu]c[üu]\s+belge",
        r"\(([a-e])\)\s*s[ıi]n[ıi]f[ıi]\s*s[üu]r[üu]c[üu]\s*belge",  # boşluksuz PDF
    )
    for kalip in kaliplar:
        for sinif in re.findall(kalip, n):
            ad = f"Sürücü belgesi ({sinif.upper()})"
            if ad not in sonuc:
                sonuc.append(ad)
    return sonuc


def _sertifikalar(n: str) -> list[str]:
    sonuc = _surucu_belgeleri(n)
    if re.search(r"bilgisayar\s*sertifika|daktilo\s*ya\s*da\s*bilgisayar|bilgisayar\s*i[şs]letmen", n):
        sonuc.append("Bilgisayar işletmenliği")  # profildeki seçenekle aynı yazım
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
        r"(\d{2})[./](\d{2})[./](\d{4})\s*(?:tarih\s*)?(?:ve\s*)?"
        r"(?:sonras[ıi]nda\s*do[ğg]anlar|sonraki\s*do[ğg]umlular|sonras[ıi]\s*do[ğg]umlu)", n)
    if m:
        return int(m.group(3))
    m = re.search(
        r"(\d{1,2})\s+(?:ocak|şubat|mart|nisan|mayıs|haziran|temmuz|ağustos|eylül|ekim|kasım|aralık)"
        r"\s+(\d{4})\s*(?:tarih\s*)?(?:ve\s*)?(?:sonras[ıi]\s*do[ğg]um|sonraki\s*do[ğg]um)", n)
    return int(m.group(2)) if m else None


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


# ---------- Bölüm şartı ve tek unvan tespiti ----------

METIN_ESIGI = 1500  # bundan kısa PDF metnine güvenilmez

YUKSEK_SEVIYELER = {"onlisans", "lisans", "yuksekLisans"}


def _bolum_sarti(metin_n: str, ogrenimler: list[str]) -> bool:
    """Ön lisans ve üstü bir ilanda bölüm/program/fakülte adı geçiyorsa True."""
    if not (set(ogrenimler) & YUKSEK_SEVIYELER):
        return False
    return re.search(r"b[öo]l[üu]m|program|fak[üu]lte", metin_n) is not None


GENEL_KELIMELER = {
    "", "PERSONEL", "PERSONELİ", "MEMUR", "UZMAN", "İŞÇİ", "VE", "ENGELLİ",
    "ESKİ", "HÜKÜMLÜ", "SÖZLEŞMELİ", "ADET", "ALACAK", "KADRO", "DESTEK",
}


def _tr_buyuk(s: str) -> str:
    return s.replace("i", "İ").replace("ı", "I").upper()


def _tek_unvan(baslik: str) -> bool:
    """'5 SÖZLEŞMELİ DESTEK PERSONELİ (ŞOFÖR) ALACAK' -> True (özel unvan var).
    '1170 SÖZLEŞMELİ PERSONEL ALACAK' -> False (genel başlık, çok kadro olabilir)."""
    if not baslik:
        return False
    kelimeler = re.sub(r"\d+", " ", _tr_buyuk(baslik)).split()
    ozel = [k for k in kelimeler if k not in GENEL_KELIMELER]
    return len(ozel) > 0


def _metin_bozuk(metin: str) -> bool:
    """Kelimeler birleşik çıkmışsa (boşluksuz PDF) şart okumasına güvenme."""
    uzun = [t for t in metin.split()
            if len(t) >= 30 and re.fullmatch(r"[A-Za-zÇĞİÖŞÜçğıöşü,;()\-]+", t)]
    return len(uzun) >= 4


def _ek_sartlar(n: str, metin: str = "") -> list[str]:
    """Profilde karşılığı olmayan ama başvuruyu etkileyen şartlar."""
    sonuc = []
    if re.search(r"deneyim|tecr[üu]be", n):
        sonuc.append("İş deneyimi şartı olabilir")
    elif re.search(r"y[ıi]l[^.]{0,60}[çc]al[ıi][şs]m[ıi][şs]", n):
        sonuc.append("Mesleki çalışma deneyimi şartı olabilir")
    if re.search(r"boy\s*uzunlu[ğg]u|boy\s*ve\s*kilo|boyu", n):
        sonuc.append("Boy/kilo şartı olabilir")
    yas = re.search(r"(\d{2})\s*ya[şs][ıi]n[ıi]\s*doldurmam[ıi][şs]", n)
    tarihli = re.search(r"\d{2}\.\d{2}\.\d{4}\s*tarih\s*ve\s*sonraki\s*do[ğg]umlular", n)
    if yas and not tarihli:  # tarihli yaş sınırını zaten doğum yılı olarak alıyoruz
        sonuc.append(f"Yaş sınırı: {yas.group(1)} yaşını doldurmamış olmak")
    if metin and _metin_bozuk(metin):
        sonuc.append("PDF metni düzensiz okundu, şartları resmî ilandan oku")
    return sonuc


def _alan_sarti(n: str, ogrenimler: list[str]) -> bool:
    """Lise ilanında belirli bir alan (meslek lisesi alanı) isteniyor mu?"""
    if "lise" not in ogrenimler:
        return False
    if re.search(r"herhangi\s*bir\s*alan", n):  # "herhangi bir alandan": şart yok
        return False
    return re.search(r"(?:orta[öo][ğg]retim|lise|meslek)[^.;]{0,160}?\balan", n) is not None


def _ehliyet_suresi(n: str):
    """'3 yıldır sahip olmak' -> 3"""
    m = re.search(r"(\d+)\s*(?:\([^)]*\)\s*)?y[ıi]ld[ıi]r\s*sahip", n)
    return int(m.group(1)) if m else None


def _boy_sarti(n: str, cinsiyet: str):
    """cinsiyet: 'erkek' | 'kad[ıi]n' -> en az boy (cm) ya da None"""
    on = rf"{cinsiyet}\w*?\s*(?:adaylar\s*i[çc]in\s*)?en\s*az\s*"
    m = re.search(on + r"(\d)[.,](\d{2})\s*(?:metre|m\b)", n)
    if m:
        cm = int(m.group(1)) * 100 + int(m.group(2))
    else:
        m = re.search(on + r"(\d{3})\s*(?:cm|santimetre)", n)
        cm = int(m.group(1)) if m else None
    return cm if cm and 140 <= cm <= 210 else None


# ---------- Kadro bazlı ayrıştırma (İçişleri, Hakimler ve Savcılar gibi) ----------

NUM_BASLIK = re.compile(r"^\s*(\d{1,2})\s*[-–.]\s*(\S.{2,100}?)\s*:?\s*$")
ALT_BASLIK = re.compile(r"^\s*([A-ZÇĞİÖŞÜ][^:;]{3,100}?)\s*:\s*$")
YASAK_KELIME = ("mezun", "için", "şart", "başvuru", "sınav", "genel", "özel",
                "ortak", "aşağıda", "ayrıca", "not")


def _dengeli(t: str) -> bool:
    return t.count("(") == t.count(")")


def _satirlari_birlestir(metin: str) -> list[str]:
    """Parantezi satır sonunda bölünmüş başlıkları tek satıra indirir."""
    ham = metin.replace("\r", "").split("\n")
    sonuc, i = [], 0
    while i < len(ham):
        t, j = ham[i], i
        if not _dengeli(t):
            birlesik = t
            for k in range(1, 4):
                if i + k >= len(ham):
                    break
                birlesik = birlesik.rstrip() + " " + ham[i + k].strip()
                if _dengeli(birlesik):
                    t, j = birlesik, i + k
                    break
        sonuc.append(t)
        i = j + 1
    return sonuc


def _baslik_tipi(satir: str):
    t = satir.strip()
    if not t or len(t) > 110:
        return None
    m = NUM_BASLIK.match(t)
    if m:
        ad = m.group(2).strip().rstrip(":").strip()
        govde = re.sub(r"\([^)]*\)", "", ad).strip()
        if (govde and govde == _tr_buyuk(govde) and re.search(r"[A-ZÇĞİÖŞÜ]{3}", govde)
                and _dengeli(ad)):
            return ("num", ad)
    m = ALT_BASLIK.match(t)
    if m:
        ad = m.group(1).strip()
        n = norm(ad)
        if (_dengeli(ad) and len(ad) >= 5 and len(ad.split()) <= 12
                and not any(k in n for k in YASAK_KELIME)):
            return ("alt", ad)
    return None


def _kadro_bolgesi(satirlar: list[str]):
    bas = None
    for i, t in enumerate(satirlar):
        n = norm(t).strip()
        if len(n) <= 40 and re.fullmatch(r"(?:[a-zçğıöşü]\)\s*)?özel\s+şartlar\W*", n):
            bas = i + 1
            break
    if bas is None:
        return None, None
    for i in range(bas, len(satirlar)):
        n = norm(satirlar[i]).strip()
        if re.match(r"(?:(?:[a-zçğıöşü]|[ivx]+)\)\s*)?(genel\s+şartlar|ba[şs]vuru\s+ve\s+ba[şs]vuru|"
                    r"ba[şs]vuru\s+(süresi|yeri|şekli))", n):
            return bas, i
    return bas, len(satirlar)


def _kadro_alanlari(unvan: str, blok: str) -> dict:
    n = norm(blok)
    ogr = _ogrenimler(n)
    belge = _sertifikalar(n)
    alternatif_yol = re.search(r"veya\s*en\s*az\s*(lise|orta[öo][ğg]retim)", n) is not None
    herhangi = re.search(r"veya\s*herhangi\s*bir\s*orta[öo][ğg]retim", n) is not None
    bolum = _bolum_sarti(n, ogr) or _alan_sarti(n, ogr)
    ek = _ek_sartlar(n)
    if herhangi:
        ek.append("Alan mezunu olmalısın ya da mesleki deneyim belgen olmalı")

    cs = _cinsiyet(n)
    if cs is None and not re.search(r"\berkek\b|\bkad[ıi]n\b", n):
        cs = "farketmez"  # bu kadronun metninde cinsiyet kısıtı geçmiyor

    kadro = {
        "unvan": unvan,
        "ogrenimler": ogr,
        "kpss_turleri": _kpss_turleri_genel(n),
        "taban_puan": _taban_genel(n),
        "cinsiyet_sarti": cs,
        "sertifika_sartlari": [] if alternatif_yol else belge,
        "bolum_alternatifi_belge": belge if alternatif_yol else [],
        "bolum_sarti": bolum,
        "ek_sartlar": ek,
        "en_erken_dogum_yili": _en_erken_dogum(n),
        "boy_min_erkek": _boy_sarti(n, "erkek"),
        "boy_min_kadin": _boy_sarti(n, "kad[ıi]n"),
        "ehliyet_suresi_yil": _ehliyet_suresi(n),
    }
    return kadro


def kadrolari_ayristir(metin: str):
    """-> (kadro listesi, kadro bölgesi dışındaki metin). Emin olamazsa ([], metin)."""
    satirlar = _satirlari_birlestir(metin)
    bas, son = _kadro_bolgesi(satirlar)
    if bas is None:
        return [], metin
    parcalar = []  # [seviye, unvan, satırlar]
    for t in satirlar[bas:son]:
        tip = _baslik_tipi(t)
        if tip:
            parcalar.append([1 if tip[0] == "num" else 2, tip[1], []])
        elif parcalar:
            parcalar[-1][2].append(t)

    kadrolar, i = [], 0
    while i < len(parcalar):
        sev, unvan, satir = parcalar[i]
        if sev == 1:
            j, cocuklar = i + 1, []
            while j < len(parcalar) and parcalar[j][0] == 2:
                cocuklar.append(parcalar[j])
                j += 1
            if cocuklar:
                for c in cocuklar:
                    kadrolar.append((c[1], "\n".join(satir + c[2])))
            else:
                kadrolar.append((unvan, "\n".join(satir)))
            i = j
        else:
            kadrolar.append((unvan, "\n".join(satir)))
            i += 1

    kadrolar = [(u, b) for u, b in kadrolar if len(b.strip()) >= 15]
    if len(kadrolar) < 2:
        return [], metin
    disari = "\n".join(satirlar[:bas] + satirlar[son:])
    return [_kadro_alanlari(u, b) for u, b in kadrolar], disari


# ---------- Ana fonksiyon ----------

def detay_ayristir(metin: str, baslik: str = "") -> dict:
    sonuc = {
        "ogrenimler": [], "kpss_turu": None, "taban_puan": None,
        "kpss_turleri": [], "kadro_cesitli": False,
        "cinsiyet_sarti": None, "sertifika_sartlari": [], "sertifika_ipucu": [],
        "il": None, "iller": [], "en_erken_dogum_yili": None,
        "nitelik_metni": None, "kpss_disi": False,
        "bolum_sarti": False, "bicim": None, "ek_sartlar": [],
        "ehliyet_suresi_yil": None, "boy_min_erkek": None, "boy_min_kadin": None,
        "kadrolar": [],
    }
    tam = norm(metin)
    sonuc["ek_sartlar"] = _ek_sartlar(tam, metin)
    sonuc["ehliyet_suresi_yil"] = _ehliyet_suresi(tam)
    sonuc["boy_min_erkek"] = _boy_sarti(tam, "erkek")
    sonuc["boy_min_kadin"] = _boy_sarti(tam, "kad[ıi]n")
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
        sonuc["bicim"] = "A"
        sonuc["bolum_sarti"] = (_bolum_sarti(n, sonuc["ogrenimler"])
                               or _alan_sarti(n, sonuc["ogrenimler"]))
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
        sonuc["bicim"] = "B"
        sonuc["bolum_sarti"] = (_bolum_sarti(dn, sonuc["ogrenimler"])
                               or _alan_sarti(dn, sonuc["ogrenimler"]))
        sonuc["iller"] = _iller(metin)
        if len(sonuc["iller"]) == 1:
            sonuc["il"] = sonuc["iller"][0]
        bas, bit = _basvuru_duyuru(tam)
        if bas:
            sonuc["basvuru_baslangic"], sonuc["son_basvuru"] = bas, bit
        return sonuc

    if not kpss_var:
        # Tablo yok ve KPSS hiç geçmiyor. Ama düzeltme ilanları kısa olur ve
        # KPSS'yi tekrarlamayabilir: onları KPSS dışı sayıp gizleme.
        # Metin çok kısaysa PDF büyük ihtimalle tam okunamamıştır: "KPSS yok"
        # sonucuna güvenme (gerçek ilanlar en az birkaç bin karakterdir).
        yeterli = len(metin.strip()) >= METIN_ESIGI
        sonuc["kpss_disi"] = yeterli and "DÜZELTME" not in _tr_buyuk(baslik)
        return sonuc

    # Biçim C
    turler = _kpss_turleri_genel(tam)
    sonuc["ogrenimler"] = _ogrenimler(tam)
    sonuc["kpss_turleri"] = turler
    sonuc["kpss_turu"] = turler[0] if len(turler) == 1 else None
    sonuc["taban_puan"] = _taban_genel(tam)
    sonuc["sertifika_ipucu"] = _sertifikalar(tam)  # varsayılan: zorunlu sayma
    sonuc["kadro_cesitli"] = True
    sonuc["bicim"] = "C"
    kadrolar, disari = kadrolari_ayristir(metin)
    if kadrolar:
        sonuc["kadrolar"] = kadrolar
        sonuc["en_erken_dogum_yili"] = _en_erken_dogum(norm(disari))  # ortak yaş sınırı
    # Metnin hiçbir yerinde erkek/kadın geçmiyorsa cinsiyet kısıtı yok demektir
    if not re.search(r"\berkek\b|\bkad[ıi]n\b", tam):
        sonuc["cinsiyet_sarti"] = "farketmez"
    sonuc["bolum_sarti"] = _bolum_sarti(tam, sonuc["ogrenimler"])
    if _tek_unvan(baslik):
        # Başlıkta özel bir unvan var (şoför, kaymakam adayı...): tek kadro varsayılır
        sonuc["kadro_cesitli"] = False
        sonuc["sertifika_sartlari"] = sonuc["sertifika_ipucu"]
        sonuc["sertifika_ipucu"] = []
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