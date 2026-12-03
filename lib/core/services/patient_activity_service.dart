import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../features/patient/models/medication_reminder_model.dart';
import '../../features/patient/models/risk_assessment_model.dart';
import 'admin_activity_service.dart';
import 'auth_service.dart';
import 'notification_service.dart';

/// Model untuk rekam riwayat dan status pengecekan risiko diabetes pasien
class PatientRiskRecord {
  final String id;
  final String date;
  final String time;
  final String status; // 'Rendah' | 'Sedang' | 'Tinggi'
  final int score;
  final String glucoseLevel;
  final String scoreDescription;
  final String recommendation;
  final String bmi;
  final String bloodPressure;
  final String familyHistory;
  final String physicalActivity;
  final double? weight;
  final double? height;
  final double? imt;
  final String? imtCategory;
  final int? age;
  final String? gender;

  const PatientRiskRecord({
    required this.id,
    required this.date,
    required this.time,
    required this.status,
    required this.score,
    required this.glucoseLevel,
    required this.scoreDescription,
    required this.recommendation,
    this.bmi = '22.4 kg/mÂ² (Normal)',
    this.bloodPressure = '120/80 mmHg',
    this.familyHistory = 'Tidak Ada',
    this.physicalActivity = 'Rutin (> 3x seminggu)',
    this.weight,
    this.height,
    this.imt,
    this.imtCategory,
    this.age,
    this.gender,
  });

  Color get statusColor {
    switch (status.toLowerCase()) {
      case 'rendah':
        return const Color(0xFF2E7D32);
      case 'sedang':
        return const Color(0xFFE65100);
      case 'tinggi':
        return const Color(0xFFD32F2F);
      default:
        return const Color(0xFF757575);
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'time': time,
      'status': status,
      'score': score,
      'glucoseLevel': glucoseLevel,
      'scoreDescription': scoreDescription,
      'recommendation': recommendation,
      'bmi': bmi,
      'bloodPressure': bloodPressure,
      'familyHistory': familyHistory,
      'physicalActivity': physicalActivity,
      'weight': weight,
      'height': height,
      'imt': imt,
      'imtCategory': imtCategory,
      'age': age,
      'gender': gender,
      'timestamp': FieldValue.serverTimestamp(),
    };
  }

  factory PatientRiskRecord.fromMap(Map<String, dynamic> map) {
    return PatientRiskRecord(
      id: map['id']?.toString() ?? 'RSK-${DateTime.now().millisecondsSinceEpoch}',
      date: map['date']?.toString() ?? 'Hari ini',
      time: map['time']?.toString() ?? '08:00',
      status: map['status']?.toString() ?? 'Rendah',
      score: (map['score'] as num?)?.toInt() ?? 25,
      glucoseLevel: map['glucoseLevel']?.toString() ?? 'Kadar Gula: - mg/dL',
      scoreDescription: map['scoreDescription']?.toString() ?? 'Skor Risiko: 25%',
      recommendation: map['recommendation']?.toString() ?? 'Pertahankan pola hidup sehat.',
      bmi: map['bmi']?.toString() ?? 'Normal',
      bloodPressure: map['bloodPressure']?.toString() ?? '120/80 mmHg',
      familyHistory: map['familyHistory']?.toString() ?? 'Tidak Ada',
      physicalActivity: map['physicalActivity']?.toString() ?? 'Rutin',
      weight: (map['weight'] as num?)?.toDouble(),
      height: (map['height'] as num?)?.toDouble(),
      imt: (map['imt'] as num?)?.toDouble(),
      imtCategory: map['imtCategory']?.toString(),
      age: (map['age'] as num?)?.toInt(),
      gender: map['gender']?.toString(),
    );
  }
}

/// Model untuk aktivitas konsultasi dokter terakhir
class PatientConsultationActivity {
  final String doctorName;
  final String specialty;
  final String date;
  final String time;
  final String lastMessage;

  const PatientConsultationActivity({
    required this.doctorName,
    required this.specialty,
    required this.date,
    required this.time,
    required this.lastMessage,
  });

  Map<String, dynamic> toMap() {
    return {
      'doctorName': doctorName,
      'specialty': specialty,
      'date': date,
      'time': time,
      'lastMessage': lastMessage,
      'timestamp': FieldValue.serverTimestamp(),
    };
  }

