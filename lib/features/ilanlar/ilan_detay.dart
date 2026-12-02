import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models/ilan.dart';
import '../../core/services/uygunluk_servisi.dart';

class IlanDetay extends StatelessWidget {
  final Ilan ilan;
  final UygunlukSonucu? sonuc;

  const IlanDetay({super.key, required this.ilan, required this.sonuc});

  static const aylar = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
  ];

  String _tarih(DateTime d) => '${d.day} ${aylar[d.month - 1]} ${d.year}';

  String _ogrenimAdi(Ogrenim o) => switch (o) {
        Ogrenim.ilkogretim => 'İlköğretim',
        Ogrenim.lise => 'Lise',
        Ogrenim.onlisans => 'Önlisans',
        Ogrenim.lisans => 'Lisans',
        Ogrenim.yuksekLisans => 'Yüksek lisans',
      };

  String _cinsiyetAdi(CinsiyetSarti? c) => switch (c) {
        null => 'Belirsiz',
        CinsiyetSarti.erkek => 'Erkek',
        CinsiyetSarti.kadin => 'Kadın',
        CinsiyetSarti.farketmez => 'Fark etmez',
      };

  Color _renk(Uygunluk u) => switch (u) {
        Uygunluk.uygun => Colors.green,
        Uygunluk.kontrolEt => Colors.orange,
        Uygunluk.uygunDegil => Colors.red,
      };

  String _etiket(Uygunluk u) => switch (u) {
        Uygunluk.uygun => 'Uygun görünüyor',
        Uygunluk.kontrolEt => 'Kontrol et: bazı şartlar belirsiz',
        Uygunluk.uygunDegil => 'Uygun değil',
      };

  Future<void> _kaynagiAc(BuildContext context) async {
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

  Widget _satir(String baslik, String deger) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(baslik,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Expanded(child: Text(deger)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ogrenimMetni = ilan.ogrenimler.isEmpty
        ? 'Belirsiz'
        : ilan.ogrenimler.map(_ogrenimAdi).join(', ');
    final puanMetni = (ilan.kpssTuru == null || ilan.tabanPuan == null)
        ? 'Belirsiz'
        : '${ilan.kpssTuru} · en az ${ilan.tabanPuan}';

    return Scaffold(
      appBar: AppBar(title: const Text('İlan detayı')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(ilan.kurum, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(ilan.baslik, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),

          if (sonuc != null)
            Card(
              color: _renk(sonuc!.durum).withValues(alpha: 0.15),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_etiket(sonuc!.durum),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    for (final n in sonuc!.nedenler) Text('• $n'),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 8),
          _satir('Kadro sayısı', '${ilan.kadroSayisi}'),
          _satir('Öğrenim', ogrenimMetni),
          _satir('KPSS', puanMetni),
          _satir('Cinsiyet', _cinsiyetAdi(ilan.cinsiyetSarti)),
          _satir(
              'Sertifika',
              ilan.sertifikaSartlari.isEmpty
                  ? 'Yok / belirtilmemiş'
                  : ilan.sertifikaSartlari.join(', ')),
          _satir('İl', ilan.il ?? 'Belirtilmemiş'),
          _satir('Yayın tarihi', _tarih(ilan.yayinTarihi)),
          _satir('Son başvuru',
              ilan.sonBasvuru == null ? 'Belirtilmemiş' : _tarih(ilan.sonBasvuru!)),
          _satir('Kaynak', ilan.kaynak),

          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => _kaynagiAc(context),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Resmî ilanı aç'),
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