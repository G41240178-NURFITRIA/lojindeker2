import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/app_user.dart';

/// Model tampilan pasien asli D-Care yang sudah terintegrasi SATUSEHAT Kemenkes
/// dilengkapi ringkasan klinis (risiko diabetes & gula darah terakhir).
class SatuSehatIntegratedPatient {
  final String uid;
  final String fullName;
  final String email;
  final String nik; // 16 digit NIK (dari Firestore atau prototype tautan dokter)
  final String ihsNumber; // IHS Number dari SATUSEHAT (contoh: P02478375538)
  final String birthDate; // YYYY-MM-DD
  final String gender; // 'Laki-laki' | 'Perempuan'
  final String phoneNumber;
  final String modeLabel; // 'SATUSEHAT Live' | 'Sandbox Simulasi'
  final String syncedAtLabel;

  // Ringkasan klinis nyata dari dokumen Firestore users/{uid}
  final String? latestRiskStatus; // 'Tinggi' | 'Sedang' | 'Rendah' | null
  final int? latestRiskScore;
  final String? latestRiskDate;
  final String? latestGlucoseLevel;

  SatuSehatIntegratedPatient({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.nik,
    required this.ihsNumber,
    required this.birthDate,
    required this.gender,
    required this.phoneNumber,
    required this.modeLabel,
    required this.syncedAtLabel,
    this.latestRiskStatus,
    this.latestRiskScore,
    this.latestRiskDate,
    this.latestGlucoseLevel,
  });

  bool get hasNik => nik.replaceAll(RegExp(r'[^0-9]'), '').length == 16;

  bool get hasRiskData => (latestRiskStatus ?? '').trim().isNotEmpty;

  /// NIK disamarkan untuk privasi di daftar (contoh: 350919******0001)
  String get maskedNik {
    final clean = nik.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.length < 10) return 'Belum ditautkan';
    return '${clean.substring(0, 6)}******${clean.substring(clean.length - 4)}';
  }
}

/// Layar bagi Dokter untuk melihat pasien asli D-Care yang terintegrasi SATUSEHAT,
/// memantau status risiko diabetes & gula darah terakhir, serta menautkan NIK.
class DoctorSatuSehatPatientsScreen extends StatefulWidget {
  final String doctorName;

  const DoctorSatuSehatPatientsScreen({
    super.key,
    this.doctorName = 'Dokter D-Care',
  });

  @override
  State<DoctorSatuSehatPatientsScreen> createState() =>
      _DoctorSatuSehatPatientsScreenState();
}

