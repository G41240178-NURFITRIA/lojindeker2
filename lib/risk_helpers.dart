/// IMT = BB / (TB dalam meter)^2, lalu diubah ke kategori BMI WHO sesuai dataset baru.
/// Batas bawah sesuai JSON model: [0, 18.5, 25, 30, 35, 40]
/// Label: ["Kurus", "Normal", "Overweight", "Obesitas I", "Obesitas II", "Obesitas III"]
class HasilImt {
  final double nilai;
  final String kategori;
  HasilImt(this.nilai, this.kategori);
}

HasilImt hitungImt(double bbKg, double tbCm) {
  if (bbKg <= 0 || tbCm <= 0) {
    throw ArgumentError('Berat dan tinggi badan harus lebih dari 0');
  }
  final m = tbCm / 100;
  final imt = double.parse((bbKg / (m * m)).toStringAsFixed(1));
  String kat;
  if (imt < 18.5) {
    kat = 'Kurus';
  } else if (imt < 25.0) {
    kat = 'Normal';
  } else if (imt < 30.0) {
    kat = 'Overweight';
  } else if (imt < 35.0) {
    kat = 'Obesitas I';
  } else if (imt < 40.0) {
    kat = 'Obesitas II';
  } else {
    kat = 'Obesitas III';
  }
  return HasilImt(imt, kat);
}

/// Umur asli (tahun penuh) dari tanggal lahir.
int hitungUsia(DateTime lahir, [DateTime? hariIni]) {
  final now = hariIni ?? DateTime.now();
  var umur = now.year - lahir.year;
  if (now.month < lahir.month ||
      (now.month == lahir.month && now.day < lahir.day)) {
    umur--;
  }
  return umur;
}

/// Pilihan Ya/Tidak di form -> label dataset baru ('Tidak' = 0, 'Ya' = 1).
String yaTidak(bool ya) => ya ? 'Ya' : 'Tidak';

/// Pilihan jenis kelamin di form -> label dataset baru ('Perempuan' = 0, 'Laki-laki' = 1).
String labelJk(bool lakiLaki) => lakiLaki ? 'Laki-laki' : 'Perempuan';
