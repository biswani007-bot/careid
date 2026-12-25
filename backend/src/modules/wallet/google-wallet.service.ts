import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
  ServiceUnavailableException,
} from '@nestjs/common';
import * as crypto from 'crypto';
import * as fs from 'fs';
import { DatabaseService } from '@database/database.service';
import {
  CreateAppointmentWalletPassDto,
  CreateGoogleWalletSaveLinkDto,
  GoogleWalletSaveLinkResponse,
} from './google-wallet.dto';

interface ServiceAccountKey {
  client_email: string;
  private_key: string;
  token_uri?: string;
}

@Injectable()
export class GoogleWalletService {
  private readonly logger = new Logger(GoogleWalletService.name);

  constructor(@Optional() private readonly prisma?: DatabaseService) {}

  private get issuerId(): string {
    return process.env.GOOGLE_WALLET_ISSUER_ID || '3388000000023253229';
  }

  private get environment(): 'TEST' | 'PRODUCTION' {
    const raw = process.env.GOOGLE_WALLET_ENVIRONMENT?.trim().toUpperCase();
    if (raw === 'PRODUCTION') {
      return 'PRODUCTION';
    }
    if (raw && raw !== 'TEST') {
      this.logger.warn(
        `Unrecognized GOOGLE_WALLET_ENVIRONMENT value; defaulting to TEST.`,
      );
    }
    return 'TEST';
  }

  private get logoUrl(): string | undefined {
    const raw = process.env.GOOGLE_WALLET_LOGO_URL?.trim();
    if (!raw) {
      return undefined;
    }
    try {
      const parsed = new URL(raw);
      if (parsed.protocol === 'https:') {
        return raw;
      }
      this.logger.warn('GOOGLE_WALLET_LOGO_URL must use HTTPS; omitting logo.');
      return undefined;
    } catch {
      this.logger.warn('GOOGLE_WALLET_LOGO_URL is not a valid URL; omitting logo.');
      return undefined;
    }
  }

  private get credentialsPath(): string {
    return (
      process.env.GOOGLE_WALLET_CREDENTIALS_PATH ||
      '/app/secrets/google-wallet-service.json'
    );
  }

  private loadCredentials(): ServiceAccountKey {
    const credentialsPath = this.credentialsPath;
    if (!fs.existsSync(credentialsPath)) {
      throw new ServiceUnavailableException(
        'Google Wallet service account credentials are not configured.',
      );
    }
    try {
      const raw = fs.readFileSync(credentialsPath, 'utf8');
      const parsed = JSON.parse(raw) as Partial<ServiceAccountKey>;
      if (!parsed.client_email || !parsed.private_key) {
        throw new Error('Missing client_email or private_key');
      }
      return {
        client_email: parsed.client_email,
        private_key: parsed.private_key,
        token_uri: parsed.token_uri || 'https://oauth2.googleapis.com/token',
      };
    } catch {
      throw new ServiceUnavailableException(
        'Google Wallet service account credentials are invalid.',
      );
    }
  }

  private signSaveJwt(
    creds: ServiceAccountKey,
    payloadObjects: Record<string, unknown>,
  ): string {
    const header = { alg: 'RS256', typ: 'JWT' };
    const now = Math.floor(Date.now() / 1000);
    const claims = {
      iss: creds.client_email,
      aud: 'google',
      origins: [],
      typ: 'savetowallet',
      iat: now,
      payload: payloadObjects,
    };

    const encode = (obj: unknown) =>
      Buffer.from(JSON.stringify(obj)).toString('base64url');

    const signingInput = `${encode(header)}.${encode(claims)}`;
    const signer = crypto.createSign('RSA-SHA256');
    signer.update(signingInput);
    signer.end();
    const signature = signer.sign(creds.private_key, 'base64url');
    return `${signingInput}.${signature}`;
  }

