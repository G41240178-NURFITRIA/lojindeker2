import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/admin_activity_service.dart';
import '../../../core/services/article_service.dart';
import '../../../core/services/patient_activity_service.dart';
import '../../../core/services/profile_image_service.dart';
import '../../../models/app_user.dart';
import '../../../services/auth_service.dart';
import '../../../services/user_repository.dart';
import '../../auth/screens/landing_screen.dart';
import '../../patient/screens/article_detail_screen.dart';
import '../../patient/screens/patient_profile_screen.dart';
import '../../patient/screens/riwayat_risiko_screen.dart';
import 'add_doctor_screen.dart';
import 'manage_admins_screen.dart';
import '../widgets/admin_satusehat_check_sheet.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _selectedTabIndex = 0;
  String _adminDisplayName = 'Administrator';
  List<AdminArticleModel> _adminArticles = [];
  Set<String> _deletedBuiltinIds = {};
  StreamSubscription<List<AdminArticleModel>>? _articleSub;
  StreamSubscription<Set<String>>? _deletedBuiltinSub;

  @override
  void initState() {
    super.initState();
    _loadAdminData();
    _subscribeToArticles();
  }

  void _subscribeToArticles() {
    _articleSub = ArticleService.instance.streamArticles().listen((articles) {
      if (mounted) {
        setState(() {
          _adminArticles = articles;
        });
      }
    });
    _deletedBuiltinSub = ArticleService.instance.streamDeletedBuiltinIds().listen((deletedIds) {
      if (mounted) {
        setState(() {
          _deletedBuiltinIds = deletedIds;
        });
      }
    });
  }

  @override
  void dispose() {
    _articleSub?.cancel();
    _deletedBuiltinSub?.cancel();
    super.dispose();
  }

  void _loadAdminData() async {
    final user = AuthService.instance.currentUser;
    if (user != null) {
      final appUser = await UserRepository.instance.findByUid(user.uid);
      if (appUser != null && mounted) {
        setState(() {
          _adminDisplayName = appUser.username.isNotEmpty
              ? appUser.username
              : (appUser.fullName.isNotEmpty ? appUser.fullName : 'Administrator');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCF8F9), // Soft pink blush background
      body: Stack(
        children: [
          // Decorative soft curved organic shape at top right
          Positioned(
            top: -70,
            right: -70,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFF8BBD0).withValues(alpha: 0.35),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Top Bar hanya muncul di tab 0 (Dashboard Home)
                if (_selectedTabIndex == 0) _buildHeader(),

                // Content area
                Expanded(
                  child: _buildCurrentTabContent(),
                ),
              ],
            ),
          ),
        ],
      ),

      // Bottom Navigation Bar (Interaktif)
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildCurrentTabContent() {
    switch (_selectedTabIndex) {
      case 0:
        return _buildDashboardContent();
      case 1:
        return PatientProfileScreen(
          patientName: _adminDisplayName,
          onBackToHome: () => setState(() => _selectedTabIndex = 0),
          onProfileUpdated: (newName) {
            setState(() => _adminDisplayName = newName);
          },
          onLogout: () => _confirmLogout(context),
          isTab: true,
        );
      default:
        return _buildDashboardContent();
    }
  }

  /// Sapaan menyesuaikan waktu secara real-time
  String _getTimeBasedGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 11) {
      return 'Selamat Pagi ✨';
    } else if (hour >= 11 && hour < 15) {
      return 'Selamat Siang ☀️';
    } else if (hour >= 15 && hour < 18) {
      return 'Selamat Sore 🌅';
    } else {
      return 'Selamat Malam 🌙';
    }
  }

  /// Top Header Bar (Sapaan waktu otomatis, nama admin, & avatar di kanan)
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Kanan: Sapaan Waktu Real Time, Nama Admin, & Avatar Profil (Klik untuk buka tab Profil)
          InkWell(
            onTap: () => setState(() => _selectedTabIndex = 1),
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _getTimeBasedGreeting(),
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFD81B60),
                        ),
                      ),
                      Text(
                        _adminDisplayName,
                        style: GoogleFonts.poppins(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF141414),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 8,
                              offset: const Offset(0, 2.5),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: ValueListenableBuilder<String?>(
                            valueListenable:
                                ProfileImageService().profileImagePath,
                            builder: (context, imagePath, _) {
                              final hasCustom =
                                  imagePath != null &&
                                  File(imagePath).existsSync();
                              return hasCustom
                                  ? Image.file(
                                      File(imagePath),
                                      fit: BoxFit.cover,
                                    )
                                  : Image.asset(
                                      'assets/images/doctor_avatar.jpg',
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) {
                                        return Container(
                                          color: const Color(0xFFF06292),
                                          child: const Icon(
                                            Icons.person,
                                            color: Colors.white,
                                            size: 28,
                                          ),
                                        );
                                      },
                                    );
                            },
                          ),
                        ),
                      ),
                      // Badge Admin kecil di sudut avatar
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD81B60),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Main Dashboard Content (Interactive with Live Data)
  Widget _buildDashboardContent() {
    return StreamBuilder<List<AppUser>>(
      stream: UserRepository.instance.streamPatients(),
      builder: (context, patientSnapshot) {
        final patients = patientSnapshot.data ?? [];
        final patientCount = patients.length;

        return StreamBuilder<List<AppUser>>(
          stream: UserRepository.instance.streamDoctors(),
          builder: (context, doctorSnapshot) {
            final doctors = doctorSnapshot.data ?? [];
            final doctorCount = doctors.length;

            return ValueListenableBuilder<List<PatientRiskRecord>>(
              valueListenable: PatientActivityService.instance.riskHistoryNotifier,
              builder: (context, riskList, _) {
                final riskCount = riskList.isNotEmpty ? riskList.length : 5;
                final latestRisk = riskList.isNotEmpty ? riskList.first : null;

                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Manajemen User (Section Title)
                      Text(
                        'Manajemen User',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF141414),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 3 Kotak Soft Pink Metric Cards Sejajar ke Samping (Otomatis Real-Time Display)
                      Row(
                        children: [
                          Expanded(
                            child: _buildSoftPinkMetricCard(
                              iconWidget: const Icon(Icons.people_alt_rounded, color: Colors.white, size: 24),
                              title: 'Total Pengguna',
                              value: '$patientCount',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildSoftPinkMetricCard(
                              iconWidget: const _DoctorOutlineIcon(color: Colors.white, size: 24),
                              title: 'Total Dokter',
                              value: '$doctorCount',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildSoftPinkMetricCard(
                              iconWidget: const _StethoscopeOutlineIcon(color: Colors.white, size: 24),
                              title: 'Konsultasi Hari ini',
                              value: '2',
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // 2. Kelola Sistem (Section Title - Bisa Diklik)
                      Text(
                        'Kelola Sistem',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF141414),
                        ),
                      ),
                      const SizedBox(height: 12),

                      _buildManagementTile(
                        iconWidget: const _DoctorOutlineIcon(color: Colors.white, size: 18),
                        title: 'Kelola Dokter',
                        subtitle: doctorCount > 0 ? '$doctorCount dokter aktif' : 'Tambah & kelola akun',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const AddDoctorScreen()),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      _buildManagementTile(
                        iconWidget: const Icon(Icons.people_alt_rounded, color: Colors.white, size: 18),
                        title: 'Kelola Pengguna',
                        subtitle: '$patientCount pengguna terdaftar',
                        onTap: () => _showKelolaPenggunaSheet(context),
                      ),
                      const SizedBox(height: 10),
                      Builder(
                        builder: (context) {
                          final builtinCount = educationalArticles
                              .where((a) => !_deletedBuiltinIds.contains(a.id))
                              .length;
                          final adminTextCount =
                              _adminArticles.where((a) => !a.isVideo).length;
                          final videoCount =
                              _adminArticles.where((a) => a.isVideo).length;
                          final totalArtikel = builtinCount + adminTextCount;
                          final subtitleText = videoCount > 0
                              ? '$totalArtikel artikel • $videoCount video YT'
                              : '$totalArtikel artikel • Video YT';
                          return _buildManagementTile(
                            iconWidget: const _ArticlesOutlineIcon(
                                color: Colors.white, size: 18),
                            title: 'Kelola Edukasi (Artikel & YT)',
                            subtitle: subtitleText,
                            onTap: () => _showKelolaArtikelSheet(context),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      StreamBuilder<List<AppUser>>(
                        stream: UserRepository.instance.streamAdmins(),
                        builder: (context, adminSnap) {
                          final count = (adminSnap.data != null && adminSnap.data!.isNotEmpty) ? adminSnap.data!.length : 1;
                          return _buildManagementTile(
                            iconWidget: const Icon(Icons.admin_panel_settings_rounded, color: Colors.white, size: 18),
                            title: 'Kelola Admin',
                            subtitle: '$count admin aktif',
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const ManageAdminsScreen()),
                              );
                            },
                          );
                        },
                      ),

                      const SizedBox(height: 24),

                      // 3. Aktivitas Terbaru (Section Title - Bisa Diklik)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Aktivitas Terbaru',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF141414),
                            ),
                          ),
                          InkWell(
                            onTap: () => _showAllActivitiesSheet(context, patients, doctors),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              child: Text(
                                'Lihat Semua',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFD81B60),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      StreamBuilder<List<AdminActivityLog>>(
                        stream: AdminActivityService.instance.streamActivities(limit: 5),
                        builder: (context, snapshot) {
                          final logs = snapshot.data ?? [];
                          if (logs.isEmpty) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFF8BBD0).withValues(alpha: 0.5), width: 1),
                              ),
                              child: Center(
                                child: Text(
                                  'Belum ada log aktivitas tercatat.',
                                  style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF757575)),
                                ),
                              ),
                            );
                          }

                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFF8BBD0).withValues(alpha: 0.5), width: 1),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFD81B60).withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                for (int i = 0; i < logs.length; i++) ...[
                                  _buildRealtimeActivityItem(context, logs[i]),
                                  if (i < logs.length - 1)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 6),
                                      child: Divider(height: 1, color: Color(0xFFFCE4EC)),
                                    ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 28),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// 3 Kotak Soft Pink Metric Card Sejajar ke Samping (Otomatis Real-Time Display)
  Widget _buildSoftPinkMetricCard({
    required Widget iconWidget,
    required String title,
    required String value,
  }) {
    return Container(
      height: 114,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF06292), // Soft pink
            Color(0xFFD81B60), // Rich rose pink
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD81B60).withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 24,
            child: Center(child: iconWidget),
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 28,
            child: Center(
              child: Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  height: 1.2,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  /// System Management List Tile (Interactive)
  Widget _buildManagementTile({
    required Widget iconWidget,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFF8BBD0).withValues(alpha: 0.4), width: 1),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFD81B60).withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF06292),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(child: iconWidget),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1F1F1F),
                  ),
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  color: const Color(0xFF888888),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFFD81B60),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Activity List Item (Interactive)
  Widget _buildRealtimeActivityItem(BuildContext context, AdminActivityLog log) {
    IconData icon;
    Color iconBg;
    switch (log.type) {
      case AdminActivityType.pasienBaru:
        icon = Icons.person_add_alt_1_rounded;
        iconBg = const Color(0xFF42A5F5);
        break;
      case AdminActivityType.dokterBaru:
        icon = Icons.medical_services_rounded;
        iconBg = const Color(0xFF66BB6A);
        break;
      case AdminActivityType.adminBaru:
        icon = Icons.admin_panel_settings_rounded;
        iconBg = const Color(0xFF8E24AA);
        break;
      case AdminActivityType.cekRisiko:
        icon = Icons.health_and_safety_rounded;
        iconBg = const Color(0xFFEF5350);
        break;
      case AdminActivityType.konsultasi:
        icon = Icons.chat_bubble_rounded;
        iconBg = const Color(0xFF7E57C2);
        break;
      case AdminActivityType.statusPengguna:
      case AdminActivityType.statusDokter:
        icon = Icons.manage_accounts_rounded;
        iconBg = const Color(0xFFFF7043);
        break;
      case AdminActivityType.resetSandi:
        icon = Icons.lock_reset_rounded;
        iconBg = const Color(0xFF26C6DA);
        break;
      case AdminActivityType.ubahSandi:
        icon = Icons.password_rounded;
        iconBg = const Color(0xFF00897B);
        break;
      case AdminActivityType.ubahProfil:
        icon = Icons.badge_rounded;
        iconBg = const Color(0xFFFB8C00);
        break;
      case AdminActivityType.hapusAkun:
        icon = Icons.person_remove_rounded;
        iconBg = const Color(0xFFC62828);
        break;
      case AdminActivityType.artikelBaru:
        icon = Icons.post_add_rounded;
        iconBg = const Color(0xFF43A047);
        break;
      case AdminActivityType.ubahArtikel:
        icon = Icons.edit_note_rounded;
        iconBg = const Color(0xFF1E88E5);
        break;
      case AdminActivityType.hapusArtikel:
        icon = Icons.delete_sweep_rounded;
        iconBg = const Color(0xFFE53935);
        break;
      case AdminActivityType.login:
        icon = Icons.login_rounded;
        iconBg = const Color(0xFF8BC34A);
        break;
      case AdminActivityType.logout:
        icon = Icons.logout_rounded;
        iconBg = const Color(0xFF90A4AE);
        break;
      case AdminActivityType.sistemNormal:
        icon = Icons.check_circle_rounded;
        iconBg = const Color(0xFFD81B60);
        break;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showAllActivitiesSheet(context, [], []),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(child: Icon(icon, color: Colors.white, size: 18)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.title,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF141414),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      log.subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: const Color(0xFF757575),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                log.relativeTime,
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFFD81B60),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFFBDBDBD),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActivityItem({
    required Widget iconWidget,
    required String title,
    required String subtitle,
    String? timeAgo,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF06292),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(child: iconWidget),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1F1F1F),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: const Color(0xFF757575),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (timeAgo != null) ...[
                const SizedBox(width: 6),
                Text(
                  timeAgo,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: const Color(0xFFB0BEC5),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFFD81B60),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// =========================================================================
  /// MODALS DENGAN ISI LENGKAP MENYESUAIKAN FITUR (KELOLA PENGGUNA, ARTIKEL, AKTIVITAS)
  /// =========================================================================

  /// 1. KELOLA PENGGUNA (Lengkap dengan data pasien real, status, search, toggle status, reset password)
  void _showKelolaPenggunaSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _KelolaPenggunaModalContent(),
    );
  }

  /// 2. KELOLA ARTIKEL EDUKASI (Lengkap dengan 3 artikel edukasi, cover image, navigasi ke detail)
  void _showKelolaArtikelSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _KelolaArtikelModalContent(),
    );
  }

  /// 3. AKTIVITAS TERBARU (Lengkap dengan riwayat log sistem dan navigasi cepat)
  void _showAllActivitiesSheet(BuildContext context, List<AppUser> patients, List<AppUser> doctors) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AktivitasTerbaruModalContent(
        patients: patients,
        doctors: doctors,
        onOpenPengguna: () {
          Navigator.pop(ctx);
          _showKelolaPenggunaSheet(context);
        },
        onOpenDokter: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddDoctorScreen(initialIndex: 1)));
        },
        onOpenArtikel: () {
          Navigator.pop(ctx);
          _showKelolaArtikelSheet(context);
        },
        onOpenRiskAI: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const RiwayatRisikoScreen(),
            ),
          );
        },
      ),
    );
  }

  /// Detail Profil Dokter dari Aktivitas Terbaru
  void _showDoctorDetailSheet(BuildContext context, AppUser doctor) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: const Color(0xFFFCE4EC),
                  child: Icon(
                    Icons.person,
                    color: doctor.isActive ? const Color(0xFFD81B60) : Colors.grey,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doctor.fullName,
                        style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        doctor.specialization ?? 'Dokter Spesialis',
                        style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFFD81B60), fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: doctor.isActive ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    doctor.isActive ? 'Aktif' : 'Nonaktif',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: doctor.isActive ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1, color: Color(0xFFFCE4EC)),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.email_outlined, size: 16, color: Color(0xFFD81B60)),
                const SizedBox(width: 8),
                Text('Email: ${doctor.email}', style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF424242))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.phone_outlined, size: 16, color: Color(0xFFD81B60)),
                const SizedBox(width: 8),
                Text('WhatsApp: ${doctor.phoneNumber}', style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF424242))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.alternate_email, size: 16, color: Color(0xFFD81B60)),
                const SizedBox(width: 8),
                Text('Username: @${doctor.username}', style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF424242))),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFF8BBD0)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('Tutup', style: GoogleFonts.poppins(color: const Color(0xFF757575))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AddDoctorScreen(initialIndex: 1)),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD81B60),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('Daftar Dokter', style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  void _showRiskCheckSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFCE4EC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.health_and_safety_rounded, color: Color(0xFFD81B60), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cek Risiko', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text('Deteksi dini faktor risiko diabetes pasien', style: GoogleFonts.poppins(fontSize: 11.5, color: const Color(0xFF757575))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Fitur Cek Risiko memfasilitasi skrining mandiri faktor risiko diabetes (IMT, riwayat keluarga, hipertensi, merokok, dll) untuk tindakan preventif dan pemantauan kesehatan.',
              style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF424242)),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const RiwayatRisikoScreen()),
                  );
                },
                icon: const Icon(Icons.history_rounded, size: 16, color: Colors.white),
                label: Text('Lihat Riwayat Risiko', style: GoogleFonts.poppins(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD81B60),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final nav = Navigator.of(context);
    await AuthService.instance.signOut(
      fullName: _adminDisplayName,
      role: 'admin',
    );
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LandingScreen()),
      (route) => false,
    );
  }

  /// Bottom Navigation Bar (Interactive - Home dan Profil)
  Widget _buildBottomNavigationBar() {
    return Container(
      height: 64,
      color: const Color(0xFFFCF8F9), // Seamless soft blush tone
      padding: const EdgeInsets.symmetric(horizontal: 50),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(0, Icons.home_outlined, Icons.home_rounded),
          _buildNavItem(1, Icons.person_outline_rounded, Icons.person_rounded),
        ],
      ),
    );
  }

  Widget _buildNavItem(int index, IconData inactiveIcon, [IconData? activeIcon]) {
    final isSelected = _selectedTabIndex == index;
    final color = isSelected ? const Color(0xFFD81B60) : const Color(0xFFB0BEC5);

    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        child: Icon(
          isSelected ? (activeIcon ?? inactiveIcon) : inactiveIcon,
          size: 28,
          color: color,
        ),
      ),
    );
  }
}

