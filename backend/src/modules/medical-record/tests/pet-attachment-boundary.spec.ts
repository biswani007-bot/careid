import { ForbiddenException } from '@nestjs/common';
import { QrService } from '@modules/qr/application/use-cases/qr.service';
import { AntivirusScannerService } from '@modules/storage/infrastructure/antivirus-scanner.service';
import { MedicalRecordService } from '../application/use-cases/medical-record.service';
import { IMedicalRecordRepository } from '../domain/repositories/medical-record.repository.interface';

describe('Pet attachment subject boundary', () => {
  const attachment = {
    id: 'attachment-a',
    medicalRecordId: 'record-a',
    patientProfileId: 'booking-a',
    virusScanStatus: 'SCAN_FAILED',
  };
  const parent = { id: 'record-a', patientProfileId: 'booking-a', petId: 'pet-a', isDeleted: false };
  const repo = {
    findRecordById: jest.fn(),
    findAttachmentById: jest.fn(),
    findAttachmentByFileName: jest.fn(),
    findAttachmentsByRecord: jest.fn(),
    findPetById: jest.fn(),
    findProfileByUserId: jest.fn(),
  };
  const scanAttachment = jest.fn();
  const service = new MedicalRecordService(
    repo as unknown as IMedicalRecordRepository,
    {} as QrService,
    { scanAttachment } as unknown as AntivirusScannerService,
  );

  beforeEach(() => {
    jest.resetAllMocks();
    repo.findRecordById.mockResolvedValue(parent);
    repo.findAttachmentById.mockResolvedValue(attachment);
    repo.findAttachmentByFileName.mockResolvedValue(attachment);
    repo.findAttachmentsByRecord.mockResolvedValue([]);
    repo.findPetById.mockResolvedValue({ ownerUserId: 'owner-a' });
    repo.findProfileByUserId.mockResolvedValue({ id: 'booking-a' });
  });

  it('denies clinician access through a guardian profile before scanning or presigning', async () => {
    await expect(service.getRecordById('human-clinician', parent.id, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    await expect(service.getRecordAttachments('human-clinician', parent.id, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    await expect(service.getAttachmentById('human-clinician', attachment.id, ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    await expect(service.getPresignedAttachmentUrl(attachment.id, 'human-clinician', ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    await expect(service.serveAttachmentFile('att-fictional.pdf', 'human-clinician', ['DOCTOR'])).rejects.toThrow(ForbiddenException);
    expect(scanAttachment).not.toHaveBeenCalled();
  });

  it('preserves owner attachment metadata and rejects a mismatched owner profile', async () => {
    await expect(service.getRecordAttachments('owner-a', parent.id, ['PATIENT'])).resolves.toEqual([]);
    repo.findProfileByUserId.mockResolvedValueOnce({ id: 'other-booking' });
    await expect(service.getRecordAttachments('owner-a', parent.id, ['PATIENT'])).rejects.toThrow(ForbiddenException);
  });
});

