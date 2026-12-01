import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/satusehat_patient.dart';
import '../../services/auth_service.dart';
import '../config/satusehat_config.dart';

/// Preset data dummy pasien Sandbox (HL7 FHIR R4) untuk uji cepat tanpa NIK.
class SatuSehatDummyPreset {
  final String label;
  final String description;
  final String name;
  final String birthDate;
  final String gender; // 'male' | 'female'

  const SatuSehatDummyPreset({
    required this.label,
    required this.description,
    required this.name,
    required this.birthDate,
    required this.gender,
  });
}

/// Service integrasi **SATUSEHAT Kemenkes (HL7 FHIR R4)** khusus modul **Patient**
/// tanpa NIK — menggunakan kombinasi parameter resmi:
/// `GET /fhir-r4/v1/Patient?name={nama}&birthdate={YYYY-MM-DD}&gender={male|female}`.
///
/// Mendukung dua mode secara otomatis:
/// 1. **Live Sandbox / Production** (via OAuth2 langsung atau Proxy lokal bila
///    `SATUSEHAT_CLIENT_ID` & `SATUSEHAT_CLIENT_SECRET` atau `SATUSEHAT_PROXY_URL` diisi di `.env`).
/// 2. **Mode Simulasi Sandbox FHIR** (default saat kredensial belum tersedia —
///    mengembalikan response `Bundle` HL7 FHIR R4 identik standar Kemenkes dan
///    melewati parser `parsePatientBundle` yang sama persis dengan mode Live).
class SatuSehatService {
  SatuSehatService._internal();
  static final SatuSehatService instance = SatuSehatService._internal();

  /// Notifier reaktif agar badge status di halaman Profil otomatis terbarui.
  final ValueNotifier<SatuSehatLinkStatus?> linkStatusNotifier =
      ValueNotifier<SatuSehatLinkStatus?>(null);

  String? _cachedToken;
  DateTime? _tokenExpiry;

  static const String _prefsKeyPrefix = 'dcare_satusehat_link_';

  /// Daftar preset uji cepat untuk **Mode Simulasi**.
  static const List<SatuSehatDummyPreset> dummyPresets = [
    SatuSehatDummyPreset(
      label: 'Budi Santoso (2 Kandidat)',
      description: 'Demo hasil ganda (nama & tgl lahir sama)',
      name: 'Budi Santoso',
      birthDate: '1985-08-17',
      gender: 'male',
    ),
    SatuSehatDummyPreset(
      label: 'Siti Aminah (1 Kandidat)',
      description: 'Demo cocok tunggal (exact match)',
      name: 'Siti Aminah',
      birthDate: '1990-04-12',
      gender: 'female',
    ),
    SatuSehatDummyPreset(
      label: 'Dewi Lestari (1 Kandidat)',
      description: 'Demo pasien diabetes Sandbox',
      name: 'Dewi Lestari',
      birthDate: '1978-11-05',
      gender: 'female',
    ),
  ];

  /// Daftar preset pasien resmi yang benar-benar ada di server
  /// **SATUSEHAT Staging Sandbox Kemenkes** (`api-satusehat-stg.dto.kemkes.go.id`).
  static const List<SatuSehatDummyPreset> liveSandboxPresets = [
    SatuSehatDummyPreset(
      label: 'Patient 01 (Live)',
      description: 'IHS resmi P20396177585 di Sandbox Kemenkes',
      name: 'Patient 01',
      birthDate: '1990-01-01',
      gender: 'male',
    ),
    SatuSehatDummyPreset(
      label: 'Patient 02 (Live)',
      description: 'IHS resmi P20396177609 di Sandbox Kemenkes',
      name: 'Patient 02',
      birthDate: '1990-01-01',
      gender: 'female',
    ),
    SatuSehatDummyPreset(
      label: 'Multi-Kandidat PTM (Live)',
      description: 'Demo hasil ganda live (Patient 02 & Patient PTM)',
      name: 'patient',
      birthDate: '1990-01-01',
      gender: 'female',
    ),
  ];

  /// Normalisasi berbagai format tanggal lahir di D-Care ke standar FHIR `YYYY-MM-DD`.
  ///
  /// Mendukung:
  /// - `YYYY-MM-DD` (format Firestore `SignUpScreen`)
  /// - `DD/MM/YYYY` atau `DD / MM / YYYY` (format input `EditProfileScreen`)
  /// - `DD-MM-YYYY`
  static String? normalizeBirthDate(String raw) {
    final cleaned = raw.trim().replaceAll(' ', '');
    if (cleaned.isEmpty) return null;

    // 1. Format ISO YYYY-MM-DD
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(cleaned);
    if (isoMatch != null) {
      return _validateAndFormatDate(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
    }

    // 2. Format lokal DD/MM/YYYY atau DD-MM-YYYY
    final dmyMatch =
        RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})$').firstMatch(cleaned);
    if (dmyMatch != null) {
      return _validateAndFormatDate(
        int.parse(dmyMatch.group(3)!),
        int.parse(dmyMatch.group(2)!),
        int.parse(dmyMatch.group(1)!),
      );
    }

