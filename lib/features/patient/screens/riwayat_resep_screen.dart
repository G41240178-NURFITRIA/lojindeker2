import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/auth_service.dart';
import 'detail_resep_screen.dart';
import 'consultation_list_screen.dart';

class MedicineModel {
  final String name;
  final String dosage;
  final String instruction;
  final String quantity;
  final bool isBottle;

  const MedicineModel({
    required this.name,
    required this.dosage,
    required this.instruction,
    required this.quantity,
    this.isBottle = false,
  });

  String get displayName => '$name $dosage';
}

class PrescriptionModel {
  final String id;
  final String date;
  final String doctorName;
  final String doctorSpecialty;
  final String status; // 'Aktif' | 'Selesai'
  final List<MedicineModel> medicines;
  final String notes;
  final int createdAtMs;

  const PrescriptionModel({
    required this.id,
    required this.date,
    required this.doctorName,
    this.doctorSpecialty = 'Sp. Penyakit Dalam',
    required this.status,
    required this.medicines,
    this.notes = 'Konsumsi obat sesuai anjuran dan pantau gula darah secara berkala.',
    this.createdAtMs = 0,
  });

  bool get isActive => status.toLowerCase() == 'aktif';
}

class RiwayatResepScreen extends StatefulWidget {
  const RiwayatResepScreen({super.key});

  @override
  State<RiwayatResepScreen> createState() => _RiwayatResepScreenState();
}

class _RiwayatResepScreenState extends State<RiwayatResepScreen> {
  static const String _kLocalPrescriptionsCacheKey = 'dcare_prescriptions_cache_v1';
  static const String _kPrescriptionVaultDocId = 'dcare_prescriptions_vault';

  int _selectedCategoryIndex = 3; // Default 'Resep'
  final int _selectedBottomNavIndex = 3; // Calendar / Schedule icon

  final List<String> _categories = const [
    'Cek Risiko',
    'Konsultasi',
    'Monitoring',
    'Resep',
  ];

  List<PrescriptionModel> _prescriptions = [];
  bool _isLoading = true;
  StreamSubscription? _userDocSub;
  StreamSubscription? _userPrescriptionsSub;
  StreamSubscription? _vaultPrescriptionsSub;
  StreamSubscription? _rootPrescriptionsSub;

  String _patientFullName = '';
  String _patientUsername = '';
  String _patientEmail = '';

  final Map<String, PrescriptionModel> _prescriptionMap = {};
  final Map<String, Map<String, dynamic>> _rawPrescriptionCache = {};
  final Set<String> _ownedPrescriptionIds = {};

  @override
  void initState() {
    super.initState();
    _loadLocalCachedPrescriptions();
    _subscribePrescriptions();
  }

  @override
  void dispose() {
    _userDocSub?.cancel();
    _userPrescriptionsSub?.cancel();
    _vaultPrescriptionsSub?.cancel();
    _rootPrescriptionsSub?.cancel();
    super.dispose();
  }

