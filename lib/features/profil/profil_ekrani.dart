import 'package:flutter/material.dart';
import '../../core/models/ilan.dart';
import '../../core/models/profil.dart';

class ProfilEkrani extends StatefulWidget {
  final Profil? mevcut;
  final ValueChanged<Profil> onKaydet;

  const ProfilEkrani({super.key, this.mevcut, required this.onKaydet});

  @override
  State<ProfilEkrani> createState() => _ProfilEkraniState();
}

class _ProfilEkraniState extends State<ProfilEkrani> {
  static const varsayilanTurler = ['P3', 'P93', 'P94'];
  static const sertifikaSecenekleri = [
    'Sürücü belgesi (B)',
    'Sürücü belgesi (D)',
    'Avukatlık ruhsatnamesi',
    'Güvenlik görevlisi sertifikası',
    'Bilgisayar işletmenliği',
    'Hasta/yaşlı bakım sertifikası',
    'İlk yardım sertifikası',
  ];

  late Ogrenim ogrenim;
  late Cinsiyet cinsiyet;
  late Set<String> sertifikalar;
  DateTime? ehliyetTarihi;
  final Map<String, TextEditingController> puanKontrol = {};
  final TextEditingController dogumKontrol = TextEditingController();
  final TextEditingController boyKontrol = TextEditingController();

  @override
  void initState() {
    super.initState();
    final m = widget.mevcut;
    ogrenim = m?.ogrenim ?? Ogrenim.lise;
    cinsiyet = m?.cinsiyet ?? Cinsiyet.erkek;
    sertifikalar = {...?m?.sertifikalar};
    ehliyetTarihi = m?.ehliyetTarihi;
    dogumKontrol.text = m?.dogumYili?.toString() ?? '';
    boyKontrol.text = m?.boy?.toString() ?? '';

    final turler = <String>[...varsayilanTurler];
    for (final k in (m?.kpssPuanlari.keys ?? const <String>[])) {
      if (!turler.contains(k)) turler.add(k);
    }
    for (final t in turler) {
      final puan = m?.kpssPuanlari[t];
      puanKontrol[t] =
          TextEditingController(text: puan == null ? '' : puan.toString());
    }
  }

  @override
  void dispose() {
    for (final c in puanKontrol.values) {
      c.dispose();
    }
    dogumKontrol.dispose();
    boyKontrol.dispose();
    super.dispose();
  }

  String _ogrenimAdi(Ogrenim o) => switch (o) {
        Ogrenim.ilkogretim => 'İlköğretim',
        Ogrenim.lise => 'Lise',
        Ogrenim.onlisans => 'Önlisans',
        Ogrenim.lisans => 'Lisans',
        Ogrenim.yuksekLisans => 'Yüksek lisans',
      };

  String _tarihMetni(DateTime d) => '${d.day}.${d.month}.${d.year}';

