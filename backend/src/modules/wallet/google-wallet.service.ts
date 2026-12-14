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
}
