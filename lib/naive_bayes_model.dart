import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/services.dart' show rootBundle;

/// Hasil prediksi Categorical Naive Bayes (3 kelas: Tidak diabetes, Prediabetes, Diabetes).
class HasilPrediksi {
  final String kelas;                     // label kelas dengan probabilitas tertinggi
  final Map<String, double> probabilitas; // 0.0 - 1.0 untuk tiap kelas
  final bool berisiko;                    // true jika kelas = Diabetes atau Prediabetes

  HasilPrediksi(this.kelas, this.probabilitas, this.berisiko);

  double get probabilitasTidakDiabetes =>
      probabilitas['Tidak diabetes'] ?? 0.0;

  double get probabilitasPrediabetes =>
      probabilitas['Prediabetes'] ?? 0.0;

  double get probabilitasDiabetes =>
      probabilitas['Diabetes'] ?? 0.0;

  /// Gabungan probabilitas risiko (Prediabetes + Diabetes)
  double get probabilitasRisikoTotal =>
      (probabilitasPrediabetes + probabilitasDiabetes).clamp(0.0, 1.0);

  /// Skor risiko terkalibrasi (0.0 - 1.0): Tidak diabetes = 0, Prediabetes = 0.5, Diabetes = 1.0
  double get skorRisiko =>
      (0.5 * probabilitasPrediabetes + probabilitasDiabetes).clamp(0.0, 1.0);

  bool get isTidakDiabetes => kelas == 'Tidak diabetes';
  bool get isPrediabetes => kelas == 'Prediabetes';
  bool get isDiabetes => kelas == 'Diabetes';
}

/// Categorical Naive Bayes (alpha=1.0) yang parameternya diekspor langsung dari
/// model_naive_bayes.pkl (253.680 data, 12 fitur, 3 kelas) ke assets/model_nb_dcare.json.
class NaiveBayesModel {
  final List<String> fitur;
  final Map<String, List<String>> kategori;
  final List<String> kelas;
  final List<double> logPrior;
  final Map<String, List<List<double>>> logLikelihood; // [fitur][kelas][kategori]
  final List<int> batasUsia;
  final List<String> labelUsia;

  NaiveBayesModel._(
    this.fitur,
    this.kategori,
    this.kelas,
    this.logPrior,
    this.logLikelihood,
    this.batasUsia,
    this.labelUsia,
  );

  static Future<NaiveBayesModel> muat(
      [String path = 'assets/model_nb_dcare.json']) async {
    final j = jsonDecode(await rootBundle.loadString(path))
        as Map<String, dynamic>;

    List<double> toD(List l) => l.map((e) => (e as num).toDouble()).toList();

    final ll = <String, List<List<double>>>{};
    (j['log_likelihood'] as Map<String, dynamic>).forEach((k, v) {
      ll[k] = (v as List).map((row) => toD(row as List)).toList();
    });

    final kat = <String, List<String>>{};
    (j['kategori'] as Map<String, dynamic>).forEach((k, v) {
      kat[k] = List<String>.from(v as List);
    });

    return NaiveBayesModel._(
      List<String>.from(j['fitur'] as List),
      kat,
      List<String>.from(j['kelas'] as List),
      toD(j['log_prior'] as List),
      ll,
      List<int>.from((j['batas_usia']['batas'] as List)),
      List<String>.from((j['batas_usia']['label'] as List)),
    );
  }

  /// [input] berisi 12 kategori sesuai `fitur` di model_nb_dcare.json:
  /// Tekanan_Darah_Tinggi, Kolesterol_Tinggi, Perokok, Stroke, Penyakit_Jantung,
  /// Aktivitas_Fisik, Konsumsi_Buah, Konsumsi_Sayur, Alkohol_Berat,
  /// Jenis_Kelamin, Kelompok_Usia, BMI_Kategori.
  ///
  /// Jika [gunakanPriorSeimbang] = true (setara `CategoricalNB(fit_prior=False)`),
  /// ketiga kelas memakai prior seimbang (1/3) agar kelas minoritas (Prediabetes 1.8%
  /// dan Diabetes 13.9% pada dataset BRFSS yang timpang) tidak tenggelam oleh
  /// mayoritas kelas Tidak diabetes (84.2%).
  HasilPrediksi prediksi(
    Map<String, String> input, {
    bool gunakanPriorSeimbang = false,
  }) {
    final skor = gunakanPriorSeimbang
        ? List<double>.filled(kelas.length, 0.0)
        : List<double>.from(logPrior);

    for (final f in fitur) {
      final nilai = input[f];
      if (nilai == null) {
        throw ArgumentError('Isian "$f" belum diisi');
      }
      final k = kategori[f]!.indexOf(nilai);
      if (k < 0) {
        throw ArgumentError('Nilai "$nilai" tidak dikenal untuk "$f"');
      }
      for (var c = 0; c < skor.length; c++) {
        skor[c] += logLikelihood[f]![c][k];
      }
    }

    // Normalisasi dengan trik log-sum-exp agar stabil (identik dengan scikit-learn)
    final maks = skor.reduce(math.max);
    final eksp = skor.map((s) => math.exp(s - maks)).toList();
    final total = eksp.reduce((a, b) => a + b);
    final prob = eksp.map((e) => e / total).toList();

    var idx = 0;
    for (var i = 1; i < prob.length; i++) {
      if (prob[i] > prob[idx]) idx = i;
    }

    final peta = <String, double>{
      for (var i = 0; i < kelas.length; i++) kelas[i]: prob[i],
    };
    final kelasTerpilih = kelas[idx];
    return HasilPrediksi(
      kelasTerpilih,
      peta,
      kelasTerpilih != 'Tidak diabetes',
    );
  }

  /// Umur (tahun) -> kelompok umur 13 kategori sesuai dataset baru (18–24 tahun s/d 80 tahun ke atas).
  String kelompokUsia(int umur) {
    for (var i = 0; i < batasUsia.length; i++) {
      if (umur < batasUsia[i]) return labelUsia[i];
    }
    return labelUsia.last;
  }
}
