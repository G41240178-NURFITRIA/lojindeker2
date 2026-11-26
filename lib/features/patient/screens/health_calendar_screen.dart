import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/services/consultation_booking_service.dart';
import '../models/consultation_booking_model.dart';
import 'consultation_list_screen.dart';

enum HealthEventType {
  doctorAppointment,
  medication,
  bloodSugarCheck,
  labTest,
}

class HealthEvent {
  final String id;
  final String title;
  final String subtitle;
  final String time;
  final DateTime date;
  final HealthEventType type;
  final String location;
  final String doctorName;
  bool isCompleted;

  HealthEvent({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.time,
    required this.date,
    required this.type,
    this.location = '',
    this.doctorName = '',
    this.isCompleted = false,
  });
}

class HealthCalendarScreen extends StatefulWidget {
  final DateTime? initialDate;
  final HealthEvent? newEvent;

  const HealthCalendarScreen({
    super.key,
    this.initialDate,
    this.newEvent,
  });

  @override
  State<HealthCalendarScreen> createState() => _HealthCalendarScreenState();
}

class _HealthCalendarScreenState extends State<HealthCalendarScreen> {
  static const Color _primaryPink = Color(0xFFF06292);
  static const Color _darkRose = Color(0xFFD81B60);
  static const Color _maroon = Color(0xFFB81018);
  static const Color _eventDotRed = Color(0xFFE53935);

  late DateTime _selectedDate;
  late DateTime _currentMonth;

  final List<HealthEvent> _events = [];
  StreamSubscription<List<ConsultationBookingModel>>? _bookingsSub;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final targetDate = widget.initialDate ?? now;
    _selectedDate = DateTime(targetDate.year, targetDate.month, targetDate.day);
    _currentMonth = DateTime(targetDate.year, targetDate.month, 1);

    if (widget.newEvent != null) {
      _events.add(widget.newEvent!);
    }

