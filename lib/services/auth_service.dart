import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../core/services/admin_activity_service.dart';
import '../core/services/doctor_chat_notification_service.dart';
import '../core/services/patient_activity_service.dart';
import '../core/services/patient_chat_notification_service.dart';
import '../core/services/profile_image_service.dart';
import '../core/services/satusehat_service.dart';
import '../core/services/session_service.dart';
import 'user_repository.dart';

/// Service autentikasi utama aplikasi D-Care.
/// Menangani login (via loginLookup), signup pasien, forgot password, dan logout.
class AuthService {
  AuthService._internal();
  static final AuthService instance = AuthService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Menandakan proses registrasi (signUpPatient) sedang berjalan.
  /// Digunakan oleh [AuthGate] agar tidak men-signOut user baru sebelum
  /// dokumen `users/{uid}` selesai ditulis ke Firestore (mencegah race condition
  /// `cloud_firestore/permission-denied`).
  final ValueNotifier<bool> isSigningUpNotifier = ValueNotifier<bool>(false);
  bool get isSigningUp => isSigningUpNotifier.value;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Pesan peringatan terakhir bila auto-POST SATUSEHAT gagal saat pendaftaran.
  String? lastSatuSehatSyncError;

  // ─── Terjemahan error Firebase → Bahasa Indonesia ─────────────────
  String _mapError(String code, [String fallback = 'Terjadi kesalahan autentikasi.']) {
    switch (code) {
      case 'user-not-found':
        return 'Akun tidak ditemukan. Periksa kembali email atau username Anda.';
      case 'wrong-password':
        return 'Password yang Anda masukkan salah.';
      case 'invalid-credential':
        return 'Email atau password tidak valid. Silakan periksa kembali.';
      case 'invalid-email':
        return 'Format alamat email tidak valid.';
      case 'email-already-in-use':
        return 'Email ini sudah terdaftar. Silakan gunakan email lain.';
      case 'weak-password':
        return 'Password terlalu lemah. Minimal 8 karakter dengan huruf dan angka.';
      case 'user-disabled':
        return 'Akun ini telah dinonaktifkan oleh administrator.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Silakan coba beberapa saat lagi.';
      case 'network-request-failed':
        return 'Gagal terhubung ke jaringan. Periksa koneksi internet Anda.';
      case 'operation-not-allowed':
        return 'Metode Email/Password belum diaktifkan di Firebase Console.';
      default:
        return fallback;
    }
  }

  // ─── Login ────────────────────────────────────────────────────────
  /// Login dengan identifier (email / username / nomor HP) + password.
  /// - Jika identifier mengandung "@" → langsung pakai sebagai email.
  /// - Jika tidak → cari di loginLookup untuk mendapat email.
  /// Return [AppUser] yang sudah memuat role.
  Future<AppUser> login({
    required String identifier,
    required String password,
  }) async {
    try {
      String emailToUse = identifier.trim();

      // Jika bukan format email, cari di loginLookup
      if (!emailToUse.contains('@')) {
        final lookup = await UserRepository.instance
            .lookupIdentifier(emailToUse);
        if (lookup == null || lookup.email.isEmpty) {
          throw Exception(
            'Akun dengan username / nomor HP tersebut tidak ditemukan.',
          );
        }
        emailToUse = lookup.email;
      }

      // Sign in Firebase Auth
      final credential = await _auth.signInWithEmailAndPassword(
        email: emailToUse,
        password: password,
      );

      final uid = credential.user?.uid;
      if (uid == null) throw Exception('Gagal mendapatkan data akun.');

      // Cari profil di Firestore
      final appUser = await UserRepository.instance.findByUid(uid);

      if (appUser == null) {
        // UID tidak ada di koleksi manapun → logout + error
        await _auth.signOut();
        throw Exception(
          'Akun tidak ditemukan dalam database. Hubungi administrator.',
        );
      }

      // Dokter tidak aktif → tolak
      if (appUser.role == AppRole.doctor && !appUser.isActive) {
        await _auth.signOut();
        throw Exception(
          'Akun dokter ini telah dinonaktifkan. Hubungi administrator.',
        );
      }

      debugPrint(
        '✅ [AuthService] Login berhasil: ${appUser.fullName} (${appUser.role.firestoreValue})',
      );

      // Catat aktivitas login ke log admin
      AdminActivityService.instance.logLogin(
        fullName: appUser.fullName.isNotEmpty ? appUser.fullName : appUser.username,
        role: appUser.role.firestoreValue,
      );

      // Bersihkan state lokal akun sebelumnya agar tidak bocor ke sesi login baru
      PatientActivityService.instance.resetLocalData();
      PatientChatNotificationService.instance.stopListening();
      DoctorChatNotificationService.instance.stopListening();
      ProfileImageService().profileImagePath.value = null;

      // Reset waktu aktif dan mulai tracking sesi otomatis
      await SessionService.instance.saveLastActive();
      await SessionService.instance.startSession(isNewLogin: true);

      return appUser;
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ [AuthService] FirebaseAuthException: ${e.code}');
      throw Exception(_mapError(e.code, e.message ?? 'Gagal login.'));
    }
  }

