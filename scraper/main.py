import hashlib
import io
import json
import sys
import time
from pathlib import Path
from urllib.parse import urljoin

import requests
from bs4 import BeautifulSoup
from pypdf import PdfReader

sys.path.insert(0, str(Path(__file__).parent))
from kamuilan import BASE, sayfa_ayristir  # noqa: E402
from detay import detay_ayristir  # noqa: E402

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/130 Safari/537.36")
BEKLEME = 1.5  # saniye, siteyi yormamak için
KOK = Path(__file__).parent.parent / "assets"
CIKTI = KOK / "ilanlar.json"
DISARIDA = KOK / "disarida.json"

AKADEMIK = ("ÖĞRETİM ÜYESİ", "ÖĞRETİM GÖREVLİSİ", "ÖĞRETİM ELEMANI",
            "ARAŞTIRMA GÖREVLİSİ", "OKUTMAN")
ASKERI = ("UZMAN ERBAŞ",)


def tr_upper(s: str) -> str:
    return s.replace("i", "İ").replace("ı", "I").upper()


def kategori(baslik: str):
    b = tr_upper(baslik)
    if "İPTAL" in b:
        return "iptal"
    if any(k in b for k in AKADEMIK):
        return "akademik"
    if any(k in b for k in ASKERI):
        return "askeri"
    return None


def pdf_metni(icerik: bytes) -> str:
    okuyucu = PdfReader(io.BytesIO(icerik))
    return "\n".join((p.extract_text() or "") for p in okuyucu.pages)


def kimlik(i: dict, gorulen: dict) -> str:
    ham = f"{i['kurum']}|{i['baslik']}|{i['son_basvuru']}"
    k = "kamuilan-" + hashlib.sha1(ham.encode()).hexdigest()[:12]
    gorulen[k] = gorulen.get(k, 0) + 1
    return k if gorulen[k] == 1 else f"{k}-{gorulen[k]}"


def main():
    s = requests.Session()
    s.headers.update({"User-Agent": UA, "Accept-Language": "tr-TR,tr;q=0.9"})

    r = s.get(BASE, timeout=30)
    r.raise_for_status()
    ilanlar = sayfa_ayristir(r.text)

    soup = BeautifulSoup(r.text, "html.parser")
    kartlar = [a for a in soup.select("ul#nav2 a.xx") if a.select_one("p.alt_p1")]
    beklenen = len(kartlar)
    if len(ilanlar) != beklenen:
        raise SystemExit(f"HATA: {beklenen} kart var, {len(ilanlar)} ayrıştırıldı")
    print(f"{len(ilanlar)} ilan bulundu")

    sonuc, disarida, hatalar = [], [], []
    gorulen = {}

    for n, (ilan, a) in enumerate(zip(ilanlar, kartlar), 1):
        ilan["id"] = kimlik(ilan, gorulen)
        ilan["kaynak_url"] = BASE  # href oturumluk; ana sayfaya yönlendir
        ilan["durum"] = "duzeltme" if "DÜZELTME" in tr_upper(ilan["baslik"]) else "aktif"

        kat = kategori(ilan["baslik"])
        if kat:
            disarida.append({
                "id": ilan["id"], "kurum": ilan["kurum"],
                "baslik": ilan["baslik"], "kategori": kat,
            })
            continue

        url = urljoin(BASE, a.get("href", ""))
        try:
            d = s.get(url, headers={"Referer": BASE}, timeout=45)
            if d.content[:4] == b"%PDF":
                metin = pdf_metni(d.content)
                if len(metin.strip()) > 100:
                    ilan.update(detay_ayristir(metin))
                else:
                    hatalar.append((ilan["kurum"], "PDF'ten metin çıkmadı (taranmış olabilir)"))
            else:
                hatalar.append((ilan["kurum"], f"PDF değil ({d.status_code})"))
        except Exception as e:  # sessiz geçme, kaydet
            hatalar.append((ilan["kurum"], str(e)[:80]))
        sonuc.append(ilan)
        print(f"[{n}/{len(ilanlar)}] {ilan['kurum'][:40]}")
        time.sleep(BEKLEME)

    toplam = len(sonuc) + len(disarida)
    print(f"\nUygulamaya: {len(sonuc)}, dışarıda: {len(disarida)}, toplam {toplam} / {beklenen}")
    if toplam != beklenen:
        raise SystemExit("HATA: toplam tutmuyor, dosyalar yazılmadı")

    KOK.mkdir(exist_ok=True)
    CIKTI.write_text(json.dumps(sonuc, ensure_ascii=False, indent=2), encoding="utf-8")
    DISARIDA.write_text(json.dumps(disarida, ensure_ascii=False, indent=2), encoding="utf-8")
    print("Yazıldı:", CIKTI, "ve", DISARIDA)

    if hatalar:
        print(f"\n{len(hatalar)} ilanda detay okunamadı (Kontrol et olarak kalır):")
        for k, h in hatalar:
            print(" -", k, "->", h)


if __name__ == "__main__":
    main()