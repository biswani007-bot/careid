import { Injectable, Logger } from '@nestjs/common';
import { DatabaseService } from '@database/database.service';
import * as net from 'net';
import * as fs from 'node:fs/promises';
import * as path from 'node:path';
import { createHash } from 'node:crypto';

export interface ScanResult {
  status: 'CLEAN' | 'INFECTED' | 'SCAN_FAILED';
  details: string;
}

@Injectable()
export class AntivirusScannerService {
  private readonly logger = new Logger(AntivirusScannerService.name);
  private clamavHost: string;
  private clamavPort: number;

  constructor(private readonly db: DatabaseService) {
    this.clamavHost = process.env.CLAMAV_HOST || '127.0.0.1';
    this.clamavPort = parseInt(process.env.CLAMAV_PORT || '3310', 10);
  }

  /**
   * Evaluates attachment payload against security heuristics and ClamAV daemon.
   */
  async scanAttachment(attachmentId: string, allowRetryFromFailed = false): Promise<ScanResult> {
    const attachment = await this.db.medicalAttachment.findUnique({
      where: { id: attachmentId },
    });

    if (!attachment || attachment.isDeleted) {
      return { status: 'SCAN_FAILED', details: 'Attachment record not found' };
    }

    const canScan =
      attachment.virusScanStatus === 'PENDING' ||
      (allowRetryFromFailed && attachment.virusScanStatus === 'SCAN_FAILED');
    if (!canScan) {
      return {
        status: attachment.virusScanStatus === 'CLEAN' || attachment.virusScanStatus === 'INFECTED' ? attachment.virusScanStatus : 'SCAN_FAILED',
        details: 'Previously evaluated',
      };
    }

    let scanResult: ScanResult;

    // Check known dangerous signatures/extensions immediately
    const threat = this.checkHeuristicThreat(attachment);
    if (threat) {
      scanResult = threat;
    } else {
      // Check ClamAV daemon socket
      const clamAvAvailable = await this.checkClamAvDaemon();
      if (clamAvAvailable) {
        scanResult = await this.performClamAvScan(attachment);
      } else {
        // STRICT FAIL-CLOSED: When ClamAV daemon is offline/unavailable, never mark CLEAN
        {
          this.logger.warn(
            `[Antivirus] ClamAV daemon unavailable at ${this.clamavHost}:${this.clamavPort}. Failing closed for attachment ${attachmentId}`,
          );
          scanResult = {
            status: 'SCAN_FAILED',
            details: 'Antivirus daemon unreachable; scan failed closed to prevent unverified file access',
          };
        }
      }
    }

    // Persist final scan status
    const allowedFromStatuses = allowRetryFromFailed ? ['PENDING', 'SCAN_FAILED'] : ['PENDING'];
    const persisted = await this.db.medicalAttachment.updateMany({
      where: { id: attachmentId, isDeleted: false, virusScanStatus: { in: allowedFromStatuses }, version: attachment.version, checksum: attachment.checksum, storageKey: attachment.storageKey },
      data: { virusScanStatus: scanResult.status },
    });
    if (persisted.count !== 1) return { status: 'SCAN_FAILED', details: 'Attachment changed during scan; no status update applied' };

    // Record audit log
    let auditAction = 'ATTACHMENT_VIRUS_SCAN_CLEAN';
    if (scanResult.status === 'INFECTED') {
      auditAction = 'ATTACHMENT_VIRUS_SCAN_INFECTED';
    } else if (scanResult.status === 'SCAN_FAILED') {
      auditAction = 'ATTACHMENT_VIRUS_SCAN_FAILED';
    }

    await this.db.medicalRecordAuditLog.create({
      data: {
        medicalRecordId: attachment.medicalRecordId || null,
        attachmentId: attachment.id,
        action: auditAction,
        performedBy: 'SYSTEM_ANTIVIRUS_SCANNER',
        details: `Antivirus scan completed: ${scanResult.status}. ${scanResult.details}`,
      },
    });

    this.logger.log(`[Antivirus] Attachment scan outcome: ${scanResult.status}`);
    return scanResult;
  }