  private signOAuthAssertionJwt(creds: ServiceAccountKey): string {
    const header = { alg: 'RS256', typ: 'JWT' };
    const now = Math.floor(Date.now() / 1000);
    const claims = {
      iss: creds.client_email,
      scope: 'https://www.googleapis.com/auth/wallet_object.issuer',
      aud: creds.token_uri || 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    };

    const encode = (obj: unknown) =>
      Buffer.from(JSON.stringify(obj)).toString('base64url');

    const signingInput = `${encode(header)}.${encode(claims)}`;
    const signer = crypto.createSign('RSA-SHA256');
    signer.update(signingInput);
    signer.end();
    const signature = signer.sign(creds.private_key, 'base64url');
    return `${signingInput}.${signature}`;
  }

  private async verifyIssuerAndEnsureClassAndObject(
    creds: ServiceAccountKey,
    genericClass: Record<string, unknown>,
    genericObject: Record<string, unknown>,
  ): Promise<{ walletApiVerified: boolean; blocker?: string }> {
    if (typeof fetch !== 'function') {
      return { walletApiVerified: false, blocker: 'Global fetch unavailable' };
    }

    // In Jest unit tests without an explicit mock or opt-in, skip external network calls
    if (process.env.JEST_WORKER_ID && process.env.GOOGLE_WALLET_VERIFY_IN_TEST !== 'true') {
      return { walletApiVerified: false, blocker: 'Skipped live API verification in unit test' };
    }

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 8000);

    try {
      const assertion = this.signOAuthAssertionJwt(creds);
      const tokenRes = await fetch(creds.token_uri || 'https://oauth2.googleapis.com/token', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({
          grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
          assertion,
        }).toString(),
        signal: controller.signal,
      });

      if (!tokenRes.ok) {
        return {
          walletApiVerified: false,
          blocker: `OAuth token exchange returned HTTP ${tokenRes.status}`,
        };
      }

      const tokenJson = (await tokenRes.json()) as { access_token?: string };
      if (!tokenJson?.access_token) {
        return {
          walletApiVerified: false,
          blocker: 'OAuth token response missing access_token',
        };
      }

      const authHeaders = {
        Authorization: `Bearer ${tokenJson.access_token}`,
      };

      const classId = String(genericClass.id);
      const classUrl = `https://walletobjects.googleapis.com/walletobjects/v1/genericClass/${encodeURIComponent(classId)}`;
      const getClassRes = await fetch(classUrl, {
        method: 'GET',
        headers: authHeaders,
        signal: controller.signal,
      });

