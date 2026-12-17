import * as bcrypt from 'bcrypt';
import { BadRequestException, HttpException, ServiceUnavailableException, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { AuthService } from '../application/use-cases/auth.service';
import { AuthRateLimiterService } from '../infrastructure/services/auth-rate-limiter.service';
import { BrevoEmailService, buildCareIdOtpEmailContent } from '../infrastructure/services/brevo-email.service';

describe('Brevo Email OTP Authentication', () => {
  let service: AuthService;
  let rateLimiter: AuthRateLimiterService;
  let mockRepo: any;
  let mockBrevo: jest.Mocked<BrevoEmailService>;

  beforeEach(() => {
    rateLimiter = new AuthRateLimiterService();
    mockRepo = {
      findUserByEmail: jest.fn(),
      findUserByPhone: jest.fn(),
      createUserWithEmail: jest.fn(),
      invalidateActiveOtps: jest.fn().mockResolvedValue(undefined),
      createOtp: jest.fn(),
      findOtpByChallengeId: jest.fn(),
      markOtpVerified: jest.fn().mockResolvedValue(undefined),
      incrementOtpAttempts: jest.fn().mockResolvedValue(undefined),
      incrementOtpResends: jest.fn().mockResolvedValue(undefined),
      createSession: jest.fn().mockResolvedValue({ id: 'sess-1' }),
      createRefreshToken: jest.fn().mockResolvedValue(undefined),
      createAuditLog: jest.fn().mockResolvedValue(undefined),
      findUserRoles: jest.fn().mockResolvedValue(['PATIENT']),
      markAccountVerified: jest.fn().mockResolvedValue(undefined),
      findUserById: jest.fn(),
    };
    mockBrevo = {
      sendOtpEmail: jest.fn().mockResolvedValue(undefined),
    } as any;

    const config = new ConfigService({
      EMAIL_PROVIDER: 'brevo',
      NODE_ENV: 'production',
      JWT_SECRET: 'test-jwt-secret-key',
      JWT_EXPIRATION: '15m',
      REFRESH_TOKEN_EXPIRATION: '7d',
    });
    service = new AuthService(
      mockRepo,
      new JwtService({ secret: 'test-jwt-secret-key' }),
      config,
      rateLimiter,
      undefined,
      mockBrevo,
    );
  });

  it('builds branded CareID HTML and text email templates with escaped OTP and logo', () => {
    const signup = buildCareIdOtpEmailContent({ otpCode: '482910<script>', purpose: 'SIGNUP' });
    expect(signup.subject).toBe('Your CareID Verification Code');
    expect(signup.htmlContent).toContain('Verify Your CareID Account');
    expect(signup.htmlContent).toContain('https://careidadmin.vnvision.in/assets/CareIDlogo-C790OuH6.png');
    expect(signup.htmlContent).toContain('482910&lt;script&gt;');
    expect(signup.htmlContent).toContain('5 minutes');
    expect(signup.textContent).toContain('CareID — Your Health, Connected.');

    const login = buildCareIdOtpEmailContent({ otpCode: '918273', purpose: 'LOGIN' });
    expect(login.htmlContent).toContain('Your CareID Login Code');
  });

  it('generates dynamic 6-digit signup OTP, invalidates prior OTPs, sends via Brevo, and verifies once', async () => {
    const user = { id: 'u-1', email: 'alice@example.com', phone: '', status: 'ACTIVE', accountVerificationStatus: 'PENDING' };
    mockRepo.findUserByEmail.mockResolvedValue(null);
    mockRepo.createUserWithEmail.mockResolvedValue(user);
    mockRepo.findUserById.mockResolvedValue(user);

    let storedHash = '';
    mockRepo.createOtp.mockImplementation(async (_uid: string, hash: string) => {
      storedHash = hash;
      return { id: 'ch-1', userId: 'u-1', otpHash: hash, expiresAt: new Date(Date.now() + 300000), isVerified: false, attempts: 0, resendCount: 0 };
    });

    const reqRes = await service.requestEmailOtp({ email: 'Alice@Example.com', purpose: 'SIGNUP' }, '10.0.0.1');
    expect(reqRes.challengeId).toBe('ch-1');
    expect(mockRepo.invalidateActiveOtps).toHaveBeenCalledWith('u-1');
    expect(mockBrevo.sendOtpEmail).toHaveBeenCalledTimes(1);
    const sentOtp = mockBrevo.sendOtpEmail.mock.calls[0][0].otpCode;
    expect(sentOtp).toMatch(/^\d{6}$/);

    // Static 123456 must fail when generated OTP differs
    mockRepo.findOtpByChallengeId.mockResolvedValue({
      id: 'ch-1', userId: 'u-1', otpHash: storedHash, expiresAt: new Date(Date.now() + 300000), isVerified: false, attempts: 0, resendCount: 0,
    });
    if (sentOtp !== '123456') {
      await expect(service.verifyEmailOtp({
        challengeId: 'ch-1', otpCode: '123456', email: 'alice@example.com', purpose: 'SIGNUP',
      }, '10.0.0.1')).rejects.toThrow(UnauthorizedException);
    }

    // Signup OTP cannot be used for LOGIN purpose
    await expect(service.verifyEmailOtp({
      challengeId: 'ch-1', otpCode: sentOtp, email: 'alice@example.com', purpose: 'LOGIN',
    }, '10.0.0.1')).rejects.toThrow(UnauthorizedException);

    // Correct SIGNUP verification succeeds and auto-verifies patient
    const verRes = await service.verifyEmailOtp({
      challengeId: 'ch-1', otpCode: sentOtp, email: 'alice@example.com', purpose: 'SIGNUP',
    }, '10.0.0.1');
    expect(verRes.accessToken).toBeTruthy();
    expect(mockRepo.markAccountVerified).toHaveBeenCalledWith('u-1', 'OTP');

    // Replay after verification is rejected
    mockRepo.findOtpByChallengeId.mockResolvedValue({
      id: 'ch-1', userId: 'u-1', otpHash: storedHash, expiresAt: new Date(Date.now() + 300000), isVerified: true, attempts: 0, resendCount: 0,
    });
    await expect(service.verifyEmailOtp({
      challengeId: 'ch-1', otpCode: sentOtp, email: 'alice@example.com', purpose: 'SIGNUP',
    }, '10.0.0.1')).rejects.toThrow(BadRequestException);
  });

  it('protects against account enumeration on LOGIN and rejects expired or max-attempt OTPs', async () => {
    mockRepo.findUserByEmail.mockResolvedValue(null);
    const enumRes = await service.requestEmailOtp({ email: 'unknown@example.com', purpose: 'LOGIN' }, '10.0.0.2');
    expect(enumRes.challengeId).toBeTruthy();
    expect(mockBrevo.sendOtpEmail).not.toHaveBeenCalled();

    // Expired OTP
    const hash = await bcrypt.hash('LOGIN:bob@example.com:654321', 10);
    mockRepo.findOtpByChallengeId.mockResolvedValue({
      id: 'ch-exp', userId: 'u-2', otpHash: hash, expiresAt: new Date(Date.now() - 1000), isVerified: false, attempts: 0, resendCount: 0,
    });
    await expect(service.verifyEmailOtp({
      challengeId: 'ch-exp', otpCode: '654321', email: 'bob@example.com', purpose: 'LOGIN',
    }, '10.0.0.2')).rejects.toThrow('OTP has expired');

    // 5-attempt lockout
    mockRepo.findOtpByChallengeId.mockResolvedValue({
      id: 'ch-lock', userId: 'u-2', otpHash: hash, expiresAt: new Date(Date.now() + 60000), isVerified: false, attempts: 5, resendCount: 0,
    });
    await expect(service.verifyEmailOtp({
      challengeId: 'ch-lock', otpCode: '654321', email: 'bob@example.com', purpose: 'LOGIN',
    }, '10.0.0.2')).rejects.toThrow('excessive incorrect attempts');
  });

  it('enforces 60s resend cooldown, rate limits, and propagates Brevo provider errors', async () => {
    const user = { id: 'u-3', email: 'carol@example.com', status: 'ACTIVE' };
    mockRepo.findUserByEmail.mockResolvedValue(user);
    mockRepo.findUserById.mockResolvedValue(user);
    mockRepo.createOtp.mockResolvedValue({ id: 'ch-3', userId: 'u-3', otpHash: 'h', expiresAt: new Date(Date.now() + 300000), isVerified: false, attempts: 0, resendCount: 0 });
    mockRepo.findOtpByChallengeId.mockResolvedValue({ id: 'ch-3', userId: 'u-3', otpHash: 'h', expiresAt: new Date(Date.now() + 300000), isVerified: false, attempts: 0, resendCount: 0 });

    await service.resendEmailOtp({ challengeId: 'ch-3', purpose: 'LOGIN', email: 'carol@example.com' }, '10.0.0.3');
    await expect(service.resendEmailOtp({ challengeId: 'ch-3', purpose: 'LOGIN', email: 'carol@example.com' }, '10.0.0.3')).rejects.toThrow(HttpException);

    // Rate limiting after 3 requests
    for (let i = 0; i < 3; i++) {
      await service.requestEmailOtp({ email: 'carol@example.com', purpose: 'LOGIN' }, '10.0.0.3');
    }
    await expect(service.requestEmailOtp({ email: 'carol@example.com', purpose: 'LOGIN' }, '10.0.0.3')).rejects.toThrow(HttpException);

    // Brevo failure
    mockBrevo.sendOtpEmail.mockRejectedValueOnce(new ServiceUnavailableException('Unable to deliver verification email at this time'));
    await expect(service.requestEmailOtp({ email: 'dave@example.com', purpose: 'LOGIN' }, '10.0.0.4')).rejects.toThrow(ServiceUnavailableException);
  });
});
