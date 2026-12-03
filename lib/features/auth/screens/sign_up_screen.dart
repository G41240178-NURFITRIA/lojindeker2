import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../services/auth_service.dart';
import '../widgets/figma_auth_field.dart';
import '../widgets/figma_red_button.dart';
import 'login_screen.dart';
import '../../patient/screens/patient_dashboard_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();

  DateTime? _selectedDob;
  String? _selectedGender; // 'male' | 'female'
  bool _isLoading = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _fullNameController.dispose();
    _passwordController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  /// Format DateTime ke "dd MMMM yyyy" bahasa Indonesia
  String _formatDisplay(DateTime date) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    return '${date.day.toString().padLeft(2, '0')} ${months[date.month - 1]} ${date.year}';
  }

  /// Format ke ISO untuk disimpan ke Firestore
  String _formatStorage(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _selectedDob ?? DateTime(now.year - 20, now.month, now.day);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1920),
      lastDate: now,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFB51419),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Color(0xFF333333),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFB51419),
                textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() => _selectedDob = picked);
    }
  }

  void _handleSignUp() async {
    final username = _usernameController.text.trim();
    final fullName = _fullNameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final mobile = _mobileController.text.trim();

    if (_selectedDob == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Silakan pilih tanggal lahir Anda.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: const Color(0xFFB51419),
        ),
      );
      return;
    }

    if (_selectedGender == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Silakan pilih jenis kelamin Anda.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: const Color(0xFFB51419),
        ),
      );
      return;
    }

    final dob = _formatStorage(_selectedDob!);

    setState(() => _isLoading = true);

    try {
      final appUser = await AuthService.instance.signUpPatient(
        username: username,
        fullName: fullName,
        email: email,
        password: password,
        phoneNumber: mobile,
        dob: dob,
        gender: _selectedGender!,
      );

      if (!mounted) return;

      final syncErr = AuthService.instance.lastSatuSehatSyncError;
      final String successMsg;
      final Color snackColor;
      if (appUser.isSatuSehatLive) {
        successMsg =
            'Pendaftaran berhasil! Otomatis terdaftar SATUSEHAT Live (IHS: ${appUser.satusehatIhsNumber}).';
        snackColor = const Color(0xFF2E7D32);
      } else if (syncErr != null && syncErr.isNotEmpty) {
        successMsg =
            'Akun D-Care berhasil dibuat, tetapi auto-POST SATUSEHAT tertunda: $syncErr';
        snackColor = const Color(0xFFE65100);
      } else if (appUser.isSatuSehatConnected) {
        successMsg =
            'Pendaftaran berhasil! Selamat datang, ${appUser.fullName} (Mode Simulasi IHS: ${appUser.satusehatIhsNumber}).';
        snackColor = const Color(0xFF2E7D32);
      } else {
        successMsg = 'Pendaftaran berhasil! Selamat datang, ${appUser.fullName}.';
        snackColor = const Color(0xFF2E7D32);
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            successMsg,
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: snackColor,
          duration: Duration(seconds: syncErr != null ? 6 : 4),
        ),
      );

      // Langsung ke PatientHome setelah daftar
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => PatientDashboardScreen(
            patientName: appUser.fullName.isNotEmpty ? appUser.fullName : 'Pasien',
          ),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceAll('Exception: ', ''),
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: const Color(0xFFB51419),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: const Color(0xfff06292),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: _handleBack,
          ),
        centerTitle: true,
        title: Text(
          'Daftar Akun',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Username Akun
              FigmaAuthField(
                label: 'Username Akun',
                hintText: 'Masukkan username akun login',
                controller: _usernameController,
              ),
              const SizedBox(height: 14),

              // Username Profil (Nama Lengkap)
              FigmaAuthField(
                label: 'Username Profil',
                hintText: 'Masukkan nama / username profil Anda',
                controller: _fullNameController,
              ),
              const SizedBox(height: 14),

              // Password
              FigmaAuthField(
                label: 'Password',
                hintText: '••••••••••••',
                controller: _passwordController,
                isPassword: true,
              ),
              const SizedBox(height: 14),

              // Email
              FigmaAuthField(
                label: 'Email',
                hintText: 'example@example.com',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 14),

              // Mobile Number
              FigmaAuthField(
                label: 'Nomor Telepon',
                hintText: '0812xxxxxxxx',
                controller: _mobileController,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 14),

              // ─── Tanggal Lahir — Date Picker ───────────────────────
              Text(
                'Tanggal Lahir',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: _pickDate,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF0F0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _selectedDob != null
                          ? const Color(0xFFB51419).withValues(alpha: 0.55)
                          : const Color(0xFFE8E8E8),
                      width: 1.3,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_month_rounded,
                        size: 20,
                        color: _selectedDob != null
                            ? const Color(0xFFB51419)
                            : const Color(0xFFBBBBBB),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _selectedDob != null
                              ? _formatDisplay(_selectedDob!)
                              : 'Pilih tanggal lahir Anda',
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            color: _selectedDob != null
                                ? const Color(0xFF222222)
                                : const Color(0xFFBBBBBB),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 26,
                        color: _selectedDob != null
                            ? const Color(0xFFB51419)
                            : const Color(0xFFBBBBBB),
                      ),
                    ],
                  ),
                ),
              ),
              // ──────────────────────────────────────────────────────

              const SizedBox(height: 14),

              // ─── Jenis Kelamin ─────────────────────────────────────
              Text(
                'Jenis Kelamin',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _buildGenderOption(
                      value: 'male',
                      label: 'Laki-laki',
                      icon: Icons.male_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildGenderOption(
                      value: 'female',
                      label: 'Perempuan',
                      icon: Icons.female_rounded,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Terms & Privacy
              Text(
                'Dengan mendaftar, Anda menyetujui Syarat Layanan & Kebijakan Privasi kami.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFF888888),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 22),

              // Sign Up Button
              FigmaRedButton(
                text: 'Daftar',
                isLoading: _isLoading,
                onPressed: _handleSignUp,
              ),
              const SizedBox(height: 24),

              // Already have an account?
              Center(
                child: GestureDetector(
                  onTap: _handleBack,
                  child: RichText(
                    text: TextSpan(
                      text: 'Sudah punya akun? ',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: const Color(0xFF666666),
                      ),
                      children: [
                        TextSpan(
                          text: 'Masuk',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFB51419),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    ),
  );
}

  Widget _buildGenderOption({
    required String value,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _selectedGender == value;
    return GestureDetector(
      onTap: () => setState(() => _selectedGender = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFCE4EC) : const Color(0xFFFFF0F0),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFB51419)
                : const Color(0xFFE8E8E8),
            width: isSelected ? 1.5 : 1.2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 19,
              color: isSelected
                  ? const Color(0xFFB51419)
                  : const Color(0xFF9E9E9E),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? const Color(0xFFB51419)
                    : const Color(0xFF555555),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
