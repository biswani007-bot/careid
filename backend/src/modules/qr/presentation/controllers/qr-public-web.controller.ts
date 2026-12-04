import { Controller, Get, HttpException, HttpStatus, Optional, Param, Req, Res, VERSION_NEUTRAL } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiExcludeController } from '@nestjs/swagger';
import { Request, Response } from 'express';
import { QrIdentityService } from '../../application/use-cases/qr-identity.service';
import { QrPublicRateLimiterService } from '../../infrastructure/security/qr-public-rate-limiter.service';
import { resolveQrRuntimeConfig } from '../../infrastructure/security/qr-crypto.util';
import { QrPublicHtmlState, renderQrPublicHtml } from '../renderers/qr-public-html.renderer';

@ApiExcludeController()
@Controller({ path: 'q', version: VERSION_NEUTRAL })
export class QrPublicWebController {
  constructor(
    private readonly qrIdentityService: QrIdentityService,
    private readonly rateLimiter: QrPublicRateLimiterService,
    @Optional() private readonly configService?: ConfigService,
  ) {}

  private applySecurityHeaders(res: Response): void {
    const cfg = resolveQrRuntimeConfig(this.configService);
    const isLiveHttps =
      cfg.mode === 'LIVE' && cfg.publicBaseUrl.toLowerCase().startsWith('https://');

    const cspDirectives = [
      "default-src 'none'",
      "style-src 'unsafe-inline'",
      "img-src 'self' data:",
      "script-src 'none'",
      "object-src 'none'",
      "frame-ancestors 'none'",
      "base-uri 'none'",
      "form-action 'none'",
    ];
    if (isLiveHttps) {
      cspDirectives.push('upgrade-insecure-requests');
    }

    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store, private');
    res.setHeader('Pragma', 'no-cache');
    res.setHeader('Expires', '0');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('Content-Security-Policy', cspDirectives.join('; '));
  }

  private mapStateToHttpStatus(state: QrPublicHtmlState): number {
    switch (state) {
      case 'ACTIVE':
      case 'LOCAL_BLOCKED':
        return HttpStatus.OK;
      case 'DISABLED':
        return HttpStatus.FORBIDDEN;
      case 'EXPIRED':
      case 'REVOKED':
        return HttpStatus.GONE;
      case 'INVALID':
        return HttpStatus.NOT_FOUND;
      case 'BAD_REQUEST':
        return HttpStatus.BAD_REQUEST;
      case 'RATE_LIMITED':
        return HttpStatus.TOO_MANY_REQUESTS;
      case 'UNAVAILABLE':
      default:
        return HttpStatus.SERVICE_UNAVAILABLE;
    }
  }

  @Get()
  async renderMissingTokenPage(@Req() req: Request, @Res() res: Response): Promise<void> {
    await this.handleRender('', req, res);
  }

  @Get(':token')
  async renderPublicQrPage(
    @Param('token') token: string,
    @Req() req: Request,
    @Res() res: Response,
  ): Promise<void> {
    await this.handleRender(token, req, res);
  }

  private async handleRender(token: string, req: Request, res: Response): Promise<void> {
    this.applySecurityHeaders(res);

    const clientIp = req.ip || req.socket?.remoteAddress;
    try {
      this.rateLimiter.checkPublicQrLimit(clientIp);
    } catch (err) {
      const html = renderQrPublicHtml({
        state: 'RATE_LIMITED',
        message: 'Too many requests. Please try again shortly.',
      });
      res.status(HttpStatus.TOO_MANY_REQUESTS).send(html);
      return;
    }

    try {
      this.qrIdentityService.assertNoFieldSelectionQueryParams(
        req.query as Record<string, unknown>,
        false,
      );
    } catch (err) {
      if (err instanceof HttpException) {
        const html = renderQrPublicHtml({
          state: 'BAD_REQUEST',
          message: 'Invalid CareID QR request.',
        });
        res.status(HttpStatus.BAD_REQUEST).send(html);
        return;
      }
    }

    try {
      const result = await this.qrIdentityService.resolvePublicQr(token, {
        ipAddress: clientIp,
        userAgent: typeof req.headers['user-agent'] === 'string' ? req.headers['user-agent'] : undefined,
      });

      const status = this.mapStateToHttpStatus(result.state);
      const html = renderQrPublicHtml({
        state: result.state,
        message: result.message,
        patient: result.patient,
      });
      res.status(status).send(html);
    } catch {
      const html = renderQrPublicHtml({
        state: 'UNAVAILABLE',
        message: 'Unable to load CareID information. Please try again.',
      });
      res.status(HttpStatus.SERVICE_UNAVAILABLE).send(html);
    }
  }
}
