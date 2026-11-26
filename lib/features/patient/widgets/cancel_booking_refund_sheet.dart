import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/consultation_booking_service.dart';
import '../models/consultation_booking_model.dart';

String formatRupiah(int amount) {
  final formatted = amount.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
  return 'Rp $formatted';
}

/// Menampilkan bottom sheet pembatalan booking & pengajuan pengembalian dana (refund).
/// Mengembalikan `true` jika booking berhasil dibatalkan.
Future<bool> showCancelBookingRefundSheet(
  BuildContext context,
  ConsultationBookingModel booking,
) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _CancelBookingRefundModal(booking: booking),
  );
  return result == true;
}

/// Menampilkan bottom sheet detail status pembatalan & pengembalian dana.
Future<void> showRefundDetailSheet(
  BuildContext context,
  ConsultationBookingModel booking,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _RefundDetailModal(booking: booking),
  );
}

class _CancelBookingRefundModal extends StatefulWidget {
  final ConsultationBookingModel booking;

  const _CancelBookingRefundModal({required this.booking});

  @override
  State<_CancelBookingRefundModal> createState() =>
      _CancelBookingRefundModalState();
}

class _CancelBookingRefundModalState extends State<_CancelBookingRefundModal> {
  static const Color _primaryPink = Color(0xFFD81B60);
  static const Color _softPinkBg = Color(0xFFFFF4F7);
  static const Color _pinkBorder = Color(0xFFF8BBD0);

  static const List<String> _presetReasons = [
    'Jadwal berhalangan / bentrok',
    'Ingin mengganti jadwal atau dokter',
    'Keluhan sudah membaik',
    'Salah memilih jadwal konsultasi',
    'Alasan lainnya',
  ];