/// =========================================================================
/// 1. KOMPONEN KELOLA PENGGUNA DENGAN ISI REAL & INTERAKTIF
/// =========================================================================
class _KelolaPenggunaModalContent extends StatefulWidget {
  const _KelolaPenggunaModalContent();

  @override
  State<_KelolaPenggunaModalContent> createState() => _KelolaPenggunaModalContentState();
}

class _KelolaPenggunaModalContentState extends State<_KelolaPenggunaModalContent> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle bar
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Modal Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.people_alt_rounded, color: Color(0xFFD81B60), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kelola Pengguna',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1F1F1F),
                            ),
                          ),
                          Text(
                            'Daftar akun pasien & status keanggotaan',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Search bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Cari nama, email, username...',
                    hintStyle: GoogleFonts.poppins(fontSize: 13, color: Colors.grey.shade500),
                    prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFFD81B60), size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFFCF8F9),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFF8BBD0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFFCE4EC)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFD81B60), width: 1.5),
                    ),
                  ),
                ),
              ),

              const Divider(height: 1, color: Color(0xFFF8BBD0)),

              // Stream Patients
              Expanded(
                child: StreamBuilder<List<AppUser>>(
                  stream: UserRepository.instance.streamPatients(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(color: Color(0xFFD81B60)),
                      );
                    }

                    final allPatients = snapshot.data ?? [];
                    final filtered = allPatients.where((p) {
                      if (_searchQuery.isEmpty) return true;
                      return p.fullName.toLowerCase().contains(_searchQuery) ||
                          p.email.toLowerCase().contains(_searchQuery) ||
                          p.username.toLowerCase().contains(_searchQuery) ||
                          p.phoneNumber.contains(_searchQuery);
                    }).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFCE4EC),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.people_outline_rounded, size: 42, color: Color(0xFFD81B60)),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isEmpty ? 'Belum ada data pasien terdaftar' : 'Pasien tidak ditemukan',
                                style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _searchQuery.isEmpty
                                    ? 'Pasien yang mendaftar melalui aplikasi akan muncul secara otomatis di sini.'
                                    : 'Coba periksa kembali kata kunci pencarian Anda.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF757575)),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      itemCount: filtered.length,
                      separatorBuilder: (ctx, i) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final patient = filtered[index];
                        return _buildPatientCard(context, patient);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPatientCard(BuildContext context, AppUser patient) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: patient.isActive
              ? const Color(0xFFF8BBD0).withValues(alpha: 0.6)
              : Colors.grey.shade300,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD81B60).withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: patient.isActive ? const Color(0xFFFCE4EC) : Colors.grey.shade200,
                child: Text(
                  patient.fullName.isNotEmpty ? patient.fullName[0].toUpperCase() : 'P',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: patient.isActive ? const Color(0xFFD81B60) : Colors.grey,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            patient.fullName,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1F1F1F),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: patient.isActive ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            patient.isActive ? 'Aktif' : 'Nonaktif',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: patient.isActive ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${patient.username} • ${patient.email}',
                      style: GoogleFonts.poppins(fontSize: 11.5, color: const Color(0xFF757575)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (patient.phoneNumber.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.phone_outlined, size: 12, color: Color(0xFF9E9E9E)),
                          const SizedBox(width: 4),
                          Text(
                            patient.phoneNumber,
                            style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF9E9E9E)),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: patient.isSatuSehatLive
                            ? const Color(0xFFE0F2F1)
                            : (patient.isSatuSehatConnected
                                ? const Color(0xFFFFF8E1)
                                : const Color(0xFFF5F5F5)),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: patient.isSatuSehatLive
                              ? const Color(0xFF00897B).withValues(alpha: 0.4)
                              : (patient.isSatuSehatConnected
                                  ? const Color(0xFFFFCA28)
                                  : Colors.grey.shade300),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            patient.isSatuSehatLive
                                ? Icons.verified_rounded
                                : (patient.isSatuSehatConnected
                                    ? Icons.science_outlined
                                    : Icons.sync_problem_rounded),
                            size: 12,
                            color: patient.isSatuSehatLive
                                ? const Color(0xFF00695C)
                                : (patient.isSatuSehatConnected
                                    ? const Color(0xFFB45309)
                                    : const Color(0xFF757575)),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            patient.isSatuSehatLive
                                ? 'SATUSEHAT Live • ${patient.satusehatIhsNumber}'
                                : (patient.isSatuSehatConnected
                                    ? 'Simulasi • ${patient.satusehatIhsNumber}'
                                    : 'Belum Sinkron SATUSEHAT'),
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: patient.isSatuSehatLive
                                  ? const Color(0xFF00695C)
                                  : (patient.isSatuSehatConnected
                                      ? const Color(0xFFB45309)
                                      : const Color(0xFF757575)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFFCE4EC)),
          const SizedBox(height: 8),

          // Action buttons for each patient
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              // Cek SATUSEHAT (GET /Patient)
              OutlinedButton.icon(
                onPressed: () => AdminSatuSehatCheckSheet.show(context, patient),
                icon: const Icon(Icons.health_and_safety_outlined,
                    size: 15, color: Color(0xFF00695C)),
                label: Text(
                  'Cek SATUSEHAT',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF00695C),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  side: const BorderSide(color: Color(0xFF00897B)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // Reset Password Button
              TextButton.icon(
                onPressed: () async {
                  try {
                    await AuthService.instance.sendPasswordResetEmail(patient.email);
                    // Catat ke log admin
                    AdminActivityService.instance.logResetSandi(
                      email: patient.email,
                      fullName: patient.fullName,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: const Color(0xFFD81B60),
                          content: Text('Link reset password dikirim ke ${patient.email}'),
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Gagal mengirim link: $e')),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.lock_reset_rounded, size: 16, color: Color(0xFFD81B60)),
                label: Text(
                  'Reset Sandi',
                  style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFFD81B60)),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              ),

              // Tombol Hapus Akun
              OutlinedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(
                        'Hapus Akun?',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                      ),
                      content: Text(
                        'Akun ${patient.fullName} akan dihapus secara permanen dari sistem. Tindakan ini tidak dapat dibatalkan.',
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                          ),
                          child: const Text('Hapus', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    try {
                      await UserRepository.instance.deletePatient(patient);
                      // Audit Trail: Catat akun pasien dihapus permanen
                      AdminActivityService.instance.logHapusAkun(
                        fullName: patient.fullName,
                        role: 'Pasien',
                        email: patient.email,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.red.shade700,
                            content: Text('Akun ${patient.fullName} berhasil dihapus.'),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gagal menghapus akun: $e')),
                        );
                      }
                    }
                  }
                },
                icon: Icon(
                  Icons.delete_forever_rounded,
                  size: 15,
                  color: Colors.red.shade700,
                ),
                label: Text(
                  'Hapus Akun',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.red.shade700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.red.shade200),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// =========================================================================
/// 2. KOMPONEN KELOLA ARTIKEL EDUKASI DENGAN ISI REAL & INTERAKTIF
/// =========================================================================

// AdminArticle sekarang menggunakan AdminArticleModel dari article_service.dart
// yang disimpan ke Firestore secara real-time.

class _KelolaArtikelModalContent extends StatefulWidget {
  const _KelolaArtikelModalContent();

  @override
  State<_KelolaArtikelModalContent> createState() => _KelolaArtikelModalContentState();
}

class _KelolaArtikelModalContentState extends State<_KelolaArtikelModalContent> {
  String _contentFilter = 'all'; // 'all' | 'article' | 'video'

  void _showTambahArtikelForm() => _showArticleForm(initialIsVideo: false);
  void _showTambahVideoForm() => _showArticleForm(initialIsVideo: true);

  void _showArticleForm({
    AdminArticleModel? articleToEdit,
    bool initialIsVideo = false,
  }) {
    final isEditing = articleToEdit != null;
    final bool isVideoMode = articleToEdit?.isVideo ?? initialIsVideo;

    final urlCtrl = TextEditingController(
      text: isVideoMode ? '' : (articleToEdit?.sourceUrl ?? ''),
    );
    final youtubeUrlCtrl = TextEditingController(
      text: isVideoMode
          ? (articleToEdit?.youtubeUrl.isNotEmpty == true
              ? articleToEdit!.youtubeUrl
              : (articleToEdit?.sourceUrl ?? ''))
          : '',
    );
    String detectedVideoId = articleToEdit?.youtubeVideoId ?? '';

    final initialImg = (articleToEdit?.effectiveImageUrl ?? '').trim();
    final imageUrlCtrl = TextEditingController(
      text: initialImg.startsWith('http') ? initialImg : '',
    );
    final sourceNameCtrl = TextEditingController(text: articleToEdit?.sourceName ?? '');
    final authorCtrl = TextEditingController(text: articleToEdit?.author ?? '');
    final publishedDateCtrl = TextEditingController(text: articleToEdit?.publishedDate ?? '');
    final titleCtrl = TextEditingController(text: articleToEdit?.title ?? '');
    final subtitleCtrl = TextEditingController(text: articleToEdit?.subtitle ?? '');
    final contentCtrl = TextEditingController(text: articleToEdit?.content ?? '');
    bool isFetchingUrl = false;
    bool hasAttemptedImageFetch = false;
    bool imageFetchFailed = false;
    Timer? urlDebounceTimer;
    String lastAutoFetchedUrl = '';
    String selectedCategory = articleToEdit?.category ?? 'Pola Makan';

    const categories = [
      'Pola Makan',
      'Olahraga',
      'Pengobatan',
      'Gaya Hidup',
      'Psikologi',
      'Pencegahan',
      'Umum',
    ];
    if (!categories.contains(selectedCategory)) {
      selectedCategory = 'Pola Makan';
    }

    Future<void> handleFetchYoutube(
      BuildContext ctx,
      void Function(VoidCallback) setModalState, {
      bool showToast = true,
    }) async {
      final raw = youtubeUrlCtrl.text.trim();
      final vid = ArticleService.extractYoutubeVideoId(raw);
      if (vid == null || vid.isEmpty) {
        if (showToast && ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              content: Text(
                'Link YouTube tidak valid. Contoh: https://youtu.be/... atau https://www.youtube.com/watch?v=...',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
        return;
      }

      urlDebounceTimer?.cancel();
      lastAutoFetchedUrl = raw;
      setModalState(() {
        isFetchingUrl = true;
        detectedVideoId = vid;
      });

      final meta = await ArticleService.instance.fetchYoutubeMetadata(raw);
      if (!ctx.mounted) return;
      setModalState(() => isFetchingUrl = false);

      if (meta != null) {
        hasAttemptedImageFetch = true;
        imageFetchFailed = false;
        detectedVideoId = vid;
        if (meta.title.isNotEmpty) titleCtrl.text = meta.title;
        if (meta.author.isNotEmpty) authorCtrl.text = meta.author;
        if (meta.sourceName.isNotEmpty) sourceNameCtrl.text = meta.sourceName;
        if (subtitleCtrl.text.trim().isEmpty && meta.summary.isNotEmpty) {
          subtitleCtrl.text = meta.summary;
        }
        imageUrlCtrl.text = meta.imageUrl;
        setModalState(() {});

        if (showToast && ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              content: Text(
                'Berhasil mengambil data & thumbnail video YouTube!',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
              backgroundColor: const Color(0xFF2E7D32),
            ),
          );
        }
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.92,
              minChildSize: 0.6,
              maxChildSize: 0.96,
              builder: (_, sc) => Column(
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 4),
                      width: 40, height: 4,
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isVideoMode ? const Color(0xFFFFEBEE) : const Color(0xFFFCE4EC),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isVideoMode
                                ? Icons.smart_display_rounded
                                : (isEditing ? Icons.edit_note_rounded : Icons.add_circle_rounded),
                            color: isVideoMode ? const Color(0xFFE53935) : const Color(0xFFD81B60),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isVideoMode
                                    ? (isEditing ? 'Edit Video YouTube' : 'Tambah Video YouTube')
                                    : (isEditing ? 'Edit Artikel Edukasi' : 'Tambah Artikel Baru'),
                                style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                isVideoMode
                                    ? 'Video akan diputar langsung di dalam aplikasi D-Care'
                                    : (isEditing
                                        ? 'Perubahan otomatis tersinkronisasi real-time ke pasien'
                                        : 'Artikel baru akan langsung tampil ke seluruh pengguna'),
                                style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF757575)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx), padding: EdgeInsets.zero),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF8BBD0)),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: sc,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── FITUR IMPOR OTOMATIS: YOUTUBE ATAU WEBSITE ──
                          if (isVideoMode) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF5F6),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFEF9A9A), width: 1.2),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2)),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.smart_display_rounded, size: 22, color: Color(0xFFE53935)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Tempel Link Video YouTube',
                                          style: GoogleFonts.poppins(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFFC62828),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Tempel link YouTube (youtube.com/watch?v=..., youtu.be/..., atau Shorts). Judul, channel, dan thumbnail akan terisi otomatis & diputar langsung di D-Care.',
                                    style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF616161), height: 1.35),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: youtubeUrlCtrl,
                                          style: GoogleFonts.poppins(fontSize: 12),
                                          onChanged: (val) {
                                            final trimmed = val.trim();
                                            urlDebounceTimer?.cancel();
                                            final vid = ArticleService.extractYoutubeVideoId(trimmed);
                                            if (vid != null &&
                                                trimmed != lastAutoFetchedUrl &&
                                                !isFetchingUrl) {
                                              urlDebounceTimer = Timer(
                                                const Duration(milliseconds: 550),
                                                () => handleFetchYoutube(ctx, setModalState, showToast: false),
                                              );
                                            }
                                          },
                                          decoration: InputDecoration(
                                            hintText: 'https://youtu.be/... atau youtube.com/watch?v=...',
                                            hintStyle: GoogleFonts.poppins(fontSize: 11, color: Colors.grey.shade400),
                                            filled: true,
                                            fillColor: Colors.white,
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFEF9A9A))),
                                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFEF9A9A))),
                                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE53935), width: 1.5)),
                                            prefixIcon: const Icon(Icons.play_circle_outline_rounded, size: 19, color: Color(0xFFE53935)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        onPressed: isFetchingUrl
                                            ? null
                                            : () => handleFetchYoutube(ctx, setModalState, showToast: true),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFFE53935),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                                        ),
                                        child: isFetchingUrl
                                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                            : Text('Ambil Video', style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white)),
                                      ),
                                    ],
                                  ),
                                  if (detectedVideoId.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      width: double.infinity,
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            'Preview Thumbnail YouTube:',
                                            style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFFC62828),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE8F5E9),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              'In-App Ready • $detectedVideoId',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.poppins(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: const Color(0xFF2E7D32),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      height: 155,
                                      width: double.infinity,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          buildArticleThumbnailWidget(
                                            imageUrl: imageUrlCtrl.text.trim().isNotEmpty
                                                ? imageUrlCtrl.text.trim()
                                                : ArticleService.youtubeThumbnailUrl(detectedVideoId),
                                            height: 155,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          Container(
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.25),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                          Center(
                                            child: Container(
                                              width: 48,
                                              height: 48,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFE53935).withValues(alpha: 0.92),
                                                shape: BoxShape.circle,
                                                border: Border.all(color: Colors.white, width: 2),
                                              ),
                                              child: const Icon(
                                                Icons.play_arrow_rounded,
                                                color: Colors.white,
                                                size: 30,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFCF8F9),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFF8BBD0), width: 1.2),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2)),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.auto_awesome_rounded, size: 20, color: Color(0xFFD81B60)),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Impor Otomatis dari URL Website',
                                        style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFFD81B60)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Masukkan link artikel (Kemenkes, Alodokter, Halodoc, dll.). Sistem akan menarik judul, gambar, dan ringkasan secara otomatis.',
                                    style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF616161), height: 1.35),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: urlCtrl,
                                          style: GoogleFonts.poppins(fontSize: 12),
                                          onChanged: (val) {
                                            final trimmed = val.trim();
                                            urlDebounceTimer?.cancel();
                                            if ((trimmed.startsWith('http://') || trimmed.startsWith('https://')) &&
                                                trimmed.length > 15 &&
                                                trimmed != lastAutoFetchedUrl &&
                                                !isFetchingUrl) {
                                              urlDebounceTimer = Timer(const Duration(milliseconds: 650), () async {
                                                if (!ctx.mounted || isFetchingUrl) return;
                                                lastAutoFetchedUrl = trimmed;
                                                setModalState(() => isFetchingUrl = true);
                                                final meta = await ArticleService.instance.fetchMetadataFromUrl(trimmed);
                                                if (!ctx.mounted) return;
                                                setModalState(() => isFetchingUrl = false);
                                                if (meta != null) {
                                                  hasAttemptedImageFetch = true;
                                                  if (meta.title.isNotEmpty) titleCtrl.text = meta.title;
                                                  if (meta.summary.isNotEmpty) subtitleCtrl.text = meta.summary;
                                                  if (meta.sourceName.isNotEmpty) sourceNameCtrl.text = meta.sourceName;
                                                  if (meta.author.isNotEmpty) authorCtrl.text = meta.author;
                                                  if (meta.publishedDate.isNotEmpty) publishedDateCtrl.text = meta.publishedDate;
                                                  if (meta.content.isNotEmpty) contentCtrl.text = meta.content;
                                                  final fetchedImg = meta.imageUrl.trim();
                                                  if (fetchedImg.startsWith('http://') || fetchedImg.startsWith('https://')) {
                                                    imageUrlCtrl.text = fetchedImg;
                                                    imageFetchFailed = false;
                                                  } else {
                                                    imageUrlCtrl.text = '';
                                                    imageFetchFailed = true;
                                                  }
                                                  setModalState(() {});
                                                }
                                              });
                                            }
                                          },
                                          decoration: InputDecoration(
                                            hintText: 'https://keslan.kemkes.go.id/...',
                                            hintStyle: GoogleFonts.poppins(fontSize: 11, color: Colors.grey.shade400),
                                            filled: true,
                                            fillColor: Colors.white,
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFF8BBD0))),
                                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFF8BBD0))),
                                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD81B60), width: 1.5)),
                                            prefixIcon: const Icon(Icons.link_rounded, size: 18, color: Color(0xFFD81B60)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        onPressed: isFetchingUrl
                                            ? null
                                            : () async {
                                                final raw = urlCtrl.text.trim();
                                                if (raw.isEmpty) {
                                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                                    SnackBar(content: Text('Masukkan URL website terlebih dahulu', style: GoogleFonts.poppins(fontSize: 12))),
                                                  );
                                                  return;
                                                }
                                                urlDebounceTimer?.cancel();
                                                lastAutoFetchedUrl = raw;
                                                setModalState(() => isFetchingUrl = true);
                                                final meta = await ArticleService.instance.fetchMetadataFromUrl(raw);
                                                setModalState(() => isFetchingUrl = false);

                                                if (meta != null) {
                                                  hasAttemptedImageFetch = true;
                                                  if (meta.title.isNotEmpty) titleCtrl.text = meta.title;
                                                  if (meta.summary.isNotEmpty) subtitleCtrl.text = meta.summary;
                                                  if (meta.sourceName.isNotEmpty) sourceNameCtrl.text = meta.sourceName;
                                                  if (meta.author.isNotEmpty) authorCtrl.text = meta.author;
                                                  if (meta.publishedDate.isNotEmpty) publishedDateCtrl.text = meta.publishedDate;
                                                  if (meta.content.isNotEmpty) contentCtrl.text = meta.content;

                                                  final fetchedImg = meta.imageUrl.trim();
                                                  if (fetchedImg.startsWith('http://') || fetchedImg.startsWith('https://')) {
                                                    imageUrlCtrl.text = fetchedImg;
                                                    imageFetchFailed = false;
                                                  } else {
                                                    imageUrlCtrl.text = '';
                                                    imageFetchFailed = true;
                                                  }
                                                  setModalState(() {});

                                                  if (ctx.mounted) {
                                                    if (imageFetchFailed) {
                                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            'Gambar artikel tidak berhasil diambil',
                                                            style: GoogleFonts.poppins(fontSize: 12),
                                                          ),
                                                          backgroundColor: Colors.red.shade700,
                                                        ),
                                                      );
                                                    } else {
                                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            'Berhasil mengambil judul, ringkasan, sumber, dan gambar asli dari ${meta.sourceName.isNotEmpty ? meta.sourceName : "Website"}!',
                                                            style: GoogleFonts.poppins(fontSize: 12),
                                                          ),
                                                          backgroundColor: const Color(0xFF2E7D32),
                                                        ),
                                                      );
                                                    }
                                                  }
                                                } else {
                                                  hasAttemptedImageFetch = true;
                                                  imageFetchFailed = true;
                                                  imageUrlCtrl.text = '';
                                                  setModalState(() {});
                                                  if (ctx.mounted) {
                                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          'Gambar artikel tidak berhasil diambil',
                                                          style: GoogleFonts.poppins(fontSize: 12),
                                                        ),
                                                        backgroundColor: Colors.red.shade700,
                                                      ),
                                                    );
                                                  }
                                                }
                                              },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFFD81B60),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                        ),
                                        child: isFetchingUrl
                                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                            : Text('Ambil Data', style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white)),
                                      ),
                                    ],
                                  ),
                                  if (imageUrlCtrl.text.trim().isNotEmpty || (hasAttemptedImageFetch && imageFetchFailed)) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Preview Gambar Thumbnail:',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFFD81B60),
                                          ),
                                        ),
                                        if (imageUrlCtrl.text.trim().startsWith('http'))
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              'Gambar Asli Website',
                                              style: GoogleFonts.poppins(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: const Color(0xFF2E7D32),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    buildArticleThumbnailWidget(
                                      imageUrl: imageUrlCtrl.text.trim(),
                                      height: 140,
                                      borderRadius: BorderRadius.circular(10),
                                      showErrorMessage: true,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),

                          _formLabel('Kategori'),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFCF8F9), borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF8BBD0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedCategory, isExpanded: true,
                                style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF1F1F1F)),
                                items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                                onChanged: (v) => setModalState(() => selectedCategory = v!),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _formLabel(isVideoMode ? 'Judul Video YouTube' : 'Judul Artikel'),
                          const SizedBox(height: 6),
                          _formField(
                            titleCtrl,
                            isVideoMode
                                ? 'Terisi otomatis dari link YouTube (bisa diedit)...'
                                : 'Contoh: Cara Mengontrol Gula Darah...',
                          ),
                          const SizedBox(height: 14),
                          _formLabel(isVideoMode ? 'Ringkasan Singkat Video' : 'Subjudul / Ringkasan Singkat'),
                          const SizedBox(height: 6),
                          _formField(
                            subtitleCtrl,
                            isVideoMode
                                ? 'Deskripsi singkat manfaat video edukasi ini...'
                                : 'Rangkuman singkat isi artikel...',
                            maxLines: 2,
                          ),
                          const SizedBox(height: 14),
                          if (isVideoMode) ...[
                            _formLabel('Nama Channel YouTube (Terisi Otomatis)'),
                            const SizedBox(height: 6),
                            _formField(authorCtrl, 'Contoh: Kemenkes RI / RSUP Dr. Sardjito'),
                            const SizedBox(height: 14),
                            _formLabel('Catatan / Poin Edukasi Video (Opsional)'),
                            const SizedBox(height: 6),
                            _formField(
                              contentCtrl,
                              'Tulis poin penting yang perlu diperhatikan pasien saat menonton video...',
                              maxLines: 4,
                            ),
                          ] else ...[
                            _formLabel('Nama Sumber / Portal Media'),
                            const SizedBox(height: 6),
                            _formField(sourceNameCtrl, 'Terisi otomatis dari website sumber...'),
                            const SizedBox(height: 14),
                            _formLabel('Nama Penulis Artikel (Opsional)'),
                            const SizedBox(height: 6),
                            _formField(authorCtrl, 'Terisi otomatis jika tersedia di artikel sumber...'),
                            const SizedBox(height: 14),
                            _formLabel('Tanggal Publikasi (Opsional)'),
                            const SizedBox(height: 6),
                            _formField(publishedDateCtrl, 'Terisi otomatis jika tersedia di artikel sumber...'),
                            const SizedBox(height: 14),
                            _formLabel('URL Gambar Thumbnail (Terisi Otomatis)'),
                            const SizedBox(height: 6),
                            TextField(
                              controller: imageUrlCtrl,
                              readOnly: true,
                              style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF616161)),
                              decoration: InputDecoration(
                                hintText: 'Terisi otomatis saat klik Ambil Data',
                                filled: true,
                                fillColor: const Color(0xFFF5F0F2),
                                prefixIcon: const Icon(Icons.image_rounded, size: 18, color: Color(0xFFD81B60)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(color: Color(0xFFF8BBD0)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(color: Color(0xFFF8BBD0)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            _formLabel('Isi Artikel'),
                            const SizedBox(height: 6),
                            _formField(contentCtrl, 'Tulis isi artikel di sini...', maxLines: 8),
                          ],
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                if (isVideoMode) {
                                  final rawYt = youtubeUrlCtrl.text.trim();
                                  final vid = ArticleService.extractYoutubeVideoId(rawYt);
                                  if (vid == null || vid.isEmpty) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Masukkan link YouTube yang valid terlebih dahulu.',
                                          style: GoogleFonts.poppins(fontSize: 12),
                                        ),
                                        backgroundColor: Colors.red.shade700,
                                      ),
                                    );
                                    return;
                                  }
                                  if (titleCtrl.text.trim().isEmpty) {
                                    final autoMeta = await ArticleService.instance.fetchYoutubeMetadata(rawYt);
                                    if (autoMeta != null && autoMeta.title.isNotEmpty) {
                                      titleCtrl.text = autoMeta.title;
                                      if (authorCtrl.text.trim().isEmpty) {
                                        authorCtrl.text = autoMeta.author;
                                      }
                                    }
                                  }
                                  if (titleCtrl.text.trim().isEmpty) {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Judul video wajib diisi.',
                                            style: GoogleFonts.poppins(fontSize: 12),
                                          ),
                                          backgroundColor: Colors.red.shade700,
                                        ),
                                      );
                                    }
                                    return;
                                  }

                                  final canonicalYtUrl = 'https://www.youtube.com/watch?v=$vid';
                                  final thumbUrl = ArticleService.youtubeThumbnailUrl(vid);
                                  final channelName = authorCtrl.text.trim();
                                  final srcName = channelName.isNotEmpty ? 'YouTube • $channelName' : 'YouTube';

                                  try {
                                    if (isEditing) {
                                      final updatedVideo = articleToEdit.copyWith(
                                        category: selectedCategory,
                                        title: titleCtrl.text.trim(),
                                        subtitle: subtitleCtrl.text.trim(),
                                        content: contentCtrl.text.trim(),
                                        readTime: '',
                                        reviewer: '',
                                        sourceUrl: canonicalYtUrl,
                                        imageUrl: thumbUrl,
                                        sourceName: srcName,
                                        author: channelName,
                                        contentType: 'video',
                                        youtubeUrl: canonicalYtUrl,
                                        youtubeVideoId: vid,
                                        updatedAt: DateTime.now(),
                                      );
                                      await ArticleService.instance.updateArticle(updatedVideo);
                                      AdminActivityService.instance.logUbahArtikel(
                                        title: '[Video YT] ${updatedVideo.title}',
                                        reviewer: 'Admin D-Care',
                                      );
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Video YouTube "${updatedVideo.title}" berhasil diperbarui!',
                                              style: GoogleFonts.poppins(fontSize: 12),
                                            ),
                                            backgroundColor: const Color(0xFF2E7D32),
                                          ),
                                        );
                                      }
                                    } else {
                                      final newVideo = AdminArticleModel(
                                        id: '',
                                        category: selectedCategory,
                                        title: titleCtrl.text.trim(),
                                        subtitle: subtitleCtrl.text.trim(),
                                        content: contentCtrl.text.trim(),
                                        readTime: '',
                                        reviewer: '',
                                        sourceUrl: canonicalYtUrl,
                                        imageUrl: thumbUrl,
                                        sourceName: srcName,
                                        author: channelName,
                                        contentType: 'video',
                                        youtubeUrl: canonicalYtUrl,
                                        youtubeVideoId: vid,
                                        createdAt: DateTime.now(),
                                      );
                                      await ArticleService.instance.addArticle(newVideo);
                                      AdminActivityService.instance.logArtikelBaru(
                                        title: '[Video YT] ${newVideo.title}',
                                        reviewer: 'Admin D-Care',
                                      );
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Video YouTube "${newVideo.title}" berhasil ditambahkan & langsung tampil di pasien!',
                                              style: GoogleFonts.poppins(fontSize: 12),
                                            ),
                                            backgroundColor: const Color(0xFF2E7D32),
                                          ),
                                        );
                                      }
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Gagal menyimpan video: $e', style: GoogleFonts.poppins(fontSize: 12)),
                                          backgroundColor: Colors.red.shade700,
                                        ),
                                      );
                                    }
                                  }
                                  return;
                                }

                                // ── SIMPAN ARTIKEL WEBSITE ──
                                if (titleCtrl.text.trim().isEmpty || contentCtrl.text.trim().isEmpty) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text('Judul dan isi artikel wajib diisi.', style: GoogleFonts.poppins(fontSize: 12)), backgroundColor: Colors.red.shade700),
                                  );
                                  return;
                                }

                                if (imageUrlCtrl.text.trim().isEmpty && urlCtrl.text.trim().isNotEmpty) {
                                  final autoMeta = await ArticleService.instance.fetchMetadataFromUrl(urlCtrl.text.trim());
                                  if (autoMeta != null && autoMeta.imageUrl.trim().startsWith('http')) {
                                    imageUrlCtrl.text = autoMeta.imageUrl.trim();
                                    if (sourceNameCtrl.text.trim().isEmpty && autoMeta.sourceName.isNotEmpty) {
                                      sourceNameCtrl.text = autoMeta.sourceName;
                                    }
                                  }
                                }

                                try {
                                  if (isEditing) {
                                    final updatedArticle = articleToEdit.copyWith(
                                      category: selectedCategory,
                                      title: titleCtrl.text.trim(),
                                      subtitle: subtitleCtrl.text.trim(),
                                      content: contentCtrl.text.trim(),
                                      readTime: '',
                                      reviewer: '',
                                      sourceUrl: urlCtrl.text.trim(),
                                      imageUrl: imageUrlCtrl.text.trim(),
                                      sourceName: sourceNameCtrl.text.trim(),
                                      author: authorCtrl.text.trim(),
                                      publishedDate: publishedDateCtrl.text.trim(),
                                      contentType: 'article',
                                      youtubeUrl: '',
                                      youtubeVideoId: '',
                                      updatedAt: DateTime.now(),
                                    );
                                    await ArticleService.instance.updateArticle(updatedArticle);
                                    AdminActivityService.instance.logUbahArtikel(
                                      title: updatedArticle.title,
                                      reviewer: 'Admin D-Care',
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Artikel "${updatedArticle.title}" berhasil diperbarui secara real-time!', style: GoogleFonts.poppins(fontSize: 12)),
                                          backgroundColor: const Color(0xFF2E7D32),
                                        ),
                                      );
                                    }
                                  } else {
                                    final newArticle = AdminArticleModel(
                                      id: '',
                                      category: selectedCategory,
                                      title: titleCtrl.text.trim(),
                                      subtitle: subtitleCtrl.text.trim(),
                                      content: contentCtrl.text.trim(),
                                      readTime: '',
                                      reviewer: '',
                                      sourceUrl: urlCtrl.text.trim(),
                                      imageUrl: imageUrlCtrl.text.trim(),
                                      sourceName: sourceNameCtrl.text.trim(),
                                      author: authorCtrl.text.trim(),
                                      publishedDate: publishedDateCtrl.text.trim(),
                                      contentType: 'article',
                                      createdAt: DateTime.now(),
                                    );
                                    await ArticleService.instance.addArticle(newArticle);
                                    AdminActivityService.instance.logArtikelBaru(
                                      title: newArticle.title,
                                      reviewer: 'Admin D-Care',
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Artikel "${newArticle.title}" berhasil ditambahkan & terhubung ke pengguna!', style: GoogleFonts.poppins(fontSize: 12)),
                                          backgroundColor: const Color(0xFF2E7D32),
                                        ),
                                      );
                                    }
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Gagal menyimpan: $e', style: GoogleFonts.poppins(fontSize: 12)), backgroundColor: Colors.red.shade700),
                                    );
                                  }
                                }
                              },
                              icon: Icon(
                                isVideoMode ? Icons.smart_display_rounded : Icons.save_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                              label: Text(
                                isVideoMode
                                    ? (isEditing ? 'Simpan Perubahan Video' : 'Simpan Video YouTube')
                                    : (isEditing ? 'Simpan Perubahan' : 'Simpan Artikel'),
                                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isVideoMode ? const Color(0xFFE53935) : const Color(0xFFD81B60),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        },
      ),
    );
  }

  Widget _formLabel(String text) => Text(text, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF1F1F1F)));

  Widget _formField(TextEditingController ctrl, String hint, {int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      style: GoogleFonts.poppins(fontSize: 13),
      maxLines: maxLines,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.poppins(fontSize: 13, color: Colors.grey),
        filled: true, fillColor: const Color(0xFFFCF8F9),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF8BBD0))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF8BBD0))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD81B60), width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }

  void _confirmDelete(AdminArticleModel article) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Hapus Artikel?', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        content: Text('Artikel "${article.title}" akan dihapus secara permanen.', style: GoogleFonts.poppins(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Batal', style: GoogleFonts.poppins(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ArticleService.instance.deleteArticle(article.id);
                // Audit Trail: Catat artikel edukasi dihapus
                AdminActivityService.instance.logHapusArtikel(
                  title: article.title,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Artikel dihapus.', style: GoogleFonts.poppins(fontSize: 12)), backgroundColor: const Color(0xFF2E7D32)),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Gagal menghapus: $e', style: GoogleFonts.poppins(fontSize: 12)), backgroundColor: Colors.red.shade700),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text('Hapus', style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteBuiltin(EducationArticle article) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Hapus Artikel Bawaan?', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        content: Text('Artikel "${article.title}" akan dihapus dari aplikasi.', style: GoogleFonts.poppins(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Batal', style: GoogleFonts.poppins(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ArticleService.instance.deleteBuiltinArticle(article.id);
                AdminActivityService.instance.logHapusArtikel(
                  title: article.title,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Artikel "${article.title}" dihapus.', style: GoogleFonts.poppins(fontSize: 12)), backgroundColor: const Color(0xFF2E7D32)),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Gagal menghapus: $e', style: GoogleFonts.poppins(fontSize: 12)), backgroundColor: Colors.red.shade700),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text('Hapus', style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AdminArticleModel>>(
      stream: ArticleService.instance.streamArticles(),
      builder: (context, snapshot) {
        final adminArticles = snapshot.data ?? [];
        return StreamBuilder<Set<String>>(
          stream: ArticleService.instance.streamDeletedBuiltinIds(),
          builder: (context, deletedSnap) {
            final deletedBuiltinIds = deletedSnap.data ?? <String>{};
            final visibleBuiltinArticles = educationalArticles
                .where((a) => !deletedBuiltinIds.contains(a.id))
                .toList();
            final totalArticles = visibleBuiltinArticles.length + adminArticles.length;
            return _buildContent(context, adminArticles, visibleBuiltinArticles, totalArticles);
          },
        );
      },
    );
  }

  Widget _buildFilterChip(String value, String label, IconData icon) {
    final isSelected = _contentFilter == value;
    final activeColor = value == 'video' ? const Color(0xFFE53935) : const Color(0xFFD81B60);
    return GestureDetector(
      onTap: () => setState(() => _contentFilter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : const Color(0xFFFCF8F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? activeColor : const Color(0xFFF8BBD0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isSelected ? Colors.white : activeColor),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF424242),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<AdminArticleModel> adminArticles,
    List<EducationArticle> visibleBuiltinArticles,
    int totalArticles,
  ) {
    final adminVideos = adminArticles.where((a) => a.isVideo).toList();
    final adminTextArticles = adminArticles.where((a) => !a.isVideo).toList();
    final filteredAdmin = _contentFilter == 'video'
        ? adminVideos
        : (_contentFilter == 'article' ? adminTextArticles : adminArticles);
    final showBuiltin = _contentFilter != 'video' && visibleBuiltinArticles.isNotEmpty;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (_, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle bar
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40, height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              // Modal Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFFFCE4EC), borderRadius: BorderRadius.circular(10)),
                      child: const _ArticlesOutlineIcon(color: Color(0xFFD81B60), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Kelola Edukasi D-Care', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700, color: const Color(0xFF1F1F1F))),
                          Text(
                            '${visibleBuiltinArticles.length + adminTextArticles.length} artikel • ${adminVideos.length} video YouTube',
                            style: GoogleFonts.poppins(fontSize: 11.5, color: const Color(0xFF757575)),
                          ),
                        ],
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ),
              // Tombol Tambah Artikel & Tambah Video YouTube + Filter Chips
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _showTambahArtikelForm,
                            icon: const Icon(Icons.post_add_rounded, size: 17, color: Colors.white),
                            label: Text(
                              'Tambah Artikel',
                              style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD81B60),
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _showTambahVideoForm,
                            icon: const Icon(Icons.smart_display_rounded, size: 18, color: Colors.white),
                            label: Text(
                              'Tambah Video YT',
                              style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE53935),
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildFilterChip('all', 'Semua ($totalArticles)', Icons.grid_view_rounded),
                          const SizedBox(width: 8),
                          _buildFilterChip('video', 'Video YouTube (${adminVideos.length})', Icons.smart_display_rounded),
                          const SizedBox(width: 8),
                          _buildFilterChip('article', 'Artikel (${visibleBuiltinArticles.length + adminTextArticles.length})', Icons.article_rounded),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFF8BBD0)),
              // Daftar Konten Edukasi
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  children: [
                    // Empty state khusus filter Video YouTube jika belum ada
                    if (_contentFilter == 'video' && adminVideos.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF5F6),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFEF9A9A)),
                        ),
                        child: Column(
                          children: [
                            const Icon(Icons.smart_display_rounded, size: 44, color: Color(0xFFE53935)),
                            const SizedBox(height: 10),
                            Text(
                              'Belum Ada Video YouTube',
                              style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w700, color: const Color(0xFF1F1F1F)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tambahkan link video YouTube edukasi diabetes agar pasien bisa menonton langsung di dalam aplikasi D-Care.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF616161), height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              onPressed: _showTambahVideoForm,
                              icon: const Icon(Icons.add_rounded, size: 17, color: Colors.white),
                              label: Text('Tambah Video Pertama', style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE53935),
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Konten buatan admin dari Firestore (Artikel & Video YouTube)
                    if (filteredAdmin.isNotEmpty) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (_contentFilter == 'video' ? const Color(0xFFE53935) : const Color(0xFFD81B60)).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _contentFilter == 'video'
                                  ? 'Video YouTube Admin'
                                  : (_contentFilter == 'article' ? 'Artikel Admin' : 'Konten Admin'),
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _contentFilter == 'video' ? const Color(0xFFE53935) : const Color(0xFFD81B60),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('${filteredAdmin.length} item', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF9E9E9E))),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...filteredAdmin.map((article) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildAdminArticleCard(article),
                      )),
                      if (showBuiltin) ...[
                        const SizedBox(height: 8),
                        const Divider(color: Color(0xFFF8BBD0)),
                        const SizedBox(height: 8),
                      ],
                    ],
                    // Label artikel bawaan
                    if (showBuiltin) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: const Color(0xFF757575).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                            child: Text('Artikel Bawaan', style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF757575))),
                          ),
                          const SizedBox(width: 8),
                          Text('${visibleBuiltinArticles.length} artikel', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF9E9E9E))),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...visibleBuiltinArticles.map((article) => Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _buildArticleItemCard(context, article),
                      )),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Card artikel / video YouTube buatan admin dari Firestore (bisa ditonton/dibaca, diedit, dihapus)
  Widget _buildAdminArticleCard(AdminArticleModel article) {
    final isVideo = article.isVideo;
    final thumbUrl = article.effectiveImageUrl;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (isVideo ? const Color(0xFFE53935) : const Color(0xFFD81B60)).withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD81B60).withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showArticleForm(articleToEdit: article),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (isVideo)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE53935),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.smart_display_rounded, size: 11, color: Colors.white),
                                  const SizedBox(width: 3),
                                  Text(
                                    'Video YT',
                                    style: GoogleFonts.poppins(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD81B60).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              article.category,
                              style: GoogleFonts.poppins(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFD81B60),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 5.5,
                                  height: 5.5,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF2E7D32),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Live',
                                  style: GoogleFonts.poppins(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF2E7D32),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Tombol Pratinjau Baca / Tonton langsung di dalam D-Care
                    InkWell(
                      onTap: () => showAdminArticleDetailSheet(context, article),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: isVideo ? const Color(0xFFFFEBEE) : const Color(0xFFFCF8F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isVideo ? const Color(0xFFEF9A9A) : const Color(0xFFF8BBD0),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isVideo ? Icons.play_circle_filled_rounded : Icons.menu_book_rounded,
                              size: 13,
                              color: isVideo ? const Color(0xFFE53935) : const Color(0xFFD81B60),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              isVideo ? 'Tonton' : 'Baca',
                              style: GoogleFonts.poppins(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isVideo ? const Color(0xFFC62828) : const Color(0xFFD81B60),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    // Tombol Edit Real-Time
                    InkWell(
                      onTap: () => _showArticleForm(articleToEdit: article),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFCE4EC),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.edit_rounded, size: 13, color: Color(0xFFD81B60)),
                            const SizedBox(width: 3),
                            Text(
                              'Edit',
                              style: GoogleFonts.poppins(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFD81B60),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    // Tombol Hapus
                    InkWell(
                      onTap: () => _confirmDelete(article),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(4.5),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.delete_outline_rounded, size: 15, color: Colors.red.shade700),
                      ),
                    ),
                  ],
                ),
                if (thumbUrl.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  if (isVideo)
                    GestureDetector(
                      onTap: () => showAdminArticleDetailSheet(context, article),
                      child: SizedBox(
                        height: 145,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            buildArticleThumbnailWidget(
                              imageUrl: thumbUrl,
                              height: 145,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            Center(
                              child: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE53935).withValues(alpha: 0.92),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    buildArticleThumbnailWidget(
                      imageUrl: thumbUrl,
                      height: 125,
                      borderRadius: BorderRadius.circular(10),
                    ),
                ],
                const SizedBox(height: 8),
                Text(
                  article.title,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1F1F1F),
                    height: 1.3,
                  ),
                ),
                if (article.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    article.subtitle,
                    style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF616161), height: 1.35),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (article.sourceName.isNotEmpty || (isVideo && article.author.isNotEmpty)) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        isVideo ? Icons.ondemand_video_rounded : Icons.language_rounded,
                        size: 13,
                        color: isVideo ? const Color(0xFFE53935) : const Color(0xFFD81B60),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          isVideo
                              ? 'Channel: ${article.author.isNotEmpty ? article.author : article.sourceName}'
                              : 'Sumber: ${article.sourceName}',
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: isVideo ? const Color(0xFFC62828) : const Color(0xFFD81B60),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (article.content.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    article.content,
                    style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF757575), height: 1.4),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Card artikel statis bawaan (tidak bisa dihapus)
  Widget _buildArticleItemCard(BuildContext context, EducationArticle article) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF8BBD0).withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD81B60).withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image Banner
          if (article.imagePath != null)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
              child: Image.asset(
                article.imagePath!,
                width: double.infinity,
                height: 130,
                fit: BoxFit.cover,
                errorBuilder: (ctx, err, stack) => Container(
                  height: 100,
                  color: const Color(0xFFFCE4EC),
                  child: const Center(
                    child: Icon(Icons.image_rounded, size: 36, color: Color(0xFFD81B60)),
                  ),
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category Capsule & Tombol Hapus
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: article.categoryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        article.category,
                        style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: article.categoryColor),
                      ),
                    ),
                    InkWell(
                      onTap: () => _confirmDeleteBuiltin(article),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.delete_outline_rounded, size: 15, color: Colors.red.shade700),
                            const SizedBox(width: 4),
                            Text(
                              'Hapus',
                              style: GoogleFonts.poppins(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.red.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Title
                Text(
                  article.title,
                  style: GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w700, color: const Color(0xFF1F1F1F), height: 1.3),
                ),
                const SizedBox(height: 4),

                // Subtitle
                Text(
                  article.subtitle,
                  style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF616161), height: 1.35),
                ),
                const SizedBox(height: 10),

                // Tombol Buka Detail
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => ArticleDetailScreen(article: article)),
                      );
                    },
                    icon: const Icon(Icons.menu_book_rounded, size: 14, color: Colors.white),
                    label: Text('Buka Detail', style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD81B60),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// =========================================================================