  Future<void> _loadLocalCachedPrescriptions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(_kLocalPrescriptionsCacheKey);
      if (rawJson != null && rawJson.isNotEmpty) {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            if (entry.value is Map) {
              _rawPrescriptionCache[entry.key] =
                  Map<String, dynamic>.from(entry.value as Map);
            }
          }
          _rebuildFromCache();
        }
      }
    } catch (e) {
      debugPrint('Error load local cached prescriptions in RiwayatResepScreen: $e');
    }
  }

  bool _isPrescriptionForCurrentUser(String id, Map<String, dynamic> data, String uid) {
    if (_ownedPrescriptionIds.contains(id)) return true;

    final pId = (data['patientId'] ?? '').toString().trim();
    if (pId.isNotEmpty && uid.isNotEmpty && pId == uid) {
      return true;
    }

    final pName = (data['patientName'] ?? '').toString().toLowerCase().trim();
    if (pName.isEmpty) return false;

    final user = AuthService.instance.currentUser;
    final candidates = <String>{
      _patientFullName.toLowerCase().trim(),
      _patientUsername.toLowerCase().trim(),
      (user?.displayName ?? '').toLowerCase().trim(),
      if (_patientEmail.contains('@')) _patientEmail.split('@').first.toLowerCase().trim(),
      if ((user?.email ?? '').contains('@'))
        (user!.email!).split('@').first.toLowerCase().trim(),
    }..removeWhere((s) => s.isEmpty || s == 'pasien');

    for (final c in candidates) {
      if (pName == c || pName.contains(c) || c.contains(pName)) {
        return true;
      }
    }
    return false;
  }

  void _rebuildFromCache() {
    if (!mounted) return;
    final uid = AuthService.instance.currentUser?.uid ?? '';
    _prescriptionMap.clear();
    for (final entry in _rawPrescriptionCache.entries) {
      if (_isPrescriptionForCurrentUser(entry.key, entry.value, uid)) {
        _parseAndInsert(entry.key, entry.value);
      }
    }
    _syncList();
  }

  void _subscribePrescriptions() {
    final user = AuthService.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    _patientEmail = (user.email ?? '').trim();

    // 1. Profil pasien real-time untuk pencocokan nama & username
    _userDocSub?.cancel();
    _userDocSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) {
      if (!mounted || !doc.exists || doc.data() == null) return;
      final d = doc.data()!;
      _patientFullName = (d['fullName'] ?? d['profileName'] ?? '').toString().trim();
      _patientUsername = (d['username'] ?? '').toString().trim();
      _patientEmail = (d['email'] ?? user.email ?? '').toString().trim();
      _rebuildFromCache();
    }, onError: (e) {
      debugPrint('Error listen user profile in RiwayatResepScreen: $e');
    });

    // 2. Subcollection users/{uid}/prescriptions
    _userPrescriptionsSub?.cancel();
    _userPrescriptionsSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('prescriptions')
        .snapshots()
        .listen((snap) {
      for (final doc in snap.docs) {
        _ownedPrescriptionIds.add(doc.id);
        _rawPrescriptionCache[doc.id] = doc.data();
      }
      _rebuildFromCache();
    }, onError: (e) {
      debugPrint('Error listen user prescriptions: $e');
      if (mounted) setState(() => _isLoading = false);
    });

    // 3. Vault consultation_chats/dcare_prescriptions_vault/messages (100% diizinkan di Firestore Rules)
    _vaultPrescriptionsSub?.cancel();
    _vaultPrescriptionsSub = FirebaseFirestore.instance
        .collection('consultation_chats')
        .doc(_kPrescriptionVaultDocId)
        .collection('messages')
        .snapshots()
        .listen((snap) {
      for (final doc in snap.docs) {
        _rawPrescriptionCache[doc.id] = doc.data();
      }
      _rebuildFromCache();
    }, onError: (e) {
      debugPrint('Error listen vault prescriptions: $e');
      if (mounted) setState(() => _isLoading = false);
    });

    // 4. Root collection prescriptions
    _rootPrescriptionsSub?.cancel();
    _rootPrescriptionsSub = FirebaseFirestore.instance
        .collection('prescriptions')
        .snapshots()
        .listen((snap) {
      for (final doc in snap.docs) {
        _rawPrescriptionCache[doc.id] = doc.data();
      }
      _rebuildFromCache();
    }, onError: (e) {
      debugPrint('Error listen root prescriptions: $e');
      if (mounted) setState(() => _isLoading = false);
    });
  }

  int _extractTimestampMs(String id, Map<String, dynamic> data) {
    final createdMs = data['createdAtMs'];
    if (createdMs is int) return createdMs;
    if (createdMs is num) return createdMs.toInt();

    final createdAt = data['createdAt'];
    if (createdAt is Timestamp) return createdAt.millisecondsSinceEpoch;
    if (createdAt is num) return createdAt.toInt();

    final updatedAt = data['updatedAt'];
    if (updatedAt is Timestamp) return updatedAt.millisecondsSinceEpoch;

    if (id.startsWith('rx_')) {
      final parts = id.split('_');
      if (parts.length >= 2) {
        final parsed = int.tryParse(parts.last);
        if (parsed != null && parsed > 1000000000) return parsed;
      }
    }
    return 0;
  }

  void _parseAndInsert(String id, Map<String, dynamic> data) {
    final rawMeds = (data['medicines'] as List<dynamic>?) ??
        (data['items'] as List<dynamic>?) ??
        [];
    final meds = rawMeds.map((m) {
      if (m is Map) {
        return MedicineModel(
          name: m['name']?.toString() ?? 'Obat',
          dosage: m['dosage']?.toString() ?? '',
          instruction: m['instruction']?.toString() ?? '',
          quantity: m['quantity']?.toString() ?? '',
          isBottle: m['isBottle'] == true,
        );
      }
      final str = m.toString();
      return MedicineModel(
        name: str,
        dosage: '',
        instruction: 'Sesuai anjuran',
        quantity: '',
      );
    }).toList();

    _prescriptionMap[id] = PrescriptionModel(
      id: id,
      date: data['date']?.toString() ?? 'Hari ini',
      doctorName: data['doctorName']?.toString() ?? 'dr. Spesialis',
      doctorSpecialty: data['doctorSpecialty']?.toString() ?? 'Sp. Penyakit Dalam',
      status: data['status']?.toString() ?? 'Aktif',
      notes: data['notes']?.toString() ?? 'Konsumsi obat secara teratur sesuai petunjuk dokter.',
      medicines: meds,
      createdAtMs: _extractTimestampMs(id, data),
    );
  }

  void _syncList() {
    if (mounted) {
      final list = _prescriptionMap.values.toList()
        ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
      setState(() {
        _prescriptions = list;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFFF06292),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.chevron_left_rounded,
            color: Colors.white,
            size: 32,
          ),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        ),
        title: Text(
          'Riwayat Resep Obat',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      body: Column(
        children: [
          // 1. Horizontal Category Tabs/Chips
          _buildCategoryTabs(),

          // 2. Prescription Cards List / Empty State
          Expanded(
            child: _prescriptions.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    physics: const BouncingScrollPhysics(),
                    itemCount: _prescriptions.length,
                    itemBuilder: (context, index) {
                      final prescription = _prescriptions[index];
                      return _buildPrescriptionCard(prescription);
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildEmptyState() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFF06292)),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFFFFF0F5),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.medication_outlined,
                color: Color(0xFFD81B60),
                size: 40,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Belum Ada Resep Obat',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF141414),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Daftar resep obat resmi yang diresepkan oleh dokter akan otomatis muncul di sini setelah konsultasi.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF757575),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ConsultationListScreen()),
                );
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Colors.white),
              label: Text(
                'Konsultasi Sekarang',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF06292),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Horizontal scrollable tabs row: Cek Risiko AI, Konsultasi, Monitoring, Resep
  Widget _buildCategoryTabs() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: List.generate(_categories.length, (index) {
            final title = _categories[index];
            final isSelected = _selectedCategoryIndex == index;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () {
                  setState(() {
                    _selectedCategoryIndex = index;
                  });
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF7D0E12)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF7D0E12),
                      width: 1.3,
                    ),
                  ),
                  child: Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF7D0E12),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  /// Card item for each prescription
  Widget _buildPrescriptionCard(PrescriptionModel prescription) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFD64D52),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Date & Doctor on left, Status on right
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Red calendar icon
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 8),
                child: Icon(
                  Icons.calendar_month_outlined,
                  size: 20,
                  color: const Color(0xFFBA171E),
                ),
              ),
              // Date and Doctor
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prescription.date,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E1E1E),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      prescription.doctorName,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF333333),
                      ),
                    ),
                  ],
                ),
              ),
              // Status Badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: prescription.isActive
                      ? const Color(0xFFE2F8E7)
                      : const Color(0xFFEEEEEE),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  prescription.status,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: prescription.isActive
                        ? const Color(0xFF1B8738)
                        : const Color(0xFF757575),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Medicines inner box with thin red border
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFD64D52),
                width: 1.2,
              ),
            ),
            child: Column(
              children: List.generate(prescription.medicines.length, (idx) {
                final med = prescription.medicines[idx];
                final isLast = idx == prescription.medicines.length - 1;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          // Custom Pill Capsule Icon (45-degree angle, top red, bottom white)
                          _buildCustomPillIcon(),

                          const SizedBox(width: 10),

                          // Medicine name, dosage, instruction
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  med.displayName,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF1E1E1E),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  med.instruction,
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w400,
                                    color: const Color(0xFF333333),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Quantity
                          Text(
                            med.quantity,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF212121),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isLast)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFF3D5D5),
                      ),
                  ],
                );
              }),
            ),
          ),

          const SizedBox(height: 12),

          // "Lihat Detail" Button
          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      DetailResepScreen.fromPrescription(prescription),
                ),
              );
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              width: double.infinity,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFBA171E),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Lihat Detail',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF8B1317),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Color(0xFF8B1317),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Custom capsule/pill icon matching the reference screenshot
  Widget _buildCustomPillIcon() {
    return Transform.rotate(
      angle: -0.7, // 45-degree angle
      child: Container(
        width: 13,
        height: 23,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: const Color(0xFFBA171E),
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            // Top half: Solid Red
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFFBA171E),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(6),
                  ),
                ),
              ),
            ),
            // Bottom half: White
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(6),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Bottom Navigation Bar with 4 icons: Home, Chat, Profile, Calendar
  Widget _buildBottomNavigationBar() {
    return Container(
      height: 64,
      color: const Color(0xFFF6ECEB),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            index: 0,
            icon: Icons.home_outlined,
            onTap: () {
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
          ),
          _buildNavItem(
            index: 1,
            icon: Icons.calendar_month_outlined,
            onTap: () {
              Navigator.of(context).popUntil((route) => route.isFirst);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ConsultationListScreen()),
              );
            },
          ),
          _buildNavItem(
            index: 2,
            icon: Icons.person_outline_rounded,
            onTap: () {
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final isSelected = _selectedBottomNavIndex == index;
    final color =
        isSelected ? const Color(0xFFBA171E) : const Color(0xFFD65C62);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(
          icon,
          size: 26,
          color: color,
        ),
      ),
    );
  }
}
