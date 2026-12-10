import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { TreatmentOfferService } from '../application/use-cases/treatment-offer.service';
import { TreatmentOfferPdfBuilder } from '../application/utils/treatment-offer-pdf.builder';

describe('Treatment Offer PDF Workflow', () => {
  const acceptedOffer = {
    id: 'offer-uuid-1',
    offerNumber: 'TO-2026-00024',
    doctorProfileId: 'doc-1',
    patientProfileId: 'pat-1',
    facilityId: 'fac-1',
    status: 'RATIFIED_ACCEPTED',
    version: 2,
    clinicalIndication: 'Coronary angiography follow-up and stenting evaluation',
    clinicalNotes: 'Patient stable. Proceed with outpatient pre-admission labs.',
    termsAndConditions: 'Standard CareID facility estimate terms apply.',
    currency: 'USD',
    grossEstimate: 5000,
    discountAmount: 500,
    netPayable: 4500,
    financingEligible: true,
    recommendedTenureMonths: 12,
    createdAt: new Date('2026-12-01T10:00:00Z'),
    dispatchedAt: new Date('2026-12-01T10:30:00Z'),
    validUntil: new Date('2026-12-31T23:59:59Z'),
    patientViewedAt: new Date('2026-12-02T09:00:00Z'),
    patientRespondedAt: new Date('2026-12-02T09:15:00Z'),
    patientResponseNotes: 'Accepted after reviewing financing options.',
    patient: {
      id: 'pat-1',
      firstName: 'PhaseThreeA',
      lastName: 'Synthetic54928981',
      patientNumber: 'PT-1796362434908',
      userId: 'pat-user-1',
    },
    doctor: {
      id: 'doc-1',
      fullName: 'Dr. Sarah Jenkins, MD',
      primarySpecialization: 'Cardiology',
      userId: 'doc-user-1',
    },
    facility: {
      id: 'fac-1',
      name: 'Metro General Hospital',
      city: 'Austin',
    },
    procedures: [
      {
        procedureCode: 'CPT-93458',
        procedureName: 'Left Heart Catheterization',
        category: 'CARDIOLOGY',
        quantity: 1,
        unitCost: 5000,
        totalCost: 5000,
      },
    ],
    financingOffers: [{ partnerName: 'CareCredit Health', status: 'AVAILABLE' }],
    financingApplications: [
      { partnerName: 'CareCredit Health', treatmentName: '12M Zero APR', status: 'UNDER_REVIEW' },
    ],
  };

  function makeService(offerOverride: any = acceptedOffer) {
    const repo: any = {
      findOfferById: jest.fn().mockResolvedValue(offerOverride),
      findOfferHistoryByAction: jest.fn().mockResolvedValue([
        {
          id: 'att-1',
          performedBy: 'doc-user-1',
          createdAt: new Date('2026-12-01T10:25:00Z'),
          notes: 'Clinically indicated.',
          metadata: {
            statement: 'I attest this procedure is clinically necessary.',
            licenseNumber: 'MD-90412',
            attestedAt: '2026-12-01T10:25:00.000Z',
            digitalSignatureHash: 'sig-hash-abc123',
          },
        },
      ]),
    };

    const db: any = {
      doctorProfile: {
        findUnique: jest.fn().mockImplementation(({ where }: any) => {
          if (where?.userId === 'doc-user-1') {
            return Promise.resolve({
              id: 'doc-1',
              verificationStatus: 'VERIFIED',
              user: { status: 'ACTIVE' },
            });
          }
          if (where?.userId === 'other-doc-user') {
            return Promise.resolve({
              id: 'doc-2',
              verificationStatus: 'VERIFIED',
              user: { status: 'ACTIVE' },
            });
          }
          return Promise.resolve(null);
        }),
      },
      patientProfile: {
        findUnique: jest.fn().mockImplementation(({ where }: any) => {
          if (where?.userId === 'pat-user-1') return Promise.resolve({ id: 'pat-1' });
          if (where?.userId === 'other-pat-user') return Promise.resolve({ id: 'pat-2' });
          return Promise.resolve(null);
        }),
      },
      familyMember: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
    };

    const clearanceService: any = {};
    const smsGateway: any = {};
    return new TreatmentOfferService(repo, db, smsGateway, clearanceService);
  }

  it('generates valid branded PDF for authorized doctor and patient with matching authoritative data', async () => {
    const service = makeService();

    const docRes = await service.generateOfferPdf('doc-user-1', 'offer-uuid-1', 'DOCTOR', ['DOCTOR']);
    const patRes = await service.generateOfferPdf('pat-user-1', 'offer-uuid-1', 'PATIENT', ['PATIENT']);

    expect(docRes.filename).toBe('careid-treatment-offer-TO-2026-00024-clinician.pdf');
    expect(patRes.filename).toBe('careid-treatment-offer-TO-2026-00024-patient.pdf');

    const docPdf = docRes.buffer.toString('latin1');
    const patPdf = patRes.buffer.toString('latin1');

    expect(docPdf.startsWith('%PDF-1.4')).toBe(true);
    expect(docPdf.trim().endsWith('%%EOF')).toBe(true);
    expect(docPdf).toContain('TREATMENT OFFER DOCUMENT \\(CLINICIAN COPY\\)');
    expect(patPdf).toContain('ACCEPTED TREATMENT OFFER DOCUMENT \\(PATIENT COPY\\)');

    for (const pdf of [docPdf, patPdf]) {
      expect(pdf).toContain('TO-2026-00024');
      expect(pdf).toContain('PhaseThreeA Synthetic54928981');
      expect(pdf).toContain('Dr. Sarah Jenkins, MD');
      expect(pdf).toContain('CPT-93458');
      expect(pdf).toContain('USD 5000.00');
      expect(pdf).toContain('USD 4500.00');
      expect(pdf).toContain('RATIFIED_ACCEPTED');
      expect(pdf).toContain('Offer acceptance does not constitute financing approval');
      expect(pdf).toContain('Page 1 of 2');
      expect(pdf).toContain('Page 2 of 2');
    }
  });

  it('supports multipage pagination when offer contains many procedures', () => {
    const manyProcedures = Array.from({ length: 28 }, (_, i) => ({
      procedureCode: `CPT-990${String(i + 1).padStart(2, '0')}`,
      procedureName: `Clinical Procedure Line Item ${i + 1}`,
      quantity: 1,
      unitCost: 100,
      totalCost: 100,
    }));

    const buf = TreatmentOfferPdfBuilder.build({
      audience: 'PATIENT',
      offerId: 'offer-uuid-multi',
      offerNumber: 'TO-2026-00999',
      status: 'RATIFIED_ACCEPTED',
      version: 1,
      generatedAt: new Date(),
      patientName: 'Test Patient',
      patientIdentifier: 'PT-123',
      doctorName: 'Dr. Test',
      facilityName: 'Metro Hospital',
      clinicalIndication: 'Multi-stage clinical intervention',
      currency: 'USD',
      grossEstimate: 2800,
      discountAmount: 0,
      discountPercent: 0,
      netPayable: 2800,
      financingEligible: false,
      createdAt: new Date(),
      validUntil: new Date(),
      patientRespondedAt: new Date(),
      procedures: manyProcedures,
      attestations: [],
    });

    const text = buf.toString('latin1');
    expect(text).toContain('/Count 2');
    expect(text).toContain('Page 1 of 2');
    expect(text).toContain('Page 2 of 2');
  });

  it('rejects PDF generation when offer has not been accepted by patient', async () => {
    const service = makeService({ ...acceptedOffer, status: 'DISPATCHED' });
    await expect(
      service.generateOfferPdf('pat-user-1', 'offer-uuid-1', 'PATIENT', ['PATIENT']),
    ).rejects.toThrow(BadRequestException);
    await expect(
      service.generateOfferPdf('doc-user-1', 'offer-uuid-1', 'DOCTOR', ['DOCTOR']),
    ).rejects.toThrow(BadRequestException);
  });

  it('blocks unauthorized patient and unauthorized doctor from downloading PDF', async () => {
    const service = makeService();
    await expect(
      service.generateOfferPdf('other-pat-user', 'offer-uuid-1', 'PATIENT', ['PATIENT']),
    ).rejects.toThrow(ForbiddenException);
    await expect(
      service.generateOfferPdf('other-doc-user', 'offer-uuid-1', 'DOCTOR', ['DOCTOR']),
    ).rejects.toThrow(ForbiddenException);
  });
});