/// 3. KOMPONEN AKTIVITAS TERBARU DENGAN ISI REAL & INTERAKTIF
/// =========================================================================
class _AktivitasTerbaruModalContent extends StatefulWidget {
  final List<AppUser> patients;
  final List<AppUser> doctors;
  final VoidCallback onOpenPengguna;
  final VoidCallback onOpenDokter;
  final VoidCallback onOpenArtikel;
  final VoidCallback onOpenRiskAI;

  const _AktivitasTerbaruModalContent({
    required this.patients,
    required this.doctors,
    required this.onOpenPengguna,
    required this.onOpenDokter,
    required this.onOpenArtikel,
    required this.onOpenRiskAI,
  });

  @override
  State<_AktivitasTerbaruModalContent> createState() => _AktivitasTerbaruModalContentState();
}

class _AktivitasTerbaruModalContentState extends State<_AktivitasTerbaruModalContent> {
  String _selectedCategory = 'Semua';

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle bar
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Modal Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.verified_user_rounded, color: Color(0xFFD81B60), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Audit Trail & Aktivitas Sistem',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1F1F1F),
                            ),
                          ),
                          Text(
                            'Riwayat spesifik keamanan sandi, akun & sistem',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Filter Category Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                child: Row(
                  children: [
                    _buildFilterChip('Semua'),
                    const SizedBox(width: 8),
                    _buildFilterChip('Sandi & Auth'),
                    const SizedBox(width: 8),
                    _buildFilterChip('Akun & Profil'),
                    const SizedBox(width: 8),
                    _buildFilterChip('Artikel Edukasi'),
                    const SizedBox(width: 8),
                    _buildFilterChip('Konsultasi & Cek'),
                  ],
                ),
              ),

              const Divider(height: 1, color: Color(0xFFF8BBD0)),

              // Activity Feed List from Firestore
              Expanded(
                child: StreamBuilder<List<AdminActivityLog>>(
                  stream: AdminActivityService.instance.streamActivities(limit: 100),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: CircularProgressIndicator(color: Color(0xFFD81B60)),
                        ),
                      );
                    }

                    final allLogs = snapshot.data ?? [];
                    final filteredLogs = allLogs.where((log) {
                      if (_selectedCategory == 'Semua') return true;
                      if (_selectedCategory == 'Sandi & Auth') {
                        return log.type == AdminActivityType.resetSandi ||
                            log.type == AdminActivityType.ubahSandi ||
                            log.type == AdminActivityType.login ||
                            log.type == AdminActivityType.logout;
                      }
                      if (_selectedCategory == 'Akun & Profil') {
                        return log.type == AdminActivityType.pasienBaru ||
                            log.type == AdminActivityType.dokterBaru ||
                            log.type == AdminActivityType.adminBaru ||
                            log.type == AdminActivityType.ubahProfil ||
                            log.type == AdminActivityType.statusPengguna ||
                            log.type == AdminActivityType.statusDokter ||
                            log.type == AdminActivityType.hapusAkun;
                      }
                      if (_selectedCategory == 'Artikel Edukasi') {
                        return log.type == AdminActivityType.artikelBaru ||
                            log.type == AdminActivityType.ubahArtikel ||
                            log.type == AdminActivityType.hapusArtikel;
                      }
                      if (_selectedCategory == 'Konsultasi & Cek') {
                        return log.type == AdminActivityType.cekRisiko ||
                            log.type == AdminActivityType.konsultasi;
                      }
                      return true;
                    }).toList();

                    if (filteredLogs.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFCE4EC),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.history_toggle_off_rounded, size: 40, color: Color(0xFFD81B60)),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Belum ada log untuk kategori ini',
                                style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Aktivitas terkait akan tercatat otomatis secara real-time.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(fontSize: 11.5, color: const Color(0xFF757575)),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      itemCount: filteredLogs.length,
                      separatorBuilder: (ctx, i) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final log = filteredLogs[index];
                        return _buildDetailedAuditCard(log);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _selectedCategory == label;
    return InkWell(
      onTap: () => setState(() => _selectedCategory = label),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFD81B60) : const Color(0xFFFCE4EC),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFFD81B60),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailedAuditCard(AdminActivityLog log) {
    IconData icon;
    Color iconBg;
    String badgeCategory;

    switch (log.type) {
      case AdminActivityType.pasienBaru:
        icon = Icons.person_add_alt_1_rounded;
        iconBg = const Color(0xFF42A5F5);
        badgeCategory = 'Pendaftaran';
        break;
      case AdminActivityType.dokterBaru:
        icon = Icons.medical_services_rounded;
        iconBg = const Color(0xFF66BB6A);
        badgeCategory = 'Akun Dokter';
        break;
      case AdminActivityType.adminBaru:
        icon = Icons.admin_panel_settings_rounded;
        iconBg = const Color(0xFF8E24AA);
        badgeCategory = 'Hak Akses';
        break;
      case AdminActivityType.cekRisiko:
        icon = Icons.health_and_safety_rounded;
        iconBg = const Color(0xFFEF5350);
        badgeCategory = 'Kesehatan';
        break;
      case AdminActivityType.konsultasi:
        icon = Icons.chat_bubble_rounded;
        iconBg = const Color(0xFF7E57C2);
        badgeCategory = 'Layanan';
        break;
      case AdminActivityType.statusPengguna:
      case AdminActivityType.statusDokter:
        icon = Icons.manage_accounts_rounded;
        iconBg = const Color(0xFFFF7043);
        badgeCategory = 'Status Akun';
        break;
      case AdminActivityType.resetSandi:
        icon = Icons.lock_reset_rounded;
        iconBg = const Color(0xFF26C6DA);
        badgeCategory = 'Keamanan';
        break;
      case AdminActivityType.ubahSandi:
        icon = Icons.password_rounded;
        iconBg = const Color(0xFF00897B);
        badgeCategory = 'Ubah Sandi';
        break;
      case AdminActivityType.ubahProfil:
        icon = Icons.badge_rounded;
        iconBg = const Color(0xFFFB8C00);
        badgeCategory = 'Data Profil';
        break;
      case AdminActivityType.hapusAkun:
        icon = Icons.person_remove_rounded;
        iconBg = const Color(0xFFC62828);
        badgeCategory = 'Hapus Akun';
        break;
      case AdminActivityType.artikelBaru:
        icon = Icons.post_add_rounded;
        iconBg = const Color(0xFF43A047);
        badgeCategory = 'Artikel Edukasi';
        break;
      case AdminActivityType.ubahArtikel:
        icon = Icons.edit_note_rounded;
        iconBg = const Color(0xFF1E88E5);
        badgeCategory = 'Artikel Edukasi';
        break;
      case AdminActivityType.hapusArtikel:
        icon = Icons.delete_sweep_rounded;
        iconBg = const Color(0xFFE53935);
        badgeCategory = 'Artikel Edukasi';
        break;
      case AdminActivityType.login:
        icon = Icons.login_rounded;
        iconBg = const Color(0xFF8BC34A);
        badgeCategory = 'Autentikasi';
        break;
      case AdminActivityType.logout:
        icon = Icons.logout_rounded;
        iconBg = const Color(0xFF90A4AE);
        badgeCategory = 'Autentikasi';
        break;
      case AdminActivityType.sistemNormal:
        icon = Icons.check_circle_rounded;
        iconBg = const Color(0xFFD81B60);
        badgeCategory = 'Sistem';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF8BBD0).withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD81B60).withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeCategory,
                        style: GoogleFonts.poppins(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFD81B60),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        log.title,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1F1F1F),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      log.relativeTime,
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        color: const Color(0xFFB0BEC5),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  log.subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    color: const Color(0xFF616161),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom Doctor Outline Icon
class _DoctorOutlineIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _DoctorOutlineIcon({required this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _DoctorOutlinePainter(color: color),
    );
  }
}