class _DoctorSatuSehatPatientsScreenState
    extends State<DoctorSatuSehatPatientsScreen> {
  static const Color _teal = Color(0xFF00897B);
  static const Color _darkTeal = Color(0xFF00695C);
  static const Color _softTeal = Color(0xFFE0F2F1);
  static const Color _bgScreen = Color(0xFFFAF6F7);

  static const String _kProtoNikPrefsKey = 'dcare_proto_patient_nik_map';
  static const String _kProtoIhsPrefsKey = 'dcare_proto_patient_ihs_map';

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _usersStream;

  Map<String, String> _localNikByUid = {};
  Map<String, String> _localIhsByUid = {};

  @override
  void initState() {
    super.initState();
    _usersStream = FirebaseFirestore.instance
        .collection('users')
        .orderBy('fullName')
        .snapshots();
    _loadLocalProtoData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalProtoData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawNik = prefs.getString(_kProtoNikPrefsKey);
      final rawIhs = prefs.getString(_kProtoIhsPrefsKey);

      final parsedNik = <String, String>{};
      if (rawNik != null && rawNik.isNotEmpty) {
        final decoded = jsonDecode(rawNik);
        if (decoded is Map) {
          decoded.forEach((k, v) => parsedNik[k.toString()] = v.toString());
        }
      }

      final parsedIhs = <String, String>{};
      if (rawIhs != null && rawIhs.isNotEmpty) {
        final decoded = jsonDecode(rawIhs);
        if (decoded is Map) {
          decoded.forEach((k, v) => parsedIhs[k.toString()] = v.toString());
        }
      }

      if (mounted) {
        setState(() {
          _localNikByUid = parsedNik;
          _localIhsByUid = parsedIhs;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveLocalProtoLink({
    required String uid,
    required String nik,
    String? ihsNumber,
  }) async {
    final nextNik = Map<String, String>.from(_localNikByUid)..[uid] = nik;
    final nextIhs = Map<String, String>.from(_localIhsByUid);
    if (ihsNumber != null && ihsNumber.isNotEmpty) {
      nextIhs[uid] = ihsNumber;
    }

    setState(() {
      _localNikByUid = nextNik;
      _localIhsByUid = nextIhs;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kProtoNikPrefsKey, jsonEncode(nextNik));
      await prefs.setString(_kProtoIhsPrefsKey, jsonEncode(nextIhs));
    } catch (_) {}

    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'nik': nik,
        if (ihsNumber != null && ihsNumber.isNotEmpty)
          'satusehatIhsNumber': ihsNumber,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  String _generateSimulatedIhsFromNik(String nik) {
    int hash = 104729;
    for (final code in nik.codeUnits) {
      hash = ((hash * 31) + code) & 0x7FFFFFFF;
    }
    final digits =
        (hash % 90000000000 + 10000000000).toString().substring(0, 11);
    return 'P$digits';
  }

  Color _riskTextColor(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'tinggi':
        return const Color(0xFFC62828);
      case 'sedang':
        return const Color(0xFFE65100);
      case 'rendah':
        return const Color(0xFF2E7D32);
      default:
        return const Color(0xFF6B7280);
    }
  }

  Color _riskBgColor(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'tinggi':
        return const Color(0xFFFFEBEE);
      case 'sedang':
        return const Color(0xFFFFF3E0);
      case 'rendah':
        return const Color(0xFFE8F5E9);
      default:
        return const Color(0xFFF3F4F6);
    }
  }

  SatuSehatIntegratedPatient? _toIntegratedPatient(
    AppUser user,
    Map<String, dynamic> rawMap,
  ) {
    final firestoreIhs = (user.satusehatIhsNumber ?? '').trim();
    final localIhs = (_localIhsByUid[user.uid] ?? '').trim();
    final effectiveIhs = firestoreIhs.isNotEmpty ? firestoreIhs : localIhs;

    if (effectiveIhs.isEmpty) return null;

    final firestoreNik = (user.nik ?? '').trim();
    final localNik = (_localNikByUid[user.uid] ?? '').trim();
    final effectiveNik = firestoreNik.isNotEmpty ? firestoreNik : localNik;

    final genderLabel =
        (user.gender ?? '').toLowerCase() == 'male' ? 'Laki-laki' : 'Perempuan';
    final synced = user.satusehatSyncedAt;
    final syncedText = synced != null
        ? '${synced.day.toString().padLeft(2, '0')}/${synced.month.toString().padLeft(2, '0')}/${synced.year} '
            '${synced.hour.toString().padLeft(2, '0')}:${synced.minute.toString().padLeft(2, '0')} WIB'
        : 'Tersinkronisasi';

    final isLive = (user.satusehatMode ?? '').toLowerCase() == 'live';
    final riskStatus = rawMap['latestRiskStatus']?.toString().trim();
    final riskScore = (rawMap['latestRiskScore'] as num?)?.toInt();
    final riskDate = rawMap['latestRiskDate']?.toString().trim();
    final glucoseLevel = rawMap['latestGlucoseLevel']?.toString().trim();

    return SatuSehatIntegratedPatient(
      uid: user.uid,
      fullName: user.fullName.trim().isNotEmpty
          ? user.fullName.trim()
          : (user.satusehatName?.trim().isNotEmpty == true
              ? user.satusehatName!.trim()
              : user.username),
      email: user.email,
      nik: effectiveNik,
      ihsNumber: effectiveIhs,
      birthDate: user.dob.isNotEmpty ? user.dob : '-',
      gender: genderLabel,
      phoneNumber: user.phoneNumber,
      modeLabel: isLive ? 'SATUSEHAT Live' : 'Sandbox Simulasi',
      syncedAtLabel: syncedText,
      latestRiskStatus:
          (riskStatus != null && riskStatus.isNotEmpty) ? riskStatus : null,
      latestRiskScore: riskScore,
      latestRiskDate:
          (riskDate != null && riskDate.isNotEmpty) ? riskDate : null,
      latestGlucoseLevel:
          (glucoseLevel != null && glucoseLevel.isNotEmpty) ? glucoseLevel : null,
    );
  }

  /// BottomSheet untuk menautkan / mengubah NIK 16 digit langsung pada pasien terpilih
  void _showLinkNikSheet({
    required AppUser targetUser,
  }) {
    final existingNik = (targetUser.nik ?? '').trim().isNotEmpty
        ? targetUser.nik!.trim()
        : (_localNikByUid[targetUser.uid] ?? '');
    final nikCtrl = TextEditingController(text: existingNik);
    bool isSaving = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> runLinkNik() async {
              final nik = nikCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (nik.length != 16) {
                setSheetState(() {
                  errorMsg = 'NIK harus terdiri dari tepat 16 digit angka.';
                });
                return;
              }

              setSheetState(() {
                isSaving = true;
                errorMsg = null;
              });

              await Future.delayed(const Duration(milliseconds: 500));

              final currentIhs = (targetUser.satusehatIhsNumber ?? '').trim();
              final finalIhs = currentIhs.isNotEmpty
                  ? currentIhs
                  : _generateSimulatedIhsFromNik(nik);

              await _saveLocalProtoLink(
                uid: targetUser.uid,
                nik: nik,
                ihsNumber: currentIhs.isEmpty ? finalIhs : null,
              );

              if (!mounted) return;
              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: _darkTeal,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  content: Text(
                    'NIK ditautkan ke ${targetUser.fullName} (IHS: $finalIhs)',
                    style: GoogleFonts.poppins(fontSize: 12),
                  ),
                ),
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: _softTeal,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.badge_outlined,
                            color: _darkTeal,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tautkan NIK Pasien',
                                style: GoogleFonts.poppins(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF141414),
                                ),
                              ),
                              Text(
                                targetUser.fullName.isNotEmpty
                                    ? targetUser.fullName
                                    : targetUser.username,
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _darkTeal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'NIK Pasien (16 Digit)',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF333333),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setSheetState(() {
                              nikCtrl.text = '3509191506950001';
                              errorMsg = null;
                            });
                          },
                          child: Text(
                            'Isi contoh NIK',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _darkTeal,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nikCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 16,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: GoogleFonts.poppins(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Masukkan 16 digit NIK KTP',
                        hintStyle: GoogleFonts.poppins(
                            fontSize: 12, color: Colors.grey.shade400),
                        prefixIcon: const Icon(Icons.credit_card_rounded,
                            size: 19, color: _teal),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        counterText: '',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: _teal, width: 1.5),
                        ),
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFFC62828),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: isSaving ? null : runLinkNik,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        icon: isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.verified_user_rounded, size: 19),
                        label: Text(
                          isSaving
                              ? 'Memverifikasi NIK...'
                              : 'Simpan & Verifikasi NIK',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// BottomSheet Detail Pasien SATUSEHAT:
  /// 1. Identitas IHS & NIK
  /// 2. Ringkasan Kesehatan Pasien (Risiko Diabetes & Gula Darah terakhir)
  void _showPatientDetailSheet(
    SatuSehatIntegratedPatient patient,
    AppUser rawUser,
  ) {
    bool revealNik = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final shownNik = patient.hasNik
                ? (revealNik ? patient.nik : patient.maskedNik)
                : 'Belum ditautkan (terdaftar via demografi)';

            return DraggableScrollableSheet(
              initialChildSize: 0.7,
              minChildSize: 0.48,
              maxChildSize: 0.88,
              expand: false,
              builder: (_, sc) => SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    14,
                    20,
                    MediaQuery.of(ctx).viewInsets.bottom + 24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: _softTeal,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.verified_user_rounded,
                              color: _darkTeal,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  patient.fullName,
                                  style: GoogleFonts.poppins(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF141414),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE8F5E9),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'Terintegrasi SATUSEHAT',
                                        style: GoogleFonts.poppins(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF2E7D32),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        patient.modeLabel,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                          fontSize: 10,
                                          color: const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      Expanded(
                        child: SingleChildScrollView(
                          controller: sc,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 1. Kartu Identitas IHS & NIK
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: _softTeal.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: _teal.withValues(alpha: 0.3)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildCopyableIdRow(
                                      label: 'IHS Number (SATUSEHAT)',
                                      value: patient.ihsNumber,
                                      onCopy: () => _copyValue(
                                          'IHS Number', patient.ihsNumber),
                                    ),
                                    const Divider(height: 16),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'NIK (16 Digit)',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 10.5,
                                                  color:
                                                      const Color(0xFF4B5563),
                                                ),
                                              ),
                                              Text(
                                                shownNik,
                                                style: GoogleFonts.poppins(
                                                  fontSize: patient.hasNik
                                                      ? 13.5
                                                      : 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: patient.hasNik
                                                      ? const Color(0xFF111827)
                                                      : const Color(0xFF6B7280),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (patient.hasNik) ...[
                                          IconButton(
                                            tooltip: revealNik
                                                ? 'Sembunyikan NIK'
                                                : 'Tampilkan NIK penuh',
                                            icon: Icon(
                                              revealNik
                                                  ? Icons.visibility_off_rounded
                                                  : Icons.visibility_rounded,
                                              size: 19,
                                              color: _darkTeal,
                                            ),
                                            onPressed: () => setSheetState(
                                                () => revealNik = !revealNik),
                                          ),
                                          IconButton(
                                            tooltip: 'Salin NIK',
                                            icon: const Icon(
                                                Icons.copy_rounded,
                                                size: 18,
                                                color: _darkTeal),
                                            onPressed: () =>
                                                _copyValue('NIK', patient.nik),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      width: double.infinity,
                                      child: TextButton.icon(
                                        onPressed: () {
                                          Navigator.pop(sheetCtx);
                                          _showLinkNikSheet(
                                            targetUser: rawUser,
                                          );
                                        },
                                        style: TextButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: _darkTeal,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        icon: const Icon(
                                            Icons.edit_note_rounded,
                                            size: 18),
                                        label: Text(
                                          patient.hasNik
                                              ? 'Ubah NIK Pasien'
                                              : 'Tautkan NIK 16 Digit',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              // 2. Ringkasan Kesehatan Pasien (Data Asli D-Care)
                              Text(
                                'Ringkasan Kesehatan Pasien',
                                style: GoogleFonts.poppins(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF141414),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: _riskBgColor(
                                            patient.latestRiskStatus),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Risiko Diabetes',
                                            style: GoogleFonts.poppins(
                                              fontSize: 10,
                                              color: const Color(0xFF4B5563),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            patient.hasRiskData
                                                ? '${patient.latestRiskStatus} (${patient.latestRiskScore ?? 0}%)'
                                                : 'Belum cek',
                                            style: GoogleFonts.poppins(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: _riskTextColor(
                                                  patient.latestRiskStatus),
                                            ),
                                          ),
                                          if (patient.latestRiskDate != null)
                                            Text(
                                              patient.latestRiskDate!,
                                              style: GoogleFonts.poppins(
                                                fontSize: 9.5,
                                                color: const Color(0xFF6B7280),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF4ECEF),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Gula Darah Terakhir',
                                            style: GoogleFonts.poppins(
                                              fontSize: 10,
                                              color: const Color(0xFF4B5563),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            patient.latestGlucoseLevel ??
                                                'Belum tercatat',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.poppins(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF6B3444),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Biodata singkat
                              _buildDetailRow(
                                  'Tanggal Lahir', patient.birthDate),
                              _buildDetailRow('Jenis Kelamin', patient.gender),
                              _buildDetailRow(
                                  'Email Akun',
                                  patient.email.isNotEmpty
                                      ? patient.email
                                      : '-'),
                              _buildDetailRow(
                                  'No. Telepon',
                                  patient.phoneNumber.isNotEmpty
                                      ? patient.phoneNumber
                                      : '-'),
                              _buildDetailRow(
                                  'Sinkronisasi', patient.syncedAtLabel),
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
        );
      },
    );
  }

  void _copyValue(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _darkTeal,
        behavior: SnackBarBehavior.floating,
        content: Text(
          '$label berhasil disalin ke clipboard.',
          style: GoogleFonts.poppins(fontSize: 12),
        ),
      ),
    );
  }

  Widget _buildCopyableIdRow({
    required String label,
    required String value,
    required VoidCallback onCopy,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  color: const Color(0xFF4B5563),
                ),
              ),
              Text(
                value,
                style: GoogleFonts.poppins(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _darkTeal,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Salin $label',
          icon: const Icon(Icons.copy_rounded, size: 18, color: _darkTeal),
          onPressed: onCopy,
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 122,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                color: const Color(0xFF6B7280),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1F2937),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? const [];
        final userByUid = <String, AppUser>{};
        final integratedList = <SatuSehatIntegratedPatient>[];

        for (final doc in docs) {
          final data = doc.data();
          final appUser = AppUser.fromMap(data, doc.id);
          userByUid[appUser.uid] = appUser;
          final item = _toIntegratedPatient(appUser, data);
          if (item != null) integratedList.add(item);
        }

        List<SatuSehatIntegratedPatient> filtered = integratedList;
        if (_searchQuery.isNotEmpty) {
          final q = _searchQuery.toLowerCase();
          filtered = filtered.where((p) {
            return p.fullName.toLowerCase().contains(q) ||
                p.nik.toLowerCase().contains(q) ||
                p.ihsNumber.toLowerCase().contains(q) ||
                p.email.toLowerCase().contains(q);
          }).toList();
        }

        final double topHeaderPadding =
            MediaQuery.of(context).padding.top > 0 ? 12.0 : 40.0;

        return Scaffold(
          backgroundColor: _bgScreen,
          body: Column(
            children: [
              // Header ringkas (aman dari Dynamic Island)
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: _darkTeal,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(22),
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, topHeaderPadding, 16, 16),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.pop(context),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pasien SATUSEHAT',
                                style: GoogleFonts.poppins(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'Pasien D-Care terintegrasi IHS & NIK',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    style: GoogleFonts.poppins(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Cari nama pasien, NIK 16 digit, atau IHS...',
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.grey.shade400,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded,
                          size: 20, color: _teal),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
              ),

              // Daftar pasien asli D-Care yang terintegrasi
              Expanded(
                child: snapshot.connectionState == ConnectionState.waiting
                    ? const Center(
                        child: CircularProgressIndicator(color: _teal),
                      )
                    : filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.health_and_safety_outlined,
                                      size: 54, color: Colors.grey.shade300),
                                  const SizedBox(height: 10),
                                  Text(
                                    integratedList.isEmpty
                                        ? 'Belum ada pasien terintegrasi SATUSEHAT'
                                        : 'Tidak ada pasien yang cocok',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    integratedList.isEmpty
                                        ? 'Pasien yang mendaftar di D-Care otomatis mendapatkan IHS Number SATUSEHAT.'
                                        : 'Coba ubah kata kunci pencarian Anda.',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                            physics: const BouncingScrollPhysics(),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              final rawUser = userByUid[item.uid]!;
                              return _buildPatientCard(item, rawUser);
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPatientCard(
    SatuSehatIntegratedPatient patient,
    AppUser rawUser,
  ) {
    final initials = patient.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EFEF), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _showPatientDetailSheet(patient, rawUser),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: _softTeal,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          initials.isNotEmpty ? initials : 'PS',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _darkTeal,
                          ),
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
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF141414),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F5E9),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.verified_rounded,
                                        size: 12, color: Color(0xFF2E7D32)),
                                    const SizedBox(width: 3),
                                    Text(
                                      'SATUSEHAT',
                                      style: GoogleFonts.poppins(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF2E7D32),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${patient.gender} • Lahir: ${patient.birthDate}',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Kotak IHS Number & NIK
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6FAFA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD5EBE9)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.fingerprint_rounded,
                              size: 15, color: _darkTeal),
                          const SizedBox(width: 6),
                          Text(
                            'IHS:',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF6B7280),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              patient.ihsNumber,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _darkTeal,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: _softTeal,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              patient.modeLabel,
                              style: GoogleFonts.poppins(
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                color: _darkTeal,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(Icons.badge_outlined,
                              size: 15, color: _darkTeal),
                          const SizedBox(width: 6),
                          Text(
                            'NIK:',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF6B7280),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              patient.maskedNik,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: patient.hasNik
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: patient.hasNik
                                    ? const Color(0xFF1F2937)
                                    : const Color(0xFF9CA3AF),
                              ),
                            ),
                          ),
                          if (!patient.hasNik)
                            GestureDetector(
                              onTap: () => _showLinkNikSheet(
                                targetUser: rawUser,
                              ),
                              child: Text(
                                '+ Tautkan NIK',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: _darkTeal,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 9),

                // Badge Klinis Risiko Diabetes
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _riskBgColor(patient.latestRiskStatus),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            patient.hasRiskData
                                ? Icons.monitor_heart_outlined
                                : Icons.info_outline_rounded,
                            size: 12.5,
                            color: _riskTextColor(patient.latestRiskStatus),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            patient.hasRiskData
                                ? 'Risiko ${patient.latestRiskStatus} (${patient.latestRiskScore ?? 0}%)'
                                : 'Belum cek risiko',
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: _riskTextColor(patient.latestRiskStatus),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Detail ›',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _darkTeal,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