  String _selectedReason = _presetReasons.first;
  String _selectedRefundCategory = 'va'; // 'qris', 'va', 'gopay'
  String _selectedBank = 'mandiri'; // 'mandiri', 'bri', 'bni', 'bca'
  final TextEditingController _customReasonCtrl = TextEditingController();
  final TextEditingController _accountNumberCtrl = TextEditingController();
  late final TextEditingController _accountNameCtrl;

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final initialMethod = (widget.booking.paymentMethod ?? '').toLowerCase();
    if (initialMethod.contains('qris')) {
      _selectedRefundCategory = 'qris';
    } else if (initialMethod.contains('gopay')) {
      _selectedRefundCategory = 'gopay';
    } else {
      _selectedRefundCategory = 'va';
      if (initialMethod.contains('bca')) {
        _selectedBank = 'bca';
      } else if (initialMethod.contains('bri')) {
        _selectedBank = 'bri';
      } else if (initialMethod.contains('bni')) {
        _selectedBank = 'bni';
      } else {
        _selectedBank = 'mandiri';
      }
    }
    _accountNameCtrl = TextEditingController(
      text: widget.booking.patientName.trim().isNotEmpty &&
              widget.booking.patientName.trim() != 'Pasien'
          ? widget.booking.patientName.trim()
          : '',
    );
  }

  @override
  void dispose() {
    _customReasonCtrl.dispose();
    _accountNumberCtrl.dispose();
    _accountNameCtrl.dispose();
    super.dispose();
  }

  int get _refundAmount => widget.booking.totalAmount ?? 52500;

  String get _bankShortName {
    switch (_selectedBank) {
      case 'bri':
        return 'BRI';
      case 'bni':
        return 'BNI';
      case 'bca':
        return 'BCA';
      case 'mandiri':
      default:
        return 'Mandiri';
    }
  }

  String get _bankFullName {
    switch (_selectedBank) {
      case 'bri':
        return 'Bank Rakyat Indonesia (BRI)';
      case 'bni':
        return 'Bank Negara Indonesia (BNI)';
      case 'bca':
        return 'Bank Central Asia (BCA)';
      case 'mandiri':
      default:
        return 'Bank Mandiri';
    }
  }

  String get _selectedRefundMethodLabel {
    if (_selectedRefundCategory == 'qris') return 'QRIS';
    if (_selectedRefundCategory == 'gopay') return 'GoPay';
    return 'Virtual Account ($_bankShortName)';
  }

  bool get _isEwalletOrQris =>
      _selectedRefundCategory == 'gopay' || _selectedRefundCategory == 'qris';

  Future<void> _submitCancellation() async {
    final finalReason = _selectedReason == 'Alasan lainnya'
        ? _customReasonCtrl.text.trim()
        : _selectedReason;

    if (finalReason.isEmpty) {
      setState(() => _errorMessage = 'Mohon tuliskan alasan pembatalan Anda.');
      return;
    }

    if (_refundAmount > 0) {
      if (_accountNumberCtrl.text.trim().length < 6) {
        setState(() => _errorMessage = _isEwalletOrQris
            ? 'Masukkan nomor HP / akun tujuan pengembalian dana yang valid.'
            : 'Masukkan nomor rekening $_bankFullName tujuan pengembalian dana yang valid.');
        return;
      }
      if (_accountNameCtrl.text.trim().isEmpty) {
        setState(() =>
            _errorMessage = 'Masukkan nama pemilik rekening / akun tujuan.');
        return;
      }
    }

    setState(() {
      _errorMessage = null;
      _isSubmitting = true;
    });

    try {
      final methodLabel = _selectedRefundMethodLabel;
      final refId =
          await ConsultationBookingService.instance.cancelBookingWithRefund(
        bookingId: widget.booking.id,
        cancelReason: finalReason,
        refundAmount: _refundAmount,
        refundMethod: methodLabel,
        refundAccountNumber: _accountNumberCtrl.text.trim(),
        refundAccountName: _accountNameCtrl.text.trim(),
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);

      // Tampilkan ringkasan bukti pembatalan & refund
      await showDialog<void>(
        context: context,
        builder: (dCtx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          contentPadding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFFE8F5E9),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF2E7D32),
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Pembatalan & Refund Diajukan',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1F1F1F),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Jadwal booking telah dibatalkan. Dana sebesar ${formatRupiah(_refundAmount)} sedang diproses ke $methodLabel Anda.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: const Color(0xFF616161),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _softPinkBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _pinkBorder),
                ),
                child: Column(
                  children: [
                    _receiptLine('Kode Refund', refId, isBold: true),
                    const SizedBox(height: 5),
                    _receiptLine('Nominal Refund', formatRupiah(_refundAmount)),
                    const SizedBox(height: 5),
                    _receiptLine('Tujuan', '$methodLabel (${_accountNumberCtrl.text.trim()})'),
                    const SizedBox(height: 5),
                    _receiptLine('Estimasi', '1–3 hari kerja'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(dCtx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'Mengerti',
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Gagal membatalkan booking: $e';
      });
    }
  }

  Widget _receiptLine(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            color: const Color(0xFF757575),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
              color: isBold ? _primaryPink : const Color(0xFF222222),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 12, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFCE4EC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.event_busy_rounded,
                    color: _primaryPink,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Batalkan Booking & Refund',
                        style: GoogleFonts.poppins(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1F1F1F),
                        ),
                      ),
                      Text(
                        'Pengembalian dana 100% sebelum sesi dimulai',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: const Color(0xFF757575),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isSubmitting ? null : () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF616161)),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: _pinkBorder),

          // Scrollable Form Content
          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Ringkasan Booking & Nominal Refund
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _softPinkBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _pinkBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                widget.booking.doctorName,
                                style: GoogleFonts.poppins(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF4A0012),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F5E9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Refund 100%',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF2E7D32),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.booking.date.isNotEmpty ? widget.booking.date : widget.booking.dateKey} • Jam ${widget.booking.timeSlot} WIB',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF616161),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1, color: _pinkBorder),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Total Dana Dikembalikan',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF424242),
                              ),
                            ),
                            Text(
                              formatRupiah(_refundAmount),
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _primaryPink,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 1. Alasan Pembatalan
                  Text(
                    'Alasan Pembatalan',
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF222222),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _presetReasons.map((reason) {
                      final isSelected = _selectedReason == reason;
                      return InkWell(
                        onTap: () => setState(() => _selectedReason = reason),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFFCE4EC)
                                : const Color(0xFFF9F9F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? _primaryPink
                                  : Colors.grey.shade300,
                              width: isSelected ? 1.3 : 1,
                            ),
                          ),
                          child: Text(
                            reason,
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected
                                  ? _primaryPink
                                  : const Color(0xFF555555),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  if (_selectedReason == 'Alasan lainnya') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _customReasonCtrl,
                      maxLines: 2,
                      style: GoogleFonts.poppins(fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: 'Tuliskan alasan pembatalan Anda...',
                        hintStyle: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                        filled: true,
                        fillColor: _softPinkBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _pinkBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _pinkBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: _primaryPink,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],

                  if (_refundAmount > 0) ...[
                    const SizedBox(height: 18),

                    // 2. Tujuan Pengembalian Dana (disamakan dengan metode pembayaran awal: QRIS, Virtual Account, GoPay)
                    Text(
                      'Metode Pengembalian Dana (Refund)',
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF222222),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildRefundPaymentOptions(),

                    const SizedBox(height: 14),

                    // Nomor Rekening / E-Wallet
                    Text(
                      _selectedRefundCategory == 'gopay'
                          ? 'Nomor HP GoPay'
                          : (_selectedRefundCategory == 'qris'
                              ? 'Nomor HP E-Wallet / Rekening QRIS'
                              : 'Nomor Rekening $_bankFullName'),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF424242),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _accountNumberCtrl,
                      keyboardType: TextInputType.number,
                      style: GoogleFonts.poppins(fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: _isEwalletOrQris
                            ? 'Contoh: 081234567890'
                            : 'Contoh: 1234567890',
                        hintStyle: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                        prefixIcon: Icon(
                          _selectedRefundCategory == 'qris'
                              ? Icons.qr_code_2_rounded
                              : (_selectedRefundCategory == 'gopay'
                                  ? Icons.account_balance_wallet_outlined
                                  : Icons.account_balance_outlined),
                          size: 18,
                          color: _primaryPink,
                        ),
                        filled: true,
                        fillColor: _softPinkBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _pinkBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _pinkBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: _primaryPink,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Nama Pemilik Akun / Rekening
                    Text(
                      'Nama Pemilik Rekening / Akun',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF424242),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _accountNameCtrl,
                      textCapitalization: TextCapitalization.words,
                      style: GoogleFonts.poppins(fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: 'Masukkan nama sesuai rekening/e-wallet',
                        hintStyle: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                        prefixIcon: const Icon(
                          Icons.person_outline_rounded,
                          size: 18,
                          color: _primaryPink,
                        ),
                        filled: true,
                        fillColor: _softPinkBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _pinkBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _pinkBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: _primaryPink,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // Info Estimasi
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFFE082)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 17,
                          color: Color(0xFFE65100),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Slot jadwal dokter akan otomatis dibuka kembali setelah dibatalkan. Proses pengembalian dana membutuhkan waktu 1–3 hari kerja.',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF795548),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFEF9A9A)),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFFC62828),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),

                  // Tombol Aksi
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: BorderSide(color: Colors.grey.shade300),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'Kembali',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF616161),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: _isSubmitting ? null : _submitCancellation,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.cancel_outlined, size: 17),
                          label: Text(
                            _isSubmitting
                                ? 'Memproses...'
                                : 'Konfirmasi Batal & Refund',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD32F2F),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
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

  /// Pilihan Metode Pengembalian Dana (disamakan dengan metode pembayaran awal)
  Widget _buildRefundPaymentOptions() {
    final isVaSelected = _selectedRefundCategory == 'va';

    return Column(
      children: [
        // 1. QRIS
        _buildPaymentOptionCard(
          id: 'qris',
          title: 'QRIS',
          subtitle: 'Pengembalian ke e-wallet atau m-banking apa saja',
          icon: Icons.qr_code_2_rounded,
        ),
        const SizedBox(height: 10),

        // 2. Virtual Account + Pilihan Bank (Mandiri, BRI, BNI, BCA)
        _buildPaymentOptionCard(
          id: 'va',
          title: 'Virtual Account',
          subtitle: 'Transfer via ATM/m-banking ($_bankShortName)',
          icon: Icons.account_balance_outlined,
          extraContent: isVaSelected ? _buildBankSelector() : null,
        ),
        const SizedBox(height: 10),

        // 3. GoPay
        _buildPaymentOptionCard(
          id: 'gopay',
          title: 'GoPay',
          subtitle: 'Pengembalian ke saldo e-wallet GoPay',
          icon: Icons.account_balance_wallet_outlined,
        ),
      ],
    );
  }

  Widget _buildPaymentOptionCard({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
    Widget? extraContent,
  }) {
    final isSelected = _selectedRefundCategory == id;

    return InkWell(
      onTap: () => setState(() => _selectedRefundCategory = id),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFFE5406C) : const Color(0xFFEEEEEE),
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFCE7EE),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: _primaryPink, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1F1F1F),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: const Color(0xFF757575),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildRadioDot(isSelected),
              ],
            ),
            if (extraContent != null) extraContent,
          ],
        ),
      ),
    );
  }

  Widget _buildBankSelector() {
    const banks = [
      {'id': 'mandiri', 'name': 'Bank Mandiri'},
      {'id': 'bri', 'name': 'Bank Rakyat Indonesia'},
      {'id': 'bni', 'name': 'Bank Negara Indonesia'},
      {'id': 'bca', 'name': 'Bank Central Asia'},
    ];

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _pinkBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_rounded,
                  size: 14, color: Color(0xFFE5406C)),
              const SizedBox(width: 6),
              Text(
                'Pilih Bank Tujuan:',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFE5406C),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...banks.map((b) {
            final bankId = b['id']!;
            final isBankSelected = _selectedBank == bankId;

            return InkWell(
              onTap: () => setState(() => _selectedBank = bankId),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                decoration: BoxDecoration(
                  color: isBankSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isBankSelected
                        ? const Color(0xFFE5406C)
                        : const Color(0xFFEADBE0),
                    width: isBankSelected ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    _buildBankLogoBadge(bankId),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        b['name']!,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: isBankSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: const Color(0xFF222222),
                        ),
                      ),
                    ),
                    _buildRadioDot(isBankSelected, size: 18),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildRadioDot(bool isSelected, {double size = 20}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected ? const Color(0xFFE5406C) : const Color(0xFFBDBDBD),
          width: 2,
        ),
      ),
      child: isSelected
          ? Center(
              child: Container(
                width: size * 0.5,
                height: size * 0.5,
                decoration: const BoxDecoration(
                  color: Color(0xFFE5406C),
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBankLogoBadge(String bankId) {
    switch (bankId) {
      case 'mandiri':
        return Container(
          width: 64,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFD6E4F0), width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 24,
                  height: 4.5,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFB700), Color(0xFFFFD54F)],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                'mandiri',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: const Color(0xFF003D79),
                  height: 1.0,
                ),
              ),
            ],
          ),
        );

      case 'bri':
        return Container(
          width: 64,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFD6E4F0), width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: const Color(0xFF00529C),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Center(
                  child: Text(
                    'B',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'BRI',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF00529C),
                ),
              ),
            ],
          ),
        );

      case 'bni':
        return Container(
          width: 64,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFF3DCD4), width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 7,
                height: 15,
                decoration: BoxDecoration(
                  color: const Color(0xFFE55300),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'BNI',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF006677),
                ),
              ),
            ],
          ),
        );

      case 'bca':
      default:
        return Container(
          width: 64,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFD6E4F0), width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.shield_rounded,
                  size: 13, color: Color(0xFF005BAC)),
              const SizedBox(width: 3),
              Text(
                'BCA',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: const Color(0xFF005BAC),
                ),
              ),
            ],
          ),
        );
    }
  }
}