class _DoctorOutlinePainter extends CustomPainter {
  final Color color;

  _DoctorOutlinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    // Doctor head
    canvas.drawCircle(Offset(w * 0.5, h * 0.28), w * 0.20, paint);

    // Doctor shoulders/torso
    final bodyPath = Path();
    bodyPath.moveTo(w * 0.15, h * 0.90);
    bodyPath.cubicTo(w * 0.15, h * 0.60, w * 0.35, h * 0.55, w * 0.50, h * 0.55);
    bodyPath.cubicTo(w * 0.65, h * 0.55, w * 0.85, h * 0.60, w * 0.85, h * 0.90);
    canvas.drawPath(bodyPath, paint);

    // Stethoscope loop around neck
    final stethPath = Path();
    stethPath.moveTo(w * 0.38, h * 0.55);
    stethPath.cubicTo(w * 0.38, h * 0.72, w * 0.62, h * 0.72, w * 0.62, h * 0.55);
    stethPath.moveTo(w * 0.50, h * 0.68);
    stethPath.lineTo(w * 0.50, h * 0.80);
    canvas.drawPath(stethPath, paint..strokeWidth = 1.4);

    // Stethoscope bell
    canvas.drawCircle(Offset(w * 0.50, h * 0.82), 1.8, Paint()..color = color..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Custom Stethoscope Outline Icon
class _StethoscopeOutlineIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _StethoscopeOutlineIcon({required this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _StethoscopeOutlinePainter(color: color),
    );
  }
}

class _StethoscopeOutlinePainter extends CustomPainter {
  final Color color;

