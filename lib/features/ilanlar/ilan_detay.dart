import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/metin.dart';
import '../../core/models/ilan.dart';
import '../../core/services/uygunluk_servisi.dart';

class IlanDetay extends StatelessWidget {
  final Ilan ilan;
  final UygunlukSonucu? sonuc;
  final List<({Kadro kadro, UygunlukSonucu sonuc})> kadroSonuclari;

  const IlanDetay({
    super.key,
    required this.ilan,
    required this.sonuc,
    this.kadroSonuclari = const [],
  });

  static const aylar = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
  ];

  String _tarih(DateTime d) => '${d.day} ${aylar[d.month - 1]} ${d.year}';

  String _puan(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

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

  String _durumBasligi(Uygunluk u) => switch (u) {
        Uygunluk.uygun => 'Sana uygun görünüyor',
        Uygunluk.kontrolEt => 'Kontrol et: bazı şartlar belirsiz',
        Uygunluk.uygunDegil => 'Sana uygun değil',
      };

  IconData _durumIkonu(Uygunluk u) => switch (u) {
        Uygunluk.uygun => Icons.check_circle,
        Uygunluk.kontrolEt => Icons.help,
        Uygunluk.uygunDegil => Icons.cancel,
      };

  /// "12 gün kaldı", "Yarın son gün", "Süresi doldu"
  String? get _kalanSure {
    final s = ilan.sonBasvuru;
    if (s == null) return null;
    final b = DateTime.now();
    final fark = DateTime(s.year, s.month, s.day)
        .difference(DateTime(b.year, b.month, b.day))
        .inDays;
    if (fark < 0) return 'Süresi doldu';
    if (fark == 0) return 'Bugün son gün';
    if (fark == 1) return 'Yarın son gün';
    return '$fark gün kaldı';
  }

  String? get _basvuruMetni {
    final bas = ilan.basvuruBaslangic;
    final son = ilan.sonBasvuru;
    if (bas != null && son != null) return '${_tarih(bas)} - ${_tarih(son)}';
    if (son != null) return 'Son gün: ${_tarih(son)}';
    return null;
  }

  String? get _kpssMetni {
    final turler = ilan.aranan;
    if (turler.isEmpty) return null;
    final tur = turler.join(' / ');
    final taban = ilan.tabanPuan;
    return taban == null ? tur : '$tur · en az ${_puan(taban)}';
  }

  String? get _boyMetni {
    final e = ilan.boyMinErkek;
    final k = ilan.boyMinKadin;
    if (e == null && k == null) return null;
    if (e != null && k != null) return 'Erkek en az $e cm, kadın en az $k cm';
    return e != null ? 'Erkek en az $e cm' : 'Kadın en az $k cm';
  }

  Future<void> _siteyiAc(BuildContext context) async {
    final ok = await launchUrl(
      Uri.parse(ilan.kaynakUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bağlantı açılamadı')),
      );
    }
  }

  Future<void> _kurumuKopyala(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: kurumAdi(ilan.kurum)));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kurum adı kopyalandı')),
      );
    }
  }

  // ---------- Küçük bileşenler ----------

  Widget _rozet(String metin, Color renk) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: renk.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(metin, style: TextStyle(fontSize: 12, color: renk)),
      );

  Widget _bolum(
          BuildContext context, String baslik, IconData ikon, List<Widget> c) =>
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(ikon,
                    size: 20, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(baslik, style: Theme.of(context).textTheme.titleSmall),
              ]),
              const SizedBox(height: 8),
              ...c,
            ],
          ),
        ),
      );

  Widget _satir(BuildContext context, String etiket, String deger,
          {Color? renk}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 104,
              child: Text(etiket,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            Expanded(
              child: Text(deger,
                  style: TextStyle(fontWeight: FontWeight.w500, color: renk)),
            ),
          ],
        ),
      );

  Widget _bilgiKutusu(BuildContext context, String metin) => Card(
        margin: const EdgeInsets.only(top: 12),
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(metin)),
            ],
          ),
        ),
      );

  Widget _durumKarti(BuildContext context, UygunlukSonucu s) {
    final renk = _renk(s.durum);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: renk.withValues(alpha: 0.14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_durumIkonu(s.durum), color: renk),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_durumBasligi(s.durum),
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  for (final n in s.nedenler)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('• $n'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kadrolar(BuildContext context) {
    int say(Uygunluk u) =>
        kadroSonuclari.where((k) => k.sonuc.durum == u).length;
    final sirali = [...kadroSonuclari]
      ..sort((a, b) => a.sonuc.durum.index.compareTo(b.sonuc.durum.index));
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        initiallyExpanded: true,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(Icons.groups,
            color: Theme.of(context).colorScheme.primary),
        title: Text('Kadrolar (${kadroSonuclari.length})',
            style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text('${say(Uygunluk.uygun)} uygun · '
            '${say(Uygunluk.kontrolEt)} kontrol et · '
            '${say(Uygunluk.uygunDegil)} uygun değil'),
        children: [
          for (final k in sirali)
            ListTile(
              dense: true,
              leading: Icon(_durumIkonu(k.sonuc.durum),
                  color: _renk(k.sonuc.durum), size: 22),
              title: Text(baslikAdi(k.kadro.unvan)),
              subtitle: k.sonuc.nedenler.isEmpty
                  ? null
                  : Text(k.sonuc.nedenler.join(' • ')),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = sonuc;
    final kadroVar = ilan.kadrolar.isNotEmpty;
    final kalan = _kalanSure;

    // ---- Şartlar: yalnızca ilandan okunabilenler ----
    final sartlar = <Widget>[];
    final okunamayanlar = <String>[];

    if (!kadroVar) {
      if (ilan.ogrenimler.isNotEmpty) {
        sartlar.add(_satir(context, 'Öğrenim',
            ilan.ogrenimler.map(_ogrenimAdi).join(', ')));
      } else {
        okunamayanlar.add('öğrenim');
      }
    }
    final kpss = _kpssMetni;
    if (kpss != null) {
      sartlar.add(_satir(context, 'KPSS', kpss));
      if (ilan.tabanPuan == null) okunamayanlar.add('taban puan');
    } else if (!ilan.kpssDisi) {
      okunamayanlar.add('KPSS türü');
    }
    if (!kadroVar) {
      final cs = ilan.cinsiyetSarti;
      if (cs != null) {
        sartlar.add(_satir(
            context,
            'Cinsiyet',
            switch (cs) {
              CinsiyetSarti.erkek => 'Erkek',
              CinsiyetSarti.kadin => 'Kadın',
              CinsiyetSarti.farketmez => 'Fark etmez',
            }));
      } else {
        okunamayanlar.add('cinsiyet');
      }
    }
    if (ilan.enErkenDogumYili != null) {
      sartlar.add(_satir(context, 'Yaş sınırı',
          '${ilan.enErkenDogumYili} ve sonrası doğumlular'));
    }
    if (!kadroVar) {
      if (_boyMetni != null) sartlar.add(_satir(context, 'Boy', _boyMetni!));
      if (ilan.sertifikaSartlari.isNotEmpty) {
        sartlar.add(
            _satir(context, 'Gerekli belge', ilan.sertifikaSartlari.join(', ')));
      }
      if (ilan.ehliyetSuresiYil != null) {
        sartlar.add(_satir(context, 'Belge süresi',
            'En az ${ilan.ehliyetSuresiYil} yıldır sahip olmak'));
      }
      if (ilan.sertifikaIpucu.isNotEmpty) {
        sartlar.add(_satir(
            context, 'Bazı kadrolar', ilan.sertifikaIpucu.join(', ')));
      }
      for (final e in ilan.ekSartlar) {
        sartlar.add(_satir(context, 'Ek şart', e, renk: Colors.orange.shade800));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('İlan detayı')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // ---- Başlık ----
          Text(kurumAdi(ilan.kurum),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(baslikAdi(ilan.baslik),
              style: Theme.of(context).textTheme.bodyLarge),
          if (ilan.durum == 'duzeltme' || ilan.kpssDisi || kadroVar)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (ilan.durum == 'duzeltme')
                    _rozet('Düzeltme ilanı', Colors.deepOrange),
                  if (ilan.kpssDisi) _rozet('KPSS dışı alım', Colors.blueGrey),
                  if (kadroVar) _rozet('Birden fazla kadro', Colors.indigo),
                ],
              ),
            ),

          if (s != null) _durumKarti(context, s),

          if (ilan.kpssDisi)
            _bilgiKutusu(
                context,
                'Bu ilan KPSS puanıyla alım yapmıyor (kura, kurumun kendi '
                'sınavı ya da özel şartlar). Şartlar için resmî ilana bak.'),
          if (ilan.durum == 'duzeltme')
            _bilgiKutusu(
                context,
                'Bu bir düzeltme ilanı. Güncel şartları ve tarihleri resmî '
                'ilandan kontrol et.'),
          if (ilan.kadroCesitli && !kadroVar)
            _bilgiKutusu(
                context,
                'Bu ilanda birden fazla kadro olabilir ve şartlar kadroya göre '
                'değişebilir. Aşağıdaki bilgiler tüm kadroların birleşimidir. '
                'Başvuracağın kadronun şartlarını resmî ilandan kontrol et.'),

          // ---- Özet ----
          _bolum(context, 'Özet', Icons.event_note, [
            if (ilan.kadroSayisi > 0)
              _satir(context, 'Kadro sayısı', '${ilan.kadroSayisi}'),
            if (_basvuruMetni != null)
              _satir(context, 'Başvuru', _basvuruMetni!),
            if (kalan != null)
              _satir(context, 'Kalan süre', kalan,
                  renk: kalan == 'Süresi doldu' ? Colors.red : null),
            if (ilan.iller.length == 1 || ilan.il != null)
              _satir(context, 'İl', ilan.il ?? ilan.iller.first),
            _satir(context, 'Yayın', _tarih(ilan.yayinTarihi)),
          ]),

          // ---- Şartlar ----
          if (sartlar.isNotEmpty || okunamayanlar.isNotEmpty)
            _bolum(
              context,
              kadroVar ? 'Ortak şartlar' : 'Şartlar',
              Icons.rule,
              [
                ...sartlar,
                if (okunamayanlar.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'İlandan okunamayan şartlar: ${okunamayanlar.join(', ')}. '
                      'Resmî ilandan kontrol et.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),

          // ---- Kadrolar ----
          if (kadroSonuclari.isNotEmpty) _kadrolar(context),

          // ---- Görev yerleri ----
          if (ilan.iller.length > 1)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: Icon(Icons.place,
                    color: Theme.of(context).colorScheme.primary),
                title: Text('Görev yerleri (${ilan.iller.length} il)',
                    style: Theme.of(context).textTheme.titleSmall),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        children: [
                          for (final il in ilan.iller)
                            Chip(
                              label: Text(il,
                                  style: const TextStyle(fontSize: 12)),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ---- İlandaki şart metni ----
          if (ilan.nitelikMetni != null && ilan.nitelikMetni!.isNotEmpty)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: Icon(Icons.description,
                    color: Theme.of(context).colorScheme.primary),
                title: Text('İlandaki şart metni',
                    style: Theme.of(context).textTheme.titleSmall),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SelectableText(ilan.nitelikMetni!),
                  ),
                ],
              ),
            ),

          // ---- Resmî ilan ----
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => _siteyiAc(context),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Kamu İlan sitesini aç'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _kurumuKopyala(context),
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Kurum adını kopyala'),
          ),
          const SizedBox(height: 8),
          Text(
            'İlan bağlantıları oturuma bağlı olduğu için doğrudan ilana '
            'gidemiyoruz. Siteyi açınca kurum adını arama kutusuna '
            'yapıştırarak ilanı bulabilirsin.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(
            'Bu bilgiler otomatik derlenmiştir ve hata içerebilir. '
            'Başvurmadan önce şartları mutlaka resmî ilan metninden kontrol et.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}