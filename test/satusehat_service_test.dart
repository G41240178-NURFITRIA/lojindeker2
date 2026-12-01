import 'package:d_care/core/services/satusehat_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SatuSehatService — Normalisasi Demografi (Tanpa NIK)', () {
    test('Normalisasi tanggal lahir mendukung YYYY-MM-DD dan DD/MM/YYYY', () {
      expect(SatuSehatService.normalizeBirthDate('1995-08-17'), '1995-08-17');
      expect(SatuSehatService.normalizeBirthDate('17/08/1995'), '1995-08-17');
      expect(SatuSehatService.normalizeBirthDate('17 / 08 / 1995'), '1995-08-17');
      expect(SatuSehatService.normalizeBirthDate('5-4-1990'), '1990-04-05');
      expect(SatuSehatService.normalizeBirthDate('31/02/1995'), isNull);
      expect(SatuSehatService.normalizeBirthDate('invalid'), isNull);
    });

    test('Normalisasi jenis kelamin ke standar FHIR male/female', () {
      expect(SatuSehatService.normalizeGender('Laki-laki'), 'male');
      expect(SatuSehatService.normalizeGender('Laki - Laki'), 'male');
      expect(SatuSehatService.normalizeGender('male'), 'male');
      expect(SatuSehatService.normalizeGender('Perempuan'), 'female');
      expect(SatuSehatService.normalizeGender('female'), 'female');
      expect(SatuSehatService.normalizeGender('other'), isNull);
    });

    test('Builder URI memakai query name, birthdate, gender tanpa NIK', () {
      final uri = SatuSehatService.buildPatientSearchUri(
        baseUrl: 'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1',
        name: 'Budi Santoso',
        birthDate: '1985-08-17',
        gender: 'male',
      );
      expect(uri.path, '/fhir-r4/v1/Patient');
      expect(uri.queryParameters['name'], 'Budi Santoso');
      expect(uri.queryParameters['birthdate'], '1985-08-17');
      expect(uri.queryParameters['gender'], 'male');
      expect(uri.queryParameters.containsKey('identifier'), isFalse);
    });
  });

  group('SatuSehatService — Parsing HL7 FHIR R4 Bundle', () {
    test('Parse response Bundle FHIR R4 resmi SATUSEHAT dengan ihs-number', () {
      final sampleBundle = <String, dynamic>{
        'resourceType': 'Bundle',
        'type': 'searchset',
        'total': 1,
        'entry': [
          {
            'fullUrl':
                'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1/Patient/P02478375538',
            'resource': {
              'resourceType': 'Patient',
              'id': 'P02478375538',
              'identifier': [
                {
                  'use': 'official',
                  'system': 'https://fhir.kemkes.go.id/id/ihs-number',
                  'value': 'P02478375538',
                }
              ],
              'active': true,
              'name': [
                {'use': 'official', 'text': 'Budi Santoso'}
              ],
              'gender': 'male',
              'birthDate': '1985-08-17',
              'address': [
                {
                  'line': ['Jl. Mastrip No. 164'],
                  'city': 'Jember',
                }
              ],
            },
          }
        ],
      };

      final patients = SatuSehatService.parsePatientBundle(sampleBundle);
      expect(patients, hasLength(1));
      expect(patients.first.ihsNumber, 'P02478375538');
      expect(patients.first.name, 'Budi Santoso');
      expect(patients.first.gender, 'male');
      expect(patients.first.genderLabel, 'Laki-laki');
      expect(patients.first.birthDate, '1985-08-17');
      expect(patients.first.city, 'Jember');
    });

    test('Mode Simulasi mengembalikan 2 kandidat untuk Budi Santoso (1985-08-17)',
        () async {
      final result = await SatuSehatService.instance.searchPatientByDemographics(
        name: 'Budi Santoso',
        birthDate: '1985-08-17',
        gender: 'Laki-laki',
        forceSimulation: true,
      );

      expect(result.isSimulation, isTrue);
      expect(result.total, 2);
      expect(result.rawBundleJson['resourceType'], 'Bundle');
      expect(result.rawBundleJson['type'], 'searchset');
      expect(result.patients.map((p) => p.city), containsAll(['Jember', 'Surabaya']));
    });

    test('Mode Simulasi menghasilkan IHS Number deterministik untuk profil pasien sendiri',
        () async {
      final first = await SatuSehatService.instance.searchPatientByDemographics(
        name: 'Nur Fitria',
        birthDate: '2003-05-14',
        gender: 'Perempuan',
        forceSimulation: true,
      );
      final second = await SatuSehatService.instance.searchPatientByDemographics(
        name: 'Nur Fitria',
        birthDate: '14/05/2003',
        gender: 'female',
        forceSimulation: true,
      );

      expect(first.total, 1);
      expect(first.patients.first.ihsNumber, startsWith('P0'));
      expect(first.patients.first.ihsNumber, second.patients.first.ihsNumber);
      expect(first.patients.first.name, 'Nur Fitria');
    });

    test('Validasi input melempar Exception saat tanggal lahir tidak valid', () {
      expect(
        () => SatuSehatService.instance.searchPatientByDemographics(
          name: 'Siti Aminah',
          birthDate: 'bukan-tanggal',
          gender: 'female',
          forceSimulation: true,
        ),
        throwsException,
      );
    });

    test('Preset Live Sandbox Kemenkes memuat Patient 01, Patient 02, & PTM', () {
      expect(SatuSehatService.liveSandboxPresets, hasLength(3));
      expect(SatuSehatService.liveSandboxPresets.first.name, 'Patient 01');
      expect(SatuSehatService.liveSandboxPresets.first.birthDate, '1990-01-01');
      expect(SatuSehatService.liveSandboxPresets.first.gender, 'male');
    });
  });

  group('SatuSehatService — POST /Patient (Khusus Resource Patient)', () {
    test('Generate NIK dummy 16 digit mengikuti aturan DD+40 untuk perempuan', () {
      final maleNik = SatuSehatService.generateSandboxDummyNik(
        birthDate: '1995-08-17',
        gender: 'male',
      );
      final femaleNik = SatuSehatService.generateSandboxDummyNik(
        birthDate: '1995-08-17',
        gender: 'female',
      );

      expect(maleNik, hasLength(16));
      expect(femaleNik, hasLength(16));
      expect(maleNik.substring(6, 12), '170895');
      expect(femaleNik.substring(6, 12), '570895');
    });

    test('Payload POST /Patient mematuhi profil FHIR R4 SATUSEHAT', () {
      final payload = SatuSehatService.buildCreatePatientPayload(
        name: 'Nur Fitria',
        birthDate: '2003-05-14',
        gender: 'female',
        nik: '3171015405031234',
        phoneNumber: '081234567890',
        email: 'nur@example.com',
      );

      expect(payload['resourceType'], 'Patient');
      expect(payload['gender'], 'female');
      expect(payload['birthDate'], '2003-05-14');
      expect(
        (payload['meta'] as Map)['profile'],
        contains('https://fhir.kemkes.go.id/r4/StructureDefinition/Patient'),
      );
      expect(
        ((payload['identifier'] as List).first as Map)['system'],
        'https://fhir.kemkes.go.id/id/nik',
      );
    });

    test('Ekstraksi IHS mendukung format root id dan wrapper data.patient_id', () {
      expect(
        SatuSehatService.extractIhsFromCreateResponse({'id': 'P20396177585'}),
        'P20396177585',
      );
      expect(
        SatuSehatService.extractIhsFromCreateResponse({
          'success': true,
          'data': {'patient_id': 'P02478375538'},
        }),
        'P02478375538',
      );
    });

    test('POST /Patient tanpa input NIK otomatis membuat identifier Sandbox & mengembalikan 201',
        () async {
      final res = await SatuSehatService.instance.createPatientInSatuSehat(
        name: 'Nur Fitria',
        birthDate: '2003-05-14',
        gender: 'female',
        forceSimulation: true,
      );

      expect(res.httpStatus, 201);
      expect(res.nik, hasLength(16));
      expect(res.ihsNumber, startsWith('P0'));
      expect(res.requestPayloadJson['resourceType'], 'Patient');
    });
  });
}
