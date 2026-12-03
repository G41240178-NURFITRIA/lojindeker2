import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/config/satusehat_config.dart';
import '../../../core/services/satusehat_service.dart';
import '../../../models/app_user.dart';
import '../../../models/satusehat_patient.dart';

/// Bottom sheet khusus Admin untuk memverifikasi keberadaan pasien di server
/// **SATUSEHAT Kemenkes** menggunakan `GET /fhir-r4/v1/Patient?name&birthdate&gender`
/// (tanpa NIK), serta mendaftarkan pasien lama via `POST /Patient` bila belum ada.
class AdminSatuSehatCheckSheet extends StatefulWidget {
  final AppUser patient;

  const AdminSatuSehatCheckSheet({
    super.key,
    required this.patient,
  });

  static Future<void> show(BuildContext context, AppUser patient) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AdminSatuSehatCheckSheet(patient: patient),
    );
  }

  @override
  State<AdminSatuSehatCheckSheet> createState() =>
      _AdminSatuSehatCheckSheetState();
}

class _AdminSatuSehatCheckSheetState extends State<AdminSatuSehatCheckSheet> {
  static const Color _darkRose = Color(0xFFD81B60);
  static const Color _teal = Color(0xFF00897B);
  static const Color _darkTeal = Color(0xFF00695C);
  static const Color _softTeal = Color(0xFFE0F2F1);

  late String _selectedGender;
  bool _isChecking = false;
  bool _isRegistering = false;
  String? _errorMessage;
  SatuSehatSearchResult? _searchResult;
  String? _syncedIhsNumber;
  String? _syncedMode;

