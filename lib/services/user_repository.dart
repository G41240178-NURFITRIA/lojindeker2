import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../models/app_user.dart';

/// Repository untuk operasi CRUD profil pengguna di Firestore.
/// Menangani semua tiga koleksi: users, doctors, admins.
class UserRepository {
  UserRepository._internal();
  static final UserRepository instance = UserRepository._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ─── Cari profil berdasarkan UID ─────────────────────────────────
  /// Cek admins → doctors → users berdasarkan UID, return AppUser atau null.
  Future<AppUser?> findByUid(String uid) async {
    for (final role in [AppRole.admin, AppRole.doctor, AppRole.pasien]) {
      try {
        final doc = await _db.collection(role.collection).doc(uid).get();
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final hasIdentity =
              ((data['fullName'] as String?) ?? '').trim().isNotEmpty ||
              ((data['email'] as String?) ?? '').trim().isNotEmpty ||
              ((data['username'] as String?) ?? '').trim().isNotEmpty;
          if (!hasIdentity) continue;
          return AppUser.fromMap(data, uid);
        }
      } catch (e) {
        debugPrint('⚠️ [UserRepository] findByUid check ${role.collection}: $e');
      }
    }
    return null;
  }

  // ─── loginLookup ─────────────────────────────────────────────────
  /// Cari email dari identifier (username / no HP / email) via loginLookup.
  Future<LoginLookup?> lookupIdentifier(String identifier) async {
    final key = identifier.toLowerCase().trim();
    try {
      final doc = await _db.collection('loginLookup').doc(key).get();
      if (doc.exists && doc.data() != null) {
        return LoginLookup.fromMap(doc.data()!);
      }
    } catch (e) {
      debugPrint('⚠️ [UserRepository] lookupIdentifier: $e');
    }
    return null;
  }

  // ─── Daftar Pasien ────────────────────────────────────────────────
  /// Simpan profil pasien baru ke `users/{uid}` dan dokumen `loginLookup`.
  Future<void> createPatient({
    required AppUser user,
    required User firebaseUser,
  }) async {
    final ts = FieldValue.serverTimestamp();
    final data = <String, dynamic>{
      ...user.toMap(),
      'createdAt': ts,
      'updatedAt': ts,
    };

    // 1. Simpan dokumen profil utama di users/{uid} terlebih dahulu
    final userRef = _db.collection('users').doc(user.uid);
    final existingUser = await userRef.get();
    if (existingUser.exists) {
      await userRef.update(<String, dynamic>{
        ...user.toMap(),
        'updatedAt': ts,
      });
    } else {
      await userRef.set(data);
    }

    // 2. Buat dokumen loginLookup (username, email, phoneNumber) jika belum ada
    //    (aturan Firestore hanya mengizinkan create untuk non-admin, bukan update).
    final lookupData = <String, dynamic>{
      ...user.toLookupMap(),
      'createdAt': ts,
    };
    final keys = <String>[
      user.username.trim().toLowerCase(),
      user.email.trim().toLowerCase(),
      if (user.phoneNumber.trim().isNotEmpty) user.phoneNumber.trim(),
    ].where((k) => k.isNotEmpty).toSet();

    for (final key in keys) {
      try {
        final ref = _db.collection('loginLookup').doc(key);
        final snap = await ref.get();
        if (!snap.exists) {
          await ref.set(lookupData);
        }
      } catch (e) {
        debugPrint('⚠️ [UserRepository] loginLookup/$key dilewati: $e');
      }
    }
  }


  // â”€â”€â”€ Admin Tambah Admin â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  /// Simpan profil admin baru + loginLookup dalam satu batch.
  Future<void> createAdmin({
    required AppUser admin,
  }) async {
    final batch = _db.batch();
    final ts = FieldValue.serverTimestamp();
    final data = <String, dynamic>{
      ...admin.toMap(),
      'createdAt': ts,
      'updatedAt': ts,
    };

    batch.set(_db.collection('admins').doc(admin.uid), data);

    final lookupData = <String, dynamic>{
      ...admin.toLookupMap(),
      'createdAt': ts,
    };

    batch.set(
      _db.collection('loginLookup').doc(admin.username.toLowerCase()),
      lookupData,
    );
    batch.set(
      _db.collection('loginLookup').doc(admin.email.toLowerCase()),
      lookupData,
    );
    if (admin.phoneNumber.trim().isNotEmpty) {
      batch.set(
        _db.collection('loginLookup').doc(admin.phoneNumber.trim()),
        lookupData,
      );
    }

    await batch.commit();
  }

  // â”€â”€â”€ Daftar Admin â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Stream<List<AppUser>> streamAdmins() {
    return _db
        .collection('admins')
        .orderBy('fullName')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AppUser.fromMap(d.data(), d.id))
            .toList());
  }

  /// Hapus akun admin secara permanen
  Future<void> deleteAdmin(AppUser admin) async {
    final batch = _db.batch();

    batch.delete(_db.collection('admins').doc(admin.uid));

    if (admin.username.trim().isNotEmpty) {
      batch.delete(
        _db.collection('loginLookup').doc(admin.username.toLowerCase()),
      );
    }
    if (admin.email.trim().isNotEmpty) {
      batch.delete(
        _db.collection('loginLookup').doc(admin.email.toLowerCase()),
      );
    }
    if (admin.phoneNumber.trim().isNotEmpty) {
      batch.delete(
        _db.collection('loginLookup').doc(admin.phoneNumber.trim()),
      );
    }

    await batch.commit();
  }
  // ─── Admin Tambah Dokter ──────────────────────────────────────────
  /// Simpan profil dokter baru + loginLookup dalam satu batch.
  Future<void> createDoctor({
    required AppUser doctor,
  }) async {
    final batch = _db.batch();
    final ts = FieldValue.serverTimestamp();
    final data = <String, dynamic>{
      ...doctor.toMap(),
      'createdAt': ts,
      'updatedAt': ts,
    };

    batch.set(_db.collection('doctors').doc(doctor.uid), data);

    final lookupData = <String, dynamic>{
      ...doctor.toLookupMap(),
      'createdAt': ts,
    };

    batch.set(
      _db.collection('loginLookup').doc(doctor.username.toLowerCase()),
      lookupData,
    );
    batch.set(
      _db.collection('loginLookup').doc(doctor.email.toLowerCase()),
      lookupData,
    );
    if (doctor.phoneNumber.trim().isNotEmpty) {
      batch.set(
        _db.collection('loginLookup').doc(doctor.phoneNumber.trim()),
        lookupData,
      );
    }

    await batch.commit();
  }

  // ─── Daftar Dokter ────────────────────────────────────────────────
  Stream<List<AppUser>> streamDoctors() {
    return _db
        .collection('doctors')
        .orderBy('fullName')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AppUser.fromMap(d.data(), d.id))
            .toList());
  }

  /// Aktif/nonaktifkan dokter
  Future<void> setDoctorActive(String uid, {required bool isActive}) async {
    await _db.collection('doctors').doc(uid).update({
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Stream profil dokter secara real-time
  Stream<AppUser?> streamDoctor(String uid) {
    return _db.collection('doctors').doc(uid).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return AppUser.fromMap(doc.data()!, doc.id);
    });
  }

  /// Bersihkan dokumen anomali/ghost di koleksi 'doctors' yang tidak memiliki
  /// identitas dokter sama sekali (fullName, username, email, dan role kosong),
  /// misalnya akibat bug lama simpan foto profil pasien ke koleksi doctors.
  /// Aman: tidak akan pernah menghapus dokter valid yang terdaftar di database.
  Future<int> cleanupGhostDoctorDocs() async {
    int deletedCount = 0;
    try {
      final snap = await _db.collection('doctors').get();
      for (final doc in snap.docs) {
        final data = doc.data();
        final fullName = (data['fullName'] as String? ?? '').trim();
        final username = (data['username'] as String? ?? '').trim();
        final email = (data['email'] as String? ?? '').trim();
        final role = (data['role'] as String? ?? '').trim();

        final isGhostDoc =
            fullName.isEmpty && username.isEmpty && email.isEmpty && role.isEmpty;
        if (isGhostDoc) {
          await doc.reference.delete();
          deletedCount++;
          debugPrint('🧹 [UserRepository] Menghapus dokumen anomali doctors/${doc.id}');
        }
      }
    } catch (e) {
      debugPrint('⚠️ [UserRepository] cleanupGhostDoctorDocs error: $e');
    }
    return deletedCount;
  }

  /// Perbarui jadwal konsultasi online dokter
  Future<void> updateDoctorSchedule(String uid, String schedule) async {
    // 1. Perbarui koleksi 'doctors' utama hanya jika dokumen dokter sudah ada
    final doctorDoc = await _db.collection('doctors').doc(uid).get();
    if (doctorDoc.exists) {
      await doctorDoc.reference.update({
        'schedule': schedule,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    // 2. Sinkronkan ke 'users' jika dokumen tersebut ada (tanpa memicu kegagalan transaksi)
    try {
      final userDoc = await _db.collection('users').doc(uid).get();
      if (userDoc.exists) {
        await _db.collection('users').doc(uid).update({
          'schedule': schedule,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}
  }

  /// Perbarui foto profil dokter
  Future<void> updateDoctorPhoto(String uid, String? photoUrl) async {
    final doctorDoc = await _db.collection('doctors').doc(uid).get();
    if (doctorDoc.exists) {
      await doctorDoc.reference.update({
        'photoUrl': photoUrl ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ─── Daftar Pasien / Pengguna ─────────────────────────────────────
  Stream<List<AppUser>> streamPatients() {
    return _db
        .collection('users')
        .orderBy('fullName')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AppUser.fromMap(d.data(), d.id))
            .toList());
  }

  /// Aktif/nonaktifkan akun pasien
  Future<void> setPatientActive(String uid, {required bool isActive}) async {
    await _db.collection('users').doc(uid).update({
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Hapus akun pasien secara permanen dari Firestore.
  /// Menghapus: profil di users/{uid}, loginLookup/{username},
  /// loginLookup/{email}, dan loginLookup/{phoneNumber} (jika ada).
  Future<void> deletePatient(AppUser patient) async {
    final batch = _db.batch();

    // 1. Hapus dokumen profil
    batch.delete(_db.collection('users').doc(patient.uid));

    // 2. Hapus loginLookup berdasarkan username
    if (patient.username.trim().isNotEmpty) {
      batch.delete(
        _db.collection('loginLookup').doc(patient.username.toLowerCase()),
      );
    }

    // 3. Hapus loginLookup berdasarkan email
    if (patient.email.trim().isNotEmpty) {
      batch.delete(
        _db.collection('loginLookup').doc(patient.email.toLowerCase()),
      );
    }

    // 4. Hapus loginLookup berdasarkan nomor HP (jika ada)
    if (patient.phoneNumber.trim().isNotEmpty) {
      batch.delete(
        _db.collection('loginLookup').doc(patient.phoneNumber.trim()),
      );
    }

    await batch.commit();
  }

  // ─── Validasi keunikan ────────────────────────────────────────────
  Future<bool> isUsernameAvailable(String username) async {
    final doc = await _db
        .collection('loginLookup')
        .doc(username.toLowerCase())
        .get();
    return !doc.exists;
  }

  Future<bool> isEmailAvailable(String email) async {
    final doc = await _db
        .collection('loginLookup')
        .doc(email.toLowerCase())
        .get();
    return !doc.exists;
  }

  Future<bool> isPhoneAvailable(String phone) async {
    final doc = await _db.collection('loginLookup').doc(phone.trim()).get();
    return !doc.exists;
  }
}