  void _hata(String mesaj) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mesaj)));
  }

  Future<void> _ehliyetTarihiSec() async {
    final simdi = DateTime.now();
    final secilen = await showDatePicker(
      context: context,
      initialDate: ehliyetTarihi ?? DateTime(simdi.year - 3, simdi.month, 1),
      firstDate: DateTime(1980),
      lastDate: simdi,
      helpText: 'Sürücü belgesi (B) alış tarihi',
    );
    if (secilen != null) setState(() => ehliyetTarihi = secilen);
  }

  Future<void> _turEkle() async {
    final kontrol = TextEditingController();
    final sonuc = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Başka KPSS türü ekle'),
        content: TextField(
          controller: kontrol,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Örn. P48'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, kontrol.text),
              child: const Text('Ekle')),
        ],
      ),
    );
    kontrol.dispose();
    if (sonuc == null) return;
    final tur = sonuc.trim().toUpperCase().replaceAll(' ', '');
    if (!RegExp(r'^P\d{1,3}$').hasMatch(tur)) {
      _hata('Geçerli bir tür yaz (örn. P48)');
      return;
    }
    if (puanKontrol.containsKey(tur)) {
      _hata('$tur zaten listede');
      return;
    }
    setState(() => puanKontrol[tur] = TextEditingController());
  }

  void _kaydet() {
    final puanlar = <String, double>{};
    for (final e in puanKontrol.entries) {
      final metin = e.value.text.trim().replaceAll(',', '.');
      if (metin.isEmpty) continue;
      final v = double.tryParse(metin);
      if (v == null || v < 0 || v > 100) {
        _hata('${e.key} puanı 0 ile 100 arasında olmalı');
        return;
      }
      puanlar[e.key] = v;
    }

    int? dogum;
    final dm = dogumKontrol.text.trim();
    if (dm.isNotEmpty) {
      dogum = int.tryParse(dm);
      if (dogum == null || dogum < 1940 || dogum > DateTime.now().year - 15) {
        _hata('Doğum yılını 4 haneli yaz (örn. 2001)');
        return;
      }
    }

    int? boy;
    final bm = boyKontrol.text.trim();
    if (bm.isNotEmpty) {
      boy = int.tryParse(bm);
      if (boy == null || boy < 120 || boy > 230) {
        _hata('Boyunu santimetre olarak yaz (örn. 175)');
        return;
      }
    }

    widget.onKaydet(Profil(
      ogrenim: ogrenim,
      cinsiyet: cinsiyet,
      kpssPuanlari: puanlar,
      sertifikalar: sertifikalar,
      dogumYili: dogum,
      boy: boy,
      ehliyetTarihi: ehliyetTarihi,
    ));
    _hata('Profil kaydedildi');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Öğrenim durumu',
              style: TextStyle(fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 8,
            children: [
              for (final o in Ogrenim.values)
                ChoiceChip(
                  label: Text(_ogrenimAdi(o)),
                  selected: ogrenim == o,
                  onSelected: (_) => setState(() => ogrenim = o),
                ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Cinsiyet',
              style: TextStyle(fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Erkek'),
                selected: cinsiyet == Cinsiyet.erkek,
                onSelected: (_) => setState(() => cinsiyet = Cinsiyet.erkek),
              ),
              ChoiceChip(
                label: const Text('Kadın'),
                selected: cinsiyet == Cinsiyet.kadin,
                onSelected: (_) => setState(() => cinsiyet = Cinsiyet.kadin),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Doğum yılı ve boy (yaş ve boy şartları için)',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: dogumKontrol,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Doğum yılı',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: boyKontrol,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  decoration: const InputDecoration(
                    labelText: 'Boy (cm)',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('KPSS puanların (olmayanı boş bırak)',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final e in puanKontrol.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: e.value,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '${e.key} puanı',
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _turEkle,
              icon: const Icon(Icons.add),
              label: const Text('Başka KPSS türü ekle'),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Sertifika ve belgelerin',
              style: TextStyle(fontWeight: FontWeight.bold)),
          for (final s in sertifikaSecenekleri)
            CheckboxListTile(
              title: Text(s),
              value: sertifikalar.contains(s),
              onChanged: (v) => setState(() {
                if (v == true) {
                  sertifikalar.add(s);
                } else {
                  sertifikalar.remove(s);
                }
              }),
            ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ehliyet (B) alış tarihi'),
            subtitle: Text(
              ehliyetTarihi == null
                  ? 'Seçilmedi ("en az 3 yıldır" gibi şartlar için)'
                  : _tarihMetni(ehliyetTarihi!),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (ehliyetTarihi != null)
                  IconButton(
                    tooltip: 'Temizle',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => ehliyetTarihi = null),
                  ),
                IconButton(
                  tooltip: 'Tarih seç',
                  icon: const Icon(Icons.calendar_month),
                  onPressed: _ehliyetTarihiSec,
                ),
              ],
            ),
            onTap: _ehliyetTarihiSec,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
        ],
      ),
    );
  }
}