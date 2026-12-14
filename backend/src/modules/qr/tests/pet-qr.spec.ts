import { ForbiddenException } from '@nestjs/common';
import { QrIdentityService } from '../application/use-cases/qr-identity.service';
import { QrService } from '../application/use-cases/qr.service';
import {
  buildCanonicalQrPayload,
  buildPetQrPayload,
  hashQrToken,
  parseVerifyQrInput,
} from '../infrastructure/security/qr-crypto.util';

describe('Pet QR Identity & Isolation', () => {
  const testPepper = 'test_qr_pepper_for_unit_tests_at_least_32_chars_long';
  const testEncKey = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  const makeConfigService = () =>
    ({
      get: (key: string) => {
        if (key === 'QR_MODE') return 'LOCAL';
        if (key === 'QR_TOKEN_PEPPER') return testPepper;
        if (key === 'QR_ENCRYPTION_KEY') return testEncKey;
        if (key === 'QR_PUBLIC_BASE_URL') return 'http://localhost:3001';
        if (key === 'QR_IDENTITY_TTL_HOURS') return '8760';
        return undefined;
      },
    }) as any;

  const makeLogger = () =>
    ({
      log: jest.fn(),
      warn: jest.fn(),
      error: jest.fn(),
      debug: jest.fn(),
    }) as any;

  it('parses CAREID-PET-QR-V1 payloads and rejects malformed tokens', () => {
    const valid = parseVerifyQrInput('CAREID-PET-QR-V1:AbCdEfGhIjKlMnOpQrStUvWxYz123456');
    expect(valid).toEqual({
      kind: 'PET_V1',
      rawToken: 'AbCdEfGhIjKlMnOpQrStUvWxYz123456',
    });

    const malformed = parseVerifyQrInput('CAREID-PET-QR-V1:short');
    expect(malformed).toMatchObject({
      kind: 'MALFORMED',
      errorCode: 'QR_MALFORMED',
    });
  });

  it('generates distinct, stable CAREID-PET-QR-V1 payloads per owned pet and blocks non-owners', async () => {
    const petAId = '11111111-1111-4111-8111-111111111111';
    const petBId = '22222222-2222-4222-8222-222222222222';
    const ownerUserId = 'owner-user-1';
    const storedQrs: any[] = [];

    const pets: Record<string, any> = {
      [petAId]: {
        id: petAId,
        ownerUserId,
        name: 'Luna Vet E2E',
        species: 'DOG',
        breed: 'Labrador',
        owner: { id: ownerUserId, patientProfile: { id: 'prof-1', firstName: 'PhaseThreeA', lastName: 'Owner' } },
      },
      [petBId]: {
        id: petBId,
        ownerUserId,
        name: 'Phase9 Barnaby',
        species: 'CAT',
        breed: 'Tabby',
        owner: { id: ownerUserId, patientProfile: { id: 'prof-1', firstName: 'PhaseThreeA', lastName: 'Owner' } },
      },
    };

    const repo: any = {
      findPetById: jest.fn(async (id: string) => pets[id] || null),
      findActivePetQr: jest.fn(async (petId: string, env: string) =>
        storedQrs.find((q) => q.petId === petId && q.environment === env && q.status === 'ACTIVE' && !q.isDeleted) || null,
      ),
      createQr: jest.fn(async (data: any) => {
        const row = {
          id: `qr-${storedQrs.length + 1}`,
          ...data,
          status: 'ACTIVE',
          issuedAt: new Date(),
          isDeleted: false,
        };
        storedQrs.push(row);
        return row;
      }),
      createAuditLog: jest.fn(async () => ({})),
      createHistory: jest.fn(async () => ({})),
      runInTransaction: jest.fn(async (fn: any) => fn(repo)),
    };

    const identityService = new QrIdentityService(repo, makeLogger(), makeConfigService());

    const resA1 = await identityService.getOrEnsurePetIdentityQr(ownerUserId, petAId);
    const resA2 = await identityService.getOrEnsurePetIdentityQr(ownerUserId, petAId);
    const resB1 = await identityService.getOrEnsurePetIdentityQr(ownerUserId, petBId);

    expect(resA1.qrType).toBe('PET_IDENTITY_QR');
    expect(resA1.tokenFormat).toBe('CAREID-PET-QR-V1');
    expect(resA1.qrPayload?.startsWith('CAREID-PET-QR-V1:')).toBe(true);
    expect(resA1.regenerated).toBe(true);
    expect(resA2.qrPayload).toBe(resA1.qrPayload);
    expect(resA2.regenerated).toBe(false);
    expect(resB1.qrPayload).not.toBe(resA1.qrPayload);

    await expect(identityService.getOrEnsurePetIdentityQr('other-user', petAId)).rejects.toThrow(ForbiddenException);
  });

  it('enforces strict human vs veterinary isolation and pet access checks in verifyQrPayload', async () => {
    const petId = '11111111-1111-4111-8111-111111111111';
    const rawPetToken = 'PetTokenAbCdEfGhIjKlMnOpQrStUvWxYz';
    const petTokenHash = hashQrToken(rawPetToken, testPepper);

    const rawHumanToken = 'HumanTokenAbCdEfGhIjKlMnOpQrStUvWx';

    const petQrRow = {
      id: 'qr-pet-1',
      entityId: petId,
      entityType: 'PET_IDENTITY',
      ownerId: 'prof-1',
      petId,
      environment: 'LOCAL',
      status: 'ACTIVE',
      signature: `sha256:${petTokenHash}`,
      checksum: petTokenHash,
      expiresAt: new Date(Date.now() + 3600_000),
      isDeleted: false,
    };

    const makeDb = (doctorOverrides: any) =>
      ({
        user: {
          findUnique: jest.fn(async ({ where }: any) => ({ id: where.id, status: 'ACTIVE' })),
        },
        doctorProfile: {
          findUnique: jest.fn(async () => ({
            id: 'doc-1',
            userId: 'doc-user-1',
            fullName: 'Biswann Prhan',
            verificationStatus: 'VERIFIED',
            clinicalPracticeType: 'VETERINARY',
            primarySpecialization: 'VETERINARY_MEDICINE',
            secondarySpecializations: [],
            subSpecializations: [],
            department: null,
            isDeleted: false,
            facilities: [{ isActive: true, facilityId: 'fac-1', facility: { id: 'fac-1', isDeleted: false, verificationStatus: 'VERIFIED' } }],
            ...doctorOverrides,
          })),
        },
      }) as any;

    const repo: any = {
      findQrByTokenHash: jest.fn(async (hash: string) => (hash === petTokenHash ? { ...petQrRow } : null)),
      findPetById: jest.fn(async () => ({
        id: petId,
        ownerUserId: 'owner-1',
        name: 'Luna Vet E2E',
        species: 'DOG',
        breed: 'Labrador',
        gender: 'FEMALE',
        dob: '2022-01-01',
        microchipId: 'MC-123',
        owner: { id: 'owner-1', patientProfile: { id: 'prof-1', firstName: 'PhaseThreeA', lastName: 'Owner' } },
      })),
      hasVeterinaryPetAccess: jest.fn(async (docUserId: string) => docUserId === 'vet-authorized'),
      createScanLog: jest.fn(async () => ({})),
    };

    // 1. Authorized Vet + Pet QR -> 200 VALID
    const vetService = new QrService(repo, makeLogger(), makeConfigService(), makeDb({ userId: 'vet-authorized' }));
    const okRes = await vetService.verifyQrPayload(
      { qrPayload: buildPetQrPayload(rawPetToken) },
      'vet-authorized',
      ['DOCTOR'],
    );
    expect(okRes.isValid).toBe(true);
    expect(okRes.clinicalSubjectType).toBe('PET');
    expect(okRes.pet?.id).toBe(petId);
    expect(okRes.pet?.name).toBe('Luna Vet E2E');
    expect(okRes.clinicalAccess?.granted).toBe(true);

    // 2. Unassigned Vet + Pet QR -> 403 VET_CLINICAL_ACCESS_DENIED
    await expect(
      vetService.verifyQrPayload({ qrPayload: buildPetQrPayload(rawPetToken) }, 'vet-unassigned', ['DOCTOR']),
    ).rejects.toThrow(ForbiddenException);

    // 3. Vet + Human QR -> 403 HUMAN_PATIENT_QR_FORBIDDEN
    await expect(
      vetService.verifyQrPayload({ qrPayload: buildCanonicalQrPayload(rawHumanToken) }, 'vet-authorized', ['DOCTOR']),
    ).rejects.toThrow('This QR code belongs to a human patient.');

    // 4. Human Doctor + Pet QR -> 403 VET_PATIENT_QR_FORBIDDEN
    const humanDocService = new QrService(
      repo,
      makeLogger(),
      makeConfigService(),
      makeDb({ clinicalPracticeType: 'HUMAN', primarySpecialization: 'CARDIOLOGY' }),
    );
    await expect(
      humanDocService.verifyQrPayload({ qrPayload: buildPetQrPayload(rawPetToken) }, 'human-doc-1', ['DOCTOR']),
    ).rejects.toThrow('This QR code belongs to a veterinary patient.');

    // 5. Tampered / unknown Pet QR -> isValid: false, QR_INVALID
    const invalidRes = await vetService.verifyQrPayload(
      { qrPayload: buildPetQrPayload('UnknownToken1234567890abcdef') },
      'vet-authorized',
      ['DOCTOR'],
    );
    expect(invalidRes.isValid).toBe(false);
    expect(invalidRes.errorCode).toBe('QR_INVALID');
  });
});
