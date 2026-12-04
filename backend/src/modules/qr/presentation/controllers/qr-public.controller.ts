import { Controller, Get, Header, Param, Req, Res } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiResponse as SwaggerResponse, ApiTags } from '@nestjs/swagger';
import { Request, Response } from 'express';
import * as crypto from 'crypto';
import { DatabaseService } from '@database/database.service';
import { QrIdentityService } from '../../application/use-cases/qr-identity.service';
import { QrPublicRateLimiterService } from '../../infrastructure/security/qr-public-rate-limiter.service';
import { constantTimeEqual } from '../../infrastructure/security/qr-crypto.util';
import { QrPublicResolveResponseDto } from '../dto/qr-identity.dto';
import { PublicAppointmentVerificationDto } from '../../../appointment/presentation/dto/appointment.dto';

@ApiTags('Public CareID QR Resolution')
@Controller('qr/public')
export class QrPublicController {
  constructor(
    private readonly qrIdentityService: QrIdentityService,
    private readonly rateLimiter: QrPublicRateLimiterService,
    private readonly db: DatabaseService,
  ) {}

  @Get('appointment/:token')
  @Header('Cache-Control', 'no-store, private')
  @Header('Pragma', 'no-cache')
  @Header('Expires', '0')
  @Header('X-Content-Type-Options', 'nosniff')
  @Header('Referrer-Policy', 'no-referrer')
  @ApiOperation({ summary: 'Anonymously verify a public CareID appointment pass (zero PII disclosed)' })
  @ApiParam({ name: 'token', description: 'CareID appointment pass QR token' })
  @SwaggerResponse({ status: 200, type: PublicAppointmentVerificationDto })
  async resolvePublicAppointmentQr(
    @Param('token') token: string,
    @Req() req: Request,
  ): Promise<PublicAppointmentVerificationDto> {
    const clientIp = req.ip || req.socket?.remoteAddress;
    this.rateLimiter.checkPublicQrLimit(clientIp);

    try {
      let cleanToken = token.trim();
      if (cleanToken.includes('/qr/public/appointment/')) {
        const parts = cleanToken.split('/qr/public/appointment/');
        cleanToken = parts[1].split(/[?#]/)[0].trim();
      }
      if (cleanToken.startsWith('CAREID-APPT-QR-V1:')) {
        cleanToken = cleanToken.slice('CAREID-APPT-QR-V1:'.length).trim();
      }

      const secret =
        process.env.QR_TOKEN_PEPPER ||
        process.env.QR_PEPPER ||
        process.env.JWT_SECRET ||
        'careid_appointment_qr_secure_pepper_2026';

      let appointmentId: string;
      let expiresAtMs: number;
      let expectedUpdatedAtMs: number | null = null;

      const v2Match = cleanToken.match(/^appt_v2_([0-9a-fA-F-]{36})_(\d+)_(\d+)_([0-9a-fA-F]{32})$/);
      if (v2Match) {
        const [, apptId, updatedAtStr, expiresAtStr, receivedSig] = v2Match;
        appointmentId = apptId;
        expectedUpdatedAtMs = Number(updatedAtStr);
        expiresAtMs = Number(expiresAtStr);
        const expectedSig = crypto
          .createHmac('sha256', secret)
          .update(`v2:${appointmentId}:${expectedUpdatedAtMs}:${expiresAtMs}`)
          .digest('hex')
          .substring(0, 32);

        if (!constantTimeEqual(receivedSig.toLowerCase(), expectedSig.toLowerCase())) {
          return {
            valid: false,
            message: 'Tampered or invalid CareID appointment QR signature',
          };
        }
      } else {
        const match = cleanToken.match(/^appt_v1_([0-9a-fA-F-]{36})_(\d+)_([0-9a-fA-F]{32})$/);
        if (!match) {
          return {
            valid: false,
            message: 'Invalid CareID appointment QR token format',
          };
        }
        const [, apptId, expiresAtStr, receivedSig] = match;
        appointmentId = apptId;
        expiresAtMs = Number(expiresAtStr);
        const expectedSig = crypto
          .createHmac('sha256', secret)
          .update(`v1:${appointmentId}:${expiresAtMs}`)
          .digest('hex')
          .substring(0, 32);

        if (!constantTimeEqual(receivedSig.toLowerCase(), expectedSig.toLowerCase())) {
          return {
            valid: false,
            message: 'Tampered or invalid CareID appointment QR signature',
          };
        }
      }

      if (Date.now() > expiresAtMs) {
        return {
          valid: false,
          message: 'CareID appointment QR pass has expired',
        };
      }

      const appt = await this.db.appointment.findUnique({
        where: { id: appointmentId },
        select: {
          id: true,
          appointmentNumber: true,
          appointmentDate: true,
          startTime: true,
          endTime: true,
          status: true,
          isDeleted: true,
          updatedAt: true,
          facility: {
            select: {
              name: true,
              city: true,
            },
          },
        },
      });

      const invalidStatuses = ['CANCELLED', 'NO_SHOW', 'COMPLETED', 'RESCHEDULED'];
      if (
        !appt ||
        appt.isDeleted ||
        invalidStatuses.includes(String(appt.status || '').toUpperCase())
      ) {
        return {
          valid: false,
          message: 'Appointment is no longer valid or has been cancelled/rescheduled',
        };
      }

      if (
        expectedUpdatedAtMs !== null &&
        appt.updatedAt instanceof Date &&
        appt.updatedAt.getTime() !== expectedUpdatedAtMs
      ) {
        return {
          valid: false,
          message: 'Appointment QR pass was invalidated after reschedule or update',
        };
      }

      const dateStr =
        appt.appointmentDate instanceof Date
          ? appt.appointmentDate.toISOString().split('T')[0]
          : String(appt.appointmentDate).split('T')[0];

      return {
        valid: true,
        appointmentNumber: appt.appointmentNumber,
        facilityName: appt.facility?.name || undefined,
        appointmentDate: dateStr,
        startTime: appt.startTime,
        endTime: appt.endTime,
        status: appt.status,
        message: 'CareID appointment verification pass confirmed',
      };
    } catch (err: any) {
      return {
        valid: false,
        message: err.message || 'Verification failed',
      };
    }
  }

  @Get(':token')
  @Header('Cache-Control', 'no-store, private')
  @Header('Pragma', 'no-cache')
  @Header('Expires', '0')
  @Header('X-Content-Type-Options', 'nosniff')
  @Header('Referrer-Policy', 'no-referrer')
  @ApiOperation({ summary: 'Anonymously resolve a public CareID identity QR token' })
  @ApiParam({ name: 'token', description: 'Opaque CareID QR bearer token' })
  @SwaggerResponse({ status: 200, type: QrPublicResolveResponseDto })
  async resolvePublicQr(
    @Param('token') token: string,
    @Req() req: Request,
  ): Promise<QrPublicResolveResponseDto> {
    const clientIp = req.ip || req.socket?.remoteAddress;
    this.rateLimiter.checkPublicQrLimit(clientIp);
    this.qrIdentityService.assertNoFieldSelectionQueryParams(req.query as Record<string, unknown>, true);

    return this.qrIdentityService.resolvePublicQr(token, {
      ipAddress: clientIp,
      userAgent: typeof req.headers['user-agent'] === 'string' ? req.headers['user-agent'] : undefined,
    });
  }

  @Get(':token/photo')
  @ApiOperation({ summary: 'Stream permitted patient profile photo for an active LIVE CareID QR token' })
  @ApiParam({ name: 'token', description: 'Opaque CareID QR bearer token' })
  async getPublicQrPhoto(
    @Param('token') token: string,
    @Req() req: Request,
    @Res() res: Response,
  ): Promise<void> {
    const clientIp = req.ip || req.socket?.remoteAddress;
    this.rateLimiter.checkPublicQrLimit(clientIp);
    this.qrIdentityService.assertNoFieldSelectionQueryParams(req.query as Record<string, unknown>, true);
    await this.qrIdentityService.streamPublicQrPhoto(token, res);
  }
}