  @override
  void initState() {
    super.initState();
    _selectedGender =
        SatuSehatService.normalizeGender(widget.patient.gender ?? '') ??
            'female';
    _syncedIhsNumber = widget.patient.satusehatIhsNumber;
    _syncedMode = widget.patient.satusehatMode;
    // Langsung jalankan GET /Patient otomatis begitu Admin membuka sheet
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runGetCheck();
    });
  }

  Future<void> _runGetCheck() async {
    setState(() {
      _isChecking = true;
      _errorMessage = null;
    });

    try {
      final result =
          await SatuSehatService.instance.searchPatientByDemographics(
        name: widget.patient.fullName,
        birthDate: widget.patient.dob,
        gender: _selectedGender,
      );

      // Jika ditemukan di SATUSEHAT & akun Firestore pasien belum menyimpan IHS
      // atau sebelumnya masih menyimpan IHS simulasi, otomatis perbarui ke IHS Live.
      final needsSave = result.patients.isNotEmpty &&
          (((_syncedIhsNumber ?? '').trim().isEmpty) ||
              (!result.isSimulation && (_syncedMode ?? '') != 'live'));
      if (needsSave) {
        final matched = result.patients.first;
        await SatuSehatService.instance.savePatientLinkForUid(
          uid: widget.patient.uid,
          patient: matched,
        );
        _syncedIhsNumber = matched.ihsNumber;
        _syncedMode = matched.sourceMode;
      }

      if (!mounted) return;
      setState(() {
        _searchResult = result;
        _isChecking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isChecking = false;
      });
    }
  }

  Future<void> _registerLegacyPatientPost() async {
    setState(() {
      _isRegistering = true;
      _errorMessage = null;
    });

    try {
      final created = await SatuSehatService.instance.createPatientInSatuSehat(
        name: widget.patient.fullName,
        birthDate: widget.patient.dob,
        gender: _selectedGender,
        phoneNumber: widget.patient.phoneNumber,
        email: widget.patient.email,
      );
      await SatuSehatService.instance.savePatientLinkForUid(
        uid: widget.patient.uid,
        patient: created.patient,
      );
      if (!mounted) return;
      setState(() {
        _syncedIhsNumber = created.ihsNumber;
        _syncedMode = created.patient.sourceMode;
        _isRegistering = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _darkTeal,
          content: Text(
            'Berhasil didaftarkan ke SATUSEHAT (IHS: ${created.ihsNumber}). Mengecek ulang via GET...',
            style: GoogleFonts.poppins(fontSize: 12),
          ),
        ),
      );
      // Langsung verifikasi balik lewat GET /Patient
      await _runGetCheck();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isRegistering = false;
      });
    }
  }

  void _showJsonDialog(String title, Map<String, dynamic> payload) {
    final pretty = const JsonEncoder.withIndent('  ').convert(payload);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF111827),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Salin JSON',
              icon: const Icon(Icons.copy_rounded, size: 18, color: _teal),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: pretty));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: _darkTeal,
                    content: Text('JSON disalin ke clipboard!',
                        style: GoogleFonts.poppins(fontSize: 12)),
                  ),
                );
              },
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 340,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                pretty,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  height: 1.4,
                  color: Color(0xFFA7F3D0),
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Tutup',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                color: _darkTeal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLive = SatuSehatConfig.isLiveConfigured;
    final normDob =
        SatuSehatService.normalizeBirthDate(widget.patient.dob) ??
            widget.patient.dob;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollController) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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

              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: _softTeal,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.health_and_safety_rounded,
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
                          'Cek Pasien di SATUSEHAT (GET)',
                          style: GoogleFonts.poppins(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF111827),
                          ),
                        ),
                        Text(
                          'Verifikasi FHIR R4 tanpa NIK (name + birthdate + gender)',
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: const Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isLive ? _softTeal : const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isLive
                            ? _teal.withValues(alpha: 0.5)
                            : const Color(0xFFFFCA28),
                      ),
                    ),
                    child: Text(
                      isLive ? 'Live' : 'Simulasi',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isLive ? _darkTeal : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Ringkasan data pasien D-Care
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF5F8),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFF8BBD0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.patient.fullName,
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF111827),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tanggal Lahir: ${normDob.isNotEmpty ? normDob : "-"} • Email: ${widget.patient.email}',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: const Color(0xFF6B7280),
                              ),
                            ),
                            if ((_syncedIhsNumber ?? '').isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(
                                    (_syncedMode ?? '').toLowerCase() == 'live'
                                        ? Icons.verified_rounded
                                        : Icons.science_outlined,
                                    size: 14,
                                    color: (_syncedMode ?? '').toLowerCase() == 'live'
                                        ? _darkTeal
                                        : const Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    (_syncedMode ?? '').toLowerCase() == 'live'
                                        ? 'IHS Live Tersimpan: $_syncedIhsNumber'
                                        : 'IHS Simulasi (Belum Live): $_syncedIhsNumber',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: (_syncedMode ?? '').toLowerCase() == 'live'
                                          ? _darkTeal
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Text(
                                  'Gender:',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF374151),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  label: Text('Laki-laki',
                                      style: GoogleFonts.poppins(fontSize: 11)),
                                  selected: _selectedGender == 'male',
                                  selectedColor: _softTeal,
                                  onSelected: (_) {
                                    setState(() => _selectedGender = 'male');
                                    _runGetCheck();
                                  },
                                ),
                                const SizedBox(width: 6),
                                ChoiceChip(
                                  label: Text('Perempuan',
                                      style: GoogleFonts.poppins(fontSize: 11)),
                                  selected: _selectedGender == 'female',
                                  selectedColor: _softTeal,
                                  onSelected: (_) {
                                    setState(() => _selectedGender = 'female');
                                    _runGetCheck();
                                  },
                                ),
                                const Spacer(),
                                IconButton(
                                  tooltip: 'Cek ulang GET /Patient',
                                  onPressed: _isChecking ? null : _runGetCheck,
                                  icon: const Icon(Icons.refresh_rounded,
                                      color: _darkTeal, size: 20),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      if (_isChecking)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Column(
                              children: [
                                CircularProgressIndicator(color: _teal),
                                SizedBox(height: 10),
                                Text('Mengecek ke server SATUSEHAT (GET /Patient)...'),
                              ],
                            ),
                          ),
                        )
                      else if (_errorMessage != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEBEE),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFEF9A9A)),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              color: const Color(0xFFB71C1C),
                            ),
                          ),
                        )
                      else if (_searchResult != null) ...[
                        // Endpoint info
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'GET ${_searchResult!.requestUrl}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: Color(0xFF374151),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        if (_searchResult!.patients.isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _teal.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.check_circle_rounded,
                                        color: _darkTeal, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Pasien Terdaftar di SATUSEHAT (${_searchResult!.total} hasil)',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: _darkTeal,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ..._searchResult!.patients.map(
                                  (p) => Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: _teal.withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                p.name,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              'IHS: ${p.ihsNumber}',
                                              style: GoogleFonts.poppins(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: _darkTeal,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Lahir: ${p.birthDate} • ${p.genderLabel}',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11,
                                            color: const Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: () => _showJsonDialog(
                                      'Response Bundle FHIR R4 (GET /Patient)',
                                      _searchResult!.rawBundleJson,
                                    ),
                                    icon: const Icon(Icons.data_object_rounded,
                                        size: 16, color: _darkTeal),
                                    label: Text(
                                      'Lihat Bundle JSON Resmi SATUSEHAT',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: _darkTeal,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: _teal),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF8E1),
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xFFFFCA28)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.info_outline_rounded,
                                        color: Color(0xFFB45309), size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Belum ditemukan di SATUSEHAT (total: 0)',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Pasien ini kemungkinan mendaftar sebelum fitur otomatis SATUSEHAT aktif, atau jenis kelaminnya berbeda. Anda bisa langsung mendaftarkannya lewat POST /Patient sekarang:',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: const Color(0xFF92400E),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: _isRegistering
                                            ? null
                                            : _registerLegacyPatientPost,
                                        icon: _isRegistering
                                            ? const SizedBox(
                                                width: 15,
                                                height: 15,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.cloud_upload_rounded,
                                                size: 16),
                                        label: Text(
                                          _isRegistering
                                              ? 'Mendaftarkan...'
                                              : 'Daftarkan ke SATUSEHAT (POST)',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: _darkRose,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 11),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
