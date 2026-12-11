import 'ilan.dart';

enum Cinsiyet { erkek, kadin }

class Profil {
  final Ogrenim ogrenim;
  final Cinsiyet cinsiyet;
  final Map<String, double> kpssPuanlari; // {"P94": 72.5}
  final Set<String> sertifikalar;
  final int? dogumYili;
  final int? boy; // cm
  final DateTime? ehliyetTarihi; // sürücü belgesi (B) alış tarihi

  const Profil({
    required this.ogrenim,
    required this.cinsiyet,
    this.kpssPuanlari = const {},
    this.sertifikalar = const {},
    this.dogumYili,
    this.boy,
    this.ehliyetTarihi,
  });
}