    _listenConsultationBookings();
  }

  @override
  void dispose() {
    _bookingsSub?.cancel();
    super.dispose();
  }

  DateTime _parseBookingDate(ConsultationBookingModel booking) {
    if (booking.dateKey.contains('-')) {
      final parts = booking.dateKey.split('-');
      if (parts.length >= 3) {
        final year = int.tryParse(parts[0].trim());
        final month = int.tryParse(parts[1].trim());
        final day = int.tryParse(parts[2].trim());
        if (year != null && month != null && day != null) {
          return DateTime(year, month, day);
        }
      }
    }
    final fallback = booking.createdAt ?? DateTime.now();
    return DateTime(fallback.year, fallback.month, fallback.day);
  }

  HealthEvent _mapBookingToEvent(ConsultationBookingModel booking) {
    final parsedDate = _parseBookingDate(booking);
    final rawTime = booking.timeSlot.trim();
    final formattedTime = rawTime.isEmpty
        ? '-'
        : (rawTime.toUpperCase().contains('WIB') ? rawTime : '$rawTime WIB');
    final specialty = booking.doctorSpecialty.trim();
    final complaint = booking.complaint.trim();

    return HealthEvent(
      id: booking.id,
      title: specialty.isNotEmpty
          ? 'Konsultasi $specialty'
          : 'Konsultasi Dokter',
      subtitle: complaint.isNotEmpty
          ? complaint
          : 'Jadwal konsultasi dokter terjadwal',
      time: formattedTime,
      date: parsedDate,
      type: HealthEventType.doctorAppointment,
      doctorName: booking.doctorName.trim(),
    );
  }

  void _listenConsultationBookings() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      setState(() => _isLoading = false);
      return;
    }

    _bookingsSub = ConsultationBookingService.instance
        .streamPatientBookings(uid)
        .listen(
      (bookings) {
        if (!mounted) return;
        final mapped = bookings.map(_mapBookingToEvent).toList();
        if (widget.newEvent != null &&
            !mapped.any((e) => e.id == widget.newEvent!.id)) {
          mapped.insert(0, widget.newEvent!);
        }
        mapped.sort((a, b) => a.time.compareTo(b.time));

        setState(() {
          _events
            ..clear()
            ..addAll(mapped);
          _isLoading = false;
        });
      },
      onError: (_) {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      },
    );
  }

  void _previousMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    });
  }

  List<HealthEvent> _getEventsForDate(DateTime date) {
    return _events.where((e) {
      return e.date.year == date.year &&
          e.date.month == date.month &&
          e.date.day == date.day;
    }).toList();
  }

  bool _hasEventsOnDate(DateTime date) {
    return _events.any((e) =>
        e.date.year == date.year &&
        e.date.month == date.month &&
        e.date.day == date.day);
  }

  Widget _buildMonthHeader() {
    final monthNames = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    final monthStr =
        '${monthNames[_currentMonth.month - 1]} ${_currentMonth.year}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded,
                color: _maroon, size: 28),
            onPressed: _previousMonth,
          ),
          Text(
            monthStr,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF141414),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded,
                color: _maroon, size: 28),
            onPressed: _nextMonth,
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarGrid() {
    final daysInMonth =
        DateTime(_currentMonth.year, _currentMonth.month + 1, 0).day;
    final firstWeekday =
        DateTime(_currentMonth.year, _currentMonth.month, 1).weekday; // 1 = Mon, 7 = Sun

    final weekTitles = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Weekday header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: weekTitles.map((w) {
              final isWeekend = w == 'Sab' || w == 'Min';
              return Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isWeekend ? _darkRose : const Color(0xFF757575),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // Days Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 42, // 6 rows max
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemBuilder: (context, index) {
              final dayOffset = index - (firstWeekday - 1);
              if (dayOffset < 0 || dayOffset >= daysInMonth) {
                return const SizedBox.shrink();
              }

              final dayNum = dayOffset + 1;
              final thisDate =
                  DateTime(_currentMonth.year, _currentMonth.month, dayNum);
              final isSelected = _selectedDate.year == thisDate.year &&
                  _selectedDate.month == thisDate.month &&
                  _selectedDate.day == thisDate.day;
              final now = DateTime.now();
              final isToday = now.year == thisDate.year &&
                  now.month == thisDate.month &&
                  now.day == thisDate.day;
              final hasEvent = _hasEventsOnDate(thisDate);

              return InkWell(
                onTap: () {
                  setState(() {
                    _selectedDate = thisDate;
                  });
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _primaryPink
                        : (isToday
                            ? const Color(0xFFFFF0F5)
                            : Colors.transparent),
                    borderRadius: BorderRadius.circular(10),
                    border: isToday && !isSelected
                        ? Border.all(color: _primaryPink, width: 1.2)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: isSelected || isToday
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : (isToday ? _maroon : const Color(0xFF212121)),
                        ),
                      ),
                      if (hasEvent)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.white : _eventDotRed,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEventCard(HealthEvent event) {
    Color badgeColor;
    Color iconBg;
    IconData icon;
    String badgeText;

    switch (event.type) {
      case HealthEventType.doctorAppointment:
        badgeColor = const Color(0xFF1976D2);
        iconBg = const Color(0xFFE3F2FD);
        icon = Icons.local_hospital_rounded;
        badgeText = 'Konsultasi Dokter';
        break;
      case HealthEventType.medication:
        badgeColor = _darkRose;
        iconBg = const Color(0xFFFCE4EC);
        icon = Icons.medication_rounded;
        badgeText = 'Minum Obat';
        break;
      case HealthEventType.bloodSugarCheck:
        badgeColor = const Color(0xFFE65100);
        iconBg = const Color(0xFFFFF3E0);
        icon = Icons.bloodtype_rounded;
        badgeText = 'Cek Gula Darah';
        break;
      case HealthEventType.labTest:
        badgeColor = const Color(0xFF388E3C);
        iconBg = const Color(0xFFE8F5E9);
        icon = Icons.biotech_rounded;
        badgeText = 'Uji Laboratorium';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFCE4EC),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: badgeColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: GoogleFonts.poppins(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: badgeColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      event.title,
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF141414),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            event.subtitle,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: const Color(0xFF616161),
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.access_time_rounded,
                  size: 14, color: _primaryPink),
              const SizedBox(width: 4),
              Text(
                event.time,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF424242),
                ),
              ),
              if (event.doctorName.isNotEmpty) ...[
                const SizedBox(width: 12),
                const Icon(Icons.person_pin_rounded,
                    size: 14, color: _primaryPink),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    event.doctorName,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF616161),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ] else if (event.location.isNotEmpty) ...[
                const SizedBox(width: 12),
                const Icon(Icons.location_on_rounded,
                    size: 14, color: _primaryPink),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    event.location,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF616161),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dailyEvents = _getEventsForDate(_selectedDate);
    final monthNames = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    final selectedDateStr =
        '${_selectedDate.day} ${monthNames[_selectedDate.month - 1]} ${_selectedDate.year}';

    return Scaffold(
      backgroundColor: const Color(0xFFFFF0F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF06292),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Kalender Kesehatan',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Monthly Header
              _buildMonthHeader(),
              const SizedBox(height: 12),

              // Calendar Grid
              _buildCalendarGrid(),
              const SizedBox(height: 16),

              // Tombol Jadwal Dokter Full Width (selebar kalender)
              SizedBox(
                width: double.infinity,
                child: InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ConsultationListScreen(),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF8BBD0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.medical_services_outlined,
                          size: 18,
                          color: _darkRose,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Jadwal Dokter',
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _darkRose,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Selected Date Header
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Agenda: $selectedDateStr',
                    style: GoogleFonts.poppins(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF212121),
                    ),
                  ),
                  Text(
                    dailyEvents.isEmpty
                        ? 'Tidak ada agenda pada hari ini'
                        : '${dailyEvents.length} agenda konsultasi terjadwal',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF757575),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Events List for Selected Day
              if (_isLoading && _events.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFCE4EC)),
                  ),
                  child: const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryPink),
                    ),
                  ),
                )
              else if (dailyEvents.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 32,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFCE4EC)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.event_available_rounded,
                        size: 44,
                        color: Color(0xFFBDBDBD),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tidak ada agenda pada hari ini',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF616161),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...dailyEvents.map((e) => _buildEventCard(e)),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
