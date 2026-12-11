import 'package:flutter/material.dart';
import '../../core/metin.dart';
import '../../core/models/ilan.dart';
import '../../core/models/profil.dart';
import '../../core/services/uygunluk_servisi.dart';
import 'ilan_detay.dart';

enum UygunlukFiltresi { varsayilan, uygun, kontrolEt, uygunDegil, tumu }

class IlanListesi extends StatefulWidget {
  final List<Ilan> ilanlar;
  final Profil? profil;
  final UygunlukServisi servis;
  final DateTime? veriZamani;
  final Future<void> Function()? onYenile;

  const IlanListesi({
    super.key,
    required this.ilanlar,
    required this.profil,
    required this.servis,
    this.veriZamani,
    this.onYenile,
  });

  @override
  State<IlanListesi> createState() => _IlanListesiState();
}

class _IlanListesiState extends State<IlanListesi> {
  UygunlukFiltresi filtre = UygunlukFiltresi.varsayilan;
  Ogrenim? ogrenimFiltresi;

  static const aylar = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
  ];

  String _ogrenimAdi(Ogrenim o) => switch (o) {
        Ogrenim.ilkogretim => 'İlköğretim',
        Ogrenim.lise => 'Lise',
        Ogrenim.onlisans => 'Önlisans',
        Ogrenim.lisans => 'Lisans',
        Ogrenim.yuksekLisans => 'Yüksek lisans',
      };

  Color _renk(Uygunluk u) => switch (u) {
        Uygunluk.uygun => Colors.green,
        Uygunluk.kontrolEt => Colors.orange,
        Uygunluk.uygunDegil => Colors.red,
      };

  String _etiket(Uygunluk u) => switch (u) {
        Uygunluk.uygun => 'Uygun',
        Uygunluk.kontrolEt => 'Kontrol et',
        Uygunluk.uygunDegil => 'Uygun değil',
      };

  String _gunBasligi(DateTime d) {
    final simdi = DateTime.now();
    final bugun = DateTime(simdi.year, simdi.month, simdi.day);
    final gun = DateTime(d.year, d.month, d.day);
    final fark = bugun.difference(gun).inDays;
    if (fark == 0) return 'Bugün';
    if (fark == 1) return 'Dün';
    return '${d.day} ${aylar[d.month - 1]} ${d.year}';
  }

  /// "Son güncelleme" satırı; 36 saatten eskiyse uyarı rengi.
  ({String metin, bool eski})? get _guncelleme {
    final z = widget.veriZamani?.toLocal();
    if (z == null) return null;
    final saat = z.hour.toString().padLeft(2, '0');
    final dk = z.minute.toString().padLeft(2, '0');
    final metin = 'Son güncelleme: ${z.day} ${aylar[z.month - 1]} $saat:$dk';
    final eski = DateTime.now().difference(z).inHours >= 36;
    return (
      metin: eski ? '$metin (liste güncel olmayabilir)' : metin,
      eski: eski,
    );
  }

  bool _gorunsunMu(Uygunluk? u) {
    if (u == null) return true; // profil yoksa hepsini göster
    return switch (filtre) {
      UygunlukFiltresi.varsayilan => u != Uygunluk.uygunDegil,
      UygunlukFiltresi.uygun => u == Uygunluk.uygun,
      UygunlukFiltresi.kontrolEt => u == Uygunluk.kontrolEt,
      UygunlukFiltresi.uygunDegil => u == Uygunluk.uygunDegil,
      UygunlukFiltresi.tumu => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final satirlar = <({Ilan ilan, UygunlukSonucu? sonuc})>[];
    for (final ilan in widget.ilanlar) {
      // Öğrenim düğmesi: yalnızca o düzeye hitap eden ilanlar. Düzeyi
      // belirsiz ilanlar yalnızca "Tüm öğrenim" görünümünde yer alır.
      if (ogrenimFiltresi != null &&
          !ilan.seviyeler.contains(ogrenimFiltresi)) {
        continue;
      }
      var sonuc = widget.profil == null
          ? null
          : widget.servis
              .kontrol(ilan, widget.profil!, seviye: ogrenimFiltresi);
      if (!_gorunsunMu(sonuc?.durum)) continue;

      // Seçili düzey, kendi düzeyinden farklıysa nedenini açıkça söyle
      final profil = widget.profil;
      if (sonuc != null &&
          profil != null &&
          ogrenimFiltresi != null &&
          ogrenimFiltresi != profil.ogrenim &&
          sonuc.durum != Uygunluk.uygunDegil) {
        sonuc = UygunlukSonucu(sonuc.durum, [
          ...sonuc.nedenler,
          'Not: bu ilan ${_ogrenimAdi(ogrenimFiltresi!)} mezunlarına olduğu '
              'kadar senin düzeyine (${_ogrenimAdi(profil.ogrenim)}) de açık',
        ]);
      }
      satirlar.add((ilan: ilan, sonuc: sonuc));
    }

    satirlar.sort((a, b) => b.ilan.yayinTarihi.compareTo(a.ilan.yayinTarihi));

    final liste = <Object>[]; // String = gün başlığı, kayıt = ilan
    String? sonBaslik;
    for (final s in satirlar) {
      final b = _gunBasligi(s.ilan.yayinTarihi);
      if (b != sonBaslik) {
        final adet = satirlar
            .where((x) => _gunBasligi(x.ilan.yayinTarihi) == b)
            .length;
        liste.add('$b · $adet ilan');
        sonBaslik = b;
      }
      liste.add(s);
    }

    final g = _guncelleme;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        actions: [
          if (widget.onYenile != null)
            IconButton(
              tooltip: 'Listeyi yenile',
              icon: const Icon(Icons.refresh),
              onPressed: () => widget.onYenile!(),
            ),
          IconButton(
            tooltip: 'Hakkında',
            icon: const Icon(Icons.info_outline),
            onPressed: _hakkinda,
          ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${satirlar.length} ilan gösteriliyor'),
            if (g != null)
              Text(
                g.metin,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: g.eski ? Colors.orange.shade800 : null,
                ),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (widget.profil == null) _profilBilgisi(),
          _uygunlukCipleri(),
          _ogrenimCipleri(),
          const Divider(height: 1),
          Expanded(
            child: liste.isEmpty
                ? const Center(child: Text('Bu filtreyle ilan bulunamadı'))
                : _yenilenebilir(ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: liste.length,
                    itemBuilder: (context, i) {
                      final oge = liste[i];
                      if (oge is String) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text(oge,
                              style: Theme.of(context).textTheme.titleSmall),
                        );
                      }
                      final s = oge as ({Ilan ilan, UygunlukSonucu? sonuc});
                      return _ilanKarti(s.ilan, s.sonuc);
                    },
                  )),
          ),
        ],
      ),
    );
  }

  Widget _profilBilgisi() => Container(
        width: double.infinity,
        color: Theme.of(context).colorScheme.secondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: const Row(
          children: [
            Icon(Icons.info_outline, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Profilini doldurunca ilanlar sana göre "Uygun", "Kontrol et" '
                've "Uygun değil" olarak ayrılır. Alttaki Profil sekmesine git.',
              ),
            ),
          ],
        ),
      );

  Widget _yenilenebilir(Widget cocuk) => widget.onYenile == null
      ? cocuk
      : RefreshIndicator(onRefresh: widget.onYenile!, child: cocuk);

  void _hakkinda() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hakkında'),
        content: const SingleChildScrollView(
          child: Text(
            'Bu uygulama resmî bir kurum uygulaması değildir ve hiçbir '
            'kamu kurumuyla bağlantısı yoktur.\n\n'
            'İlanlar kamuilan.sbb.gov.tr sitesindeki duyurulardan otomatik '
            'derlenir. Bilgiler eksik ya da hatalı olabilir. "Uygun", '
            '"Kontrol et" ve "Uygun değil" etiketleri yalnızca yol '
            'göstericidir: başvurmadan önce şartları mutlaka resmî ilan '
            'metninden kontrol et.\n\n'
            'Profil bilgilerin yalnızca bu cihazda saklanır, hiçbir yere '
            'gönderilmez.\n\n'
            'Listeyi yenilemek için aşağı çekebilirsin.',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
        ],
      ),
    );
  }

  Widget _uygunlukCipleri() {
    Widget cip(String ad, UygunlukFiltresi f) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(ad),
            selected: filtre == f,
            onSelected: (_) => setState(() => filtre = f),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(children: [
        cip('Uygun + Kontrol et', UygunlukFiltresi.varsayilan),
        cip('Uygun', UygunlukFiltresi.uygun),
        cip('Kontrol et', UygunlukFiltresi.kontrolEt),
        cip('Uygun değil', UygunlukFiltresi.uygunDegil),
        cip('Tümü', UygunlukFiltresi.tumu),
      ]),
    );
  }

  Widget _ogrenimCipleri() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: const Text('Tüm öğrenim'),
            selected: ogrenimFiltresi == null,
            onSelected: (_) => setState(() => ogrenimFiltresi = null),
          ),
        ),
        for (final o in Ogrenim.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_ogrenimAdi(o)),
              selected: ogrenimFiltresi == o,
              onSelected: (_) => setState(() => ogrenimFiltresi = o),
            ),
          ),
      ]),
    );
  }

  Widget _rozet(String metin, Color renk) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: renk.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(metin, style: TextStyle(fontSize: 11, color: renk)),
      );

  Widget _durumEtiketi(Uygunluk u) {
    final renk = _renk(u);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: renk.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: renk.withValues(alpha: 0.5)),
      ),
      child: Text(
        _etiket(u),
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _ilanKarti(Ilan ilan, UygunlukSonucu? sonuc) {
    final etiketler = <Widget>[
      if (sonuc != null) _durumEtiketi(sonuc.durum),
      if (ilan.durum == 'duzeltme') _rozet('Düzeltme', Colors.deepOrange),
      if (ilan.kpssDisi) _rozet('KPSS dışı', Colors.blueGrey),
      if (ilan.kadroCesitli) _rozet('Birden fazla kadro', Colors.indigo),
    ];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => IlanDetay(
              ilan: ilan,
              sonuc: sonuc,
              kadroSonuclari: widget.profil == null || ilan.kpssDisi
                  ? const []
                  : widget.servis.kadroSonuclari(ilan, widget.profil!),
            ),
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Soldaki renkli şerit: yeşil / turuncu / kırmızı
              Container(
                width: 5,
                color: sonuc == null
                    ? Colors.transparent
                    : _renk(sonuc.durum),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kurumAdi(ilan.kurum),
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(baslikAdi(ilan.baslik)),
                      if (etiketler.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: etiketler,
                          ),
                        ),
                      if (sonuc != null && sonuc.nedenler.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            sonuc.nedenler.join(' • '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}