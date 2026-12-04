import 'package:d_care/naive_bayes_model.dart';
import 'package:d_care/risk_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pengujian validasi kesesuaian hasil skrining Categorical Naive Bayes (alpha=1.0)
/// pada aplikasi Flutter D-Care terhadap model baru model_naive_bayes.pkl
/// (scikit-learn 1.6.1, 253.680 data, 12 fitur, 3 kelas).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NaiveBayesModel model;

  setUpAll(() async {
    model = await NaiveBayesModel.muat();
  });

  group('1. Validasi Konversi Input & Batas Kategori Dataset Baru (risk_helpers.dart)', () {
    test('hitungImt mengikuti 6 kategori BMI WHO sesuai bmi_batas_bawah JSON', () {
      expect(hitungImt(45, 165).kategori, 'Kurus');       // 16.5 (< 18.5)
      expect(hitungImt(60, 165).kategori, 'Normal');      // 22.0 (18.5 - 24.9)
      expect(hitungImt(75, 165).kategori, 'Overweight');  // 27.5 (25.0 - 29.9)
      expect(hitungImt(90, 165).kategori, 'Obesitas I');  // 33.1 (30.0 - 34.9)
      expect(hitungImt(100, 165).kategori, 'Obesitas II'); // 36.7 (35.0 - 39.9)
      expect(hitungImt(115, 165).kategori, 'Obesitas III'); // 42.2 (>= 40.0)
      expect(() => hitungImt(0, 170), throwsArgumentError);
    });

    test('kelompokUsia mengikuti 13 kelompok umur sesuai dataset baru', () {
      expect(model.kelompokUsia(18), '18–24 tahun');
      expect(model.kelompokUsia(24), '18–24 tahun');
      expect(model.kelompokUsia(25), '25–29 tahun');
      expect(model.kelompokUsia(32), '30–34 tahun');
      expect(model.kelompokUsia(37), '35–39 tahun');
      expect(model.kelompokUsia(42), '40–44 tahun');
      expect(model.kelompokUsia(48), '45–49 tahun');
      expect(model.kelompokUsia(52), '50–54 tahun');
      expect(model.kelompokUsia(58), '55–59 tahun');
      expect(model.kelompokUsia(63), '60–64 tahun');
      expect(model.kelompokUsia(68), '65–69 tahun');
      expect(model.kelompokUsia(72), '70–74 tahun');
      expect(model.kelompokUsia(78), '75–79 tahun');
      expect(model.kelompokUsia(80), '80 tahun ke atas');
      expect(model.kelompokUsia(92), '80 tahun ke atas');
    });

    test('hitungUsia, yaTidak, dan labelJk sesuai format dataset baru', () {
      expect(hitungUsia(DateTime(2006, 11, 2), DateTime(2026, 11, 20)), 20);
      expect(hitungUsia(DateTime(2006, 12, 1), DateTime(2026, 11, 20)), 19);
      expect(labelJk(true), 'Laki-laki');
      expect(labelJk(false), 'Perempuan');
      expect(yaTidak(true), 'Ya');
      expect(yaTidak(false), 'Tidak');
    });
  });

  group('2. Validasi 12 Skenario Prediksi Flutter vs model_naive_bayes.pkl (sklearn 1.6.1)', () {
    final testCases = <Map<String, dynamic>>[
      {
        'kode': 'T01',
        'nama': 'Dewasa Muda Sehat (18-24, Normal)',
        'umur': 21,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(false),
          'Kolesterol_Tinggi': yaTidak(false),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(true),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(false),
          'BMI_Kategori': hitungImt(60, 165).kategori,
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.999183909713,
        'expectedPre': 0.000353330942,
        'expectedDm': 0.000462759345,
      },
      {
        'kode': 'T02',
        'nama': 'Dewasa Sehat Aktif (30-34, Normal, Laki-laki)',
        'umur': 32,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(false),
          'Kolesterol_Tinggi': yaTidak(false),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(true),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': 'Normal',
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.998091103032,
        'expectedPre': 0.000766979637,
        'expectedDm': 0.001141917332,
      },
      {
        'kode': 'T03',
        'nama': 'Perokok + Kurus + Usia 25-29',
        'umur': 27,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(false),
          'Kolesterol_Tinggi': yaTidak(false),
          'Perokok': yaTidak(true),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(false),
          'Konsumsi_Buah': yaTidak(false),
          'Konsumsi_Sayur': yaTidak(false),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': hitungImt(45, 165).kategori,
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.992991024742,
        'expectedPre': 0.002707299279,
        'expectedDm': 0.004301675979,
      },
      {
        'kode': 'T04',
        'nama': 'Overweight + Kolesterol Tinggi (40-44)',
        'umur': 42,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(false),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(true),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(false),
          'BMI_Kategori': hitungImt(75, 165).kategori,
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.977749508614,
        'expectedPre': 0.005756771903,
        'expectedDm': 0.016493719483,
      },
      {
        'kode': 'T05',
        'nama': 'Hipertensi + Kolesterol + Overweight (50-54)',
        'umur': 52,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(true),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(true),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': 'Overweight',
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.816252738108,
        'expectedPre': 0.021785901156,
        'expectedDm': 0.161961360737,
      },
      {
        'kode': 'T06',
        'nama': 'Hipertensi + Kolesterol + Obesitas I (55-59)',
        'umur': 57,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(true),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(false),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(false),
          'BMI_Kategori': hitungImt(90, 165).kategori,
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.533315057026,
        'expectedPre': 0.046070402441,
        'expectedDm': 0.420614540533,
      },
      {
        'kode': 'T07',
        'nama': 'Hipertensi + Kolesterol + Jantung + Obesitas I (60-64)',
        'umur': 62,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(true),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(true),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(true),
          'Aktivitas_Fisik': yaTidak(false),
          'Konsumsi_Buah': yaTidak(false),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': 'Obesitas I',
        },
        'expectedKelas': 'Diabetes',
        'expectedTidak': 0.104524046703,
        'expectedPre': 0.038828885072,
        'expectedDm': 0.856647068224,
      },
      {
        'kode': 'T08',
        'nama': 'Komorbid Berat + Stroke + Obesitas II (65-69)',
        'umur': 67,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(true),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(true),
          'Stroke': yaTidak(true),
          'Penyakit_Jantung': yaTidak(true),
          'Aktivitas_Fisik': yaTidak(false),
          'Konsumsi_Buah': yaTidak(false),
          'Konsumsi_Sayur': yaTidak(false),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': hitungImt(100, 165).kategori,
        },
        'expectedKelas': 'Diabetes',
        'expectedTidak': 0.013232158883,
        'expectedPre': 0.018385448428,
        'expectedDm': 0.968382392689,
      },
      {
        'kode': 'T09',
        'nama': 'Obesitas III + Hipertensi + Kolesterol (70-74)',
        'umur': 72,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(true),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(false),
          'Konsumsi_Buah': yaTidak(false),
          'Konsumsi_Sayur': yaTidak(false),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(false),
          'BMI_Kategori': hitungImt(115, 165).kategori,
        },
        'expectedKelas': 'Diabetes',
        'expectedTidak': 0.145844130741,
        'expectedPre': 0.049448228204,
        'expectedDm': 0.804707641054,
      },
      {
        'kode': 'T10',
        'nama': 'Lansia 80+ Komorbid Lengkap + Obesitas III',
        'umur': 83,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(true),
          'Kolesterol_Tinggi': yaTidak(true),
          'Perokok': yaTidak(true),
          'Stroke': yaTidak(true),
          'Penyakit_Jantung': yaTidak(true),
          'Aktivitas_Fisik': yaTidak(false),
          'Konsumsi_Buah': yaTidak(false),
          'Konsumsi_Sayur': yaTidak(false),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': 'Obesitas III',
        },
        'expectedKelas': 'Diabetes',
        'expectedTidak': 0.010843886958,
        'expectedPre': 0.019437525658,
        'expectedDm': 0.969718587385,
      },
      {
        'kode': 'T11',
        'nama': 'Alkohol Berat + Perokok + Normal (45-49)',
        'umur': 47,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(false),
          'Kolesterol_Tinggi': yaTidak(false),
          'Perokok': yaTidak(true),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(true),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(true),
          'Jenis_Kelamin': labelJk(true),
          'BMI_Kategori': 'Normal',
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.996086586194,
        'expectedPre': 0.001881500856,
        'expectedDm': 0.002031912950,
      },
      {
        'kode': 'T12',
        'nama': 'Obesitas II + Tanpa Komorbid (35-39)',
        'umur': 37,
        'input': {
          'Tekanan_Darah_Tinggi': yaTidak(false),
          'Kolesterol_Tinggi': yaTidak(false),
          'Perokok': yaTidak(false),
          'Stroke': yaTidak(false),
          'Penyakit_Jantung': yaTidak(false),
          'Aktivitas_Fisik': yaTidak(true),
          'Konsumsi_Buah': yaTidak(true),
          'Konsumsi_Sayur': yaTidak(true),
          'Alkohol_Berat': yaTidak(false),
          'Jenis_Kelamin': labelJk(false),
          'BMI_Kategori': 'Obesitas II',
        },
        'expectedKelas': 'Tidak diabetes',
        'expectedTidak': 0.985201078072,
        'expectedPre': 0.004911094161,
        'expectedDm': 0.009887827766,
      },
    ];

    for (final tc in testCases) {
      test('${tc['kode']}: ${tc['nama']}', () {
        final input = <String, String>{
          ...Map<String, String>.from(tc['input'] as Map),
          'Kelompok_Usia': model.kelompokUsia(tc['umur'] as int),
        };
        final hasil = model.prediksi(input);

        // 1. Total probabilitas ketiga kelas harus = 1.0 (100%)
        final totalProb = hasil.probabilitas.values.reduce((a, b) => a + b);
        expect(totalProb, closeTo(1.0, 1e-12));

        // 2. Kelas prediksi harus identik dengan sklearn CategoricalNB
        expect(hasil.kelas, tc['expectedKelas']);

        // 3. Ketiga probabilitas kelas cocok hingga 11 angka di belakang koma
        expect(
          hasil.probabilitasTidakDiabetes,
          closeTo(tc['expectedTidak'] as double, 1e-11),
        );
        expect(
          hasil.probabilitasPrediabetes,
          closeTo(tc['expectedPre'] as double, 1e-11),
        );
        expect(
          hasil.probabilitasDiabetes,
          closeTo(tc['expectedDm'] as double, 1e-11),
        );
      });
    }
  });

  group('3. Validasi Penanganan Input Tidak Lengkap / Tidak Dikenal', () {
    test('Melempar ArgumentError jika ada fitur yang belum diisi', () {
      expect(() => model.prediksi({'Jenis_Kelamin': 'Perempuan'}), throwsArgumentError);
    });

    test('Melempar ArgumentError jika label kategori tidak sesuai dataset baru', () {
      expect(
        () => model.prediksi({
          'Tekanan_Darah_Tinggi': 'Iya', // salah: dataset baru pakai 'Ya'
          'Kolesterol_Tinggi': 'Tidak',
          'Perokok': 'Tidak',
          'Stroke': 'Tidak',
          'Penyakit_Jantung': 'Tidak',
          'Aktivitas_Fisik': 'Ya',
          'Konsumsi_Buah': 'Ya',
          'Konsumsi_Sayur': 'Ya',
          'Alkohol_Berat': 'Tidak',
          'Jenis_Kelamin': 'Perempuan',
          'Kelompok_Usia': '18–24 tahun',
          'BMI_Kategori': 'Normal',
        }),
        throwsArgumentError,
      );
    });
  });

  group('4. Validasi Mode Prior Seimbang (Tidak diabetes, Prediabetes, Diabetes)', () {
    test('Dewasa muda sehat tetap diprediksi Tidak diabetes dengan skor rendah', () {
      final hasil = model.prediksi({
        'Tekanan_Darah_Tinggi': 'Tidak',
        'Kolesterol_Tinggi': 'Tidak',
        'Perokok': 'Tidak',
        'Stroke': 'Tidak',
        'Penyakit_Jantung': 'Tidak',
        'Aktivitas_Fisik': 'Ya',
        'Konsumsi_Buah': 'Ya',
        'Konsumsi_Sayur': 'Ya',
        'Alkohol_Berat': 'Tidak',
        'Jenis_Kelamin': 'Perempuan',
        'Kelompok_Usia': '18–24 tahun',
        'BMI_Kategori': 'Normal',
      }, gunakanPriorSeimbang: true);

      expect(hasil.kelas, 'Tidak diabetes');
      expect(hasil.isTidakDiabetes, isTrue);
      expect(hasil.skorRisiko, lessThan(0.20));
    });

    test('Profil risiko menengah (T05) terdeteksi Prediabetes dengan skor sedang', () {
      final hasil = model.prediksi({
        'Tekanan_Darah_Tinggi': 'Ya',
        'Kolesterol_Tinggi': 'Ya',
        'Perokok': 'Tidak',
        'Stroke': 'Tidak',
        'Penyakit_Jantung': 'Tidak',
        'Aktivitas_Fisik': 'Ya',
        'Konsumsi_Buah': 'Ya',
        'Konsumsi_Sayur': 'Ya',
        'Alkohol_Berat': 'Tidak',
        'Jenis_Kelamin': 'Laki-laki',
        'Kelompok_Usia': '50–54 tahun',
        'BMI_Kategori': 'Overweight',
      }, gunakanPriorSeimbang: true);

      expect(hasil.kelas, 'Prediabetes');
      expect(hasil.isPrediabetes, isTrue);
      expect(hasil.skorRisiko, inInclusiveRange(0.40, 0.65));
    });

    test('Profil risiko tinggi (T06: Hipertensi + Kolesterol + Obesitas I) terdeteksi Diabetes', () {
      final hasil = model.prediksi({
        'Tekanan_Darah_Tinggi': 'Ya',
        'Kolesterol_Tinggi': 'Ya',
        'Perokok': 'Tidak',
        'Stroke': 'Tidak',
        'Penyakit_Jantung': 'Tidak',
        'Aktivitas_Fisik': 'Tidak',
        'Konsumsi_Buah': 'Ya',
        'Konsumsi_Sayur': 'Ya',
        'Alkohol_Berat': 'Tidak',
        'Jenis_Kelamin': 'Perempuan',
        'Kelompok_Usia': '55–59 tahun',
        'BMI_Kategori': 'Obesitas I',
      }, gunakanPriorSeimbang: true);

      expect(hasil.kelas, 'Diabetes');
      expect(hasil.isDiabetes, isTrue);
      expect(hasil.skorRisiko, greaterThanOrEqualTo(0.65));
    });
  });
}
