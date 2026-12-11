enum Ogrenim { ilkogretim, lise, onlisans, lisans, yuksekLisans }

enum CinsiyetSarti { erkek, kadin, farketmez }

class Ilan {
  final String id;
  final String kurum;
  final String baslik;
  final int kadroSayisi;
  final Set<Ogrenim> ogrenimler;
  final String? kpssTuru; // tek tür varsa
  final List<String> kpssTurleri; // birden fazla tür olabilir (P3, P93...)
  final double? tabanPuan;
  final bool kadroCesitli; // kadrolara göre şartlar değişiyor
  final bool kpssDisi; // KPSS ile alım yok
  final int? ehliyetSuresiYil; // belgeyi en az kaç yıldır taşımak
  final int? boyMinErkek; // cm
  final int? boyMinKadin; // cm
  final List<String> bolumAlternatifiBelge; // bölüm yerine geçebilen belge
  final List<Kadro> kadrolar; // kadro bazlı şartlar (varsa)
  final List<String> ekSartlar; // profilde karşılığı olmayan ek şartlar
  final bool bolumSarti; // belirli bölüm/program/fakülte isteniyor olabilir
  final CinsiyetSarti? cinsiyetSarti; // null = bilinmiyor
  final List<String> sertifikaSartlari;
  final List<String> sertifikaIpucu; // metinde geçiyor ama zorunlu sayılmaz
  final int? enErkenDogumYili;
  final String? il;
  final List<String> iller;
  final String? nitelikMetni;
  final String durum; // aktif | duzeltme
  final DateTime? basvuruBaslangic;
  final DateTime? sonBasvuru;
  final DateTime yayinTarihi;
  final String kaynak;
  final String kaynakUrl;

  const Ilan({
    required this.id,
    required this.kurum,
    required this.baslik,
    required this.kadroSayisi,
    required this.ogrenimler,
    this.kpssTuru,
    this.kpssTurleri = const [],
    this.tabanPuan,
    this.kadroCesitli = false,
    this.kpssDisi = false,
    this.bolumSarti = false,
    this.ekSartlar = const [],
    this.ehliyetSuresiYil,
    this.boyMinErkek,
    this.boyMinKadin,
    this.bolumAlternatifiBelge = const [],
    this.kadrolar = const [],
    this.cinsiyetSarti,
    this.sertifikaSartlari = const [],
    this.sertifikaIpucu = const [],
    this.enErkenDogumYili,
    this.il,
    this.iller = const [],
    this.nitelikMetni,
    this.durum = 'aktif',
    this.basvuruBaslangic,
    this.sonBasvuru,
    required this.yayinTarihi,
    required this.kaynak,
    required this.kaynakUrl,
  });

  /// Uygunluk kontrolünde kullanılacak KPSS türleri.
  List<String> get aranan =>
      kpssTurleri.isNotEmpty ? kpssTurleri : (kpssTuru != null ? [kpssTuru!] : const []);

  /// İlanın hitap ettiği öğrenim düzeyleri: öğrenim şartı, kadrolar ve KPSS türü
  /// (P94 ortaöğretim, P93 önlisans, P3 lisans).
  Set<Ogrenim> get seviyeler {
    final s = <Ogrenim>{...ogrenimler};
    for (final k in kadrolar) {
      s.addAll(k.ogrenimler);
    }
    for (final t in aranan) {
      switch (t) {
        case 'P94':
          s.add(Ogrenim.lise);
        case 'P93':
          s.add(Ogrenim.onlisans);
        case 'P3':
          s.add(Ogrenim.lisans);
      }
    }
    return s;
  }

  static DateTime? _tarih(dynamic v) =>
      v is String ? DateTime.tryParse(v) : null;

  static List<String> _liste(dynamic v) =>
      v is List ? v.map((e) => e.toString()).toList() : <String>[];

  /// Bu ilanın tek bir kadrosunu, kendi başına bir ilanmış gibi döndürür.
  /// Kadroda yazmayan bilgiler (KPSS türü, taban puan, ortak yaş sınırı)
  /// ilandan alınır.
  Ilan kadroIlani(Kadro k) => Ilan(
        id: id,
        kurum: kurum,
        baslik: baslik,
        kadroSayisi: kadroSayisi,
        ogrenimler: k.ogrenimler.isNotEmpty ? k.ogrenimler : ogrenimler,
        kpssTuru: k.kpssTurleri.isNotEmpty ? null : kpssTuru,
        kpssTurleri: k.kpssTurleri.isNotEmpty ? k.kpssTurleri : kpssTurleri,
        tabanPuan: k.tabanPuan ?? tabanPuan,
        kadroCesitli: false,
        kpssDisi: kpssDisi,
        bolumSarti: k.bolumSarti,
        bolumAlternatifiBelge: k.bolumAlternatifiBelge,
        ekSartlar: k.ekSartlar,
        ehliyetSuresiYil: k.ehliyetSuresiYil,
        boyMinErkek: k.boyMinErkek,
        boyMinKadin: k.boyMinKadin,
        cinsiyetSarti: k.cinsiyetSarti,
        sertifikaSartlari: k.sertifikaSartlari,
        sertifikaIpucu: const [],
        enErkenDogumYili: k.enErkenDogumYili ?? enErkenDogumYili,
        il: il,
        iller: iller,
        nitelikMetni: nitelikMetni,
        durum: durum,
        basvuruBaslangic: basvuruBaslangic,
        sonBasvuru: sonBasvuru,
        yayinTarihi: yayinTarihi,
        kaynak: kaynak,
        kaynakUrl: kaynakUrl,
      );

