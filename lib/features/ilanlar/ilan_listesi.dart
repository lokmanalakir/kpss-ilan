import 'package:flutter/material.dart';
import '../../core/models/ilan.dart';
import '../../core/models/profil.dart';
import '../../core/services/uygunluk_servisi.dart';
import 'ilan_detay.dart';

enum UygunlukFiltresi { varsayilan, uygun, kontrolEt, uygunDegil, tumu }

class IlanListesi extends StatefulWidget {
  final List<Ilan> ilanlar;
  final Profil? profil;
  final UygunlukServisi servis;

  const IlanListesi({
    super.key,
    required this.ilanlar,
    required this.profil,
    required this.servis,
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
    // 1) Her ilan için uygunluk hesapla
    final satirlar = <({Ilan ilan, UygunlukSonucu? sonuc})>[];
    for (final ilan in widget.ilanlar) {
      final sonuc = widget.profil == null
          ? null
          : widget.servis.kontrol(ilan, widget.profil!);

      // 2) Öğrenim filtresi: şartı belirsiz ilanları GİZLEME
      if (ogrenimFiltresi != null &&
          ilan.ogrenimler.isNotEmpty &&
          !ilan.ogrenimler.contains(ogrenimFiltresi)) {
        continue;
      }
      if (!_gorunsunMu(sonuc?.durum)) continue;
      satirlar.add((ilan: ilan, sonuc: sonuc));
    }

    // 3) Yeniden eskiye sırala
    satirlar.sort((a, b) => b.ilan.yayinTarihi.compareTo(a.ilan.yayinTarihi));

    // 4) Günlere grupla
    final liste = <Object>[]; // String = başlık, satır = ilan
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

    return Scaffold(
      appBar: AppBar(
        title: Text('${satirlar.length} ilan gösteriliyor'),
      ),
      body: Column(
        children: [
          _uygunlukCipleri(),
          _ogrenimCipleri(),
          const Divider(height: 1),
          Expanded(
            child: liste.isEmpty
                ? const Center(child: Text('Bu filtreyle ilan bulunamadı'))
                : ListView.builder(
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
                  ),
          ),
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

    Widget _ilanKarti(Ilan ilan, UygunlukSonucu? sonuc) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => IlanDetay(ilan: ilan, sonuc: sonuc),
          ),
        ),
        title: Text(ilan.kurum),
        subtitle: Text(
          sonuc == null || sonuc.nedenler.isEmpty
              ? ilan.baslik
              : '${ilan.baslik}\n${sonuc.nedenler.join(' • ')}',
        ),
        isThreeLine: sonuc != null && sonuc.nedenler.isNotEmpty,
        trailing: sonuc == null
            ? null
            : Chip(
                label: Text(_etiket(sonuc.durum)),
                backgroundColor: _renk(sonuc.durum).withValues(alpha: 0.2),
              ),
      ),
    );
  }
}