      if (getClassRes.status === 404) {
        const createClassRes = await fetch(
          'https://walletobjects.googleapis.com/walletobjects/v1/genericClass',
          {
            method: 'POST',
            headers: {
              ...authHeaders,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify(genericClass),
            signal: controller.signal,
          },
        );
        if (!createClassRes.ok && createClassRes.status !== 409) {
          return {
            walletApiVerified: false,
            blocker: `Google Wallet genericClass creation returned HTTP ${createClassRes.status}`,
          };
        }
      } else if (!getClassRes.ok) {
        return {
          walletApiVerified: false,
          blocker: `Google Wallet genericClass lookup returned HTTP ${getClassRes.status}`,
        };
      }

      const objectId = String(genericObject.id);
      const objectUrl = `https://walletobjects.googleapis.com/walletobjects/v1/genericObject/${encodeURIComponent(objectId)}`;
      const getObjRes = await fetch(objectUrl, {
        method: 'GET',
        headers: authHeaders,
        signal: controller.signal,
      });

      if (getObjRes.status === 404) {
        const createObjRes = await fetch(
          'https://walletobjects.googleapis.com/walletobjects/v1/genericObject',
          {
            method: 'POST',
            headers: {
              ...authHeaders,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify(genericObject),
            signal: controller.signal,
          },
        );
        if (!createObjRes.ok && createObjRes.status !== 409) {
          return {
            walletApiVerified: false,
            blocker: `Google Wallet genericObject creation returned HTTP ${createObjRes.status}`,
          };
        }
        return { walletApiVerified: true };
      }

      if (getObjRes.ok) {
        const patchObjRes = await fetch(objectUrl, {
          method: 'PATCH',
          headers: {
            ...authHeaders,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify(genericObject),
          signal: controller.signal,
        });
        if (!patchObjRes.ok) {
          this.logger.warn(`Google Wallet genericObject update returned HTTP ${patchObjRes.status}`);
          return {
            walletApiVerified: false,
            blocker: `Google Wallet genericObject update returned HTTP ${patchObjRes.status}`,
          };
        }
        return { walletApiVerified: true };
      }

      return {
        walletApiVerified: false,
        blocker: `Google Wallet genericObject lookup returned HTTP ${getObjRes.status}`,
      };
    } catch (err: any) {
      const msg = err?.name === 'AbortError' ? 'Google Wallet API request timed out' : 'Google Wallet API check failed';
      this.logger.warn(`${msg}: ${err?.message || 'unknown error'}`);
      return {
        walletApiVerified: false,
        blocker: msg,
      };
    } finally {
      clearTimeout(timeout);
    }
  }

  async createSaveLink(
    userId: string,
    dto: CreateGoogleWalletSaveLinkDto,
  ): Promise<GoogleWalletSaveLinkResponse> {
    if (!userId) {
      throw new ForbiddenException('Authenticated patient user required');
    }

    const rawFmId = dto?.familyMemberId?.trim() || undefined;
    const rawRecipType = dto?.recipientType?.trim().toUpperCase();
    const effectiveFmId =
      rawFmId && rawFmId.toUpperCase() !== 'SELF' && rawFmId.toLowerCase() !== 'null'
        ? rawFmId
        : undefined;

    if (rawRecipType === 'FAMILY_MEMBER' && !effectiveFmId) {
      throw new BadRequestException('familyMemberId is required when recipientType is FAMILY_MEMBER');
    }
    if (rawRecipType === 'SELF' && effectiveFmId) {
      throw new BadRequestException('familyMemberId must not be provided when recipientType is SELF');
    }

    let profileId = userId;
    let subjectType: 'SELF' | 'FAMILY_MEMBER' = effectiveFmId ? 'FAMILY_MEMBER' : 'SELF';
    let resolvedSubjectId = userId;
    let profile: {
      id: string;
      status?: string | null;
      firstName?: string | null;
      lastName?: string | null;
      patientNumber?: string | null;
    } | null = null;
    let member: {
      id: string;
      patientProfileId: string;
      fullName?: string | null;
      relationship?: string | null;
      status: string;
      archivedAt: Date | null;
    } | null = null;

    if (this.prisma?.patientProfile) {
      profile = await this.prisma.patientProfile.findUnique({
        where: { userId },
        select: { id: true, status: true, firstName: true, lastName: true, patientNumber: true },
      });
      if (!profile) {
        throw new NotFoundException('Patient profile not found for authenticated user');
      }
      profileId = profile.id;
      resolvedSubjectId = profile.id;

      if (effectiveFmId) {
        member = await this.prisma.familyMember.findUnique({
          where: { id: effectiveFmId },
          select: {
            id: true,
            patientProfileId: true,
            fullName: true,
            relationship: true,
            status: true,
            archivedAt: true,
          },
        });
        if (!member) {
          throw new NotFoundException('Family member not found or archived');
        }
        if (member.patientProfileId !== profileId) {
          throw new ForbiddenException('Access denied: family member belongs to another patient profile');
        }
        if (member.status === 'ARCHIVED' || member.archivedAt !== null) {
          throw new NotFoundException('Family member not found or archived');
        }
        if (member.status !== 'ACTIVE') {
          throw new BadRequestException('Family member is inactive and cannot be added to Google Wallet');
        }
        subjectType = 'FAMILY_MEMBER';
        resolvedSubjectId = member.id;
      }
    } else if (effectiveFmId) {
      resolvedSubjectId = effectiveFmId;
    }

    const creds = this.loadCredentials();
    const cleanSubjectId = resolvedSubjectId.replace(/[^a-zA-Z0-9_-]/g, '');
    const subjectSuffix = subjectType === 'FAMILY_MEMBER' ? `fm_${cleanSubjectId}` : `self_${cleanSubjectId}`;

    const issuerId = this.issuerId;
    const environment = this.environment;
    const classId = `${issuerId}.careid_health_id_test_v1`;
    const objectId = `${issuerId}.careid_${subjectSuffix}`;

    const displayName =
      subjectType === 'FAMILY_MEMBER'
        ? (member?.fullName?.trim() || 'CareID Family Member')
        : ([profile?.firstName, profile?.lastName]
            .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
            .map((v) => v.trim())
            .join(' ') || 'CareID Patient');

    const profileCareId = profile?.patientNumber?.trim();
    const careIdNumber =
      subjectType === 'FAMILY_MEMBER'
        ? (profileCareId
            ? `${profileCareId}-FM-${cleanSubjectId.slice(0, 6).toUpperCase()}`
            : `CAREID-FM-${cleanSubjectId.slice(0, 8).toUpperCase()}`)
        : (profileCareId || `CAREID-SELF-${cleanSubjectId.slice(0, 8).toUpperCase()}`);

    const relationshipLabel = member?.relationship?.trim();
    const subjectScopeLabel =
      subjectType === 'FAMILY_MEMBER'
        ? `FAMILY_MEMBER (${relationshipLabel || 'DEPENDENT'})`
        : 'SELF';

    const genericClass: Record<string, unknown> = {
      id: classId,
      classTemplateInfo: {
        cardTemplateOverride: {
          cardRowTemplateInfos: [
            {
              oneItem: {
                item: {
                  firstValue: {
                    fields: [{ fieldPath: "object.textModulesData['subject_scope']" }],
                  },
                },
              },
            },
          ],
        },
      },
    };

    const logoUrl = this.logoUrl;

    // Minimal non-PHI display identity only — zero diagnoses, prescriptions, lab data, or raw auth secrets
    const genericObject: Record<string, unknown> = {
      id: objectId,
      classId,
      state: 'ACTIVE',
      hexBackgroundColor: '#5B14B8',
      ...(logoUrl
        ? {
            logo: {
              sourceUri: {
                uri: logoUrl,
              },
              contentDescription: {
                defaultValue: {
                  language: 'en-US',
                  value: 'CareID Logo',
                },
              },
            },
          }
        : {}),
      cardTitle: {
        defaultValue: {
          language: 'en-US',
          value: 'CareID Digital Health ID',
        },
      },
      header: {
        defaultValue: {
          language: 'en-US',
          value: displayName,
        },
      },
      subheader: {
        defaultValue: {
          language: 'en-US',
          value: careIdNumber,
        },
      },
      textModulesData: [
        {
          id: 'subject_scope',
          header: 'SCOPE',
          body: subjectScopeLabel,
        },
      ],
      barcode: {
        type: 'QR_CODE',
        value: careIdNumber,
      },
    };

    const apiCheck = await this.verifyIssuerAndEnsureClassAndObject(creds, genericClass, genericObject);

    const jwt = this.signSaveJwt(creds, {
      genericClasses: [genericClass],
      genericObjects: [genericObject],
    });

    return {
      success: true,
      walletProvider: 'GOOGLE',
      environment,
      saveUrl: `https://pay.google.com/gp/v/save/${jwt}`,
      passObjectId: objectId,
      classId,
      objectId,
      issuerId,
      subjectType,
      walletApiVerified: apiCheck.walletApiVerified,
      ...(apiCheck.blocker ? { blocker: apiCheck.blocker } : {}),
    };
  }

  private getAppointmentQrSecret(): string {
    return (
      process.env.QR_PEPPER ||
      process.env.JWT_SECRET ||
      'careid_appointment_qr_secure_pepper_2026'
    );
  }

  private generateAppointmentQrToken(appointmentId: string, expiresAtMs: number): string {
    const secret = this.getAppointmentQrSecret();
    const payload = `v1:${appointmentId}:${expiresAtMs}`;
    const sig = crypto
      .createHmac('sha256', secret)
      .update(payload)
      .digest('hex')
      .substring(0, 32);
    return `appt_v1_${appointmentId}_${expiresAtMs}_${sig}`;
  }

  async createAppointmentPassSaveLink(
    userId: string,
    dto: CreateAppointmentWalletPassDto,
  ): Promise<GoogleWalletSaveLinkResponse> {
    if (!userId) {
      throw new ForbiddenException('Authenticated patient user required');
    }

    const appointmentId = dto?.appointmentId?.trim();
    if (!appointmentId) {
      throw new BadRequestException('appointmentId is required');
    }

    if (!this.prisma?.patientProfile || !this.prisma?.appointment) {
      throw new ServiceUnavailableException('Appointment database service is unavailable.');
    }

    const profile = await this.prisma.patientProfile.findUnique({
      where: { userId },
      select: { id: true, firstName: true, lastName: true, patientNumber: true },
    });
    if (!profile) {
      throw new NotFoundException('Patient profile not found for authenticated user');
    }

    const appointment = await this.prisma.appointment.findFirst({
      where: { id: appointmentId, isDeleted: false },
      select: {
        id: true,
        appointmentNumber: true,
        patientProfileId: true,
        recipientType: true,
        familyMemberId: true,
        petId: true,
        appointmentDate: true,
        startTime: true,
        endTime: true,
        status: true,
        patientProfile: {
          select: { id: true, firstName: true, lastName: true, patientNumber: true },
        },
        familyMember: {
          select: { id: true, fullName: true, relationship: true },
        },
        pet: {
          select: { id: true, name: true, species: true },
        },
        doctorProfile: {
          select: { fullName: true },
        },
        facility: {
          select: { name: true },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Appointment not found');
    }

    if (appointment.patientProfileId !== profile.id) {
      throw new ForbiddenException('Access denied: appointment belongs to another patient profile');
    }

    const normalizedStatus = String(appointment.status || '').trim().toUpperCase();
    if (normalizedStatus === 'CANCELLED' || normalizedStatus === 'NO_SHOW') {
      throw new BadRequestException(
        'Cancelled or no-show appointments cannot be added to Google Wallet.',
      );
    }

    const creds = this.loadCredentials();
    const issuerId = this.issuerId;
    const environment = this.environment;
    const cleanApptId = appointment.id.replace(/[^a-zA-Z0-9_-]/g, '');
    const classId = `${issuerId}.careid_appointment_pass_v1`;
    const objectId = `${issuerId}.careid_appt_${cleanApptId}`;

    const rawRecipient = String(appointment.recipientType || '').trim().toUpperCase();
    const isFamilyMember = rawRecipient === 'FAMILY_MEMBER' || Boolean(appointment.familyMemberId);
    const isPet = !isFamilyMember && Boolean(appointment.petId || appointment.pet);

    const subjectType: 'SELF' | 'FAMILY_MEMBER' | 'PET' = isFamilyMember
      ? 'FAMILY_MEMBER'
      : isPet
        ? 'PET'
        : 'SELF';

    // Strict identity resolution: never substitute booking account holder's name/CareID for FAMILY_MEMBER
    let displaySubjectName: string;
    if (isFamilyMember) {
      displaySubjectName = appointment.familyMember?.fullName?.trim() || 'Family Member';
    } else if (isPet) {
      displaySubjectName = appointment.pet?.name?.trim() || 'Pet Patient';
    } else {
      displaySubjectName =
        [appointment.patientProfile?.firstName, appointment.patientProfile?.lastName]
          .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
          .map((v) => v.trim())
          .join(' ') || 'CareID Patient';
    }

    const rawDoctorName = appointment.doctorProfile?.fullName?.trim() || '';
    const doctorLabel = rawDoctorName
      ? (/^dr\.?\s/i.test(rawDoctorName) ? rawDoctorName : `Dr. ${rawDoctorName}`)
      : 'CareID Clinician';
    const facilityName = appointment.facility?.name?.trim() || 'CareID Clinic';

    const dateStr =
      appointment.appointmentDate instanceof Date
        ? appointment.appointmentDate.toISOString().split('T')[0]
        : String(appointment.appointmentDate).split('T')[0];
    const timeLabel = appointment.startTime
      ? appointment.endTime
        ? `${appointment.startTime} - ${appointment.endTime}`
        : appointment.startTime
      : '';
    const scheduleLabel = timeLabel ? `${dateStr} • ${timeLabel}` : dateStr;

    // Reuse existing appointment kiosk QR payload format
    const apptDateTime = new Date(appointment.appointmentDate);
    if (appointment.endTime) {
      const [h, m] = appointment.endTime.split(':').map((x) => parseInt(x, 10));
      apptDateTime.setHours(h || 23, m || 59, 0, 0);
    }
    const endMs = apptDateTime.getTime() + 24 * 60 * 60 * 1000;
    const minExpiryMs = Date.now() + 7 * 24 * 60 * 60 * 1000;
    const expiresAtMs = Math.max(endMs, minExpiryMs);
    const token = this.generateAppointmentQrToken(appointment.id, expiresAtMs);
    const baseUrl = process.env.PUBLIC_API_URL || process.env.API_BASE_URL || '';
    const verificationUrl = baseUrl
      ? `${baseUrl}/qr/public/appointment/${token}`
      : `/api/v1/qr/public/appointment/${token}`;

    const genericClass: Record<string, unknown> = {
      id: classId,
      classTemplateInfo: {
        cardTemplateOverride: {
          cardRowTemplateInfos: [
            {
              twoItems: {
                startItem: {
                  firstValue: {
                    fields: [{ fieldPath: "object.textModulesData['schedule']" }],
                  },
                },
                endItem: {
                  firstValue: {
                    fields: [{ fieldPath: "object.textModulesData['reference']" }],
                  },
                },
              },
            },
          ],
        },
      },
    };

    const logoUrl = this.logoUrl;
    const textModulesData = [
      {
        id: 'schedule',
        header: 'DATE & TIME',
        body: scheduleLabel,
      },
      {
        id: 'reference',
        header: 'APPOINTMENT',
        body: appointment.appointmentNumber || appointment.id,
      },
      {
        id: 'clinician',
        header: 'PROVIDER',
        body: doctorLabel,
      },
      {
        id: 'facility',
        header: 'LOCATION',
        body: facilityName,
      },
    ];

    // Minimal non-PHI check-in pass — zero diagnoses, prescriptions, lab data, or notes
    const genericObject: Record<string, unknown> = {
      id: objectId,
      classId,
      state: 'ACTIVE',
      hexBackgroundColor: '#28006D',
      ...(logoUrl
        ? {
            logo: {
              sourceUri: { uri: logoUrl },
              contentDescription: {
                defaultValue: { language: 'en-US', value: 'CareID Logo' },
              },
            },
          }
        : {}),
      cardTitle: {
        defaultValue: {
          language: 'en-US',
          value: 'CareID Kiosk Pass',
        },
      },
      header: {
        defaultValue: {
          language: 'en-US',
          value: displaySubjectName,
        },
      },
      subheader: {
        defaultValue: {
          language: 'en-US',
          value: facilityName,
        },
      },
      textModulesData,
      barcode: {
        type: 'QR_CODE',
        value: verificationUrl,
      },
    };

    const apiCheck = await this.verifyIssuerAndEnsureClassAndObject(
      creds,
      genericClass,
      genericObject,
    );

    const jwt = this.signSaveJwt(creds, {
      genericClasses: [genericClass],
      genericObjects: [genericObject],
    });

    return {
      success: true,
      walletProvider: 'GOOGLE',
      environment,
      saveUrl: `https://pay.google.com/gp/v/save/${jwt}`,
      passObjectId: objectId,
      classId,
      objectId,
      issuerId,
      subjectType,
      walletApiVerified: apiCheck.walletApiVerified,
      ...(apiCheck.blocker ? { blocker: apiCheck.blocker } : {}),
    };
  }
}
