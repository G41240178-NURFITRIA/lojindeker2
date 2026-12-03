import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/constants/app_colors.dart';
import 'core/services/app_background_service.dart';
import 'core/services/doctor_chat_notification_service.dart';
import 'core/services/patient_activity_service.dart';
import 'core/services/patient_chat_notification_service.dart';
import 'core/services/session_service.dart';
import 'features/admin/screens/admin_dashboard_screen.dart';
import 'features/auth/screens/landing_screen.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/widgets/app_logo_badge.dart';
import 'features/doctor/screens/doctor_dashboard_screen.dart';
import 'features/patient/screens/patient_dashboard_screen.dart';
import 'models/app_user.dart';
import 'services/auth_service.dart';
import 'services/user_repository.dart';

/// AuthGate mengontrol aliran autentikasi aplikasi berdasarkan status login
/// FirebaseAuth, pemeriksaan timeout cold start, dan role pengguna di Firestore.
///
/// Seluruh listener auth dan pemuatan profil dikelola di state (bukan dibuat ulang
/// di dalam `build()`), sehingga rebuild akibat pemuatan font, resize layar, atau
/// pembaruan MediaQuery tidak akan pernah memicu layar putih / blink ulang.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<User?>? _authSubscription;

  bool _isResolvingInitial = true;
  bool _coldStartTimedOut = false;
  bool _hasHandledColdStart = false;

  AppUser? _activeAppUser;
  String? _resolvedUid;
  int _resolveGeneration = 0;

  @override
  void initState() {
    super.initState();
    _initAuthFlow();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  void _initAuthFlow() {
    if (Firebase.apps.isEmpty) {
      _isResolvingInitial = false;
      return;
    }

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      (User? user) {
        _handleAuthStateChanged(user);
      },
      onError: (Object error) {
        debugPrint('⚠️ [AuthGate] authStateChanges error: $error');
        if (!mounted) return;
        setState(() {
          _activeAppUser = null;
          _resolvedUid = null;
          _isResolvingInitial = false;
        });
      },
    );
  }

  Future<void> _handleAuthStateChanged(User? user) async {
    final int gen = ++_resolveGeneration;

    // 1. Jika tidak ada user login
    if (user == null) {
      _hasHandledColdStart = true;
      _stopAllUserServices();
      if (!mounted || gen != _resolveGeneration) return;
      setState(() {
        _activeAppUser = null;
        _resolvedUid = null;
        _isResolvingInitial = false;
      });
      return;
    }

    // 2. Cek cold-start session timeout sekali saja saat aplikasi pertama dibuka
    if (!_hasHandledColdStart) {
      _hasHandledColdStart = true;
      try {
        final isExpired =
            await SessionService.instance.isSessionExpiredOnColdStart();
        if (!mounted || gen != _resolveGeneration) return;
        if (isExpired) {
          _coldStartTimedOut = true;
          _stopAllUserServices();
          try {
            await AuthService.instance.signOut();
          } catch (_) {}
          if (!mounted) return;
          setState(() {
            _activeAppUser = null;
            _resolvedUid = null;
            _isResolvingInitial = false;
          });
          return;
        }
      } catch (e) {
        debugPrint('⚠️ [AuthGate] Cold start check error: $e');
      }
    }

    // 3. Jika UID sama dengan yang sudah aktif & profil sudah dimuat, jangan reload/blink ulang!
    if (_resolvedUid == user.uid && _activeAppUser != null) {
      if (_isResolvingInitial && mounted) {
        setState(() => _isResolvingInitial = false);
      }
      return;
    }

    // 4. Muat profil & role dari Firestore
    AppUser? appUser;
    try {
      appUser = await UserRepository.instance.findByUid(user.uid);
    } catch (e) {
      debugPrint('⚠️ [AuthGate] Gagal memuat profil user: $e');
    }

    if (!mounted || gen != _resolveGeneration) return;

    // UID tidak ditemukan di admins, doctors, maupun users
    if (appUser == null) {
      _stopAllUserServices();
      _signOutWithMessage('Akun tidak terdaftar di sistem.');
      setState(() {
        _activeAppUser = null;
        _resolvedUid = null;
        _isResolvingInitial = false;
      });
      return;
    }

    // Validasi status dokter aktif
    if (appUser.role == AppRole.doctor && !appUser.isActive) {
      _stopAllUserServices();
      _signOutWithMessage(
        'Akun dokter Anda dinonaktifkan. Hubungi admin.',
      );
      setState(() {
        _activeAppUser = null;
        _resolvedUid = null;
        _isResolvingInitial = false;
      });
      return;
    }

    // 5. Aktifkan layanan sesuai role (di luar build() agar tidak pernah memicu setState during build)
    _startServicesForUser(appUser);

    if (!mounted || gen != _resolveGeneration) return;
    setState(() {
      _coldStartTimedOut = false;
      _activeAppUser = appUser;
      _resolvedUid = user.uid;
      _isResolvingInitial = false;
    });
  }

  void _stopAllUserServices() {
    PatientChatNotificationService.instance.stopListening();
    DoctorChatNotificationService.instance.stopListening();
    PatientActivityService.instance.resetLocalData();
  }

  void _startServicesForUser(AppUser appUser) {
    switch (appUser.role) {
      case AppRole.admin:
        break;
      case AppRole.doctor:
        DoctorChatNotificationService.instance.startListening(
          appUser.uid,
          doctorName: appUser.fullName,
        );
        AppBackgroundService.instance.startKeepAlive(
          uid: appUser.uid,
          role: 'doctor',
          name: appUser.fullName,
        );
      case AppRole.pasien:
        PatientChatNotificationService.instance.startListening(
          appUser.uid,
          patientName: appUser.fullName,
        );
        AppBackgroundService.instance.startKeepAlive(
          uid: appUser.uid,
          role: 'pasien',
          name: appUser.fullName,
        );
        PatientActivityService.instance.loadUserDataFromFirestore();
    }
  }

  void _signOutWithMessage(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await AuthService.instance.signOut();
      } catch (_) {}
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFBA171E),
        ),
      );
    });
  }

  Widget _buildBrandedLoadingScreen() {
    return const Scaffold(
      key: ValueKey('auth_loading'),
      backgroundColor: AppColors.bgGradientTop,
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.bgGradientTop,
                AppColors.bgGradientMid,
              ],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppLogoBadge(size: 96),
                SizedBox(height: 28),
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResolvedScreen() {
    if (_isResolvingInitial) {
      return _buildBrandedLoadingScreen();
    }

    if (_coldStartTimedOut) {
      return const LoginScreen(key: ValueKey('auth_login_timeout'));
    }

    final appUser = _activeAppUser;
    if (appUser == null) {
      return const LandingScreen(key: ValueKey('auth_landing'));
    }

    switch (appUser.role) {
      case AppRole.admin:
        return AdminDashboardScreen(key: ValueKey('auth_admin_${appUser.uid}'));
      case AppRole.doctor:
        return DoctorDashboardScreen(
          key: ValueKey('auth_doctor_${appUser.uid}'),
          doctorName: appUser.fullName,
          doctorId: appUser.uid,
        );
      case AppRole.pasien:
        return PatientDashboardScreen(
          key: ValueKey('auth_pasien_${appUser.uid}'),
          patientName: appUser.fullName,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _buildResolvedScreen(),
    );
  }
}
