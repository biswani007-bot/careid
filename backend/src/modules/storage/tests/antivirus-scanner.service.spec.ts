import { Test, TestingModule } from '@nestjs/testing';
import { AntivirusScannerService } from '../infrastructure/antivirus-scanner.service';
import { DatabaseService } from '@database/database.service';
import * as net from 'net';

describe('AntivirusScannerService', () => {
  let service: AntivirusScannerService;
  let db: any;

  beforeEach(async () => {
    db = {
      medicalAttachment: {
        findUnique: jest.fn(),
        findMany: jest.fn(),
        update: jest.fn(),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      medicalRecordAuditLog: {
        create: jest.fn(),
      },
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        AntivirusScannerService,
        {
          provide: DatabaseService,
          useValue: db,
        },
      ],
    }).compile();

    service = module.get<AntivirusScannerService>(AntivirusScannerService);
  });

  it('should persist CLEAN only when the content scanner reports CLEAN', async () => {
    jest.spyOn(service as any, 'checkClamAvDaemon').mockResolvedValue(true);
    jest.spyOn(service as any, 'performClamAvScan').mockResolvedValue({ status: 'CLEAN', details: 'Synthetic content scan result' });
    const mockAtt = {
      id: 'att-1',
      fileName: 'lab_results.pdf',
      originalName: 'lab_results.pdf',
      virusScanStatus: 'PENDING',
      medicalRecordId: 'rec-1',
    };
    db.medicalAttachment.findUnique.mockResolvedValue(mockAtt);
    db.medicalAttachment.update.mockResolvedValue({ ...mockAtt, virusScanStatus: 'CLEAN' });

    const result = await service.scanAttachment('att-1');

    expect(result.status).toBe('CLEAN');
    expect(db.medicalAttachment.updateMany).toHaveBeenCalledWith({
      where: expect.objectContaining({ id: 'att-1', virusScanStatus: 'PENDING', isDeleted: false }),
      data: { virusScanStatus: 'CLEAN' },
    });
    expect(db.medicalRecordAuditLog.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: 'ATTACHMENT_VIRUS_SCAN_CLEAN',
          attachmentId: 'att-1',
        }),
      }),
    );
  });

  it('should FAIL CLOSED and return SCAN_FAILED when ClamAV daemon is unreachable and bypass is disabled', async () => {
    jest.spyOn(service as any, 'checkClamAvDaemon').mockResolvedValue(false);
    delete process.env.ALLOW_MOCK_VIRUS_SCAN;

    const mockAtt = {
      id: 'att-safe-unscanned',
      fileName: 'doctor_notes.pdf',
      originalName: 'doctor_notes.pdf',
      virusScanStatus: 'PENDING',
      medicalRecordId: 'rec-1',
    };
    db.medicalAttachment.findUnique.mockResolvedValue(mockAtt);
    db.medicalAttachment.update.mockResolvedValue({ ...mockAtt, virusScanStatus: 'SCAN_FAILED' });

    const result = await service.scanAttachment('att-safe-unscanned');

    expect(result.status).toBe('SCAN_FAILED');
    expect(db.medicalAttachment.updateMany).toHaveBeenCalledWith({
      where: expect.objectContaining({ id: 'att-safe-unscanned', virusScanStatus: 'PENDING', isDeleted: false }),
      data: { virusScanStatus: 'SCAN_FAILED' },
    });
    expect(db.medicalRecordAuditLog.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: 'ATTACHMENT_VIRUS_SCAN_FAILED',
          attachmentId: 'att-safe-unscanned',
        }),
      }),
    );
  });

  it('should detect dangerous executable file and transition status to INFECTED', async () => {
    const mockAtt = {
      id: 'att-malware',
      fileName: 'trojan_payload.exe',
      originalName: 'trojan_payload.exe',
      virusScanStatus: 'PENDING',
      medicalRecordId: 'rec-1',
    };
    db.medicalAttachment.findUnique.mockResolvedValue(mockAtt);
    db.medicalAttachment.update.mockResolvedValue({ ...mockAtt, virusScanStatus: 'INFECTED' });

    const result = await service.scanAttachment('att-malware');

    expect(result.status).toBe('INFECTED');
    expect(db.medicalAttachment.updateMany).toHaveBeenCalledWith({
      where: expect.objectContaining({ id: 'att-malware', virusScanStatus: 'PENDING', isDeleted: false }),
      data: { virusScanStatus: 'INFECTED' },
    });
    expect(db.medicalRecordAuditLog.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          action: 'ATTACHMENT_VIRUS_SCAN_INFECTED',
        }),
      }),
    );
  });

  it('should detect EICAR virus test string in filename and flag INFECTED', async () => {
    const mockAtt = {
      id: 'att-eicar',
      fileName: 'eicar-test-file.txt',
      originalName: 'eicar-test-file.txt',
      virusScanStatus: 'PENDING',
      medicalRecordId: null,
    };
    db.medicalAttachment.findUnique.mockResolvedValue(mockAtt);
    db.medicalAttachment.update.mockResolvedValue({ ...mockAtt, virusScanStatus: 'INFECTED' });

    const result = await service.scanAttachment('att-eicar');

    expect(result.status).toBe('INFECTED');
  });

  it('should process batch of pending attachments', async () => {
    jest.spyOn(service as any, 'checkClamAvDaemon').mockResolvedValue(true);
    jest.spyOn(service as any, 'performClamAvScan').mockResolvedValue({ status: 'CLEAN', details: 'Synthetic content scan result' });
    db.medicalAttachment.findMany.mockResolvedValue([
      { id: 'att-1', fileName: 'scan1.pdf', virusScanStatus: 'PENDING' },
      { id: 'att-2', fileName: 'scan2.jpg', virusScanStatus: 'PENDING' },
    ]);
    db.medicalAttachment.findUnique
      .mockResolvedValueOnce({ id: 'att-1', fileName: 'scan1.pdf', virusScanStatus: 'PENDING' })
      .mockResolvedValueOnce({ id: 'att-2', fileName: 'scan2.jpg', virusScanStatus: 'PENDING' });

    const result = await service.scanPendingBatch(10);

    expect(result.scanned).toBe(2);
    expect(result.clean).toBe(2);
    expect(result.infected).toBe(0);
  });
  it('does not treat a reachable daemon as proof of a clean file', async () => {
    jest.spyOn(service as any, 'checkClamAvDaemon').mockResolvedValue(true);
    db.medicalAttachment.findUnique.mockResolvedValue({ id: 'att-1', fileName: 'synthetic.pdf', virusScanStatus: 'PENDING' });
    expect((await service.scanAttachment('att-1')).status).toBe('SCAN_FAILED');
  });
  it('does not automatically retry historical failed attachments', async () => {
    db.medicalAttachment.findUnique.mockResolvedValue({ id: 'att-1', virusScanStatus: 'SCAN_FAILED' });
    expect((await service.scanAttachment('att-1')).status).toBe('SCAN_FAILED');
    expect(db.medicalAttachment.updateMany).not.toHaveBeenCalled();
  });
  it.each([['stream: OK', 'CLEAN'], ['stream: Synthetic-Test FOUND', 'INFECTED'], ['stream: ERROR', 'SCAN_FAILED']])('sends original bytes and maps definitive scanner response %s', async (reply, expected) => {
    const bytes = Buffer.from('synthetic original attachment');
    const server = net.createServer(socket => {
      let received = Buffer.alloc(0);
      socket.on('data', chunk => {
        received = Buffer.concat([received, Buffer.from(chunk)]);
        const command = Buffer.from('zINSTREAM\0');
        if (received.length < command.length + 4 + bytes.length + 4) return;
        const size = received.readUInt32BE(command.length);
        if (received.subarray(0, command.length).equals(command) && size === bytes.length && received.subarray(command.length + 4, command.length + 4 + size).equals(bytes)) socket.end(reply + '\0');
        else socket.end('stream: ERROR\0');
      });
    });
    await new Promise<void>(resolve => server.listen(0, '127.0.0.1', resolve));
    try {
      Object.assign(service, { clamavHost: '127.0.0.1', clamavPort: (server.address() as net.AddressInfo).port });
      expect((await (service as any).scanOriginalBytes(bytes)).status).toBe(expected);
    } finally { await new Promise<void>(resolve => server.close(() => resolve())); }
  });
});