class _RefundDetailModal extends StatelessWidget {
  final ConsultationBookingModel booking;

  const _RefundDetailModal({required this.booking});

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '-';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hh:$mm WIB';
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = booking.refundStatus == 'completed';
    final statusLabel = isCompleted
        ? 'Dana Telah Dikembalikan'
        : 'Sedang Diproses (1–3 hari kerja)';
    final statusBg =
        isCompleted ? const Color(0xFFE8F5E9) : const Color(0xFFFFF8E1);
    final statusFg =
        isCompleted ? const Color(0xFF2E7D32) : const Color(0xFFE65100);
    final refundNominal = booking.refundAmount ?? booking.totalAmount ?? 0;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE4EC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.currency_exchange_rounded,
                  color: Color(0xFFD81B60),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Detail Pengembalian Dana',
                      style: GoogleFonts.poppins(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1F1F1F),
                      ),
                    ),
                    Text(
                      booking.doctorName,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF757575),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Color(0xFF616161)),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Status Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  isCompleted
                      ? Icons.check_circle_rounded
                      : Icons.hourglass_top_rounded,
                  size: 18,
                  color: statusFg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusLabel,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: statusFg,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4F7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF8BBD0)),
            ),
            child: Column(
              children: [
                _detailRow('Kode Referensi Refund', booking.refundReferenceId ?? '-', highlight: true),
                const Divider(height: 16, color: Color(0xFFF8BBD0)),
                _detailRow('Nominal Refund', formatRupiah(refundNominal), highlight: true),
                const SizedBox(height: 8),
                _detailRow('Metode Tujuan', booking.refundMethod ?? (booking.paymentMethod ?? '-')),
                const SizedBox(height: 8),
                _detailRow('No. Rekening / E-Wallet', booking.refundAccountNumber ?? '-'),
                const SizedBox(height: 8),
                _detailRow('Atas Nama', booking.refundAccountName ?? booking.patientName),
                const Divider(height: 16, color: Color(0xFFF8BBD0)),
                _detailRow('Jadwal Dibatalkan', '${booking.date.isNotEmpty ? booking.date : booking.dateKey} (${booking.timeSlot})'),
                const SizedBox(height: 8),
                _detailRow('Alasan Pembatalan', booking.cancelReason ?? '-'),
                const SizedBox(height: 8),
                _detailRow('Waktu Pembatalan', _formatDateTime(booking.cancelledAt)),
              ],
            ),
          ),

          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD81B60),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: Text(
                'Tutup',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool highlight = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11.5,
            color: const Color(0xFF757575),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
              color: highlight ? const Color(0xFFD81B60) : const Color(0xFF222222),
            ),
          ),
        ),
      ],
    );
  }
}