    return null;
  }

  static String? _validateAndFormatDate(int year, int month, int day) {
    if (year < 1900 || year > DateTime.now().year) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return '${year.toString().padLeft(4, '0')}-'
        '${month.toString().padLeft(2, '0')}-'
        '${day.toString().padLeft(2, '0')}';
  }

  /// Normalisasi jenis kelamin ke kode standar FHIR (`male` / `female`).
  static String? normalizeGender(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'male':
      case 'laki-laki':
      case 'laki - laki':
      case 'pria':
      case 'l':
      case 'm':
        return 'male';
      case 'female':
      case 'perempuan':
      case 'wanita':
      case 'p':
      case 'f':
        return 'female';
      default:
        return null;
    }
  }

  /// Membangun URI resmi endpoint pencarian pasien SATUSEHAT tanpa NIK.
  static Uri buildPatientSearchUri({
    required String baseUrl,
    required String name,
    required String birthDate,
    required String gender,
  }) {
    final normalizedBase =
        baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return Uri.parse('$normalizedBase/Patient').replace(
      queryParameters: <String, String>{
        'name': name.trim(),
        'birthdate': birthDate.trim(),
        'gender': gender.trim().toLowerCase(),
      },
    );
  }

  /// Parsing response JSON `Bundle` (searchset) standar HL7 FHIR R4 SATUSEHAT.
  /// Dipakai bersama oleh Mode Live maupun Mode Simulasi agar 100% konsisten.
  static List<SatuSehatPatient> parsePatientBundle(
    Map<String, dynamic> bundleJson, {
    String sourceMode = 'live',
  }) {
    final entries = bundleJson['entry'];
    if (entries is! List) return const <SatuSehatPatient>[];

    final results = <SatuSehatPatient>[];
    for (final entry in entries) {
      if (entry is! Map) continue;
      final resource = entry['resource'];
      if (resource is! Map) continue;
      final resourceMap = Map<String, dynamic>.from(resource);
      if ((resourceMap['resourceType'] ?? '').toString() != 'Patient') {
        continue;
      }
      final patient = SatuSehatPatient.fromFhirJson(
        resourceMap,
        sourceMode: sourceMode,
      );
      if (patient.ihsNumber.isNotEmpty) {
        results.add(patient);
      }
    }
    return results;
  }

  /// Mencari pasien di SATUSEHAT berdasarkan **Nama, Tanggal Lahir, dan Jenis Kelamin** (tanpa NIK).
  ///
  /// Jika [forceSimulation] = `false` dan kredensial `.env` terisi, akan memanggil
  /// server SATUSEHAT Sandbox/Live (via proxy bila dikonfigurasi, atau langsung via OAuth2).
  /// Jika kredensial belum diisi, otomatis berjalan di **Mode Simulasi Sandbox FHIR**.
  Future<SatuSehatSearchResult> searchPatientByDemographics({
    required String name,
    required String birthDate,
    required String gender,
    bool forceSimulation = false,
    http.Client? httpClient,
  }) async {
    final cleanName = name.trim();
    if (cleanName.length < 2) {
      throw Exception('Nama pasien minimal 2 karakter.');
    }

    final cleanBirthDate = normalizeBirthDate(birthDate);
    if (cleanBirthDate == null) {
      throw Exception(
        'Format tanggal lahir tidak valid. Gunakan format YYYY-MM-DD (contoh: 1995-08-17).',
      );
    }

    final cleanGender = normalizeGender(gender);
    if (cleanGender == null) {
      throw Exception('Pilih jenis kelamin terlebih dahulu (Laki-laki / Perempuan).');
    }

    final useLive = !forceSimulation && SatuSehatConfig.isLiveConfigured;
    if (!useLive) {
      return _searchPatientSimulation(
        name: cleanName,
        birthDate: cleanBirthDate,
        gender: cleanGender,
      );
    }

    final client = httpClient ?? http.Client();
    try {
      return await _searchPatientLive(
        client: client,
        name: cleanName,
        birthDate: cleanBirthDate,
        gender: cleanGender,
      );
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// Memanggil API SATUSEHAT Live/Sandbox (melalui Proxy lokal atau OAuth2 langsung).
  Future<SatuSehatSearchResult> _searchPatientLive({
    required http.Client client,
    required String name,
    required String birthDate,
    required String gender,
  }) async {
    final officialUri = buildPatientSearchUri(
      baseUrl: SatuSehatConfig.baseUrl,
      name: name,
      birthDate: birthDate,
      gender: gender,
    );

    try {
      http.Response response;
      if (SatuSehatConfig.proxyUrl.isNotEmpty) {
        final proxyUri = Uri.parse('${SatuSehatConfig.proxyUrl}/satusehat/patient')
            .replace(
          queryParameters: <String, String>{
            'name': name,
            'birthdate': birthDate,
            'gender': gender,
          },
        );
        response = await client
            .get(proxyUri, headers: const {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 20));
      } else {
        final token = await _getAccessToken(client);
        response = await client.get(
          officialUri,
          headers: <String, String>{
            'Authorization': 'Bearer $token',
            'Accept': 'application/fhir+json',
          },
        ).timeout(const Duration(seconds: 20));
      }

      if (response.statusCode == 401) {
        _cachedToken = null;
        _tokenExpiry = null;
        throw Exception(
          'Token SATUSEHAT ditolak (401). Periksa kembali Client ID & Client Secret di .env.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Server SATUSEHAT mengembalikan status ${response.statusCode}: ${response.body}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw Exception('Format response FHIR dari SATUSEHAT tidak valid.');
      }

      final patients = parsePatientBundle(decoded, sourceMode: 'live');
      return SatuSehatSearchResult(
        patients: patients,
        rawBundleJson: decoded,
        requestUrl: officialUri.toString(),
        isSimulation: false,
        fetchedAt: DateTime.now(),
      );
    } on http.ClientException catch (e) {
      if (kIsWeb && SatuSehatConfig.proxyUrl.isEmpty) {
        throw Exception(
          'Permintaan langsung dari browser (Flutter Web) diblokir CORS oleh SATUSEHAT. '
          'Jalankan `python scripts/satusehat_proxy.py` lalu isi `SATUSEHAT_PROXY_URL=http://localhost:8085` di `.env`.',
        );
      }
      throw Exception('Gagal menghubungi server SATUSEHAT: ${e.message}');
    }
  }

  /// Mendapatkan & men-cache OAuth2 Bearer Token dari SATUSEHAT.
  Future<String> _getAccessToken(http.Client client) async {
    if (_cachedToken != null &&
        _tokenExpiry != null &&
        DateTime.now().isBefore(_tokenExpiry!)) {
      return _cachedToken!;
    }

    final tokenUri = Uri.parse(
      '${SatuSehatConfig.authUrl}/accesstoken?grant_type=client_credentials',
    );
    final response = await client
        .post(
          tokenUri,
          headers: const {
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: <String, String>{
            'client_id': SatuSehatConfig.clientId,
            'client_secret': SatuSehatConfig.clientSecret,
          },
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Gagal autentikasi OAuth2 SATUSEHAT (${response.statusCode}). '
        'Pastikan Client ID & Client Secret Sandbox valid.',
      );
    }

    final body = jsonDecode(response.body);
    if (body is! Map<String, dynamic> ||
        (body['access_token'] ?? '').toString().isEmpty) {
      throw Exception('Response token SATUSEHAT tidak memuat access_token.');
    }

    final accessToken = body['access_token'].toString();
    final expiresIn =
        int.tryParse((body['expires_in'] ?? '3599').toString()) ?? 3599;
    _cachedToken = accessToken;
    _tokenExpiry =
        DateTime.now().add(Duration(seconds: (expiresIn - 60).clamp(60, 3600)));
    return accessToken;
  }

  /// Mode Simulasi Sandbox FHIR R4: menghasilkan JSON `Bundle` (`searchset`)
  /// dengan struktur persis spesifikasi SATUSEHAT Kemenkes.
  Future<SatuSehatSearchResult> _searchPatientSimulation({
    required String name,
    required String birthDate,
    required String gender,
  }) async {
    // Simulasi jeda jaringan ringan agar UX terasa realistis
    await Future<void>.delayed(const Duration(milliseconds: 550));

    final officialUri = buildPatientSearchUri(
      baseUrl: SatuSehatConfig.baseUrl,
      name: name,
      birthDate: birthDate,
      gender: gender,
    );

    final bundle = buildSimulatedFhirBundle(
      baseUrl: SatuSehatConfig.baseUrl,
      name: name,
      birthDate: birthDate,
      gender: gender,
    );

    final patients = parsePatientBundle(bundle, sourceMode: 'simulation');
    return SatuSehatSearchResult(
      patients: patients,
      rawBundleJson: bundle,
      requestUrl: officialUri.toString(),
      isSimulation: true,
      fetchedAt: DateTime.now(),
    );
  }

  /// Membangun payload JSON `Bundle` HL7 FHIR R4 simulasi untuk pencarian tanpa NIK.
  static Map<String, dynamic> buildSimulatedFhirBundle({
    required String baseUrl,
    required String name,
    required String birthDate,
    required String gender,
  }) {
    final normalizedBase =
        baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final lowerName = name.trim().toLowerCase();

    // Skenario uji kosong (opsional untuk demonstrasi jika pasien tidak ditemukan)
    if (lowerName == 'tidak ditemukan' || lowerName == 'unknown') {
      return <String, dynamic>{
        'resourceType': 'Bundle',
        'type': 'searchset',
        'total': 0,
        'entry': <Map<String, dynamic>>[],
      };
    }

    // Katalog pasien dummy Sandbox Kemenkes (format resmi HL7 FHIR R4)
    final sandboxCatalog = <Map<String, dynamic>>[
      _buildFhirPatientResource(
        ihsNumber: 'P02478375538',
        name: 'Budi Santoso',
        gender: 'male',
        birthDate: '1985-08-17',
        city: 'Jember',
        addressLine: 'Jl. Mastrip No. 164, Sumbersari',
      ),
      _buildFhirPatientResource(
        ihsNumber: 'P02478912041',
        name: 'Budi Santoso',
        gender: 'male',
        birthDate: '1985-08-17',
        city: 'Surabaya',
        addressLine: 'Jl. Dharmawangsa No. 28, Gubeng',
      ),
      _buildFhirPatientResource(
        ihsNumber: 'P03194280115',
        name: 'Siti Aminah',
        gender: 'female',
        birthDate: '1990-04-12',
        city: 'Jember',
        addressLine: 'Jl. Kalimantan No. 37, Tegalboto',
      ),
      _buildFhirPatientResource(
        ihsNumber: 'P01984563209',
        name: 'Dewi Lestari',
        gender: 'female',
        birthDate: '1978-11-05',
        city: 'Malang',
        addressLine: 'Jl. Veteran No. 12, Klojen',
      ),
    ];

    // Cari kecocokan di katalog Sandbox berdasarkan nama + birthdate + gender
    final matchedResources = sandboxCatalog.where((res) {
      final resName =
          ((res['name'] as List).first['text'] as String).toLowerCase();
      final resDob = (res['birthDate'] as String).trim();
      final resGender = (res['gender'] as String).toLowerCase();
      return resName.contains(lowerName) &&
          resDob == birthDate &&
          resGender == gender;
    }).toList();

    // Jika pasien menguji memakai nama akun D-Care miliknya sendiri,
    // hasilkan record FHIR R4 deterministik agar alur demo langsung berjalan mulus.
    if (matchedResources.isEmpty) {
      final deterministicIhs = _generateDeterministicIhs(name, birthDate, gender);
      matchedResources.add(
        _buildFhirPatientResource(
          ihsNumber: deterministicIhs,
          name: _toTitleCase(name),
          gender: gender,
          birthDate: birthDate,
          city: 'Indonesia (Sandbox)',
          addressLine: 'Terverifikasi via MPI SATUSEHAT Sandbox',
        ),
      );
    }

    final entries = matchedResources
        .map(
          (res) => <String, dynamic>{
            'fullUrl': '$normalizedBase/Patient/${res['id']}',
            'resource': res,
            'search': const <String, dynamic>{'mode': 'match'},
          },
        )
        .toList();

    return <String, dynamic>{
      'resourceType': 'Bundle',
      'type': 'searchset',
      'total': entries.length,
      'entry': entries,
    };
  }

  static Map<String, dynamic> _buildFhirPatientResource({
    required String ihsNumber,
    required String name,
    required String gender,
    required String birthDate,
    required String city,
    required String addressLine,
  }) {
    return <String, dynamic>{
      'resourceType': 'Patient',
      'id': ihsNumber,
      'meta': <String, dynamic>{
        'versionId': '1',
        'lastUpdated': DateTime.now().toUtc().toIso8601String(),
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
      'active': true,
      'name': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'official',
          'text': name,
        },
      ],
      'gender': gender,
      'birthDate': birthDate,
      'address': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'home',
          'line': <String>[addressLine],
          'city': city,
          'country': 'ID',
        },
      ],
    };
  }

  /// Menghasilkan IHS Number deterministik (`P0` + 10 digit) dari demografi pasien.
  static String _generateDeterministicIhs(
    String name,
    String birthDate,
    String gender,
  ) {
    final seed = '${name.trim().toLowerCase()}|$birthDate|$gender';
    int hash1 = 2166136261;
    int hash2 = 5381;
    for (final unit in seed.codeUnits) {
      hash1 = ((hash1 ^ unit) * 16777619) & 0x7FFFFFFF;
      hash2 = (((hash2 << 5) + hash2) ^ unit) & 0x7FFFFFFF;
    }
    final part1 = (hash1 % 100000).toString().padLeft(5, '0');
    final part2 = (hash2 % 100000).toString().padLeft(5, '0');
    return 'P0$part1$part2';
  }

  static String _toTitleCase(String input) {
    return input
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  // ─── POST /fhir-r4/v1/Patient (Daftar Pasien Baru — Khusus Patient) ─────

  /// Membuat NIK dummy 16 digit khusus uji coba **Sandbox** (BUKAN NIK asli).
  /// Mengikuti format wilayah Indonesia (`317101` + `DDMMYY` [+40 bila perempuan] + 4 digit acak).
  static String generateSandboxDummyNik({
    required String birthDate,
    required String gender,
    Random? random,
  }) {
    final rng = random ?? Random();
    final normDob = normalizeBirthDate(birthDate) ?? '1995-08-17';
    final normGender = normalizeGender(gender) ?? 'female';
    final parts = normDob.split('-');
    final yy = parts[0].substring(2, 4);
    final mm = parts[1];
    final ddRaw = int.tryParse(parts[2]) ?? 17;
    final dd = (normGender == 'female' ? ddRaw + 40 : ddRaw)
        .toString()
        .padLeft(2, '0');
    final suffix = (1000 + rng.nextInt(9000)).toString();
    return '317101$dd$mm$yy$suffix';
  }

  /// Membangun payload JSON `POST /fhir-r4/v1/Patient` sesuai profil resmi
  /// `https://fhir.kemkes.go.id/r4/StructureDefinition/Patient`.
  static Map<String, dynamic> buildCreatePatientPayload({
    required String name,
    required String birthDate,
    required String gender,
    required String nik,
    String phoneNumber = '',
    String email = '',
    String birthCity = 'Jakarta',
    String addressLine = 'Jl. Kesehatan No. 10',
    String city = 'Jakarta Pusat',
  }) {
    final cleanName = name.trim();
    final cleanPhone = phoneNumber.trim();
    final cleanEmail = email.trim();
    final cleanBirthCity =
        birthCity.trim().isNotEmpty ? birthCity.trim() : 'Jakarta';
    final cleanAddress =
        addressLine.trim().isNotEmpty ? addressLine.trim() : 'Jl. Kesehatan No. 10';
    final cleanCity = city.trim().isNotEmpty ? city.trim() : 'Jakarta Pusat';

    final telecom = <Map<String, dynamic>>[
      if (cleanPhone.isNotEmpty)
        <String, dynamic>{
          'system': 'phone',
          'value': cleanPhone,
          'use': 'mobile',
        },
      if (cleanEmail.isNotEmpty)
        <String, dynamic>{
          'system': 'email',
          'value': cleanEmail,
          'use': 'home',
        },
    ];

    return <String, dynamic>{
      'resourceType': 'Patient',
      'meta': const <String, dynamic>{
        'profile': <String>[
          'https://fhir.kemkes.go.id/r4/StructureDefinition/Patient',
        ],
      },
      'identifier': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'official',
          'system': 'https://fhir.kemkes.go.id/id/nik',
          'value': nik.trim(),
        },
      ],
      'active': true,
      'name': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'official',
          'text': cleanName,
        },
      ],
      if (telecom.isNotEmpty) 'telecom': telecom,
      'gender': gender,
      'birthDate': birthDate,
      'deceasedBoolean': false,
      'address': <Map<String, dynamic>>[
        <String, dynamic>{
          'use': 'home',
          'line': <String>[cleanAddress],
          'city': cleanCity,
          'postalCode': '10270',
          'country': 'ID',
          'extension': const <Map<String, dynamic>>[
            <String, dynamic>{
              'url':
                  'https://fhir.kemkes.go.id/r4/StructureDefinition/administrativeCode',
              'extension': <Map<String, dynamic>>[
                <String, dynamic>{'url': 'province', 'valueCode': '31'},
                <String, dynamic>{'url': 'city', 'valueCode': '3171'},
                <String, dynamic>{'url': 'district', 'valueCode': '317101'},
                <String, dynamic>{'url': 'village', 'valueCode': '3171011001'},
                <String, dynamic>{'url': 'rt', 'valueCode': '001'},
                <String, dynamic>{'url': 'rw', 'valueCode': '002'},
              ],
            },
          ],
        },
      ],
      'maritalStatus': const <String, dynamic>{
        'coding': <Map<String, dynamic>>[
          <String, dynamic>{
            'system': 'http://terminology.hl7.org/CodeSystem/v3-MaritalStatus',
            'code': 'U',
            'display': 'unmarried',
          },
        ],
        'text': 'Belum Kawin',
      },
      'multipleBirthInteger': 0,
      'communication': const <Map<String, dynamic>>[
        <String, dynamic>{
          'language': <String, dynamic>{
            'coding': <Map<String, dynamic>>[
              <String, dynamic>{
                'system': 'urn:ietf:bcp:47',
                'code': 'id-ID',
                'display': 'Indonesian',
              },
            ],
            'text': 'Indonesian',
          },
          'preferred': true,
        },
      ],
      'extension': <Map<String, dynamic>>[
        <String, dynamic>{
          'url': 'https://fhir.kemkes.go.id/r4/StructureDefinition/birthPlace',
          'valueAddress': <String, dynamic>{
            'city': cleanBirthCity,
            'country': 'ID',
          },
        },
        const <String, dynamic>{
          'url':
              'https://fhir.kemkes.go.id/r4/StructureDefinition/citizenshipStatus',
          'valueCode': 'WNI',
        },
      ],
    };
  }

  /// Mengekstrak IHS Number dari response `POST /Patient` SATUSEHAT
  /// (mendukung format FHIR standar `id` maupun wrapper MPI `data.patient_id`).
  static String extractIhsFromCreateResponse(Map<String, dynamic> response) {
    final directId = (response['id'] ?? '').toString().trim();
    if (directId.isNotEmpty) return directId;

    final data = response['data'];
    if (data is Map) {
      final pid =
          (data['patient_id'] ?? data['patientId'] ?? data['id'] ?? '')
              .toString()
              .trim();
      if (pid.isNotEmpty) return pid;
    }

    final identifiers = response['identifier'];
    if (identifiers is List) {
      for (final item in identifiers) {
        if (item is Map) {
          final system = (item['system'] ?? '').toString().toLowerCase();
          final value = (item['value'] ?? '').toString().trim();
          if (system.contains('ihs-number') && value.isNotEmpty) {
            return value;
          }
        }
      }
    }
    return '';
  }

  /// Mendaftarkan pasien baru ke SATUSEHAT melalui **`POST /fhir-r4/v1/Patient`**
  /// (KHUSUS resource `Patient` saja — tidak membuat Location/Encounter/Observation).
  ///
  /// Pasien di D-Care tidak perlu menginput NIK: jika [nik] kosong, sistem otomatis
  /// membuatkan identifier dummy Sandbox 16 digit agar lolos validasi wajib
  /// `Patient.identifier` (RuleNumber 10166) di server SATUSEHAT Staging.
  Future<SatuSehatCreatePatientResult> createPatientInSatuSehat({
    required String name,
    required String birthDate,
    required String gender,
    String? nik,
    String phoneNumber = '',
    String email = '',
    String birthCity = 'Jakarta',
    String addressLine = 'Jl. Kesehatan No. 10',
    String city = 'Jakarta Pusat',
    bool forceSimulation = false,
    http.Client? httpClient,
  }) async {
    final cleanName = name.trim();
    if (cleanName.length < 2) {
      throw Exception('Nama pasien minimal 2 karakter.');
    }

    final cleanBirthDate = normalizeBirthDate(birthDate);
    if (cleanBirthDate == null) {
      throw Exception(
        'Format tanggal lahir tidak valid. Gunakan format YYYY-MM-DD.',
      );
    }

    final cleanGender = normalizeGender(gender);
    if (cleanGender == null) {
      throw Exception('Pilih jenis kelamin terlebih dahulu (Laki-laki / Perempuan).');
    }

    final rawNik = (nik ?? '').replaceAll(RegExp(r'\D'), '');
    final cleanNik = rawNik.length == 16
        ? rawNik
        : generateSandboxDummyNik(
            birthDate: cleanBirthDate,
            gender: cleanGender,
          );

    final payload = buildCreatePatientPayload(
      name: cleanName,
      birthDate: cleanBirthDate,
      gender: cleanGender,
      nik: cleanNik,
      phoneNumber: phoneNumber,
      email: email,
      birthCity: birthCity,
      addressLine: addressLine,
      city: city,
    );

    final useLive = !forceSimulation && SatuSehatConfig.isLiveConfigured;
    if (!useLive) {
      await Future<void>.delayed(const Duration(milliseconds: 550));
      final simIhs = _generateDeterministicIhs(cleanName, cleanBirthDate, cleanGender);
      final simResp = <String, dynamic>{
        ...payload,
        'id': simIhs,
        'identifier': <Map<String, dynamic>>[
          <String, dynamic>{
            'use': 'official',
            'system': 'https://fhir.kemkes.go.id/id/nik',
            'value': '################',
          },
          <String, dynamic>{
            'use': 'official',
            'system': 'https://fhir.kemkes.go.id/id/ihs-number',
            'value': simIhs,
          },
        ],
      };
      final patient = SatuSehatPatient(
        ihsNumber: simIhs,
        name: cleanName,
        gender: cleanGender,
        birthDate: cleanBirthDate,
        city: city,
        addressLine: addressLine,
        sourceMode: 'simulation',
        rawFhirJson: simResp,
      );
      return SatuSehatCreatePatientResult(
        patient: patient,
        httpStatus: 201,
        nik: cleanNik,
        isSimulation: true,
        createdAt: DateTime.now(),
        requestPayloadJson: payload,
        rawResponseJson: simResp,
      );
    }

    final client = httpClient ?? http.Client();
    try {
      http.Response response;
      if (SatuSehatConfig.proxyUrl.isNotEmpty) {
        final proxyUri = Uri.parse('${SatuSehatConfig.proxyUrl}/satusehat/patient');
        response = await client
            .post(
              proxyUri,
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 25));
      } else {
        final token = await _getAccessToken(client);
        final uri = Uri.parse('${SatuSehatConfig.baseUrl}/Patient');
        response = await client
            .post(
              uri,
              headers: <String, String>{
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
                'Accept': 'application/fhir+json',
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 25));
      }

      if (response.statusCode == 401) {
        _cachedToken = null;
        _tokenExpiry = null;
        throw Exception(
          'Token SATUSEHAT ditolak (401). Periksa kembali Client ID & Client Secret di .env.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'POST /Patient ditolak SATUSEHAT (${response.statusCode}): ${response.body}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw Exception('Format response POST /Patient dari SATUSEHAT tidak valid.');
      }

      final ihsNumber = extractIhsFromCreateResponse(decoded);
      if (ihsNumber.isEmpty) {
        throw Exception(
          'POST /Patient berhasil (${response.statusCode}), tetapi IHS Number tidak ditemukan di response: ${response.body}',
        );
      }

      final patient = SatuSehatPatient(
        ihsNumber: ihsNumber,
        name: cleanName,
        gender: cleanGender,
        birthDate: cleanBirthDate,
        city: city,
        addressLine: addressLine,
        sourceMode: 'live',
        rawFhirJson: decoded,
      );

      return SatuSehatCreatePatientResult(
        patient: patient,
        httpStatus: response.statusCode,
        nik: cleanNik,
        isSimulation: false,
        createdAt: DateTime.now(),
        requestPayloadJson: payload,
        rawResponseJson: decoded,
      );
    } on http.ClientException catch (e) {
      if (kIsWeb && SatuSehatConfig.proxyUrl.isEmpty) {
        throw Exception(
          'Permintaan langsung dari browser (Flutter Web) diblokir CORS oleh SATUSEHAT. '
          'Jalankan `scripts/start_satusehat_proxy.bat` lalu isi `SATUSEHAT_PROXY_URL=http://localhost:8085` di `.env`.',
        );
      }
      throw Exception(
        'Proxy SATUSEHAT belum berjalan atau gagal menghubungi server (${e.message}). '
        'Jalankan `scripts/start_satusehat_proxy.bat` terlebih dahulu.',
      );
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  // ─── Penyimpanan & Sinkronisasi Status ke Firestore + Local Cache ────────

  String _resolveUid() => AuthService.instance.currentUser?.uid ?? 'guest';

  /// Memuat status koneksi SATUSEHAT pasien saat ini dari Firestore / cache lokal.
  Future<SatuSehatLinkStatus?> loadPatientLink() async {
    final user = AuthService.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final ihs = (data['satusehatIhsNumber'] ?? '').toString().trim();
          if (ihs.isNotEmpty) {
            Map<String, dynamic>? rawFhir;
            if (data['satusehatFhirResource'] is Map) {
              rawFhir = Map<String, dynamic>.from(
                data['satusehatFhirResource'] as Map,
              );
            }
            DateTime? syncedAt;
            final ts = data['satusehatSyncedAt'];
            if (ts is Timestamp) syncedAt = ts.toDate();
            if (ts is String) syncedAt = DateTime.tryParse(ts);

            final status = SatuSehatLinkStatus(
              ihsNumber: ihs,
              satusehatName: (data['satusehatName'] ?? data['fullName'] ?? '')
                  .toString()
                  .trim(),
              gender: (data['satusehatGender'] ?? data['gender'] ?? '')
                  .toString()
                  .trim(),
              birthDate: (data['satusehatBirthDate'] ?? data['dob'] ?? '')
                  .toString()
                  .trim(),
              mode: (data['satusehatMode'] ?? 'simulation').toString(),
              syncedAt: syncedAt,
              rawFhirResource: rawFhir,
            );
            linkStatusNotifier.value = status;
            await _saveLocalCache(user.uid, status);
            return status;
          }
        }
      } catch (e) {
        debugPrint('⚠️ [SatuSehatService] loadPatientLink Firestore error: $e');
      }
    }

    final cached = await _loadLocalCache(_resolveUid());
    linkStatusNotifier.value = cached;
    return cached;
  }

  /// Menyimpan IHS Number & metadata FHIR pasien ke Firestore `users/{uid}`
  /// (mematuhi `firestore.rules` tanpa mengubah field `role`).
  /// Dapat dipanggil saat pendaftaran pasien baru maupun oleh Admin saat verifikasi.
  Future<SatuSehatLinkStatus> savePatientLinkForUid({
    required String uid,
    required SatuSehatPatient patient,
    bool updateLocalNotifier = false,
  }) async {
    final now = DateTime.now();
    final status = SatuSehatLinkStatus(
      ihsNumber: patient.ihsNumber,
      satusehatName: patient.name,
      gender: patient.gender,
      birthDate: patient.birthDate,
      mode: patient.sourceMode,
      syncedAt: now,
      rawFhirResource: patient.toFhirJson(),
    );

    if (uid.trim().isNotEmpty) {
      try {
        final docRef =
            FirebaseFirestore.instance.collection('users').doc(uid.trim());
        final docSnap = await docRef.get();
        if (docSnap.exists) {
          await docRef.update(<String, dynamic>{
            'gender': patient.gender,
            'satusehatIhsNumber': patient.ihsNumber,
            'satusehatName': patient.name,
            'satusehatGender': patient.gender,
            'satusehatBirthDate': patient.birthDate,
            'satusehatMode': patient.sourceMode,
            'satusehatSyncedAt': FieldValue.serverTimestamp(),
            'satusehatFhirResource': patient.toFhirJson(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (e) {
        debugPrint('⚠️ [SatuSehatService] savePatientLinkForUid Firestore error: $e');
      }
    }

    if (updateLocalNotifier) {
      await _saveLocalCache(uid.trim().isNotEmpty ? uid.trim() : _resolveUid(), status);
      linkStatusNotifier.value = status;
    }
    return status;
  }

  /// Menyimpan IHS Number & metadata FHIR pasien yang sedang login.
  Future<SatuSehatLinkStatus> savePatientLink(SatuSehatPatient patient) {
    final uid = AuthService.instance.currentUser?.uid ?? '';
    return savePatientLinkForUid(
      uid: uid,
      patient: patient,
      updateLocalNotifier: true,
    );
  }

  /// Memutuskan koneksi SATUSEHAT dari profil pasien.
  Future<void> unlinkPatient() async {
    final user = AuthService.instance.currentUser;
    if (user != null) {
      try {
        final docRef =
            FirebaseFirestore.instance.collection('users').doc(user.uid);
        final docSnap = await docRef.get();
        if (docSnap.exists) {
          await docRef.update(<String, dynamic>{
            'satusehatIhsNumber': FieldValue.delete(),
            'satusehatName': FieldValue.delete(),
            'satusehatGender': FieldValue.delete(),
            'satusehatBirthDate': FieldValue.delete(),
            'satusehatMode': FieldValue.delete(),
            'satusehatSyncedAt': FieldValue.delete(),
            'satusehatFhirResource': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (e) {
        debugPrint('⚠️ [SatuSehatService] unlinkPatient Firestore error: $e');
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_prefsKeyPrefix${_resolveUid()}');
    } catch (_) {}

    linkStatusNotifier.value = null;
  }

  Future<void> _saveLocalCache(String uid, SatuSehatLinkStatus status) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_prefsKeyPrefix$uid',
        jsonEncode(<String, dynamic>{
          'ihsNumber': status.ihsNumber,
          'satusehatName': status.satusehatName,
          'gender': status.gender,
          'birthDate': status.birthDate,
          'mode': status.mode,
          'syncedAt': status.syncedAt?.toIso8601String(),
          'rawFhirResource': status.rawFhirResource,
        }),
      );
    } catch (_) {}
  }

  Future<SatuSehatLinkStatus?> _loadLocalCache(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefsKeyPrefix$uid');
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return null;
      final ihs = (map['ihsNumber'] ?? '').toString().trim();
      if (ihs.isEmpty) return null;
      return SatuSehatLinkStatus(
        ihsNumber: ihs,
        satusehatName: (map['satusehatName'] ?? '').toString(),
        gender: (map['gender'] ?? '').toString(),
        birthDate: (map['birthDate'] ?? '').toString(),
        mode: (map['mode'] ?? 'simulation').toString(),
        syncedAt: map['syncedAt'] != null
            ? DateTime.tryParse(map['syncedAt'].toString())
            : null,
        rawFhirResource: map['rawFhirResource'] is Map
            ? Map<String, dynamic>.from(map['rawFhirResource'] as Map)
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}
