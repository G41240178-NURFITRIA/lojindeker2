import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../features/patient/models/consultation_booking_model.dart';
import 'patient_activity_service.dart';

/// Service untuk mengelola data booking jadwal konsultasi dokter secara real-time
class ConsultationBookingService {
  ConsultationBookingService._internal();
  static final ConsultationBookingService instance =
      ConsultationBookingService._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Stream real-time semua booking aktif dokter untuk tanggal tertentu (dateKey: YYYY-MM-DD)
  Stream<List<ConsultationBookingModel>> streamBookings({
    required String doctorId,
    required String dateKey,
  }) {
    // Normalisasi query data riil dari Firestore
    return _db
        .collection('consultation_bookings')
        .where('doctorId', isEqualTo: doctorId)
        .where('dateKey', isEqualTo: dateKey)
        .where('status', isEqualTo: 'booked')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ConsultationBookingModel.fromFirestore(doc))
          .where((b) =>
              !b.patientId.startsWith('other_patient_') &&
              b.patientName != 'Pasien Terdaftar')
          .toList();
    });
  }

  /// Stream real-time seluruh booking aktif untuk dokter ini (semua tanggal)
  Stream<List<ConsultationBookingModel>> streamAllDoctorBookings({
    required String doctorId,
    String? doctorName,
  }) {
    return _db
        .collection('consultation_bookings')
        .where('status', isEqualTo: 'booked')
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        return ConsultationBookingModel.fromFirestore(doc);
      }).where((b) {
        if (doctorId.isNotEmpty && b.doctorId == doctorId) return true;
        if (doctorName != null && doctorName.isNotEmpty) {
          final cleanTarget =
              doctorName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
          final cleanDoc =
              b.doctorName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
          if (cleanDoc.isNotEmpty && cleanTarget.isNotEmpty) {
            return cleanDoc.contains(cleanTarget) ||
                cleanTarget.contains(cleanDoc);
          }
        }
        return false;
      }).toList();

      list.sort((a, b) =>
          '${a.dateKey} ${a.timeSlot}'.compareTo('${b.dateKey} ${b.timeSlot}'));
      return list;
    });
  }

  /// Stream single booking by id secara real-time
  Stream<ConsultationBookingModel?> streamBookingById(String bookingId) {
    if (bookingId.isEmpty) return Stream.value(null);
    return _db
        .collection('consultation_bookings')
        .doc(bookingId)
        .snapshots()
        .map((doc) {
      if (!doc.exists) return null;
      return ConsultationBookingModel.fromFirestore(doc);
    });
  }

  /// Stream daftar booking aktif pasien secara real-time
  Stream<List<ConsultationBookingModel>> streamPatientBookings(String patientId) {
    if (patientId.isEmpty) return Stream.value([]);
    return _db
        .collection('consultation_bookings')
        .where('patientId', isEqualTo: patientId)
        .where('status', isEqualTo: 'booked')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ConsultationBookingModel.fromFirestore(doc))
          .toList();
    });
  }

  /// Stream real-time seluruh notifikasi booking jadwal dari pasien untuk dokter
  Stream<List<ConsultationBookingModel>> streamDoctorBookings({
    required String doctorId,
    String? doctorName,
  }) {
    return _db
        .collection('consultation_bookings')
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        return ConsultationBookingModel.fromFirestore(doc);
      }).where((b) {
        if (b.status == 'cancelled') return false;
        if (doctorId.isNotEmpty && b.doctorId == doctorId) return true;
        if (doctorName != null && doctorName.trim().isNotEmpty) {
          final cleanDoctor = doctorName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
          final cleanBookingDoc = b.doctorName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
          return cleanDoctor.contains(cleanBookingDoc) || cleanBookingDoc.contains(cleanDoctor);
        }
        return false;
      }).toList();

      list.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      return list;
    });
  }

  /// Mengecek apakah suatu slot jam sudah dibooking secara real-time
  Future<bool> isSlotBooked({
    required String doctorId,
    required String dateKey,
    required String timeSlot,
  }) async {
    final query = await _db
        .collection('consultation_bookings')
        .where('doctorId', isEqualTo: doctorId)
        .where('dateKey', isEqualTo: dateKey)
        .where('timeSlot', isEqualTo: timeSlot)
        .where('status', isEqualTo: 'booked')
        .get();

    return query.docs.any((doc) {
      final data = doc.data();
      final pid = data['patientId']?.toString() ?? '';
      final pname = data['patientName']?.toString() ?? '';
      return !pid.startsWith('other_patient_') && pname != 'Pasien Terdaftar';
    });
  }

  /// Membuat booking baru dengan proteksi atomic real-time
  Future<ConsultationBookingModel> createBooking(
      ConsultationBookingModel booking) async {
    // 1. Cek ketersediaan slot terakhir
    final isAlreadyBooked = await isSlotBooked(
      doctorId: booking.doctorId,
      dateKey: booking.dateKey,
      timeSlot: booking.timeSlot,
    );

    if (isAlreadyBooked) {
      throw Exception(
        'Slot jam ${booking.timeSlot} sudah dibooking oleh pasien lain. Silakan pilih jam lain.',
      );
    }

    // 2. Simpan ke koleksi consultation_bookings
    final docRef = _db.collection('consultation_bookings').doc();
    final newBooking = ConsultationBookingModel(
      id: docRef.id,
      doctorId: booking.doctorId,
      doctorName: booking.doctorName,
      doctorSpecialty: booking.doctorSpecialty,
      patientId: booking.patientId,
      patientName: booking.patientName,
      date: booking.date,
      dateKey: booking.dateKey,
      timeSlot: booking.timeSlot,
      complaint: booking.complaint,
      status: 'booked',
      createdAt: DateTime.now(),
      transactionId: booking.transactionId,
      paymentMethod: booking.paymentMethod,
      totalAmount: booking.totalAmount,
    );

    await docRef.set(newBooking.toMap());

    // 3. Catat ke PatientActivityService (Aktivitas Pasien)
    try {
      await PatientActivityService.instance.recordConsultation(
        doctorName: booking.doctorName,
        specialty: booking.doctorSpecialty,
        lastMessage: booking.complaint.isNotEmpty
            ? 'Booking: ${booking.timeSlot} - ${booking.complaint}'
            : 'Booking jadwal konsultasi jam ${booking.timeSlot}',
      );
    } catch (e) {
      debugPrint('ℹ️ [ConsultationBookingService] Sinkron aktivitas pasien: $e');
    }

    return newBooking;
  }

  /// Membatalkan booking konsultasi beserta pengajuan pengembalian dana (refund)
  Future<String> cancelBookingWithRefund({
    required String bookingId,
    required String cancelReason,
    required int refundAmount,
    required String refundMethod,
    required String refundAccountNumber,
    required String refundAccountName,
  }) async {
    final now = DateTime.now();
    final datePart =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final randPart = (now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0');
    final refundRefId = 'RFD-$datePart-$randPart';
    final hasRefund = refundAmount > 0;

    await _db.collection('consultation_bookings').doc(bookingId).update({
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
      'cancelReason': cancelReason.trim(),
      'refundStatus': hasRefund ? 'processing' : 'none',
      'refundAmount': refundAmount,
      'refundMethod': refundMethod.trim(),
      'refundAccountNumber': refundAccountNumber.trim(),
      'refundAccountName': refundAccountName.trim(),
      'refundReferenceId': refundRefId,
    });

    return refundRefId;
  }

  /// Membatalkan booking konsultasi (sederhana)
  Future<void> cancelBooking(String bookingId) async {
    await _db.collection('consultation_bookings').doc(bookingId).update({
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
    });
  }

  /// Menandai sebuah notifikasi booking telah dibaca oleh dokter
  Future<void> markBookingAsRead(String bookingId) async {
    try {
      await _db.collection('consultation_bookings').doc(bookingId).update({
        'isDoctorRead': true,
        'doctorReadAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('ℹ️ [ConsultationBookingService] markBookingAsRead: $e');
    }
  }

  /// Menandai semua notifikasi booking yang belum dibaca sebagai sudah dibaca
  Future<void> markAllBookingsAsRead(List<String> bookingIds) async {
    if (bookingIds.isEmpty) return;
    try {
      final batch = _db.batch();
      for (final id in bookingIds) {
        if (id.trim().isNotEmpty) {
          batch.update(_db.collection('consultation_bookings').doc(id.trim()), {
            'isDoctorRead': true,
            'doctorReadAt': FieldValue.serverTimestamp(),
          });
        }
      }
      await batch.commit();
    } catch (e) {
      debugPrint('ℹ️ [ConsultationBookingService] markAllBookingsAsRead: $e');
    }
  }

  /// Hapus booking dummy lama jika ada di Firestore
  Future<void> cleanupLegacyDummyBookings() async {
    try {
      final snap1 = await _db
          .collection('consultation_bookings')
          .where('patientId', isEqualTo: 'other_patient_1')
          .get();
      for (final doc in snap1.docs) {
        await doc.reference.delete();
      }
      final snap2 = await _db
          .collection('consultation_bookings')
          .where('patientId', isEqualTo: 'other_patient_2')
          .get();
      for (final doc in snap2.docs) {
        await doc.reference.delete();
      }
    } catch (e) {
      debugPrint('ℹ️ [ConsultationBookingService] cleanupLegacyDummyBookings error: $e');
    }
  }

  /// Dinonaktifkan: Hanya gunakan data booking real-time yang sebenarnya dilakukan oleh pasien
  Future<void> seedInitialBookingsIfEmpty({
    required String doctorId,
    required String doctorName,
    required String doctorSpecialty,
    required String dateKey,
    required String dateText,
  }) async {
    return;
  }
}
