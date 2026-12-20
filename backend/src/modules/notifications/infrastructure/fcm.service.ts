import { Injectable, Logger, OnModuleInit, Optional } from '@nestjs/common';
import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import * as fs from 'fs';
import { DatabaseService } from '@database/database.service';

const DEFAULT_FIREBASE_CREDENTIALS_PATH =
  '/app/secrets/firebase/careid-6bee5-firebase-adminsdk-fbsvc-a46953d21c.json';

export interface FcmDeliveryResult {
  status: 'DELIVERED' | 'PENDING' | 'FAILED';
  attemptedTokens: number;
  successCount: number;
  failureCount: number;
  reason?: string;
}

/**
 * Firebase Cloud Messaging (FCM) service for generic, non-PHI push notifications.
 * Persists device tokens in PostgreSQL `device_tokens` table (survives restarts)
 * with safe in-memory fallback when no DB instance is injected (isolated unit tests).
 * Never logs full device tokens.
 */
@Injectable()
export class FcmService implements OnModuleInit {
  private readonly logger = new Logger(FcmService.name);
  private initialized = false;
  private readonly memoryFallback = new Map<string, Set<string>>();

  constructor(@Optional() private readonly db?: DatabaseService) {}

  onModuleInit(): void {
    const credentialsPath =
      process.env.FIREBASE_CREDENTIALS_PATH || DEFAULT_FIREBASE_CREDENTIALS_PATH;

    if (!fs.existsSync(credentialsPath)) {
      this.logger.warn(
        `Firebase credentials not found at "${credentialsPath}". FCM push notifications will be a no-op.`,
      );
      return;
    }

    try {
      if (getApps().length === 0) {
        const serviceAccount = JSON.parse(
          fs.readFileSync(credentialsPath, 'utf8'),
        );
        initializeApp({
          credential: cert(serviceAccount),
        });
      }
      this.initialized = true;
      this.logger.log('Firebase Admin SDK initialized for FCM.');
    } catch (error) {
      this.logger.error(
        `Failed to initialize Firebase Admin SDK: ${(error as Error).message}`,
      );
    }
  }

  private normalizePlatform(platform?: string): string {
    const upper = (platform || 'ANDROID').toUpperCase();
    return ['ANDROID', 'IOS', 'WEB'].includes(upper) ? upper : 'ANDROID';
  }

  async registerDeviceToken(
    userId: string,
    token: string,
    platform = 'ANDROID',
  ): Promise<void> {
    if (!userId || !token || !token.trim()) return;
    const cleanToken = token.trim();
    const normPlatform = this.normalizePlatform(platform);

    if (this.db && (this.db as any).deviceToken?.upsert) {
      const now = new Date();
      await (this.db as any).deviceToken.upsert({
        where: { token: cleanToken },
        update: {
          userId,
          platform: normPlatform,
          isActive: true,
          revokedAt: null,
          lastSeenAt: now,
        },
        create: {
          userId,
          token: cleanToken,
          platform: normPlatform,
          isActive: true,
          lastSeenAt: now,
        },
      });
      return;
    }

    let tokens = this.memoryFallback.get(userId);
    if (!tokens) {
      tokens = new Set<string>();
      this.memoryFallback.set(userId, tokens);
    }
    tokens.add(cleanToken);
  }

  async unregisterDeviceToken(userId: string, token?: string): Promise<void> {
    if (!userId) return;
    const now = new Date();

    if (this.db && (this.db as any).deviceToken?.updateMany) {
      await (this.db as any).deviceToken.updateMany({
        where: {
          userId,
          ...(token?.trim() ? { token: token.trim() } : {}),
          isActive: true,
        },
        data: { isActive: false, revokedAt: now },
      });
      return;
    }

    if (!token) {
      this.memoryFallback.delete(userId);
      return;
    }
    const tokens = this.memoryFallback.get(userId);
    if (tokens) {
      tokens.delete(token.trim());
      if (tokens.size === 0) this.memoryFallback.delete(userId);
    }
  }

  async getDeviceTokens(userId: string): Promise<string[]> {
    if (!userId) return [];
    if (this.db && (this.db as any).deviceToken?.findMany) {
      const rows = await (this.db as any).deviceToken.findMany({
        where: { userId, isActive: true },
        select: { token: true },
      });
      return rows.map((r: any) => r.token).filter(Boolean);
    }
    return Array.from(this.memoryFallback.get(userId) ?? []);
  }

  async sendPushNotification(
    userId: string,
    title: string,
    body: string,
    data?: Record<string, string>,
  ): Promise<void> {
    await this.sendPushNotificationWithResult(userId, title, body, data);
  }

  async sendPushNotificationWithResult(
    userId: string,
    title: string,
    body: string,
    data?: Record<string, string>,
  ): Promise<FcmDeliveryResult> {
    if (!this.initialized) {
      return {
        status: 'PENDING',
        attemptedTokens: 0,
        successCount: 0,
        failureCount: 0,
        reason: 'Firebase Admin SDK not initialized',
      };
    }

    const tokens = await this.getDeviceTokens(userId);
    if (tokens.length === 0) {
      return {
        status: 'PENDING',
        attemptedTokens: 0,
        successCount: 0,
        failureCount: 0,
        reason: 'No registered device tokens for user',
      };
    }

    try {
      const response = await getMessaging().sendEachForMulticast({
        tokens,
        notification: { title, body },
        data,
      });

      const invalidTokens: string[] = [];
      response.responses.forEach((res, idx) => {
        if (!res.success && res.error) {
          const code = res.error.code;
          if (
            code === 'messaging/registration-token-not-registered' ||
            code === 'messaging/invalid-registration-token'
          ) {
            invalidTokens.push(tokens[idx]);
          }
        }
      });

      for (const bad of invalidTokens) {
        await this.unregisterDeviceToken(userId, bad);
      }

      return {
        status: response.successCount > 0 ? 'DELIVERED' : 'FAILED',
        attemptedTokens: tokens.length,
        successCount: response.successCount,
        failureCount: response.failureCount,
        ...(response.successCount === 0
          ? { reason: 'FCM delivery failed for all device tokens' }
          : {}),
      };
    } catch (error) {
      const msg = (error as Error).message;
      this.logger.error(
        `Failed to send FCM push notification for user ${userId}: ${msg}`,
      );
      return {
        status: 'FAILED',
        attemptedTokens: tokens.length,
        successCount: 0,
        failureCount: tokens.length,
        reason: msg,
      };
    }
  }
}