  // ─── Legacy wrapper compat dengan kode lama ───────────────────────
  // Masih dipakai oleh login_screen.dart lama
  Future<AppUser> loginAutoRole({
    required String identifier,
    required String password,
  }) => login(identifier: identifier, password: password);

  // ─── Daftar Pasien ────────────────────────────────────────────────
  /// Membuat akun pasien baru.
  /// 1. Validasi input
  /// 2. createUserWithEmailAndPassword
  /// 3. WriteBatch: users/{uid} + 3 dokumen loginLookup
  /// 4. Jika Firestore gagal → hapus Auth user (rollback)
  Future<AppUser> signUpPatient({
    required String username,
    required String fullName,
    required String email,
    required String password,
    required String phoneNumber,
    required String dob,
    String gender = 'female',
  }) async {
    // ── Validasi ──────────────────────────────────────────────────
    final usernameClean = username.trim().toLowerCase();
    final emailClean = email.trim().toLowerCase();
    final phoneClean = phoneNumber.trim();
    final fullNameClean = fullName.trim();
    final dobClean = dob.trim();

    if (usernameClean.isEmpty ||
        fullNameClean.isEmpty ||
        emailClean.isEmpty ||
        password.isEmpty ||
        phoneClean.isEmpty ||
        dobClean.isEmpty) {
      throw Exception('Semua field wajib diisi.');
    }

    // Username tidak boleh mengandung '/' karena dipakai sebagai ID dokumen Firestore
    if (usernameClean.contains('/')) {
      throw Exception('Username akun tidak boleh mengandung karakter "/".');
    }

    // Email valid
    final emailRegex = RegExp(r'^[\w._%+\-]+@[\w.\-]+\.[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(emailClean)) {
      throw Exception('Format email tidak valid.');
    }

    // HP: dimulai 08, 10-14 digit
    final phoneRegex = RegExp(r'^08\d{8,12}$');
    if (!phoneRegex.hasMatch(phoneClean)) {
      throw Exception(
        'Nomor HP harus dimulai dengan 08 dan terdiri dari 10–14 digit.',
      );
    }

    // Password min 8, huruf + angka
    if (password.length < 8 ||
        !password.contains(RegExp(r'[a-zA-Z]')) ||
        !password.contains(RegExp(r'[0-9]'))) {
      throw Exception(
        'Password minimal 8 karakter dan harus mengandung huruf serta angka.',
      );
    }

    // Tanggal lahir tidak di masa depan
    final dobDate = DateTime.tryParse(dobClean);
    if (dobDate == null) {
      throw Exception('Format tanggal lahir tidak valid.');
    }
    if (dobDate.isAfter(DateTime.now())) {
      throw Exception('Tanggal lahir tidak boleh di masa depan.');
    }

    // ── Cek keunikan ──────────────────────────────────────────────
    final repo = UserRepository.instance;

    if (!await repo.isUsernameAvailable(usernameClean)) {
      throw Exception('Username "$usernameClean" sudah digunakan.');
    }
    if (!await repo.isEmailAvailable(emailClean)) {
      throw Exception('Email "$emailClean" sudah terdaftar.');
    }
    if (!await repo.isPhoneAvailable(phoneClean)) {
      throw Exception('Nomor HP "$phoneClean" sudah terdaftar.');
    }

    // ── Buat akun Firebase Auth ───────────────────────────────────
    // Tandai sedang registrasi agar AuthGate tidak men-signOut user baru
    // sebelum dokumen users/{uid} selesai ditulis ke Firestore.
    isSigningUpNotifier.value = true;
    User? createdNewAuthUser;
    try {
      final firebaseAuth = _auth;
      UserCredential credential;
      try {
        credential = await firebaseAuth.createUserWithEmailAndPassword(
          email: emailClean,
          password: password,
        );
        createdNewAuthUser = credential.user;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          // Coba sign in jika akun Auth sudah terbuat sebelumnya akibat error batch
          try {
            credential = await firebaseAuth.signInWithEmailAndPassword(
              email: emailClean,
              password: password,
            );
          } catch (_) {
            rethrow;
          }
        } else {
          rethrow;
        }
      }

      final firebaseUser = credential.user!;
      // Force-refresh ID token agar Firestore Security Rules menerima
      // UID baru sebelum WriteBatch dieksekusi (mencegah permission-denied).
      try {
        await firebaseUser.getIdToken(true);
      } catch (_) {}

      final normalizedGender =
          SatuSehatService.normalizeGender(gender) ?? 'female';

      AppUser appUser = AppUser(
        uid: firebaseUser.uid,
        fullName: fullNameClean,
        username: usernameClean,
        email: emailClean,
        phoneNumber: phoneClean,
        dob: dobClean,
        role: AppRole.pasien,
        gender: normalizedGender,
      );

      // ── Simpan profil & loginLookup ke Firestore (dengan 1x retry jika token Web masih sinkron) ──
      Future<void> cleanupFailedAuth() async {
        if (createdNewAuthUser != null) {
          try {
            await createdNewAuthUser.delete();
          } catch (_) {}
        } else {
          try {
            await firebaseAuth.signOut();
          } catch (_) {}
        }
      }

      try {
        await repo.createPatient(
          user: appUser,
          firebaseUser: firebaseUser,
        );
      } catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('permission-denied')) {
          debugPrint(
            '⚠️ [AuthService] Retry createPatient setelah refresh token Auth...',
          );
          try {
            await firebaseUser.getIdToken(true);
          } catch (_) {}
          await Future<void>.delayed(const Duration(milliseconds: 500));
          try {
            await repo.createPatient(
              user: appUser,
              firebaseUser: firebaseUser,
            );
          } catch (_) {
            await cleanupFailedAuth();
            rethrow;
          }
        } else {
          await cleanupFailedAuth();
          rethrow;
        }
      }

      try {
        await firebaseUser.updateDisplayName(fullNameClean);
      } catch (_) {}

      debugPrint(
        '✅ [AuthService] Pasien terdaftar: ${appUser.uid}',
      );

      // ── Otomatis POST /Patient ke SATUSEHAT Kemenkes (tanpa NIK) ──
      // Non-blocking terhadap keberhasilan registrasi: jika SATUSEHAT/proxy
      // sedang tidak tersedia, akun D-Care tetap berhasil dibuat dan pesan
      // peringatan disimpan di lastSatuSehatSyncError.
      lastSatuSehatSyncError = null;
      try {
        final ssResult =
            await SatuSehatService.instance.createPatientInSatuSehat(
          name: fullNameClean,
          birthDate: dobClean,
          gender: normalizedGender,
          phoneNumber: phoneClean,
          email: emailClean,
        );
        await SatuSehatService.instance.savePatientLinkForUid(
          uid: firebaseUser.uid,
          patient: ssResult.patient,
          updateLocalNotifier: true,
        );
        appUser = appUser.copyWith(
          satusehatIhsNumber: ssResult.ihsNumber,
          satusehatName: ssResult.patient.name,
          satusehatMode: ssResult.patient.sourceMode,
          satusehatSyncedAt: ssResult.createdAt,
        );
        debugPrint(
          '✅ [AuthService] Otomatis terdaftar di SATUSEHAT '
          '(${ssResult.isSimulation ? "SIMULASI" : "LIVE"}, IHS: ${ssResult.ihsNumber})',
        );
      } catch (e) {
        lastSatuSehatSyncError = e.toString().replaceFirst('Exception: ', '');
        debugPrint(
          '⚠️ [AuthService] Auto-POST SATUSEHAT dilewati (akun tetap terbuat): $e',
        );
      }

      // Catat aktivitas pendaftaran pasien baru ke log admin
      AdminActivityService.instance.logPasienBaru(
        fullName: fullNameClean,
        email: emailClean,
        username: usernameClean,
      );

      // Bersihkan state lokal akun sebelumnya agar akun baru mulai dari kondisi bersih
      PatientActivityService.instance.resetLocalData();
      PatientChatNotificationService.instance.stopListening();
      DoctorChatNotificationService.instance.stopListening();
      ProfileImageService().profileImagePath.value = null;

      // Mulai tracking sesi otomatis untuk pasien baru
      await SessionService.instance.saveLastActive();
      await SessionService.instance.startSession(isNewLogin: true);

      return appUser;
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ [AuthService] signUpPatient Firebase: ${e.code}');
      throw Exception(_mapError(e.code, e.message ?? 'Gagal mendaftar.'));
    } finally {
      isSigningUpNotifier.value = false;
    }
  }

  // ─── Legacy compat untuk sign_up_screen.dart lama ─────────────────
  Future<AppUser> signUp({
    required String email,
    required String password,
    String? username,
    required String fullName,
    required String phoneNumber,
    required String dob,
    dynamic role,
  }) async {
    return signUpPatient(
      username: username ?? fullName,
      fullName: fullName,
      email: email,
      password: password,
      phoneNumber: phoneNumber,
      dob: dob,
    );
  }


  // â”€â”€â”€ Admin Tambah Admin â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  /// Membuat akun admin via Firebase App sekunder agar admin utama tidak ter-logout.
  Future<AppUser> createAdminAsAdmin({
    required String username,
    required String fullName,
    required String email,
    required String password,
    String? phoneNumber,
    String? dob,
  }) async {
    final usernameClean = username.trim().toLowerCase();
    final emailClean = email.trim().toLowerCase();
    final phoneClean = (phoneNumber ?? '').trim();
    final fullNameClean = fullName.trim();
    final dobClean = (dob ?? '').trim();

    if (usernameClean.isEmpty || fullNameClean.isEmpty || emailClean.isEmpty || password.isEmpty) {
      throw Exception('Nama, username, email, dan password wajib diisi.');
    }

    if (password.length < 8) {
      throw Exception('Password minimal 8 karakter.');
    }

    // Validasi keunikan
    final repo = UserRepository.instance;
    if (!await repo.isUsernameAvailable(usernameClean)) {
      throw Exception('Username "$usernameClean" sudah digunakan.');
    }
    if (!await repo.isEmailAvailable(emailClean)) {
      throw Exception('Email "$emailClean" sudah terdaftar.');
    }
    if (phoneClean.isNotEmpty && !await repo.isPhoneAvailable(phoneClean)) {
      throw Exception('Nomor HP "$phoneClean" sudah terdaftar.');
    }

    // Buat Firebase App sekunder agar admin tidak ter-logout
    FirebaseApp? secondaryApp;
    try {
      final mainOptions = Firebase.app().options;
      const secondaryName = 'secondary_admin_creation';

      try {
        final old = Firebase.app(secondaryName);
        await old.delete();
      } catch (_) {}

      secondaryApp = await Firebase.initializeApp(
        name: secondaryName,
        options: mainOptions,
      );

      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: emailClean,
        password: password,
      );

      final uid = credential.user!.uid;
      await credential.user!.updateDisplayName(fullNameClean);

      // Sign out dari instance sekunder
      await secondaryAuth.signOut();

      final newAdmin = AppUser(
        uid: uid,
        fullName: fullNameClean,
        username: usernameClean,
        email: emailClean,
        phoneNumber: phoneClean,
        dob: dobClean,
        role: AppRole.admin,
        isActive: true,
      );

      await repo.createAdmin(admin: newAdmin);

      debugPrint('âœ… [AuthService] Admin dibuat oleh admin utama: $uid');

      // Catat aktivitas penambahan admin ke log
      try {
        AdminActivityService.instance.logAdminBaru(
          fullName: fullNameClean,
          username: usernameClean,
          email: emailClean,
        );
      } catch (_) {}

      return newAdmin;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapError(e.code, e.message ?? 'Gagal membuat akun admin.'));
    } finally {
      try {
        await secondaryApp?.delete();
      } catch (_) {}
    }
  }

  // ─── Admin Tambah Dokter ──────────────────────────────────────────
  /// Membuat akun dokter via Firebase App sekunder agar admin tidak ter-logout.
  Future<AppUser> createDoctorAsAdmin({
    required String username,
    required String fullName,
    required String email,
    required String password,
    required String phoneNumber,
    required String dob,
    required String specialization,
  }) async {
    final usernameClean = username.trim().toLowerCase();
    final emailClean = email.trim().toLowerCase();
    final phoneClean = phoneNumber.trim();

    // Validasi keunikan
    final repo = UserRepository.instance;
    if (!await repo.isUsernameAvailable(usernameClean)) {
      throw Exception('Username "$usernameClean" sudah digunakan.');
    }
    if (!await repo.isEmailAvailable(emailClean)) {
      throw Exception('Email "$emailClean" sudah terdaftar.');
    }
    if (phoneClean.isNotEmpty && !await repo.isPhoneAvailable(phoneClean)) {
      throw Exception('Nomor HP "$phoneClean" sudah terdaftar.');
    }

    // Buat Firebase App sekunder agar admin tidak ter-logout
    FirebaseApp? secondaryApp;
    try {
      // Gunakan options app utama
      final mainOptions = Firebase.app().options;
      const secondaryName = 'secondary_doctor_creation';

      // Hapus instance lama jika ada
      try {
        final old = Firebase.app(secondaryName);
        await old.delete();
      } catch (_) {}

      secondaryApp = await Firebase.initializeApp(
        name: secondaryName,
        options: mainOptions,
      );

      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: emailClean,
        password: password,
      );

      final uid = credential.user!.uid;
      await credential.user!.updateDisplayName(fullName.trim());

      // Sign out dari instance sekunder
      await secondaryAuth.signOut();

      final doctor = AppUser(
        uid: uid,
        fullName: fullName.trim(),
        username: usernameClean,
        email: emailClean,
        phoneNumber: phoneClean,
        dob: dob.trim(),
        role: AppRole.doctor,
        specialization: specialization.trim(),
        isActive: true,
      );

      await repo.createDoctor(doctor: doctor);

      debugPrint('✅ [AuthService] Dokter dibuat oleh admin: $uid');

      // Catat aktivitas penambahan dokter ke log admin
      AdminActivityService.instance.logDokterBaru(
        fullName: fullName.trim(),
        specialization: specialization.trim(),
        email: emailClean,
      );

      return doctor;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapError(e.code, e.message ?? 'Gagal membuat akun dokter.'));
    } finally {
      try {
        await secondaryApp?.delete();
      } catch (_) {}
    }
  }

  // ─── Reset Password ───────────────────────────────────────────────
  Future<void> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim();
    debugPrint('📧 [AuthService] Mengirim password reset email ke: $cleanEmail');
    try {
      await _auth.sendPasswordResetEmail(email: cleanEmail);
      debugPrint('✅ [AuthService] Permintaan sendPasswordResetEmail berhasil dikirim ke server Firebase untuk $cleanEmail.');
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ [AuthService] FirebaseAuthException saat sendPasswordResetEmail: code=${e.code}, message=${e.message}');
      throw Exception(
        _mapError(e.code, e.message ?? 'Gagal mengirim email reset.'),
      );
    } catch (e) {
      debugPrint('❌ [AuthService] General error saat sendPasswordResetEmail: $e');
      rethrow;
    }
  }

  /// Memverifikasi dan menerapkan password baru menggunakan kode pemulihan (oobCode)
  Future<void> confirmPasswordReset({
    required String code,
    required String newPassword,
  }) async {
    try {
      await _auth.confirmPasswordReset(
        code: code.trim(),
        newPassword: newPassword.trim(),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'expired-action-code') {
        throw Exception('Kode pemulihan telah kedaluwarsa. Silakan minta kode baru.');
      } else if (e.code == 'invalid-action-code') {
        throw Exception('Kode pemulihan tidak valid. Periksa kembali kode dari email Anda.');
      }
      throw Exception(
        _mapError(e.code, e.message ?? 'Gagal memperbarui kata sandi.'),
      );
    }
  }

  // ─── Ganti Kata Sandi ──────────────────────────────────────────────
  /// Mengubah password pengguna saat ini (Dokter / Pasien / Admin).
  /// Memerlukan [currentPassword] untuk re-autentikasi akun demi keamanan,
  /// dan [newPassword] minimal 8 karakter serta mengandung huruf dan angka.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? userEmail,
  }) async {
    final current = _auth.currentUser;
    final email = (current?.email ?? userEmail)?.trim();

    if (email == null || email.isEmpty) {
      throw Exception('Data akun tidak ditemukan. Silakan login kembali.');
    }

    final newPassClean = newPassword.trim();
    if (newPassClean.length < 8 ||
        !newPassClean.contains(RegExp(r'[a-zA-Z]')) ||
        !newPassClean.contains(RegExp(r'[0-9]'))) {
      throw Exception(
        'Kata sandi baru minimal 8 karakter dan harus mengandung huruf serta angka.',
      );
    }

    try {
      if (current != null && current.email != null) {
        // Re-autentikasi menggunakan kata sandi saat ini
        final cred = EmailAuthProvider.credential(
          email: current.email!,
          password: currentPassword.trim(),
        );
        await current.reauthenticateWithCredential(cred);
        await current.updatePassword(newPassClean);
        debugPrint('✅ [AuthService] Kata sandi berhasil diperbarui untuk ${current.email}');

        // Audit Trail: Catat perubahan kata sandi
        try {
          final appUser = await UserRepository.instance.findByUid(current.uid);
          await AdminActivityService.instance.logUbahSandi(
            email: current.email!,
            fullName: appUser?.fullName ?? current.displayName ?? '',
            role: appUser?.role.firestoreValue ?? 'pengguna',
          );
        } catch (_) {}
      } else {
        // Fallback jika session re-auth diperlukan
        final result = await _auth.signInWithEmailAndPassword(
          email: email,
          password: currentPassword.trim(),
        );
        await result.user?.updatePassword(newPassClean);
        debugPrint('✅ [AuthService] Kata sandi berhasil diperbarui via signIn fallback untuk $email');

        // Audit Trail: Catat perubahan kata sandi
        try {
          final uid = result.user?.uid;
          final appUser = uid != null ? await UserRepository.instance.findByUid(uid) : null;
          await AdminActivityService.instance.logUbahSandi(
            email: email,
            fullName: appUser?.fullName ?? '',
            role: appUser?.role.firestoreValue ?? 'pengguna',
          );
        } catch (_) {}
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ [AuthService] changePassword error: ${e.code}');
      throw Exception(_mapError(e.code, e.message ?? 'Gagal mengubah kata sandi.'));
    }
  }

  // ─── Logout ───────────────────────────────────────────────────────
  Future<void> signOut({String fullName = '', String role = ''}) async {
    // Catat aktivitas logout ke log admin sebelum sign out
    if (fullName.isNotEmpty) {
      await AdminActivityService.instance.logLogout(
        fullName: fullName,
        role: role,
      );
    }
    PatientChatNotificationService.instance.stopListening();
    DoctorChatNotificationService.instance.stopListening();
    PatientActivityService.instance.resetLocalData();
    ProfileImageService().profileImagePath.value = null;
    await SessionService.instance.stopSession();
    await _auth.signOut();
    debugPrint('ℹ️ [AuthService] User logout.');
  }
}