  _StethoscopeOutlinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    // Eartips
    canvas.drawCircle(Offset(w * 0.32, h * 0.18), 1.8, Paint()..color = color..style = PaintingStyle.fill);
    canvas.drawCircle(Offset(w * 0.68, h * 0.18), 1.8, Paint()..color = color..style = PaintingStyle.fill);

    // Binaural tubes curving to junction
    final path = Path();
    path.moveTo(w * 0.32, h * 0.18);
    path.cubicTo(w * 0.32, h * 0.42, w * 0.50, h * 0.46, w * 0.50, h * 0.56);

    final path2 = Path();
    path2.moveTo(w * 0.68, h * 0.18);
    path2.cubicTo(w * 0.68, h * 0.42, w * 0.50, h * 0.46, w * 0.50, h * 0.56);
    path.addPath(path2, Offset.zero);

    // Loop to chestpiece
    path.cubicTo(w * 0.50, h * 0.76, w * 0.82, h * 0.76, w * 0.82, h * 0.60);
    path.cubicTo(w * 0.82, h * 0.48, w * 0.70, h * 0.48, w * 0.70, h * 0.58);
    canvas.drawPath(path, paint);

    // Chestpiece (diaphragm)
    canvas.drawCircle(Offset(w * 0.70, h * 0.58), 2.5, Paint()..color = color..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Custom Articles / Books Outline Icon
class _ArticlesOutlineIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _ArticlesOutlineIcon({required this.color, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _ArticlesOutlinePainter(color: color),
    );
  }
}

class _ArticlesOutlinePainter extends CustomPainter {
  final Color color;

  _ArticlesOutlinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    // Bookshelf line
    canvas.drawLine(Offset(w * 0.10, h * 0.85), Offset(w * 0.90, h * 0.85), paint);

    // Book 1
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.20, h * 0.22, w * 0.16, h * 0.63), const Radius.circular(2)),
      paint,
    );

    // Book 2
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.42, h * 0.22, w * 0.16, h * 0.63), const Radius.circular(2)),
      paint,
    );

    // Book 3
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.64, h * 0.22, w * 0.16, h * 0.63), const Radius.circular(2)),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
