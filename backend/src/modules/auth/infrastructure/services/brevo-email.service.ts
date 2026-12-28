import { Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

export type EmailOtpPurpose = 'SIGNUP' | 'LOGIN' | 'DOCTOR_LOGIN' | 'FACILITY_ADMIN_LOGIN';

const CAREID_LOGO_URL = 'https://careidadmin.vnvision.in/assets/CareIDlogo-C790OuH6.png';

export function escapeHtml(input: string): string {
  return String(input ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function buildCareIdOtpEmailContent(params: {
  otpCode: string;
  purpose: EmailOtpPurpose;
}): { subject: string; htmlContent: string; textContent: string } {
  const safeOtp = escapeHtml(params.otpCode);
  const heading =
    params.purpose === 'SIGNUP'
      ? 'Verify Your CareID Account'
      : params.purpose === 'DOCTOR_LOGIN'
        ? 'Your CareID Doctor Login Code'
        : params.purpose === 'FACILITY_ADMIN_LOGIN'
          ? 'Your CareID Facility Admin Login Code'
          : 'Your CareID Login Code';
  const safeHeading = escapeHtml(heading);
  const subject = 'Your CareID Verification Code';

  const htmlContent = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${subject}</title>
</head>
<body style="margin:0;padding:0;background-color:#F8F9FF;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#191C1D;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background-color:#F8F9FF;padding:32px 16px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;background-color:#FFFFFF;border-radius:20px;border:1px solid #E1E3E4;overflow:hidden;box-shadow:0 4px 16px rgba(40,0,109,0.06);">
          <tr>
            <td align="center" style="padding:28px 24px 16px 24px;border-bottom:1px solid #F1EFF6;">
              <img src="${CAREID_LOGO_URL}" alt="CareID" width="136" style="display:block;max-width:136px;height:auto;border:0;font-family:sans-serif;font-size:20px;font-weight:700;color:#5B14B8;" />
            </td>
          </tr>
          <tr>
            <td style="padding:28px 28px 24px 28px;">
              <p style="margin:0 0 8px 0;font-size:12px;font-weight:700;letter-spacing:0.8px;text-transform:uppercase;color:#006971;">Verify Your Email Address</p>
              <h1 style="margin:0 0 16px 0;font-size:22px;line-height:28px;font-weight:700;color:#28006D;">${safeHeading}</h1>
              <p style="margin:0 0 12px 0;font-size:15px;line-height:22px;color:#494552;">Hello,</p>
              <p style="margin:0 0 22px 0;font-size:15px;line-height:22px;color:#494552;">Use the verification code below to continue securely with your CareID account.</p>
              <div style="margin:0 0 22px 0;padding:18px 16px;background-color:#F5F3FF;border:1px solid #DDD6FE;border-radius:14px;text-align:center;">
                <span style="font-size:32px;line-height:38px;font-weight:800;letter-spacing:8px;color:#5B14B8;font-family:'Courier New',Courier,monospace;">${safeOtp}</span>
              </div>
              <p style="margin:0 0 12px 0;font-size:14px;line-height:20px;color:#191C1D;">This code expires in <strong>5 minutes</strong>.</p>
              <p style="margin:0 0 12px 0;font-size:13px;line-height:20px;color:#494552;">If you did not request this code, you can ignore this email.</p>
              <p style="margin:0;font-size:13px;line-height:20px;color:#494552;">For your security, never share your verification code with anyone.</p>
            </td>
          </tr>
          <tr>
            <td style="padding:18px 28px;background-color:#F8F9FA;border-top:1px solid #E1E3E4;text-align:center;">
              <p style="margin:0;font-size:13px;font-weight:600;color:#5B14B8;">CareID — Your Health, Connected.</p>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;

  const textContent = [
    'CareID',
    '',
    'Verify Your Email Address',
    heading,
    '',
    'Hello,',
    'Use the verification code below to continue securely with your CareID account.',
    '',
    `Verification Code: ${params.otpCode}`,
    '',
    'This code expires in 5 minutes.',
    'If you did not request this code, you can ignore this email.',
    'For your security, never share your verification code with anyone.',
    '',
    'CareID — Your Health, Connected.',
  ].join('\n');

  return { subject, htmlContent, textContent };
}

@Injectable()
export class BrevoEmailService {
  private readonly logger = new Logger(BrevoEmailService.name);

  constructor(private readonly configService: ConfigService) {}

  async sendOtpEmail(params: {
    toEmail: string;
    otpCode: string;
    purpose: EmailOtpPurpose;
  }): Promise<void> {
    const provider = (this.configService.get<string>('EMAIL_PROVIDER') || '').trim().toLowerCase();
    const apiKey = (this.configService.get<string>('BREVO_API_KEY') || '').trim();
    const senderEmail = (this.configService.get<string>('BREVO_SENDER_EMAIL') || 'no-reply@mycareid.com').trim();
    const senderName = (this.configService.get<string>('BREVO_SENDER_NAME') || 'CareID').trim();

    if (provider !== 'brevo') {
      this.logger.warn(`EMAIL_PROVIDER is '${provider || 'unset'}'; skipping external Brevo email dispatch.`);
      return;
    }

    if (!apiKey) {
      this.logger.error('BREVO_API_KEY is missing while EMAIL_PROVIDER=brevo');
      throw new ServiceUnavailableException('Email verification service is temporarily unavailable');
    }

    const { subject, htmlContent, textContent } = buildCareIdOtpEmailContent({
      otpCode: params.otpCode,
      purpose: params.purpose,
    });

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 10000);
    try {
      const res = await fetch('https://api.brevo.com/v3/smtp/email', {
        method: 'POST',
        headers: {
          accept: 'application/json',
          'content-type': 'application/json',
          'api-key': apiKey,
        },
        body: JSON.stringify({
          sender: { name: senderName, email: senderEmail },
          to: [{ email: params.toEmail }],
          subject,
          htmlContent,
          textContent,
        }),
        signal: controller.signal,
      });

      if (!res.ok) {
        const errBody = await res.text().catch(() => '');
        this.logger.error(`Brevo transactional email failed with HTTP ${res.status}: ${errBody.slice(0, 200)}`);
        throw new ServiceUnavailableException('Unable to deliver verification email at this time');
      }
    } catch (error: any) {
      if (error instanceof ServiceUnavailableException) throw error;
      this.logger.error(`Brevo email request error: ${error?.name || 'Error'}`);
      throw new ServiceUnavailableException('Unable to deliver verification email at this time');
    } finally {
      clearTimeout(timeout);
    }
  }
}
