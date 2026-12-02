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

  static DateTime? _tarih(dynamic v) =>
      v is String ? DateTime.tryParse(v) : null;

  static List<String> _liste(dynamic v) =>
      v is List ? v.map((e) => e.toString()).toList() : <String>[];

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