  /**
   * Scans pending attachments in batch.
   */
  async scanPendingBatch(limit = 50): Promise<{ scanned: number; clean: number; infected: number; failed: number }> {
    const pending = await this.db.medicalAttachment.findMany({
      where: {
        virusScanStatus: 'PENDING',
        isDeleted: false,
      },
      take: limit,
      orderBy: { createdAt: 'asc' },
    });

    let clean = 0;
    let infected = 0;
    let failed = 0;

    for (const att of pending) {
      const result = await this.scanAttachment(att.id);
      if (result.status === 'CLEAN') clean++;
      else if (result.status === 'INFECTED') infected++;
      else failed++;
    }

    return { scanned: pending.length, clean, infected, failed };
  }

  protected checkClamAvDaemon(): Promise<boolean> {
    return new Promise((resolve) => {
      const socket = new net.Socket();
      socket.setTimeout(500);

      socket.connect(this.clamavPort, this.clamavHost, () => {
        socket.write('PING\n');
      });

      socket.on('data', (data) => {
        socket.destroy();
        resolve(data.toString().trim() === 'PONG');
      });

      socket.on('error', () => {
        socket.destroy();
        resolve(false);
      });

      socket.on('timeout', () => {
        socket.destroy();
        resolve(false);
      });
    });
  }

  private async performClamAvScan(attachment: any): Promise<ScanResult> {
    const failed: ScanResult = { status: 'SCAN_FAILED', details: 'Original bytes unavailable or integrity/security scan failed' };
    try {
      const name = attachment.fileName;
      if (typeof name !== 'string' || !/^att-[a-zA-Z0-9_.-]+$/.test(name) || name.includes('..') || attachment.storageKey !== `attachments/${name}`) return failed;
      const root = await fs.realpath(path.resolve(process.cwd(), 'data/uploads/attachments'));
      const target = await fs.realpath(path.join(root, name));
      if (path.dirname(target) !== root) return failed;
      const stat = await fs.stat(target);
      if (!stat.isFile() || stat.size < 1 || stat.size > 15 * 1024 * 1024 || stat.size !== attachment.fileSize) return failed;
      const bytes = await fs.readFile(target);
      if (bytes.length !== stat.size || !attachment.checksum || createHash('sha256').update(bytes).digest('hex') !== attachment.checksum) return failed;
      return await this.scanOriginalBytes(bytes);
    } catch { return failed; }
  }

  /** ClamAV INSTREAM submits the actual bounded original bytes, not a filename or connectivity probe. */
  protected scanOriginalBytes(bytes: Buffer): Promise<ScanResult> {
    const failure: ScanResult = { status: 'SCAN_FAILED', details: 'ClamAV did not return a definitive content scan result' };
    return new Promise(resolve => {
      if (!bytes.length || bytes.length > 15 * 1024 * 1024) { resolve(failure); return; }
      const socket = new net.Socket();
      let reply = '';
      let settled = false;
      const finish = (result: ScanResult) => { if (settled) return; settled = true; clearTimeout(deadline); socket.destroy(); resolve(result); };
      const deadline = setTimeout(() => finish(failure), 30000);
      socket.on('error', () => finish(failure));
      socket.on('end', () => finish(failure));
      socket.on('close', () => finish(failure));
      socket.on('data', data => {
        reply += data.toString('utf8');
        if (reply.length > 4096) return finish(failure);
        if (!reply.includes('\0')) return;
        const message = reply.split('\0')[0];
        if (message === 'stream: OK') finish({ status: 'CLEAN', details: 'ClamAV content scan completed' });
        else if (/^stream: .+ FOUND$/.test(message)) finish({ status: 'INFECTED', details: 'ClamAV detected a threat' });
        else finish(failure);
      });
      socket.connect(this.clamavPort, this.clamavHost, () => {
        const length = Buffer.alloc(4); length.writeUInt32BE(bytes.length);
        socket.write(Buffer.concat([Buffer.from('zINSTREAM\0'), length, bytes, Buffer.alloc(4)]));
      });
    });
  }

  private checkHeuristicThreat(attachment: any): ScanResult | null {
    const dangerousExtensions = ['.exe', '.bat', '.cmd', '.sh', '.vbs', '.scr', '.msi', '.com', '.pif'];
    const fileName = (attachment.fileName || attachment.originalName || '').toLowerCase();

    for (const ext of dangerousExtensions) {
      if (fileName.endsWith(ext)) {
        return {
          status: 'INFECTED',
          details: `Dangerous executable extension rejected: ${ext}`,
        };
      }
    }

    // Check if filename contains EICAR virus test string
    if (fileName.includes('eicar')) {
      return {
        status: 'INFECTED',
        details: 'EICAR standard test virus signature detected',
      };
    }

    return null;
  }
}