  factory PatientConsultationActivity.fromMap(Map<String, dynamic> map) {
    return PatientConsultationActivity(
      doctorName: map['doctorName']?.toString() ?? 'dr. Koko',
      specialty: map['specialty']?.toString() ?? 'Spesialis Penyakit Dalam',
      date: map['date']?.toString() ?? '18 Mei 2026',
      time: map['time']?.toString() ?? '14:00',
      lastMessage: map['lastMessage']?.toString() ?? 'Konsultasi selesai',
    );
  }
}

/// Info hasil kalkulasi pengingat obat berikutnya
class NextReminderInfo {
  final MedicationReminder? reminder;
  final String timeText; // contoh: '19.00'
  final String labelText; // contoh: 'Hari ini, 19.00'
  final String subtitleText; // contoh: 'Pengingat obat berikutnya: 19.00'
  final bool allTakenToday;
  final bool hasActiveReminders;

  const NextReminderInfo({
    required this.reminder,
    required this.timeText,
    required this.labelText,
    required this.subtitleText,
    required this.allTakenToday,
    required this.hasActiveReminders,
  });
}

/// Service pusat untuk mengelola dan menyinkronkan:
/// 1. Status Kesehatan Anda (Hasil Cek Risiko terkini)
/// 2. Aktivitas Terbaru (Cek Risiko, Konsultasi Dokter, Pengingat Obat)
class PatientActivityService {
  static final PatientActivityService instance = PatientActivityService._internal();
  PatientActivityService._internal() {
    _initDefaultData();
  }

