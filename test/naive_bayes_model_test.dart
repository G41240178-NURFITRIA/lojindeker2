import 'package:d_care/naive_bayes_model.dart';
import 'package:d_care/risk_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pengujian validasi kesesuaian hasil skrining Categorical Naive Bayes
/// pada aplikasi Flutter D-Care terhadap model hasil training Google Colab
/// (assets/model_nb_dcare.json).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NaiveBayesModel model;

  setUpAll(() async {
    model = await NaiveBayesModel.muat();
  });

  group('1. Validasi Konversi Input & Batas Kategori (risk_helpers.dart)', () {
    test('hitungImt mengikuti standar Asia-Pasifik sesuai batas_imt JSON', () {
      expect(hitungImt(52, 160).kategori, 'Normal'); // 20.3 (< 23)
      expect(hitungImt(68, 170).kategori, 'Beresiko'); // 23.5 (23 - 24.9)
      expect(hitungImt(80, 170).kategori, 'Obes 1'); // 27.7 (25 - 29.9)
      expect(hitungImt(65, 145).kategori, 'Obes 2'); // 30.9 (>= 30)
      expect(() => hitungImt(0, 170), throwsArgumentError);
    });

    test('kelompokUsia mengikuti batas_usia JSON', () {
      expect(model.kelompokUsia(16), '0-17');
      expect(model.kelompokUsia(18), '18-34');
      expect(model.kelompokUsia(35), '35-49');
      expect(model.kelompokUsia(50), '50-64');
      expect(model.kelompokUsia(65), '65+');
    });

    test('hitungUsia, yaTidak, dan labelJk sesuai format dataset', () {
      expect(hitungUsia(DateTime(2006, 11, 2), DateTime(2026, 11, 20)), 20);
      expect(hitungUsia(DateTime(2006, 12, 1), DateTime(2026, 11, 20)), 19);
      expect(labelJk(true), 'Laki - Laki');
      expect(labelJk(false), 'Perempuan');
      expect(yaTidak(true), 'Iya');
      expect(yaTidak(false), 'Tidak');
    });
  });

  group('2. Validasi 10 Skenario Prediksi Flutter vs Google Colab', () {
    final testCases = <Map<String, dynamic>>[
      {
        'kode': 'V01',
        'nama': 'Remaja Normal Sehat',
        'input': {
          'JK': labelJk(false),
          'Usia': '0-17',
          'IMT': 'Normal',
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(true),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Non Diabetes Melitus Tipe 2',
        'expectedBerisiko': false,
        'expectedProbDm': 0.132626301812,
      },
      {
        'kode': 'V02',
        'nama': 'Dewasa Muda Normal Sehat (BB 52, TB 160, 22 thn)',
        'input': {
          'JK': labelJk(false),
          'Usia': '18-34',
          'IMT': hitungImt(52, 160).kategori,
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(true),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Non Diabetes Melitus Tipe 2',
        'expectedBerisiko': false,
        'expectedProbDm': 0.137370291865,
      },
      {
        'kode': 'V03',
        'nama': 'Laki-Laki Normal Perokok Tanpa Gaya Hidup Sehat',
        'input': {
          'JK': labelJk(true),
          'Usia': '18-34',
          'IMT': 'Normal',
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(true),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(false),
          'Konsumsi Buah': yaTidak(false),
          'Konsumsi Sayur': yaTidak(false),
        },
        'expectedKelas': 'Non Diabetes Melitus Tipe 2',
        'expectedBerisiko': false,
        'expectedProbDm': 0.170631205815,
      },
      {
        'kode': 'V04',
        'nama': 'IMT Normal + Riwayat Keluarga DM (35-49)',
        'input': {
          'JK': labelJk(false),
          'Usia': '35-49',
          'IMT': 'Normal',
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(true),
          'Aktivitas Fisik': yaTidak(true),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.692520042540,
      },
      {
        'kode': 'V05',
        'nama': 'IMT Normal + Hipertensi (50-64)',
        'input': {
          'JK': labelJk(true),
          'Usia': '50-64',
          'IMT': 'Normal',
          'Hipertensi': yaTidak(true),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(true),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.824601776449,
      },
      {
        'kode': 'V06',
        'nama': 'IMT Beresiko (BB 68, TB 170) + Usia 35-49',
        'input': {
          'JK': labelJk(true),
          'Usia': '35-49',
          'IMT': hitungImt(68, 170).kategori,
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(true),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.668939667218,
      },
      {
        'kode': 'V07',
        'nama': 'IMT Obes 1 (BB 80, TB 170) Tanpa Riwayat',
        'input': {
          'JK': labelJk(false),
          'Usia': '35-49',
          'IMT': hitungImt(80, 170).kategori,
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(true),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.990523164601,
      },
      {
        'kode': 'V08',
        'nama': 'IMT Obes 2 (BB 65, TB 145) Buah & Sayur Iya',
        'input': {
          'JK': labelJk(false),
          'Usia': '18-34',
          'IMT': hitungImt(65, 145).kategori,
          'Hipertensi': yaTidak(false),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(false),
          'Aktivitas Fisik': yaTidak(false),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.680875037036,
      },
      {
        'kode': 'V09',
        'nama': 'Obes 1 + Hipertensi + Merokok + Keluarga (50-64)',
        'input': {
          'JK': labelJk(true),
          'Usia': '50-64',
          'IMT': 'Obes 1',
          'Hipertensi': yaTidak(true),
          'Riwayat Kardiovaskuler': yaTidak(false),
          'Riwayat Merokok': yaTidak(true),
          'Riwayat Keluarga': yaTidak(true),
          'Aktivitas Fisik': yaTidak(false),
          'Konsumsi Buah': yaTidak(false),
          'Konsumsi Sayur': yaTidak(false),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.999974297595,
      },
      {
        'kode': 'V10',
        'nama': 'Lansia 65+ Komorbid Lengkap (Hipertensi + Kardio + Keluarga)',
        'input': {
          'JK': labelJk(false),
          'Usia': '65+',
          'IMT': 'Normal',
          'Hipertensi': yaTidak(true),
          'Riwayat Kardiovaskuler': yaTidak(true),
          'Riwayat Merokok': yaTidak(false),
          'Riwayat Keluarga': yaTidak(true),
          'Aktivitas Fisik': yaTidak(false),
          'Konsumsi Buah': yaTidak(true),
          'Konsumsi Sayur': yaTidak(true),
        },
        'expectedKelas': 'Diabetes Melitus Tipe 2',
        'expectedBerisiko': true,
        'expectedProbDm': 0.997841898252,
      },
    ];

    for (final tc in testCases) {
      test('${tc['kode']}: ${tc['nama']}', () {
        final input = Map<String, String>.from(tc['input'] as Map);
        final hasil = model.prediksi(input);

        // 1. Total probabilitas kedua kelas harus = 1.0 (100%)
        final totalProb = hasil.probabilitas.values.reduce((a, b) => a + b);
        expect(totalProb, closeTo(1.0, 1e-12));

        // 2. Kelas & status risiko harus persis sama dengan Google Colab
        expect(hasil.kelas, tc['expectedKelas']);
        expect(hasil.berisiko, tc['expectedBerisiko']);

        // 3. Nilai probabilitas Diabetes harus sama persis (selisih < 1e-11)
        expect(
          hasil.probabilitasDiabetes,
          closeTo(tc['expectedProbDm'] as double, 1e-11),
        );

        // 4. Konsistensi batas keputusan 50% (MAP)
        expect(hasil.berisiko, hasil.probabilitasDiabetes >= 0.5);
      });
    }
  });

  group('3. Validasi Penanganan Input Tidak Lengkap / Tidak Dikenal', () {
    test('Melempar ArgumentError jika ada fitur yang belum diisi', () {
      expect(() => model.prediksi({'JK': 'Perempuan'}), throwsArgumentError);
    });

    test('Melempar ArgumentError jika label kategori tidak sesuai dataset', () {
      expect(
        () => model.prediksi({
          'JK': 'Laki-Laki', // salah: dataset pakai 'Laki - Laki'
          'Usia': '18-34',
          'IMT': 'Normal',
          'Hipertensi': 'Tidak',
          'Riwayat Kardiovaskuler': 'Tidak',
          'Riwayat Merokok': 'Tidak',
          'Riwayat Keluarga': 'Tidak',
          'Aktivitas Fisik': 'Iya',
          'Konsumsi Buah': 'Iya',
          'Konsumsi Sayur': 'Iya',
        }),
        throwsArgumentError,
      );
    });
  });

  group('4. Validasi 5 Baris Data Asli Dataset Excel (Colab vs Flutter)', () {
    final dataAsliExcel = <Map<String, dynamic>>[
      {
        'noExcel': 1,
        'input': {
          'JK': 'Perempuan',
          'IMT': 'Obes 2',
          'Hipertensi': 'Iya',
          'Riwayat Kardiovaskuler': 'Tidak',
          'Riwayat Merokok': 'Tidak',
          'Riwayat Keluarga': 'Tidak',
          'Aktivitas Fisik': 'Tidak',
          'Konsumsi Buah': 'Tidak',
          'Konsumsi Sayur': 'Iya',
          'Usia': '65+',
        },
        'kelasColab': 'Diabetes Melitus Tipe 2',
        'berisiko': true,
        'probDmPersenColab': 99.3548,
        'probNonDmPersenColab': 0.6452,
      },
      {
        'noExcel': 2,
        'input': {
          'JK': 'Laki - Laki',
          'IMT': 'Beresiko',
          'Hipertensi': 'Iya',
          'Riwayat Kardiovaskuler': 'Tidak',
          'Riwayat Merokok': 'Iya',
          'Riwayat Keluarga': 'Tidak',
          'Aktivitas Fisik': 'Iya',
          'Konsumsi Buah': 'Tidak',
          'Konsumsi Sayur': 'Tidak',
          'Usia': '35-49',
        },
        'kelasColab': 'Diabetes Melitus Tipe 2',
        'berisiko': true,
        'probDmPersenColab': 99.2150,
        'probNonDmPersenColab': 0.7850,
      },
      {
        'noExcel': 3,
        'input': {
          'JK': 'Laki - Laki',
          'IMT': 'Obes 2',
          'Hipertensi': 'Iya',
          'Riwayat Kardiovaskuler': 'Tidak',
          'Riwayat Merokok': 'Tidak',
          'Riwayat Keluarga': 'Tidak',
          'Aktivitas Fisik': 'Tidak',
          'Konsumsi Buah': 'Iya',
          'Konsumsi Sayur': 'Tidak',
          'Usia': '65+',
        },
        'kelasColab': 'Diabetes Melitus Tipe 2',
        'berisiko': true,
        'probDmPersenColab': 98.5316,
        'probNonDmPersenColab': 1.4684,
      },
      {
        'noExcel': 315,
        'input': {
          'JK': 'Laki - Laki',
          'IMT': 'Normal',
          'Hipertensi': 'Tidak',
          'Riwayat Kardiovaskuler': 'Tidak',
          'Riwayat Merokok': 'Iya',
          'Riwayat Keluarga': 'Tidak',
          'Aktivitas Fisik': 'Iya',
          'Konsumsi Buah': 'Iya',
          'Konsumsi Sayur': 'Iya',
          'Usia': '0-17',
        },
        'kelasColab': 'Non Diabetes Melitus Tipe 2',
        'berisiko': false,
        'probDmPersenColab': 13.5220,
        'probNonDmPersenColab': 86.4780,
      },
      {
        'noExcel': 316,
        'input': {
          'JK': 'Laki - Laki',
          'IMT': 'Normal',
          'Hipertensi': 'Tidak',
          'Riwayat Kardiovaskuler': 'Tidak',
          'Riwayat Merokok': 'Tidak',
          'Riwayat Keluarga': 'Tidak',
          'Aktivitas Fisik': 'Tidak',
          'Konsumsi Buah': 'Tidak',
          'Konsumsi Sayur': 'Tidak',
          'Usia': '35-49',
        },
        'kelasColab': 'Non Diabetes Melitus Tipe 2',
        'berisiko': false,
        'probDmPersenColab': 16.1873,
        'probNonDmPersenColab': 83.8127,
      },
    ];

    for (final row in dataAsliExcel) {
      test('Excel No ${row['noExcel']} cocok persis dengan Google Colab', () {
        final input = Map<String, String>.from(row['input'] as Map);
        final hasil = model.prediksi(input);
        final dmFlutter = hasil.probabilitasDiabetes * 100;
        final nonDmFlutter =
            (hasil.probabilitas['Non Diabetes Melitus Tipe 2'] ?? 0.0) * 100;

        // Cetak perbandingan agar mudah dicek / di-screenshot untuk dosen
        // ignore: avoid_print
        print(
          'Excel No ${row['noExcel']} | '
          'Colab: ${row['kelasColab']} (DM ${(row['probDmPersenColab'] as double).toStringAsFixed(4)}%) | '
          'Flutter: ${hasil.kelas} (DM ${dmFlutter.toStringAsFixed(4)}%)',
        );

        expect(hasil.kelas, row['kelasColab']);
        expect(hasil.berisiko, row['berisiko']);
        expect(dmFlutter, closeTo(row['probDmPersenColab'] as double, 0.0001));
        expect(
          nonDmFlutter,
          closeTo(row['probNonDmPersenColab'] as double, 0.0001),
        );
      });
    }
  });
}