  factory Ilan.fromJson(Map<String, dynamic> j) {
    final ogrenimAdlari = Ogrenim.values.asNameMap();
    final ogr = <Ogrenim>{};
    for (final e in (j['ogrenimler'] as List? ?? const [])) {
      final o = ogrenimAdlari[e.toString()];
      if (o != null) ogr.add(o);
    }
    final cs = j['cinsiyet_sarti'];
    return Ilan(
      id: j['id'] as String,
      kurum: j['kurum'] as String,
      baslik: j['baslik'] as String,
      kadroSayisi: (j['kadro_sayisi'] as num?)?.toInt() ?? 0,
      ogrenimler: ogr,
      kpssTuru: j['kpss_turu'] as String?,
      kpssTurleri: _liste(j['kpss_turleri']),
      tabanPuan: (j['taban_puan'] as num?)?.toDouble(),
      kadroCesitli: j['kadro_cesitli'] == true,
      kpssDisi: j['kpss_disi'] == true,
      bolumSarti: j['bolum_sarti'] == true,
      ekSartlar: _liste(j['ek_sartlar']),
      ehliyetSuresiYil: (j['ehliyet_suresi_yil'] as num?)?.toInt(),
      boyMinErkek: (j['boy_min_erkek'] as num?)?.toInt(),
      boyMinKadin: (j['boy_min_kadin'] as num?)?.toInt(),
      bolumAlternatifiBelge: _liste(j['bolum_alternatifi_belge']),
      kadrolar: (j['kadrolar'] as List? ?? const [])
          .map((e) => Kadro.fromJson(e as Map<String, dynamic>))
          .toList(),
      cinsiyetSarti:
          cs is String ? CinsiyetSarti.values.asNameMap()[cs] : null,
      sertifikaSartlari: _liste(j['sertifika_sartlari']),
      sertifikaIpucu: _liste(j['sertifika_ipucu']),
      enErkenDogumYili: (j['en_erken_dogum_yili'] as num?)?.toInt(),
      il: j['il'] as String?,
      iller: _liste(j['iller']),
      nitelikMetni: j['nitelik_metni'] as String?,
      durum: (j['durum'] as String?) ?? 'aktif',
      basvuruBaslangic: _tarih(j['basvuru_baslangic']),
      sonBasvuru: _tarih(j['son_basvuru']),
      yayinTarihi: _tarih(j['yayin_tarihi']) ?? DateTime.now(),
      kaynak: (j['kaynak'] as String?) ?? '',
      kaynakUrl: (j['kaynak_url'] as String?) ?? '',
    );
  }
}

/// Birden fazla kadrosu olan ilanlarda her kadronun kendi şartları.
class Kadro {
  final String unvan;
  final Set<Ogrenim> ogrenimler;
  final List<String> kpssTurleri;
  final double? tabanPuan;
  final CinsiyetSarti? cinsiyetSarti;
  final List<String> sertifikaSartlari;
  final List<String> bolumAlternatifiBelge;
  final bool bolumSarti;
  final List<String> ekSartlar;
  final int? enErkenDogumYili;
  final int? boyMinErkek;
  final int? boyMinKadin;
  final int? ehliyetSuresiYil;

  const Kadro({
    required this.unvan,
    this.ogrenimler = const {},
    this.kpssTurleri = const [],
    this.tabanPuan,
    this.cinsiyetSarti,
    this.sertifikaSartlari = const [],
    this.bolumAlternatifiBelge = const [],
    this.bolumSarti = false,
    this.ekSartlar = const [],
    this.enErkenDogumYili,
    this.boyMinErkek,
    this.boyMinKadin,
    this.ehliyetSuresiYil,
  });

  static List<String> _liste(dynamic v) =>
      v is List ? v.map((e) => e.toString()).toList() : <String>[];

  factory Kadro.fromJson(Map<String, dynamic> j) {
    final adlar = Ogrenim.values.asNameMap();
    final ogr = <Ogrenim>{};
    for (final e in (j['ogrenimler'] as List? ?? const [])) {
      final o = adlar[e.toString()];
      if (o != null) ogr.add(o);
    }
    final cs = j['cinsiyet_sarti'];
    return Kadro(
      unvan: (j['unvan'] as String?) ?? '',
      ogrenimler: ogr,
      kpssTurleri: _liste(j['kpss_turleri']),
      tabanPuan: (j['taban_puan'] as num?)?.toDouble(),
      cinsiyetSarti: cs is String ? CinsiyetSarti.values.asNameMap()[cs] : null,
      sertifikaSartlari: _liste(j['sertifika_sartlari']),
      bolumAlternatifiBelge: _liste(j['bolum_alternatifi_belge']),
      bolumSarti: j['bolum_sarti'] == true,
      ekSartlar: _liste(j['ek_sartlar']),
      enErkenDogumYili: (j['en_erken_dogum_yili'] as num?)?.toInt(),
      boyMinErkek: (j['boy_min_erkek'] as num?)?.toInt(),
      boyMinKadin: (j['boy_min_kadin'] as num?)?.toInt(),
      ehliyetSuresiYil: (j['ehliyet_suresi_yil'] as num?)?.toInt(),
    );
  }
}