  static String formatIndonesianDate(DateTime date) {
    const months = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static String formatTime(DateTime date) {
    return '${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';
  }

  // ValueNotifiers untuk reaktivitas UI real-time
  // null = belum ada data (pengguna baru / belum pernah cek)
  final ValueNotifier<PatientRiskRecord?> latestRiskNotifier = ValueNotifier<PatientRiskRecord?>(null);

  final ValueNotifier<List<PatientRiskRecord>> riskHistoryNotifier = ValueNotifier<List<PatientRiskRecord>>([]);

  // null = belum pernah konsultasi
  final ValueNotifier<PatientConsultationActivity?> latestConsultationNotifier = ValueNotifier<PatientConsultationActivity?>(null);

  final ValueNotifier<List<MedicationReminder>> remindersNotifier = ValueNotifier<List<MedicationReminder>>([]);

  bool _isInitialized = false;
  String? _loadedUid;

  void _initDefaultData() {
    if (_isInitialized) return;
    _isInitialized = true;
    // Coba sinkronisasi dari Firestore jika user login
    loadUserDataFromFirestore();
  }

  /// Bersihkan seluruh cache lokal aktivitas pasien (dipanggil saat logout / ganti akun / daftar akun baru)
  void resetLocalData() {
    _loadedUid = null;
    dummyRiskAssessments.clear();
    void applyReset() {
      if (latestRiskNotifier.value != null) {
        latestRiskNotifier.value = null;
      }
      if (riskHistoryNotifier.value.isNotEmpty) {
        riskHistoryNotifier.value = const [];
      }
      if (latestConsultationNotifier.value != null) {
        latestConsultationNotifier.value = null;
      }
      if (remindersNotifier.value.isNotEmpty) {
        remindersNotifier.value = const [];
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => applyReset());
    } else {
      applyReset();
    }
  }

  /// Memuat data pengguna dari Firestore jika telah login
  Future<void> loadUserDataFromFirestore() async {
    final user = AuthService.instance.currentUser;
    if (user == null) {
      resetLocalData();
      return;
    }

    // Jika berganti akun / baru daftar akun baru, bersihkan dulu cache akun sebelumnya
    if (_loadedUid != user.uid) {
      resetLocalData();
      _loadedUid = user.uid;
    }

    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (userDoc.exists && userDoc.data() != null) {
        final data = userDoc.data()!;

        // 1. Cek latest risk assessment
        if (data['latestRiskStatus'] != null) {
          final status = data['latestRiskStatus'].toString();
          final score = (data['latestRiskScore'] as num?)?.toInt() ?? 25;
          final date = data['latestRiskDate']?.toString() ?? formatIndonesianDate(DateTime.now());
          final time = data['latestRiskTime']?.toString() ?? '10:00';

          latestRiskNotifier.value = PatientRiskRecord(
            id: 'RSK-SYNC',
            date: date,
            time: time,
            status: status,
            score: score,
            glucoseLevel: data['latestGlucoseLevel']?.toString() ?? 'Kadar Gula: -',
            scoreDescription: 'Skor Risiko: $score%',
            recommendation: data['latestRiskRecommendation']?.toString() ?? 'Pola hidup sehat',
          );
        } else {
          latestRiskNotifier.value = null;
        }

        // 2. Cek latest consultation
        if (data['latestDoctorName'] != null &&
            data['latestDoctorName'].toString().trim().isNotEmpty) {
          latestConsultationNotifier.value = PatientConsultationActivity(
            doctorName: data['latestDoctorName'].toString(),
            specialty: data['latestDoctorSpecialty']?.toString() ?? 'Spesialis Penyakit Dalam',
            date: data['latestConsultationDate']?.toString() ?? 'Hari ini',
            time: data['latestConsultationTime']?.toString() ?? '14:00',
            lastMessage: data['latestConsultationMessage']?.toString() ?? 'Konsultasi selesai',
          );
        } else {
          latestConsultationNotifier.value = null;
        }
      } else {
        latestRiskNotifier.value = null;
        latestConsultationNotifier.value = null;
      }

      // 3. Muat daftar pengingat obat dari subcollection
      final remSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('medication_reminders')
          .get();

      if (remSnapshot.docs.isNotEmpty) {
        final loadedReminders = remSnapshot.docs.map((doc) {
          return MedicationReminder.fromMap(doc.data());
        }).toList();
        remindersNotifier.value = loadedReminders;

        // Jadwalkan otomatis alarm ke notifikasi HP untuk semua pengingat yang aktif
        for (final rem in loadedReminders) {
          if (rem.isActive) {
            NotificationService().scheduleReminderNotification(
              id: rem.id.hashCode,
              medicineName: rem.medicineName,
              dosage: rem.dosage,
              timeStr: rem.time,
            );
          }
        }
      } else {
        remindersNotifier.value = [];
      }

      // 4. Muat daftar riwayat risiko dari subcollection
      final riskSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('risk_assessments')
          .orderBy('timestamp', descending: true)
          .get();

      if (riskSnapshot.docs.isNotEmpty) {
        final loadedRisks = riskSnapshot.docs.map((doc) {
          return PatientRiskRecord.fromMap(doc.data());
        }).toList();
        riskHistoryNotifier.value = loadedRisks;
        latestRiskNotifier.value = loadedRisks.first;
      } else {
        // Pengguna baru: tidak ada data, tetap kosong
        riskHistoryNotifier.value = [];
        latestRiskNotifier.value = null;
      }

      // 5. Muat latest consultation langsung dari consultation_chats jika belum ada atau untuk selalu update
      try {
        final chatQuery = await FirebaseFirestore.instance
            .collection('consultation_chats')
            .where('patientId', isEqualTo: user.uid)
            .get();

        if (chatQuery.docs.isNotEmpty) {
          final docs = chatQuery.docs.toList();
          docs.sort((a, b) {
            final tA = (a.data()['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime(2000);
            final tB = (b.data()['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime(2000);
            return tB.compareTo(tA);
          });
          final latestData = docs.first.data();
          final docName = latestData['doctorName']?.toString() ?? 'Dokter';
          final docSpec = latestData['doctorSpecialty']?.toString() ?? 'Spesialis Penyakit Dalam';
          final lastMsg = latestData['lastMessage']?.toString() ?? 'Konsultasi aktif';
          final lastTime = (latestData['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime.now();

          latestConsultationNotifier.value = PatientConsultationActivity(
            doctorName: docName,
            specialty: docSpec,
            date: formatIndonesianDate(lastTime),
            time: formatTime(lastTime),
            lastMessage: lastMsg,
          );
        } else if (userDoc.exists && userDoc.data() != null && userDoc.data()!['latestDoctorName'] != null) {
          // Tetap gunakan data dari userDoc
        } else {
          latestConsultationNotifier.value = null;
        }
      } catch (e) {
        debugPrint('â„¹ï¸ [PatientActivityService] Gagal load latest consultation chat: $e');
        if (!userDoc.exists || userDoc.data() == null || userDoc.data()!['latestDoctorName'] == null) {
          latestConsultationNotifier.value = null;
        }
      }
    } catch (e) {
      debugPrint('â„¹ï¸ [PatientActivityService] Gagal load dari Firestore (menggunakan data lokal): $e');
    }
  }

  // ==========================================
  // METODE UNTUK CEK RISIKO / STATUS KESEHATAN
  // ==========================================

  /// Menyimpan hasil pengecekan risiko diabetes terbaru dari pengguna
  Future<void> recordRiskAssessment({
    required int score,
    required String status,
    required double weight,
    required double height,
    required double imt,
    required String imtCategory,
    required int age,
    required String gender,
    bool familyHistory = false,
    required bool smokingHistory,
    required bool hypertensionHistory,
    bool cardiovascularHistory = false,
    bool highCholesterol = false,
    bool strokeHistory = false,
    bool heartDiseaseHistory = false,
    bool physicalActivity = true,
    bool heavyAlcohol = false,
  }) async {
    final now = DateTime.now();
    final dateStr = formatIndonesianDate(now);
    final timeStr = formatTime(now);

    final String recommendation;
    if (status.toLowerCase() == 'rendah') {
      recommendation = 'Pertahankan gaya hidup sehat Anda. Lanjutkan olahraga rutin dan pola makan seimbang.';
    } else if (status.toLowerCase() == 'sedang') {
      recommendation = 'Perhatikan asupan gula, tekanan darah, dan kolesterol. Tingkatkan aktivitas fisik dan pantau gula darah berkala.';
    } else {
      recommendation = 'Terdapat indikator risiko signifikan. Sangat disarankan berkonsultasi dengan dokter untuk cek gula darah (GDP / HbA1c).';
    }

    final komorbidList = <String>[
      if (highCholesterol) 'Kolesterol Tinggi',
      if (strokeHistory) 'Stroke',
      if (heartDiseaseHistory || cardiovascularHistory) 'Penyakit Jantung',
      if (heavyAlcohol) 'Alkohol Berat',
    ];
    final komorbidSummary = komorbidList.isNotEmpty
        ? komorbidList.join(', ')
        : (familyHistory ? 'Ada' : 'Tidak Ada');

    final newRecord = PatientRiskRecord(
      id: 'RSK-${now.millisecondsSinceEpoch}',
      date: dateStr,
      time: timeStr,
      status: status,
      score: score,
      glucoseLevel: 'Kolesterol: ${highCholesterol ? "Tinggi" : "Normal"}',
      scoreDescription: 'Skor Risiko: $score% • Kategori $status',
      recommendation: recommendation,
      bmi: '${imt.toStringAsFixed(1)} kg/m² ($imtCategory)',
      bloodPressure: hypertensionHistory ? 'Tinggi' : 'Normal',
      familyHistory: komorbidSummary,
      physicalActivity: physicalActivity ? 'Aktif' : 'Kurang Aktif',
      weight: weight,
      height: height,
      imt: imt,
      imtCategory: imtCategory,
      age: age,
      gender: gender,
    );

    // Update state reaktif lokal seketika
    latestRiskNotifier.value = newRecord;
    riskHistoryNotifier.value = [newRecord, ...riskHistoryNotifier.value];

    // Sinkronkan juga ke dummyRiskAssessments agar layar lain terupdate
    final newLevel = status.toLowerCase() == 'tinggi'
        ? RiskLevel.tinggi
        : (status.toLowerCase() == 'sedang' ? RiskLevel.sedang : RiskLevel.rendah);
    
    dummyRiskAssessments.insert(
      0,
      RiskAssessmentModel(
        id: newRecord.id,
        date: dateStr,
        time: timeStr,
        score: score,
        level: newLevel,
        factorsUsed: ['BMI', 'Usia', 'Hipertensi', 'Kolesterol'],
        age: '$age tahun',
        diet: 'Tercatat',
        physicalActivity: physicalActivity ? 'Aktif' : 'Kurang Aktif',
        familyHistory: komorbidSummary,
        dominantFactors: [
          RiskDominantFactor(name: 'BMI ($imtCategory)', isHighlighted: imt >= 25),
          RiskDominantFactor(name: 'Usia', isHighlighted: age >= 45),
          if (hypertensionHistory) const RiskDominantFactor(name: 'Hipertensi', isHighlighted: true),
          if (highCholesterol) const RiskDominantFactor(name: 'Kolesterol Tinggi', isHighlighted: true),
        ],
      ),
    );

    // Simpan ke Firestore jika user online
    final user = AuthService.instance.currentUser;
    if (user != null) {
      try {
        // Catat ke log admin
        AdminActivityService.instance.logCekRisiko(
          patientName: user.displayName ?? user.email ?? '',
          status: status,
          score: score,
        );

        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'latestRiskStatus': status,
          'latestRiskScore': score,
          'latestRiskDate': dateStr,
          'latestRiskTime': timeStr,
          'latestRiskRecommendation': recommendation,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('risk_assessments')
            .doc(newRecord.id)
            .set(newRecord.toMap());
      } catch (e) {
        debugPrint('Error saving risk assessment to Firestore: $e');
      }
    }
  }

  // ==========================================
  // METODE UNTUK KONSULTASI DOKTER
  // ==========================================

  /// Memperbarui aktivitas konsultasi dokter terakhir
  Future<void> recordConsultation({
    required String doctorName,
    String specialty = 'Spesialis Penyakit Dalam',
    String? lastMessage,
    DateTime? timestamp,
  }) async {
    final now = timestamp ?? DateTime.now();
    final dateStr = formatIndonesianDate(now);
    final timeStr = formatTime(now);

    final activity = PatientConsultationActivity(
      doctorName: doctorName,
      specialty: specialty,
      date: dateStr,
      time: timeStr,
      lastMessage: lastMessage ?? 'Sesi konsultasi dokter',
    );

    latestConsultationNotifier.value = activity;

    final user = AuthService.instance.currentUser;
    if (user != null) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'latestDoctorName': doctorName,
          'latestDoctorSpecialty': specialty,
          'latestConsultationDate': dateStr,
          'latestConsultationTime': timeStr,
          'latestConsultationMessage': activity.lastMessage,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Error saving consultation to Firestore: $e');
      }
    }
  }

  // ==========================================
  // METODE UNTUK PENGINGAT OBAT
  // ==========================================

  List<MedicationReminder> get reminders => remindersNotifier.value;

  /// Menambahkan jadwal pengingat obat baru dan mendaftarkan alarm harian ke HP
  Future<void> addReminder(MedicationReminder reminder) async {
    remindersNotifier.value = [reminder, ...remindersNotifier.value];
    _syncReminderToFirestore(reminder);
    // Daftarkan alarm harian: (1) notifikasi in-app, (2) alarm native HP
    if (reminder.isActive) {
      await NotificationService().scheduleReminderNotification(
        id: reminder.id.hashCode,
        medicineName: reminder.medicineName,
        dosage: reminder.dosage,
        timeStr: reminder.time,
      );
      // Buka Clock app Android agar user simpan alarm native dengan label sesuai obat
      await NotificationService.openNativeAlarm(
        medicineName: reminder.medicineName,
        dosage: reminder.dosage,
        schedule: reminder.schedule,
        timeStr: reminder.time,
      );
    }
  }

  /// Menghapus jadwal pengingat obat dan membatalkan alarm HP
  Future<void> removeReminder(String id) async {
    // Batalkan alarm HP sebelum dihapus
    await NotificationService().cancelReminderNotification(id.hashCode);
    remindersNotifier.value = remindersNotifier.value.where((r) => r.id != id).toList();
    final user = AuthService.instance.currentUser;
    if (user != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('medication_reminders')
            .doc(id)
            .delete();
      } catch (e) {
        debugPrint('Error deleting reminder from Firestore: $e');
      }
    }
  }

  /// Mengaktifkan atau menonaktifkan pengingat obat, termasuk alarm HP
  Future<void> toggleReminderActive(String id, bool isActive) async {
    final updatedList = remindersNotifier.value.map((r) {
      if (r.id == id) {
        r.isActive = isActive;
      }
      return r;
    }).toList();
    remindersNotifier.value = updatedList;

    final rem = updatedList.firstWhere((r) => r.id == id);
    _syncReminderToFirestore(rem);

    // Aktifkan atau batalkan alarm HP sesuai status toggle
    if (isActive) {
      // (1) Notifikasi in-app tetap berjalan
      await NotificationService().scheduleReminderNotification(
        id: rem.id.hashCode,
        medicineName: rem.medicineName,
        dosage: rem.dosage,
        timeStr: rem.time,
      );
      // (2) Buka Clock app Android agar user simpan alarm native dengan label obat
      await NotificationService.openNativeAlarm(
        medicineName: rem.medicineName,
        dosage: rem.dosage,
        schedule: rem.schedule,
        timeStr: rem.time,
      );
    } else {
      // Batalkan notifikasi in-app
      await NotificationService().cancelReminderNotification(rem.id.hashCode);
      // Buka daftar alarm HP agar user bisa hapus alarm native secara manual
      await NotificationService.openNativeAlarmList();
    }
  }

  /// Mengubah status sudah diminum hari ini
  Future<void> toggleReminderTaken(String id, bool isTaken) async {
    final updatedList = remindersNotifier.value.map((r) {
      if (r.id == id) {
        r.isTakenToday = isTaken;
      }
      return r;
    }).toList();
    remindersNotifier.value = updatedList;

    final rem = updatedList.firstWhere((r) => r.id == id);
    _syncReminderToFirestore(rem);
  }

  /// Mengubah waktu jam pengingat obat dan memperbarui alarm HP
  Future<void> updateReminderTime(String id, String newTime) async {
    final updatedList = remindersNotifier.value.map((r) {
      if (r.id == id) {
        r.time = newTime;
      }
      return r;
    }).toList();
    remindersNotifier.value = updatedList;

    final rem = updatedList.firstWhere((r) => r.id == id);
    _syncReminderToFirestore(rem);

    // Batalkan alarm lama dan jadwalkan ulang dengan waktu baru
    if (rem.isActive) {
      await NotificationService().cancelReminderNotification(rem.id.hashCode);
      await NotificationService().scheduleReminderNotification(
        id: rem.id.hashCode,
        medicineName: rem.medicineName,
        dosage: rem.dosage,
        timeStr: newTime,
      );
    }
  }

  void _syncReminderToFirestore(MedicationReminder rem) async {
    final user = AuthService.instance.currentUser;
    if (user != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('medication_reminders')
            .doc(rem.id)
            .set(rem.toMap(), SetOptions(merge: true));
      } catch (e) {
        debugPrint('Error syncing reminder to Firestore: $e');
      }
    }
  }

  /// Menghitung jadwal pengingat obat berikutnya yang paling relevan untuk Dashboard
  NextReminderInfo getNextReminderInfo() {
    final activeReminders = remindersNotifier.value.where((r) => r.isActive).toList();

    if (activeReminders.isEmpty) {
      return const NextReminderInfo(
        reminder: null,
        timeText: '-',
        labelText: 'Belum diatur',
        subtitleText: 'Belum ada pengingat obat aktif',
        allTakenToday: false,
        hasActiveReminders: false,
      );
    }

    final untakenReminders = activeReminders.where((r) => !r.isTakenToday).toList();

    if (untakenReminders.isEmpty) {
      return const NextReminderInfo(
        reminder: null,
        timeText: 'Selesai',
        labelText: 'Semua diminum',
        subtitleText: 'Semua obat hari ini sudah diminum âœ¨',
        allTakenToday: true,
        hasActiveReminders: true,
      );
    }

    // Urutkan berdasarkan waktu jam
    untakenReminders.sort((a, b) {
      final aMinutes = _parseTimeToMinutes(a.time);
      final bMinutes = _parseTimeToMinutes(b.time);
      return aMinutes.compareTo(bMinutes);
    });

    final now = DateTime.now();
    final currentMinutes = now.hour * 60 + now.minute;

    // Cari jadwal hari ini yang terdekat setelah jam sekarang
    MedicationReminder? nextRem = untakenReminders.firstWhere(
      (r) => _parseTimeToMinutes(r.time) >= currentMinutes,
      orElse: () => untakenReminders.first, // Jika semua sudah lewat, ambil yang pertama
    );

    final cleanTime = nextRem.time.replaceAll(':', '.');
    return NextReminderInfo(
      reminder: nextRem,
      timeText: cleanTime,
      labelText: 'Hari ini, $cleanTime',
      subtitleText: 'Pengingat obat berikutnya: $cleanTime',
      allTakenToday: false,
      hasActiveReminders: true,
    );
  }

  int _parseTimeToMinutes(String timeStr) {
    try {
      final clean = timeStr.trim().replaceAll('.', ':');
      final parts = clean.split(':');
      if (parts.isNotEmpty) {
        final h = int.tryParse(parts[0]) ?? 0;
        final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
        return h * 60 + m;
      }
    } catch (_) {}
    return 0;
  }
}
