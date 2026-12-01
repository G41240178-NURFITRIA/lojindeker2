/// Model data resource `Patient` sesuai standar HL7 FHIR R4 SATUSEHAT Kemenkes.
class SatuSehatPatient {
  /// IHS Number (contoh: `P02478375538`)
  final String ihsNumber;

  /// Nama lengkap resmi pasien di Master Patient Index (MPI) SATUSEHAT
  final String name;

  /// Jenis kelamin standar FHIR (`male` | `female` | `other` | `unknown`)
  final String gender;

  /// Tanggal lahir standar FHIR (`YYYY-MM-DD`)
  final String birthDate;

  /// Status aktif pasien di SATUSEHAT
  final bool active;

  /// Alamat singkat / kota (opsional, membantu verifikasi bila ada nama ganda)
  final String city;
  final String addressLine;

  /// `live` (dari server SATUSEHAT) atau `simulation` (mode simulasi Sandbox)
  final String sourceMode;

  /// Raw JSON resource FHIR R4 `Patient` untuk transparansi & inspeksi demo
  final Map<String, dynamic> rawFhirJson;

  const SatuSehatPatient({
    required this.ihsNumber,
    required this.name,
    required this.gender,
    required this.birthDate,
    this.active = true,
    this.city = '',
    this.addressLine = '',
    this.sourceMode = 'simulation',
    required this.rawFhirJson,
  });

  /// Label jenis kelamin ramah pengguna Indonesia.
  String get genderLabel {
    switch (gender.toLowerCase()) {
      case 'male':
        return 'Laki-laki';
      case 'female':
        return 'Perempuan';
      default:
        return 'Tidak diketahui';
    }
  }

  /// Parsing satu resource FHIR R4 `Patient` dari response API SATUSEHAT.
  factory SatuSehatPatient.fromFhirJson(
    Map<String, dynamic> resource, {
    String sourceMode = 'live',
  }) {
    // 1. Ambil IHS Number dari `id` atau `identifier[system=ihs-number]`
    String ihs = (resource['id'] ?? '').toString().trim();
    final identifiers = resource['identifier'];
    if (identifiers is List) {
      for (final item in identifiers) {
        if (item is Map) {
          final system = (item['system'] ?? '').toString().toLowerCase();
          final value = (item['value'] ?? '').toString().trim();
          if (system.contains('ihs-number') && value.isNotEmpty) {
            ihs = value;
            break;
          }
        }
      }
    }

    // 2. Ambil nama pasien dari `name[0].text` atau gabungan `given` + `family`
    String parsedName = '';
    final names = resource['name'];
    if (names is List && names.isNotEmpty) {
      final first = names.first;
      if (first is Map) {
        final text = (first['text'] ?? '').toString().trim();
        if (text.isNotEmpty) {
          parsedName = text;
        } else {
          final given = (first['given'] is List)
              ? (first['given'] as List).map((e) => e.toString()).join(' ')
              : '';
          final family = (first['family'] ?? '').toString().trim();
          parsedName = '$given $family'.trim();
        }
      }
    }

    // 3. Alamat / kota (opsional)
    String parsedCity = '';
    String parsedLine = '';
    final addresses = resource['address'];
    if (addresses is List && addresses.isNotEmpty) {
      final firstAddr = addresses.first;
      if (firstAddr is Map) {
        parsedCity = (firstAddr['city'] ?? '').toString().trim();
        if (firstAddr['line'] is List && (firstAddr['line'] as List).isNotEmpty) {
          parsedLine = (firstAddr['line'] as List).first.toString().trim();
        }
      }
    }

    return SatuSehatPatient(
      ihsNumber: ihs,
      name: parsedName.isNotEmpty ? parsedName : 'Pasien SATUSEHAT',
      gender: (resource['gender'] ?? 'unknown').toString().toLowerCase(),
      birthDate: (resource['birthDate'] ?? '').toString().trim(),
      active: resource['active'] is bool ? resource['active'] as bool : true,
      city: parsedCity,
      addressLine: parsedLine,
      sourceMode: sourceMode,
      rawFhirJson: Map<String, dynamic>.from(resource),
    );
  }

  /// Membangun struktur JSON resource FHIR R4 `Patient` sesuai profil SATUSEHAT.
  Map<String, dynamic> toFhirJson() {
    if (rawFhirJson.isNotEmpty) return rawFhirJson;
    return <String, dynamic>{
      'resourceType': 'Patient',
      'id': ihsNumber,
      'meta': <String, dynamic>{
        'profile': <String>[
          'https://fhir.kemkes.go.id/r4/StructureDefinition/Patient',
        ],
      },
      'identifier': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'official',
          'system': 'https://fhir.kemkes.go.id/id/ihs-number',
          'value': ihsNumber,
        },
      ],
      'active': active,
      'name': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'official',
          'text': name,
        },
      ],
      'gender': gender,
      'birthDate': birthDate,
      if (city.isNotEmpty || addressLine.isNotEmpty)
        'address': <Map<String, dynamic>>[
          <String, dynamic>{
            'use': 'home',
            if (addressLine.isNotEmpty) 'line': <String>[addressLine],
            if (city.isNotEmpty) 'city': city,
            'country': 'ID',
          },
        ],
    };
  }
}

/// Hasil pencarian `GET /fhir-r4/v1/Patient?name=...&birthdate=...&gender=...`.
class SatuSehatSearchResult {
  final List<SatuSehatPatient> patients;
  final Map<String, dynamic> rawBundleJson;
  final String requestUrl;
  final bool isSimulation;
  final DateTime fetchedAt;

  const SatuSehatSearchResult({
    required this.patients,
    required this.rawBundleJson,
    required this.requestUrl,
    required this.isSimulation,
    required this.fetchedAt,
  });

  int get total => patients.length;
  bool get isEmpty => patients.isEmpty;
}

/// Status koneksi SATUSEHAT yang tersimpan pada akun pasien D-Care.
class SatuSehatLinkStatus {
  final String ihsNumber;
  final String satusehatName;
  final String gender;
  final String birthDate;
  final String mode; // 'live' | 'simulation'
  final DateTime? syncedAt;
  final Map<String, dynamic>? rawFhirResource;

  const SatuSehatLinkStatus({
    required this.ihsNumber,
    required this.satusehatName,
    required this.gender,
    required this.birthDate,
    required this.mode,
    this.syncedAt,
    this.rawFhirResource,
  });

  bool get isConnected => ihsNumber.trim().isNotEmpty;
  bool get isLive => mode.toLowerCase() == 'live';

  String get genderLabel {
    switch (gender.toLowerCase()) {
      case 'male':
        return 'Laki-laki';
      case 'female':
        return 'Perempuan';
      default:
        return '-';
    }
  }
}

/// Hasil pendaftaran pasien baru lewat `POST /fhir-r4/v1/Patient` (khusus resource Patient).
class SatuSehatCreatePatientResult {
  final SatuSehatPatient patient;
  final int httpStatus;
  final String nik;
  final bool isSimulation;
  final DateTime createdAt;
  final Map<String, dynamic> requestPayloadJson;
  final Map<String, dynamic> rawResponseJson;

  const SatuSehatCreatePatientResult({
    required this.patient,
    required this.httpStatus,
    required this.nik,
    required this.isSimulation,
    required this.createdAt,
    required this.requestPayloadJson,
    required this.rawResponseJson,
  });

  String get ihsNumber => patient.ihsNumber;
}
