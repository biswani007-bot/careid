import { Injectable, BadRequestException, UnauthorizedException, ForbiddenException, NotFoundException, ConflictException, Inject, Optional } from '@nestjs/common';
import { JwtService, JwtSignOptions } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcrypt';
import * as crypto from 'crypto';
import * as fs from 'fs';
import * as path from 'path';
import { IAuthRepository } from '../../domain/repositories/auth.repository.interface';
import { AuthRateLimiterService } from '../../infrastructure/services/auth-rate-limiter.service';
import { BrevoEmailService } from '../../infrastructure/services/brevo-email.service';
import { SmsGatewayService } from '../../../notifications/infrastructure/sms-gateway.service';
import { RequestOtpDto, RequestOtpResponseDto } from '../../presentation/dto/request-otp.dto';
import { VerifyOtpDto, VerifyOtpResponseDto } from '../../presentation/dto/verify-otp.dto';
import { RequestEmailOtpDto, RequestEmailOtpResponseDto, VerifyEmailOtpDto, ResendEmailOtpDto } from '../../presentation/dto/email-otp.dto';
import { DemoRegisterDto, DemoRegisterResponseDto } from '../../presentation/dto/demo-register.dto';
import { ResendOtpDto, ResendOtpResponseDto } from '../../presentation/dto/resend-otp.dto';
import { RefreshTokenDto, RefreshTokenResponseDto } from '../../presentation/dto/refresh-token.dto';
import { LogoutDto, LogoutResponseDto } from '../../presentation/dto/logout.dto';
import { LogoutAllDto, LogoutAllResponseDto } from '../../presentation/dto/logout-all.dto';
import { SessionResponseDto } from '../../presentation/dto/session-response.dto';
import { UserMeResponseDto } from '../../presentation/dto/user-me-response.dto';
import { AdminLoginDto, AdminLoginResponseDto } from '../../presentation/dto/admin-login.dto';
import { PasswordLoginDto, PasswordLoginResponseEnvelopeDto } from '../../presentation/dto/password-login.dto';
import { UpdateMeDto } from '../../presentation/dto/update-me.dto';
import { ChangePasswordDto } from '../../presentation/dto/change-password.dto';
import { parseDurationToMs } from '@common/utils/duration.util';

import { isLocalFictionalPatientPhone, LOCAL_PATIENT_OTP_CODE } from '../services/local-patient-otp';

type JwtStringValue = `${number}${'m' | 'h' | 'd'}`;

@Injectable()
export class AuthService {
  private readonly permissionMap: Record<string, string[]> = {
    PATIENT: ['read:profile', 'write:profile', 'read:health-card', 'read:reports', 'write:reports', 'read:insurance', 'write:insurance'],
    FAMILY_MEMBER: ['read:profile', 'read:health-card', 'read:reports', 'read:insurance'],
    DOCTOR: ['read:profile', 'read:reports', 'write:reports', 'read:health-card', 'verify:health-card', 'read:self-audit'],
    VETERINARIAN: ['read:profile', 'write:profile', 'read:veterinary', 'write:veterinary', 'read:pet-records', 'write:pet-records', 'read:self-audit'],
    DOCTOR_VET: ['read:profile', 'write:profile', 'read:veterinary', 'write:veterinary', 'read:pet-records', 'write:pet-records', 'read:self-audit'],
    FACILITY_ADMIN: ['read:facility', 'write:facility', 'read:staff', 'write:staff'],
    STAFF: ['read:facility', 'read:profile', 'read:health-card', 'verify:health-card'],
    ADMIN: ['read:all', 'write:all', 'read:audit-logs'],
    SUPER_ADMIN: ['read:all', 'write:all', 'delete:all', 'read:audit-logs', 'manage:roles'],
  };

  private readonly recentRotations = new Map<string, { rotatedAt: number; result: RefreshTokenResponseDto }>();
  private readonly ROTATION_CONCURRENCY_WINDOW_MS = 10000;

  private cleanRecentRotations(): void {
    const now = Date.now();
    for (const [key, value] of this.recentRotations.entries()) {
      if (now - value.rotatedAt > this.ROTATION_CONCURRENCY_WINDOW_MS) {
        this.recentRotations.delete(key);
      }
    }
  }

  constructor(
    @Inject('IAuthRepository')
    private readonly authRepository: IAuthRepository,
    private readonly jwtService: JwtService,
    private readonly configService: ConfigService,
    private readonly rateLimiter: AuthRateLimiterService,
    @Optional()
    private readonly smsGateway?: SmsGatewayService,
    @Optional()
    private readonly brevoEmailService?: BrevoEmailService,
  ) {}

  private getDevelopmentTestOtpCode(): string | null {
    if ((this.configService.get<string>('EMAIL_PROVIDER') || '').trim().toLowerCase() === 'brevo') {
      return null;
    }
    const nodeEnv = this.configService.get<string>('NODE_ENV')?.trim().toLowerCase();
    const appEnv = this.configService.get<string>('APP_ENV')?.trim().toLowerCase();
    const depEnv = this.configService.get<string>('DEPLOYMENT_ENV')?.trim().toLowerCase();
    if (nodeEnv !== 'development') return null;
    if (appEnv !== 'development' || depEnv !== 'development') return null;
    if (this.configService.get<string>('LOCAL_DOCKER_FIXED_OTP') !== 'true') return null;
    if (this.configService.get<string>('ENABLE_TEST_OTP') !== 'true') return null;
    const code = this.configService.get<string>('TEST_OTP_CODE')?.trim();
    return code === LOCAL_PATIENT_OTP_CODE ? code : null;
  }

  private generateSecureOtp(localPatientOtp: boolean): string {
    if (localPatientOtp) return LOCAL_PATIENT_OTP_CODE;
    const devTestOtp = this.getDevelopmentTestOtpCode();
    if (devTestOtp) return devTestOtp;
    let code: string;
    do {
      code = crypto.randomInt(100000, 1000000).toString();
    } while (code === LOCAL_PATIENT_OTP_CODE);
    return code;
  }

  private async assertFictionalPatient(phone: string, user?: any): Promise<void> {
    if (!isLocalFictionalPatientPhone(phone) || user?.doctorProfile
      || user?.patientProfile?.clinicalRecords?.length) {
      throw new ForbiddenException('Local OTP is restricted to fictional patient accounts');
    }
    if (user) {
      const roles = await this.authRepository.findUserRoles(user.id);
      if (roles.some((role) => role !== 'PATIENT')) {
        throw new ForbiddenException('Local OTP is restricted to fictional patient accounts');
      }
    }
  }

  private isDemoModeActive(): boolean {
    const rawAppEnv = this.configService.get<string>('APP_ENV')?.trim().toLowerCase();
    const rawDepEnv = this.configService.get<string>('DEPLOYMENT_ENV')?.trim().toLowerCase();
    if (rawAppEnv && rawDepEnv && rawAppEnv !== rawDepEnv) {
      return false;
    }
    return (
      this.configService.get<string>('ENABLE_DEMO_TESTING') === 'true' &&
      this.configService.get<string>('ENABLE_TEST_OTP') === 'true'
    );
  }

  async registerDemoAccount(dto: DemoRegisterDto, ipAddress?: string): Promise<DemoRegisterResponseDto> {
    if (!this.isDemoModeActive()) {
      throw new ForbiddenException('Demo testing registration is not enabled on this server');
    }

    const cleanPhone = dto.phone.trim();
    const demoIdentifier = `demo:${cleanPhone}`;
    const role = (dto.role || 'PATIENT').toUpperCase();

    let user: any = this.authRepository.findUserWithProfiles
      ? await this.authRepository.findUserWithProfiles(demoIdentifier)
      : await this.authRepository.findUserByPhone(demoIdentifier);

    if (!user) {
      if (role === 'DOCTOR') {
        if (!this.authRepository.createDemoDoctor) {
          throw new ForbiddenException('Demo doctor registration is unavailable');
        }
        user = await this.authRepository.createDemoDoctor(
          demoIdentifier,
          dto.fullName,
          dto.specialty,
          dto.licenseNumber,
        );
      } else {
        user = await this.authRepository.createUser(demoIdentifier);
      }
      await this.authRepository.createAuditLog(
        user.id,
        'DEMO_ACCOUNT_REGISTERED',
        `Demo ${role} registered under isolated identifier ${demoIdentifier}`,
        ipAddress,
      );
    }

    return {
      demoIdentifier,
      phone: cleanPhone,
      role,
      message: 'Demo account ready. Request OTP and verify using the demo OTP.',
    };
  }

  async requestEmailOtp(
    dto: RequestEmailOtpDto,
    ipAddress?: string,
  ): Promise<RequestEmailOtpResponseDto> {
    const email = dto.email.trim().toLowerCase();
    const purpose = dto.purpose;
    this.rateLimiter.checkRequestOtpLimit(ipAddress, `email:${email}`);

    const genericMessage = 'If eligible, a 6-digit verification code has been sent to the email address.';
    let user: any = await this.authRepository.findUserByEmail(email);

    if (purpose === 'LOGIN' || purpose === 'DOCTOR_LOGIN' || purpose === 'FACILITY_ADMIN_LOGIN') {
      if (!user) {
        return { challengeId: crypto.randomUUID(), message: genericMessage };
      }
      if (user.status && user.status !== 'ACTIVE') {
        return { challengeId: crypto.randomUUID(), message: genericMessage };
      }
      const roles = await this.authRepository.findUserRoles(user.id);
      if (roles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN')) {
        throw new ForbiddenException('Administrator accounts must sign in with email and password');
      }
      if (
        purpose === 'DOCTOR_LOGIN' &&
        !roles.some((r) => r === 'DOCTOR' || r === 'VETERINARIAN')
      ) {
        return { challengeId: crypto.randomUUID(), message: genericMessage };
      }
      if (
        purpose === 'FACILITY_ADMIN_LOGIN' &&
        !roles.some((r) => r === 'FACILITY_ADMIN')
      ) {
        return { challengeId: crypto.randomUUID(), message: genericMessage };
      }
    } else {
      if (!user && dto.phone?.trim()) {
        const byPhone = await this.authRepository.findUserByPhone(dto.phone.trim());
        if (byPhone) {
          user = byPhone;
        }
      }
      if (user && user.status && user.status !== 'ACTIVE') {
        throw new UnauthorizedException('Account is inactive or blocked');
      }
      if (!user) {
        if (!this.authRepository.createUserWithEmail) {
          user = await this.authRepository.createUser(dto.phone?.trim() || `email:${email}`);
        } else {
          user = await this.authRepository.createUserWithEmail(email, dto.phone?.trim());
        }
      }
    }

    if (this.authRepository.invalidateActiveOtps) {
      await this.authRepository.invalidateActiveOtps(user.id);
    }

    const rawOtp = crypto.randomInt(100000, 1000000).toString();
    const verifierInput = `${purpose}:${email}:${rawOtp}`;
    const otpHash = await bcrypt.hash(verifierInput, 10);
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000);

    const otpEntity = await this.authRepository.createOtp(user.id, otpHash, expiresAt);
    await this.authRepository.createAuditLog(
      user.id,
      'EMAIL_OTP_REQUESTED',
      `Email OTP (${purpose}) requested`,
      ipAddress,
    );

    await this.brevoEmailService?.sendOtpEmail({
      toEmail: email,
      otpCode: rawOtp,
      purpose,
    });

    return {
      challengeId: otpEntity.id,
      message: genericMessage,
    };
  }

  async resendEmailOtp(
    dto: ResendEmailOtpDto,
    ipAddress?: string,
  ): Promise<RequestEmailOtpResponseDto> {
    this.rateLimiter.checkResendOtpCooldown(dto.challengeId);

    const otpRecord = await this.authRepository.findOtpByChallengeId(dto.challengeId);
    if (!otpRecord) {
      throw new BadRequestException('Invalid OTP challenge session');
    }
    if (otpRecord.isVerified) {
      throw new BadRequestException('OTP has already been verified');
    }
    if (otpRecord.resendCount >= 3) {
      throw new BadRequestException('OTP resend limit reached. Please request a new OTP challenge');
    }

    const dbUser = await this.dbUserFetch(otpRecord.userId);
    const targetEmail = (dto.email || dbUser?.email || '').trim().toLowerCase();
    if (!targetEmail) {
      throw new BadRequestException('No email address associated with this challenge');
    }
    if (dto.purpose === 'DOCTOR_LOGIN') {
      const roles = await this.authRepository.findUserRoles(otpRecord.userId);
      if (!roles.some((r) => r === 'DOCTOR' || r === 'VETERINARIAN')) {
        throw new ForbiddenException('Doctor account required');
      }
    }
    if (dto.purpose === 'FACILITY_ADMIN_LOGIN') {
      const roles = await this.authRepository.findUserRoles(otpRecord.userId);
      if (!roles.some((r) => r === 'FACILITY_ADMIN')) {
        throw new ForbiddenException('Facility Admin account required');
      }
    }

    const rawOtp = crypto.randomInt(100000, 1000000).toString();
    const verifierInput = `${dto.purpose}:${targetEmail}:${rawOtp}`;
    const otpHash = await bcrypt.hash(verifierInput, 10);
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000);

    await this.authRepository.incrementOtpResends(otpRecord.id, otpHash, expiresAt);
    await this.authRepository.createAuditLog(
      otpRecord.userId,
      'EMAIL_OTP_RESENT',
      `Email OTP (${dto.purpose}) resent count: ${otpRecord.resendCount + 1}`,
      ipAddress,
    );

    await this.brevoEmailService?.sendOtpEmail({
      toEmail: targetEmail,
      otpCode: rawOtp,
      purpose: dto.purpose,
    });

    return {
      challengeId: otpRecord.id,
      message: 'Verification code resent to your email address.',
    };
  }

  async verifyEmailOtp(
    dto: VerifyEmailOtpDto,
    ipAddress?: string,
    userAgent?: string,
  ): Promise<VerifyOtpResponseDto> {
    this.rateLimiter.checkVerifyOtpLimit(ipAddress);

    const otpRecord = await this.authRepository.findOtpByChallengeId(dto.challengeId);
    if (!otpRecord) {
      throw new BadRequestException('Invalid OTP challenge session');
    }
    if (otpRecord.isVerified) {
      throw new BadRequestException('OTP has already been verified');
    }
    if (otpRecord.attempts >= 5) {
      throw new BadRequestException('OTP challenge locked due to excessive incorrect attempts');
    }
    if (new Date() > new Date(otpRecord.expiresAt)) {
      throw new BadRequestException('OTP has expired');
    }

    const dbUser = await this.dbUserFetch(otpRecord.userId);
    if (!dbUser) {
      throw new UnauthorizedException('User account not found');
    }
    if (dbUser.status && dbUser.status !== 'ACTIVE') {
      throw new UnauthorizedException('Account is inactive or blocked');
    }

    const email = dto.email.trim().toLowerCase();
    const verifierInput = `${dto.purpose}:${email}:${dto.otpCode.trim()}`;
    const matches = await bcrypt.compare(verifierInput, otpRecord.otpHash);
    if (!matches) {
      await this.authRepository.incrementOtpAttempts(otpRecord.id);
      await this.authRepository.createAuditLog(
        otpRecord.userId,
        'EMAIL_OTP_VERIFICATION_FAILED',
        `Incorrect or mismatched email OTP (${dto.purpose})`,
        ipAddress,
      );
      throw new UnauthorizedException('Invalid OTP code');
    }

    const roles = await this.authRepository.findUserRoles(otpRecord.userId);
    if (roles.includes('ADMIN') || roles.includes('SUPER_ADMIN')) {
      throw new ForbiddenException('Administrator accounts must sign in with email and password');
    }
    if (
      dto.purpose === 'DOCTOR_LOGIN' &&
      !roles.some((r) => r === 'DOCTOR' || r === 'VETERINARIAN')
    ) {
      throw new ForbiddenException('Doctor account required');
    }
    if (
      dto.purpose === 'FACILITY_ADMIN_LOGIN' &&
      !roles.some((r) => r === 'FACILITY_ADMIN')
    ) {
      throw new ForbiddenException('Facility Admin account required');
    }

    await this.authRepository.markOtpVerified(otpRecord.id);
    const session = await this.authRepository.createSession(otpRecord.userId, ipAddress, userAgent);

    let accountVerificationStatus = dbUser.accountVerificationStatus || 'PENDING';
    if (
      dto.purpose !== 'DOCTOR_LOGIN'
      && roles.includes('PATIENT')
      && accountVerificationStatus !== 'VERIFIED'
      && this.authRepository.markAccountVerified
    ) {
      await this.authRepository.markAccountVerified(otpRecord.userId, 'OTP');
      accountVerificationStatus = 'VERIFIED';
    }

    const permissions = Array.from(
      new Set(roles.flatMap(role => this.permissionMap[role] || [])),
    );
    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';
    const accessToken = this.jwtService.sign(
      { sub: otpRecord.userId, email, phone: dbUser?.phone, sessionId: session.id, roles, permissions, isDemo: false },
      { secret: secretKey, expiresIn: (this.configService.get<string>('JWT_EXPIRATION') || '15m') as JwtStringValue },
    );
    const refreshExpirationStr = this.configService.get<string>('REFRESH_TOKEN_EXPIRATION') || '7d';
    const refreshDurationMs = parseDurationToMs(refreshExpirationStr);
    const tokenId = crypto.randomUUID();
    const rawRefreshToken = this.jwtService.sign(
      { sub: otpRecord.userId, sessionId: session.id, jti: tokenId, type: 'refresh' },
      { secret: secretKey, expiresIn: refreshExpirationStr as JwtStringValue },
    );
    const refreshHash = await bcrypt.hash(rawRefreshToken, 10);
    await this.authRepository.createRefreshToken(
      otpRecord.userId,
      refreshHash,
      new Date(Date.now() + refreshDurationMs),
      tokenId,
    );
    await this.authRepository.createAuditLog(
      otpRecord.userId,
      'USER_EMAIL_OTP_VERIFIED',
      `Verified email OTP (${dto.purpose}) for session ${session.id}`,
      ipAddress,
    );

    return {
      accessToken,
      refreshToken: rawRefreshToken,
      expiresIn: this.configService.get<string>('JWT_EXPIRATION') || '15m',
      user: {
        id: dbUser.id,
        phone: dbUser.phone ?? '',
        email,
        status: dbUser.status || 'ACTIVE',
        accountVerificationStatus,
        roles,
      },
    };
  }

  async requestOtp(dto: RequestOtpDto, ipAddress?: string, localPatientOtp = false): Promise<RequestOtpResponseDto> {
    const isDemoRequest = dto.isDemo === true;
    if (localPatientOtp && (isDemoRequest || dto.role?.toUpperCase() !== 'PATIENT')) {
      throw new ForbiddenException('Local OTP requires a fictional patient');
    }
    if (isDemoRequest && !this.isDemoModeActive()) {
      throw new ForbiddenException('Demo testing mode is not enabled on this server');
    }

    const lookupPhone = isDemoRequest ? `demo:${dto.phone.trim()}` : dto.phone.trim();

    // 1. Enforce IP and Phone sliding-window rate limits
    this.rateLimiter.checkRequestOtpLimit(ipAddress, lookupPhone);

    // 2. Resolve or provision user account
    let user: any = null;
    if (this.authRepository.findUserWithProfiles) {
      user = await this.authRepository.findUserWithProfiles(lookupPhone);
    } else {
      user = await this.authRepository.findUserByPhone(lookupPhone);
    }

    if (localPatientOtp) await this.assertFictionalPatient(lookupPhone, user);
    if (isDemoRequest && !user) {
      throw new NotFoundException('Demo account not registered. Please register a demo account first.');
    }

    if (user) {
      let existingRoles: string[] = Array.isArray(user.userRoles)
        ? user.userRoles.map((ur: any) => ur.role?.name || ur.roleId).filter(Boolean)
        : [];
      if (existingRoles.length === 0 && typeof this.authRepository.findUserRoles === 'function') {
        existingRoles = await this.authRepository.findUserRoles(user.id);
      }
      if (existingRoles.some((r) => r === 'ADMIN' || r === 'SUPER_ADMIN')) {
        await this.authRepository.createAuditLog(
          user.id,
          'ADMIN_OTP_BLOCKED',
          'Blocked OTP login attempt for administrator account',
          ipAddress,
        );
        throw new ForbiddenException('Administrator accounts must sign in with email and password');
      }
    }

    const requestedRole = dto.role?.toUpperCase();
    if (requestedRole === 'DOCTOR') {
      if (!user) {
        throw new NotFoundException(`No registered doctor found with phone number ${dto.phone}. Please contact your hospital administrator.`);
      }
      if (user.status && user.status !== 'ACTIVE') {
        throw new UnauthorizedException('Account is inactive or blocked');
      }
      const isDoctor =
        user.doctorProfile ||
        user.userRoles?.some((ur: any) => ['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET'].includes(ur.role?.name));
      if (!isDoctor) {
        throw new ForbiddenException('Account does not have an active doctor profile');
      }
      if (user.doctorProfile?.verificationStatus === 'SUSPENDED' || user.doctorProfile?.verificationStatus === 'REJECTED') {
        throw new UnauthorizedException('Doctor account is suspended or rejected');
      }
    } else {
      if (user && user.status && user.status !== 'ACTIVE') {
        throw new UnauthorizedException('Account is inactive or blocked');
      }
      if (!user) {
        user = await this.authRepository.createUser(lookupPhone);
      }
    }

    // 3. Cryptographically secure random OTP generation (with controlled test/demo OTP when explicitly enabled)
    const rawOtp = this.generateSecureOtp(localPatientOtp);
    const otpHash = await bcrypt.hash(rawOtp, 10);
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000);

    // 4. Persist challenge in database
    const otpEntity = await this.authRepository.createOtp(user.id, otpHash, expiresAt);
    await this.authRepository.createAuditLog(user.id, 'OTP_REQUESTED', `OTP requested for phone: ${lookupPhone}`, ipAddress);

    if (!localPatientOtp) {
      if (isDemoRequest) this.smsGateway?.recordInTestInbox(dto.phone, rawOtp, 'Demo OTP challenge');
      else await this.smsGateway?.sendOtpSms(dto.phone, rawOtp);
    }

    return {
      challengeId: otpEntity.id,
      message: 'OTP sent successfully to registered phone number',
    };
  }

  async resendOtp(dto: ResendOtpDto, ipAddress?: string, localPatientOtp = false): Promise<ResendOtpResponseDto> {
    // 1. Enforce 60-second cooldown between resends for the same challenge
    this.rateLimiter.checkResendOtpCooldown(dto.challengeId);

    const otpRecord = await this.authRepository.findOtpByChallengeId(dto.challengeId);
    if (!otpRecord) {
      throw new BadRequestException('Invalid OTP challenge session');
    }

    if (otpRecord.isVerified) {
      throw new BadRequestException('OTP has already been verified');
    }

    if (otpRecord.resendCount >= 3) {
      throw new BadRequestException('OTP resend limit reached. Please request a new OTP challenge');
    }

    const dbUser = await this.dbUserFetch(otpRecord.userId);
    if (localPatientOtp) await this.assertFictionalPatient(dbUser?.phone ?? '', dbUser);
    const rawOtp = this.generateSecureOtp(localPatientOtp);
    const otpHash = await bcrypt.hash(rawOtp, 10);
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000);

    await this.authRepository.incrementOtpResends(otpRecord.id, otpHash, expiresAt);
    await this.authRepository.createAuditLog(otpRecord.userId, 'OTP_RESENT', `OTP resent count: ${otpRecord.resendCount + 1}`, ipAddress);

    if (!localPatientOtp && dbUser?.phone) {
      if (dbUser.phone.startsWith('demo:')) {
        this.smsGateway?.recordInTestInbox(dbUser.phone.slice(5), rawOtp, 'Demo OTP challenge');
      } else {
        await this.smsGateway?.sendOtpSms(dbUser.phone, rawOtp);
      }
    }

    return {
      challengeId: otpRecord.id,
      message: 'OTP resent successfully',
    };
  }

  async verifyOtp(dto: VerifyOtpDto, ipAddress?: string, userAgent?: string, localPatientOtp = false): Promise<VerifyOtpResponseDto> {
    // 1. Enforce IP verification attempt frequency limit
    this.rateLimiter.checkVerifyOtpLimit(ipAddress);

    const otpRecord = await this.authRepository.findOtpByChallengeId(dto.challengeId);
    if (!otpRecord) {
      throw new BadRequestException('Invalid OTP challenge session');
    }

    if (otpRecord.isVerified) {
      throw new BadRequestException('OTP has already been verified');
    }

    if (otpRecord.attempts >= 3) {
      throw new BadRequestException('OTP challenge locked due to excessive incorrect attempts');
    }

    if (new Date() > new Date(otpRecord.expiresAt)) {
      throw new BadRequestException('OTP has expired');
    }

    // 2. Fetch user and account status verification
    const dbUser = await this.dbUserFetch(otpRecord.userId);
    if (!dbUser) {
      throw new UnauthorizedException('User account not found');
    }

    if (dbUser.status && dbUser.status !== 'ACTIVE') {
      await this.authRepository.createAuditLog(otpRecord.userId, 'OTP_VERIFICATION_FAILED', `Account status is ${dbUser.status}`, ipAddress);
      throw new UnauthorizedException('Account is inactive or blocked');
    }

    const isDemoUser = Boolean(dbUser.phone?.startsWith('demo:'));
    if (dto.isDemo === true && !isDemoUser) {
      await this.authRepository.incrementOtpAttempts(otpRecord.id);
      throw new UnauthorizedException('Challenge does not belong to a demo account');
    }

    // Cross-challenge phone binding check (if client supplied phone)
    const expectedPhone = isDemoUser ? `demo:${dto.phone}` : dto.phone;
    if (dto.phone && dbUser.phone !== expectedPhone) {
      await this.authRepository.incrementOtpAttempts(otpRecord.id);
      await this.authRepository.createAuditLog(otpRecord.userId, 'OTP_VERIFICATION_FAILED', 'Phone mismatch for challenge', ipAddress);
      throw new UnauthorizedException('Challenge does not match phone number');
    }

    if (localPatientOtp) await this.assertFictionalPatient(dbUser.phone, dbUser);

    // Every mode verifies the stored hash for this one challenge.
    const allowFixedTestOtp = localPatientOtp || Boolean(this.getDevelopmentTestOtpCode());
    if (!await bcrypt.compare(dto.otpCode, otpRecord.otpHash)
      || (!allowFixedTestOtp && dto.otpCode === LOCAL_PATIENT_OTP_CODE)) {
      await this.authRepository.incrementOtpAttempts(otpRecord.id);
      await this.authRepository.createAuditLog(otpRecord.userId, 'OTP_VERIFICATION_FAILED', 'Incorrect OTP entered', ipAddress);
      throw new UnauthorizedException('Invalid OTP code');
    }

    // Role-specific verification check if requested
    if (dto.role?.toUpperCase() === 'DOCTOR') {
      const doc = this.authRepository.findDoctorProfileByUserId
        ? await this.authRepository.findDoctorProfileByUserId(otpRecord.userId)
        : null;
      if (!doc) {
        throw new ForbiddenException('Account does not have an active doctor profile');
      }
      if (doc.verificationStatus === 'SUSPENDED' || doc.verificationStatus === 'REJECTED') {
        throw new UnauthorizedException('Doctor account is suspended or rejected');
      }
    }

    // 4. Mark challenge verified and create session
    await this.authRepository.markOtpVerified(otpRecord.id);
    const session = await this.authRepository.createSession(otpRecord.userId, ipAddress, userAgent);

    const roles = await this.authRepository.findUserRoles(otpRecord.userId);
    if (roles.includes('ADMIN') || roles.includes('SUPER_ADMIN')) {
      await this.authRepository.createAuditLog(
        otpRecord.userId,
        'ADMIN_OTP_BLOCKED',
        'Blocked OTP verification for administrator account',
        ipAddress,
      );
      throw new ForbiddenException('Administrator accounts must sign in with email and password');
    }

    // Auto-verify PATIENT account status server-side after successful OTP verification (idempotent).
    // Does NOT modify patient_profiles.status (profile completion), KYC, or doctor/vet credentials.
    let accountVerificationStatus = dbUser.accountVerificationStatus || 'PENDING';
    if (
      roles.includes('PATIENT')
      && accountVerificationStatus !== 'VERIFIED'
      && this.authRepository.markAccountVerified
    ) {
      await this.authRepository.markAccountVerified(otpRecord.userId, 'OTP');
      accountVerificationStatus = 'VERIFIED';
      await this.authRepository.createAuditLog(
        otpRecord.userId,
        'PATIENT_ACCOUNT_VERIFIED_OTP',
        'Patient account automatically verified upon successful OTP verification',
        ipAddress,
      );
    }

    const permissions = Array.from(
      new Set(roles.flatMap(role => this.permissionMap[role] || [])),
    );

    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';

    const accessTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: (this.configService.get<string>('JWT_EXPIRATION') || '15m') as JwtStringValue,
    };

    const refreshExpirationStr = this.configService.get<string>('REFRESH_TOKEN_EXPIRATION') || '7d';
    const refreshDurationMs = parseDurationToMs(refreshExpirationStr);

    const refreshTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: refreshExpirationStr as JwtStringValue,
    };

    const accessToken = this.jwtService.sign(
      { sub: otpRecord.userId, phone: dbUser?.phone, sessionId: session.id, roles, permissions, isDemo: isDemoUser },
      accessTokenOptions,
    );

    // 5. Generate unique token identifier (jti) for O(1) indexed lookup on rotation
    const tokenId = crypto.randomUUID();
    const rawRefreshToken = this.jwtService.sign(
      { sub: otpRecord.userId, sessionId: session.id, jti: tokenId, type: 'refresh' },
      refreshTokenOptions,
    );

    const refreshHash = await bcrypt.hash(rawRefreshToken, 10);
    const refreshExpiresAt = new Date(Date.now() + refreshDurationMs);

    await this.authRepository.createRefreshToken(otpRecord.userId, refreshHash, refreshExpiresAt, tokenId);
    await this.authRepository.createAuditLog(otpRecord.userId, 'USER_LOGIN', `Logged in successfully from session ${session.id}`, ipAddress);

    // Resolve optional doctorProfile for enriched response
    let doctorProfileData: any = undefined;
    if (this.authRepository.findDoctorProfileByUserId) {
      const doc = await this.authRepository.findDoctorProfileByUserId(otpRecord.userId);
      if (doc) {
        doctorProfileData = {
          id: doc.id,
          userId: doc.userId,
          fullName: doc.fullName,
          primarySpecialization: doc.primarySpecialization,
          clinicalPracticeType: doc.clinicalPracticeType || 'HUMAN_HEALTHCARE',
          registrationNumber: doc.registrationNumber,
          licenseNumber: doc.licenseNumber,
          verificationStatus: doc.verificationStatus,
          providerIdentifier: doc.providerIdentifier,
        };
      }
    }

    return {
      accessToken,
      refreshToken: rawRefreshToken,
      expiresIn: String(accessTokenOptions.expiresIn),
      user: {
        id: dbUser.id,
        phone: dbUser.phone,
        email: dbUser.email,
        status: dbUser.status,
        accountVerificationStatus,
        roles,
        permissions,
      },
      roles,
      doctorProfile: doctorProfileData,
    };
  }

  async adminLogin(dto: AdminLoginDto, ipAddress?: string, userAgent?: string): Promise<AdminLoginResponseDto> {
    // 1. Enforce rate limiting to prevent brute-forcing
    if (this.rateLimiter && typeof this.rateLimiter.checkVerifyOtpLimit === 'function') {
      this.rateLimiter.checkVerifyOtpLimit(ipAddress);
    }

    // 2. Normalize email consistently (trim whitespace and case-insensitive)
    const normalizedEmail = dto.email ? dto.email.trim().toLowerCase() : '';
    if (!normalizedEmail) {
      throw new UnauthorizedException('Invalid email or password');
    }

    // 3. Lookup account using existing repository conventions
    const user = await this.authRepository.findUserByEmail(normalizedEmail);
    if (!user) {
      throw new UnauthorizedException('Invalid email or password');
    }

    // 4. Verify password hash exists on account
    if (!user.passwordHash) {
      throw new UnauthorizedException('Invalid email or password');
    }

    // 5. Verify password using bcrypt
    const isPasswordValid = await bcrypt.compare(dto.password, user.passwordHash);
    if (!isPasswordValid) {
      await this.authRepository.createAuditLog(user.id, 'ADMIN_LOGIN_FAILED', 'Invalid password attempt', ipAddress);
      throw new UnauthorizedException('Invalid email or password');
    }

    // 6. Reject inactive, suspended, or blocked accounts
    if (user.status !== 'ACTIVE') {
      await this.authRepository.createAuditLog(user.id, 'ADMIN_LOGIN_FAILED', `Account status is ${user.status}`, ipAddress);
      throw new UnauthorizedException('Account is inactive or blocked');
    }

    // 7. Verify administrator roles (ADMIN or SUPER_ADMIN only)
    const roles = await this.authRepository.findUserRoles(user.id);
    const hasAdminRole = roles.includes('ADMIN') || roles.includes('SUPER_ADMIN');
    if (!hasAdminRole) {
      await this.authRepository.createAuditLog(user.id, 'ADMIN_LOGIN_FAILED', 'Non-admin user attempted admin login', ipAddress);
      throw new ForbiddenException('Access denied. Administrator privileges required.');
    }

    // 8. Create session
    const session = await this.authRepository.createSession(user.id, ipAddress, userAgent);

    // 9. Compute permissions from permissionMap
    const permissions = Array.from(
      new Set(roles.flatMap((role) => this.permissionMap[role] || [])),
    );

    // 10. Issue access and refresh JWTs using existing token infrastructure
    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';

    const accessTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: (this.configService.get<string>('JWT_EXPIRATION') || '15m') as JwtStringValue,
    };

    const refreshExpirationStr = this.configService.get<string>('REFRESH_TOKEN_EXPIRATION') || '7d';
    const refreshDurationMs = parseDurationToMs(refreshExpirationStr);

    const refreshTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: refreshExpirationStr as JwtStringValue,
    };

    const accessToken = this.jwtService.sign(
      { sub: user.id, email: user.email, phone: user.phone, sessionId: session.id, roles, permissions },
      accessTokenOptions,
    );

    const tokenId = crypto.randomUUID();
    const rawRefreshToken = this.jwtService.sign(
      { sub: user.id, sessionId: session.id, jti: tokenId, type: 'refresh' },
      refreshTokenOptions,
    );

    const refreshHash = await bcrypt.hash(rawRefreshToken, 10);
    const refreshExpiresAt = new Date(Date.now() + refreshDurationMs);

    await this.authRepository.createRefreshToken(user.id, refreshHash, refreshExpiresAt, tokenId);
    await this.authRepository.createAuditLog(user.id, 'ADMIN_LOGIN', `Admin logged in successfully from session ${session.id}`, ipAddress);

    return {
      accessToken,
      refreshToken: rawRefreshToken,
      expiresIn: String(accessTokenOptions.expiresIn),
      user: {
        id: user.id,
        email: user.email || normalizedEmail,
        phone: user.phone,
        status: user.status,
        roles,
        permissions,
      },
    };
  }

  async passwordLogin(
    dto: PasswordLoginDto,
    ipAddress?: string,
    userAgent?: string,
  ): Promise<PasswordLoginResponseEnvelopeDto> {
    // 1. Enforce rate limiting to prevent brute-forcing
    if (this.rateLimiter && typeof this.rateLimiter.checkVerifyOtpLimit === 'function') {
      this.rateLimiter.checkVerifyOtpLimit(ipAddress);
    }

    // 2. Validate identifier and password
    const rawIdentifier = dto.identifier || (dto as any).email || (dto as any).username || (dto as any).phone;
    const identifier = typeof rawIdentifier === 'string' ? rawIdentifier.trim() : '';
    if (!identifier || !dto.password) {
      throw new BadRequestException('Identifier and password are required');
    }

    // 3. Lookup account using repository findUserByIdentifier
    let user: any = null;
    if (typeof this.authRepository.findUserByIdentifier === 'function') {
      user = await this.authRepository.findUserByIdentifier(identifier);
    } else if (identifier.includes('@')) {
      user = await this.authRepository.findUserByEmail(identifier.toLowerCase());
    } else {
      user = await this.authRepository.findUserByPhone(identifier);
    }

    if (!user) {
      throw new UnauthorizedException('Invalid identifier or password');
    }

    // 4. Verify password hash exists on account
    if (!user.passwordHash) {
      throw new UnauthorizedException('Invalid identifier or password');
    }

    // 5. Verify password using bcrypt
    const isPasswordValid = await bcrypt.compare(dto.password, user.passwordHash);
    if (!isPasswordValid) {
      await this.authRepository.createAuditLog(
        user.id,
        'ADMIN_PASSWORD_LOGIN_FAILED',
        'Invalid password attempt',
        ipAddress,
      );
      throw new UnauthorizedException('Invalid identifier or password');
    }

    // 6. Reject inactive, suspended, or blocked accounts
    if (user.status !== 'ACTIVE') {
      await this.authRepository.createAuditLog(
        user.id,
        'ADMIN_PASSWORD_LOGIN_FAILED',
        `Account status is ${user.status}`,
        ipAddress,
      );
      throw new UnauthorizedException('Account is inactive or blocked');
    }

    // 7. Determine assigned roles
    let userRoles: string[] = [];
    if (Array.isArray(user.userRoles) && user.userRoles.length > 0) {
      userRoles = user.userRoles.map((ur: any) => ur.role?.name || ur.roleId).filter(Boolean);
    }
    if (userRoles.length === 0) {
      userRoles = await this.authRepository.findUserRoles(user.id);
    }

    // 8. Verify role privileges (ADMIN, SUPER_ADMIN, DOCTOR, VETERINARIAN, DOCTOR_VET, FACILITY_ADMIN, STAFF)
    const hasAdminRole = userRoles.includes('ADMIN') || userRoles.includes('SUPER_ADMIN');
    const hasDoctorRole = userRoles.some((r) => ['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET'].includes(r));
    const hasStaffRole = userRoles.some((r) => ['FACILITY_ADMIN', 'STAFF'].includes(r));

    if (!hasAdminRole && !hasDoctorRole && !hasStaffRole) {
      await this.authRepository.createAuditLog(
        user.id,
        'ADMIN_PASSWORD_LOGIN_FAILED',
        'Non-privileged user attempted password login',
        ipAddress,
      );
      throw new ForbiddenException('Access denied. Administrator privileges required.');
    }

    // 9. Determine primary role and role details
    let primaryRoleObj: { id: string; name: string };
    const superAdminUr = user.userRoles?.find((ur: any) => ur.role?.name === 'SUPER_ADMIN');
    const adminUr = user.userRoles?.find((ur: any) => ur.role?.name === 'ADMIN');
    const doctorUr = user.userRoles?.find((ur: any) => ['DOCTOR', 'VETERINARIAN', 'DOCTOR_VET'].includes(ur.role?.name));
    const primaryUr = superAdminUr || adminUr || doctorUr || (user.userRoles && user.userRoles[0]);

    if (primaryUr && primaryUr.role) {
      primaryRoleObj = {
        id: primaryUr.role.id,
        name: primaryUr.role.name,
      };
    } else {
      const roleName = userRoles.includes('SUPER_ADMIN')
        ? 'SUPER_ADMIN'
        : userRoles.includes('ADMIN')
        ? 'ADMIN'
        : userRoles.includes('VETERINARIAN')
        ? 'VETERINARIAN'
        : userRoles.includes('DOCTOR')
        ? 'DOCTOR'
        : (userRoles[0] || 'DOCTOR');
      primaryRoleObj = {
        id: primaryUr?.roleId || (roleName === 'SUPER_ADMIN' ? 'e48f72dc-1839-4e4d-8cf4-14b89ee06bbd' : '965e3a09-ad4c-42bd-8fb1-125910d7a8f4'),
        name: roleName,
      };
    }

    // 10. Create session
    const session = await this.authRepository.createSession(user.id, ipAddress, userAgent);

    // 11. Compute permissions
    const permissions = Array.from(
      new Set(userRoles.flatMap((role) => this.permissionMap[role] || [])),
    );

    // 12. Issue access and refresh JWTs
    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';

    const jwtExpirationStr = this.configService.get<string>('JWT_EXPIRATION') || '15m';
    const jwtDurationMs = parseDurationToMs(jwtExpirationStr);
    const expiresInSec = Math.floor(jwtDurationMs / 1000);

    const accessTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: jwtExpirationStr as JwtStringValue,
    };

    const refreshExpirationStr = this.configService.get<string>('REFRESH_TOKEN_EXPIRATION') || '7d';
    const refreshDurationMs = parseDurationToMs(refreshExpirationStr);

    const refreshTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: refreshExpirationStr as JwtStringValue,
    };

    const accessToken = this.jwtService.sign(
      {
        sub: user.id,
        email: user.email,
        phone: user.phone,
        sessionId: session.id,
        roles: userRoles,
        permissions,
      },
      accessTokenOptions,
    );

    const tokenId = crypto.randomUUID();
    const rawRefreshToken = this.jwtService.sign(
      {
        sub: user.id,
        sessionId: session.id,
        jti: tokenId,
        type: 'refresh',
      },
      refreshTokenOptions,
    );

    const refreshHash = await bcrypt.hash(rawRefreshToken, 10);
    const refreshExpiresAt = new Date(Date.now() + refreshDurationMs);

    await this.authRepository.createRefreshToken(user.id, refreshHash, refreshExpiresAt, tokenId);
    const auditAction = hasAdminRole
      ? 'ADMIN_PASSWORD_LOGIN'
      : hasDoctorRole
      ? 'DOCTOR_PASSWORD_LOGIN'
      : 'STAFF_PASSWORD_LOGIN';
    const auditDetails = hasAdminRole
      ? `Admin logged in successfully via password from session ${session.id}`
      : hasDoctorRole
      ? `Doctor logged in successfully via password from session ${session.id}`
      : `Staff member logged in successfully via password from session ${session.id}`;

    await this.authRepository.createAuditLog(
      user.id,
      auditAction,
      auditDetails,
      ipAddress,
    );

    return {
      success: true,
      statusCode: 200,
      message: 'Login successful',
      data: {
        access_token: accessToken,
        refresh_token: rawRefreshToken,
        token_type: 'Bearer',
        expires_in: expiresInSec,
        accessToken,
        refreshToken: rawRefreshToken,
        user: {
          id: user.id,
          user_type: hasAdminRole ? 'admin' : (hasDoctorRole ? 'doctor' : 'staff'),
          role: primaryRoleObj,
          email: user.email || undefined,
          phone: user.phone || undefined,
          avatarUrl: user.avatarUrl || undefined,
          status: user.status,
          roles: userRoles,
          clinicalPracticeType: user.doctorProfile?.clinicalPracticeType || (userRoles.includes('VETERINARIAN') ? 'VETERINARY_MEDICINE' : (hasDoctorRole ? 'HUMAN_HEALTHCARE' : undefined)),
          doctorProfile: user.doctorProfile ? {
            ...user.doctorProfile,
            clinicalPracticeType: user.doctorProfile.clinicalPracticeType || 'HUMAN_HEALTHCARE',
          } : undefined,
          permissions,
        },
      },
    };
  }

  async refreshToken(dto: RefreshTokenDto, ipAddress?: string): Promise<RefreshTokenResponseDto> {
    // 1. Enforce IP sliding-window rate limit for token refresh
    this.rateLimiter.checkRefreshTokenLimit(ipAddress);

    let decoded: any;
    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';

    try {
      decoded = this.jwtService.verify(dto.refreshToken, { secret: secretKey });
    } catch {
      throw new UnauthorizedException('Invalid or expired refresh token');
    }

    if (!decoded || decoded.type !== 'refresh' || !decoded.sub) {
      throw new UnauthorizedException('Invalid or malformed refresh token');
    }

    const userId = decoded.sub;
    const sessionId = decoded.sessionId;
    const tokenId = decoded.jti;

    // Check user session status if sessionId present (SEC-03)
    if (sessionId) {
      const session = await this.authRepository.findSessionById(sessionId);
      if (!session || !session.isActive || session.userId !== userId) {
        throw new UnauthorizedException('Session is inactive or revoked');
      }
    }

    // Check recent legitimate rotation cache (concurrency window)
    this.cleanRecentRotations();
    if (tokenId && this.recentRotations.has(tokenId)) {
      return this.recentRotations.get(tokenId)!.result;
    }

    // 1. Locate token record: use jti primary key lookup if present, or fallback to candidate comparison
    let tokenRecord: any = null;
    if (tokenId) {
      tokenRecord = await this.authRepository.findRefreshTokenById(tokenId);
    } else {
      // Backward-compatible fallback for legacy tokens issued without jti
      const candidates = await this.authRepository.findRecentTokensByUser(userId, 10);
      for (const candidate of candidates) {
        if (await bcrypt.compare(dto.refreshToken, candidate.tokenHash)) {
          tokenRecord = candidate;
          break;
        }
      }
    }

    if (!tokenRecord) {
      throw new UnauthorizedException('Invalid refresh token');
    }

    // 2. User ownership check BEFORE replay attribution (SEC-05)
    if (tokenRecord.userId !== userId) {
      throw new UnauthorizedException('Invalid token ownership');
    }

    // 3. Replay detection: If token was previously revoked
    if (tokenRecord.isRevoked) {
      // Check if it was rotated in our concurrency cache
      if (tokenId && this.recentRotations.has(tokenId)) {
        return this.recentRotations.get(tokenId)!.result;
      }
      await this.authRepository.revokeAllUserTokens(userId);
      await this.authRepository.invalidateAllSessions(userId);
      await this.authRepository.createAuditLog(userId, 'REFRESH_TOKEN_REPLAY_ATTACK', 'Token replay attack detected', ipAddress);
      throw new UnauthorizedException('Invalid or reuse of refresh token');
    }

    // 4. Expiration check against stored expiration
    if (new Date() > new Date(tokenRecord.expiresAt)) {
      throw new UnauthorizedException('Refresh token has expired');
    }

    // 5. Cryptographic hash verification against stored bcrypt hash
    const isMatch = await bcrypt.compare(dto.refreshToken, tokenRecord.tokenHash);
    if (!isMatch) {
      throw new UnauthorizedException('Invalid refresh token');
    }

    // 6. Concurrency-safe atomic token rotation (SEC-02)
    const revoked = await this.authRepository.revokeRefreshTokenIfActive(tokenRecord.id);
    if (!revoked) {
      // Another concurrent request revoked this token just now
      if (tokenId && this.recentRotations.has(tokenId)) {
        return this.recentRotations.get(tokenId)!.result;
      }
      throw new UnauthorizedException('Refresh token is no longer active');
    }

    const roles = await this.authRepository.findUserRoles(userId);
    const permissions = Array.from(
      new Set(roles.flatMap(role => this.permissionMap[role] || [])),
    );

    const accessTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: (this.configService.get<string>('JWT_EXPIRATION') || '15m') as JwtStringValue,
    };

    const refreshExpirationStr = this.configService.get<string>('REFRESH_TOKEN_EXPIRATION') || '7d';
    const refreshDurationMs = parseDurationToMs(refreshExpirationStr);

    const refreshTokenOptions: JwtSignOptions = {
      secret: secretKey,
      expiresIn: refreshExpirationStr as JwtStringValue,
    };

    const newAccessToken = this.jwtService.sign(
      { sub: userId, sessionId, roles, permissions },
      accessTokenOptions,
    );

    const newTokenId = crypto.randomUUID();
    const newRefreshToken = this.jwtService.sign(
      { sub: userId, sessionId, jti: newTokenId, type: 'refresh' },
      refreshTokenOptions,
    );

    const refreshHash = await bcrypt.hash(newRefreshToken, 10);
    const refreshExpiresAt = new Date(Date.now() + refreshDurationMs);

    await this.authRepository.createRefreshToken(userId, refreshHash, refreshExpiresAt, newTokenId);
    await this.authRepository.createAuditLog(userId, 'TOKEN_REFRESH', 'Tokens rotated successfully', ipAddress);

    const result: RefreshTokenResponseDto = {
      accessToken: newAccessToken,
      refreshToken: newRefreshToken,
    };

    if (tokenId) {
      this.recentRotations.set(tokenId, {
        rotatedAt: Date.now(),
        result,
      });
    }

    return result;
  }

  async logout(dto: LogoutDto, ipAddress?: string): Promise<LogoutResponseDto> {
    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';
    let decoded: any;
    try {
      decoded = this.jwtService.verify(dto.refreshToken, {
        secret: secretKey,
        ignoreExpiration: true,
      });
    } catch {
      throw new UnauthorizedException('Invalid refresh token signature or format');
    }

    if (!decoded || decoded.type !== 'refresh' || !decoded.sub) {
      throw new UnauthorizedException('Invalid refresh token claims');
    }

    if (decoded.jti) {
      await this.authRepository.revokeRefreshToken(decoded.jti);
    } else {
      await this.authRepository.revokeAllUserTokens(decoded.sub);
    }
    if (decoded.sessionId) {
      await this.authRepository.invalidateSession(decoded.sessionId, decoded.sub);
    }
    await this.authRepository.createAuditLog(decoded.sub, 'USER_LOGOUT', 'Logged out session successfully', ipAddress);

    return {
      success: true,
      message: 'Logged out successfully',
    };
  }

  async logoutAll(dto: LogoutAllDto, ipAddress?: string): Promise<LogoutAllResponseDto> {
    const secretKey = this.configService.get<string>('JWT_SECRET') || 'hvapi_default_secret_key';
    let decoded: any;
    try {
      decoded = this.jwtService.verify(dto.refreshToken, {
        secret: secretKey,
        ignoreExpiration: true,
      });
    } catch {
      throw new UnauthorizedException('Invalid refresh token signature or format');
    }

    if (!decoded || decoded.type !== 'refresh' || !decoded.sub) {
      throw new UnauthorizedException('Invalid refresh token claims');
    }

    await this.authRepository.revokeAllUserTokens(decoded.sub);
    await this.authRepository.invalidateAllSessions(decoded.sub);
    await this.authRepository.createAuditLog(decoded.sub, 'USER_LOGOUT_ALL', 'Logged out all sessions and tokens', ipAddress);

    return {
      success: true,
      message: 'Logged out all devices successfully',
    };
  }

  async getActiveSessions(userId: string, ipAddress?: string): Promise<SessionResponseDto[]> {
    const sessions = await this.authRepository.findActiveSessions(userId);
    await this.authRepository.createAuditLog(userId, 'SESSIONS_VIEW', 'Active sessions view retrieved', ipAddress);
    return sessions.map(s => ({
      id: s.id,
      ipAddress: s.ipAddress,
      userAgent: s.userAgent,
      createdAt: s.createdAt,
    }));
  }

  async revokeSession(sessionId: string, userId: string, ipAddress?: string): Promise<void> {
    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(sessionId || '');
    if (!isUuid) {
      throw new BadRequestException('Invalid session ID format. Must be a valid UUID');
    }

    const session = await this.authRepository.findSessionById(sessionId);
    if (!session) {
      throw new NotFoundException(`Session ${sessionId} not found`);
    }
    if (session.userId !== userId) {
      throw new ForbiddenException('Cannot revoke another user\'s session');
    }

    await this.authRepository.invalidateSession(session.id, userId);
    await this.authRepository.createAuditLog(userId, 'SESSION_REVOKED', `Session ${session.id} manually terminated`, ipAddress);
  }

  async revokeOtherSessions(userId: string, currentSessionId: string, ipAddress?: string): Promise<void> {
    await this.authRepository.invalidateOtherSessions(userId, currentSessionId);
    await this.authRepository.createAuditLog(userId, 'OTHER_SESSIONS_REVOKED', 'All other active sessions terminated', ipAddress);
  }

  async getMe(userId: string, ipAddress?: string): Promise<UserMeResponseDto> {
    const roles = await this.authRepository.findUserRoles(userId);
    const permissions = Array.from(
      new Set(roles.flatMap(role => this.permissionMap[role] || [])),
    );

    const dbUser = await this.dbUserFetch(userId);
    await this.authRepository.createAuditLog(userId, 'ME_PROFILE_VIEW', 'Retrieved current user profile details', ipAddress);

    return {
      id: userId,
      email: dbUser?.email || undefined,
      phone: dbUser?.phone || '',
      avatarUrl: dbUser?.avatarUrl || undefined,
      status: dbUser?.status || 'ACTIVE',
      roles,
      permissions,
    };
  }

  private detectImageExtension(buffer?: Buffer): 'jpg' | 'png' | 'webp' {
    if (!buffer || buffer.length < 12) {
      throw new BadRequestException('Invalid or empty image file');
    }
    // JPEG: FF D8 FF
    if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
      return 'jpg';
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (
      buffer[0] === 0x89 &&
      buffer[1] === 0x50 &&
      buffer[2] === 0x4e &&
      buffer[3] === 0x47 &&
      buffer[4] === 0x0d &&
      buffer[5] === 0x0a &&
      buffer[6] === 0x1a &&
      buffer[7] === 0x0a
    ) {
      return 'png';
    }
    // WebP: RIFF....WEBP
    if (
      buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
      buffer.subarray(8, 12).toString('ascii') === 'WEBP'
    ) {
      return 'webp';
    }
    throw new BadRequestException('Unsupported image format. Only JPEG, PNG, and WebP images are allowed.');
  }

  async uploadMyPhoto(
    userId: string,
    file?: { buffer?: Buffer; size?: number; originalname?: string; mimetype?: string },
    ipAddress?: string,
  ): Promise<{ avatarUrl: string; message: string }> {
    if (!file || !file.buffer) {
      throw new BadRequestException('Image file is required');
    }
    if ((file.size ?? file.buffer.length) > 5 * 1024 * 1024) {
      throw new BadRequestException('Profile photo size exceeds maximum limit of 5MB');
    }

    const dbUser = await this.dbUserFetch(userId);
    if (!dbUser) {
      throw new NotFoundException('Authenticated user not found');
    }

    const detectedExt = this.detectImageExtension(file.buffer);
    const safeUserId = String(userId).replace(/[^a-zA-Z0-9_-]/g, '');
    const safeFilename = `admin-${safeUserId}-${Date.now()}-${crypto.randomBytes(4).toString('hex')}.${detectedExt}`;
    const uploadDir = path.join(process.cwd(), 'data', 'uploads', 'photos');
    if (!fs.existsSync(uploadDir)) {
      fs.mkdirSync(uploadDir, { recursive: true });
    }

    const targetPath = path.join(uploadDir, safeFilename);
    fs.writeFileSync(targetPath, file.buffer);

    const avatarKey = `uploads/photos/${safeFilename}`;
    const avatarUrl = `/api/v1/auth/photo/file/${safeFilename}`;
    const oldAvatarKey = dbUser.avatarKey;

    try {
      const repo = this.authRepository as any;
      if (typeof repo.updateUserAvatar === 'function') {
        await repo.updateUserAvatar(userId, avatarUrl, avatarKey);
      } else if (repo.db?.user?.update) {
        await repo.db.user.update({
          where: { id: userId },
          data: { avatarUrl, avatarKey },
        });
      } else {
        throw new Error('User avatar persistence is unavailable');
      }
    } catch (dbErr) {
      if (fs.existsSync(targetPath)) {
        try {
          fs.unlinkSync(targetPath);
        } catch {}
      }
      throw dbErr;
    }

    if (
      oldAvatarKey &&
      typeof oldAvatarKey === 'string' &&
      oldAvatarKey.startsWith('uploads/photos/') &&
      oldAvatarKey !== avatarKey
    ) {
      const oldFilename = path.basename(oldAvatarKey);
      if (/^admin-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(oldFilename)) {
        const oldPath = path.join(uploadDir, oldFilename);
        if (fs.existsSync(oldPath)) {
          try {
            fs.unlinkSync(oldPath);
          } catch {}
        }
      }
    }

    await this.authRepository.createAuditLog(
      userId,
      'USER_PHOTO_UPLOADED',
      `Updated profile photo (${safeFilename})`,
      ipAddress,
    );

    return { avatarUrl, message: 'Profile photo updated successfully' };
  }

  async serveUserPhotoFile(filename: string, res: any): Promise<void> {
    if (!filename || !/^admin-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$/i.test(filename)) {
      throw new BadRequestException('Invalid filename format or disallowed extension');
    }

    const photosDir = path.resolve(process.cwd(), 'data', 'uploads', 'photos');
    const filePath = path.resolve(photosDir, filename);
    if (!filePath.startsWith(photosDir + path.sep)) {
      throw new BadRequestException('Invalid file path');
    }

    if (!fs.existsSync(filePath)) {
      throw new NotFoundException('Profile photo not found');
    }

    const ext = path.extname(filename).toLowerCase();
    const mimeTypes: Record<string, string> = {
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.webp': 'image/webp',
    };
    const contentType = mimeTypes[ext] || 'application/octet-stream';

    res.setHeader('Content-Type', contentType);
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
    fs.createReadStream(filePath).pipe(res);
  }

  async updateMe(userId: string, dto: UpdateMeDto, ipAddress?: string): Promise<UserMeResponseDto> {
    const prisma = (this.authRepository as any).db;
    if (dto.email) {
      const existingEmail = await prisma.user.findFirst({
        where: { email: dto.email, id: { not: userId } },
      });
      if (existingEmail) {
        throw new ConflictException(`Email ${dto.email} is already in use`);
      }
    }
    if (dto.phone) {
      const existingPhone = await prisma.user.findFirst({
        where: { phone: dto.phone, id: { not: userId } },
      });
      if (existingPhone) {
        throw new ConflictException(`Phone ${dto.phone} is already in use`);
      }
    }

    await prisma.user.update({
      where: { id: userId },
      data: {
        email: dto.email !== undefined ? dto.email : undefined,
        phone: dto.phone !== undefined ? dto.phone : undefined,
      },
    });

    await this.authRepository.createAuditLog(userId, 'ME_PROFILE_UPDATE', 'Updated user profile details', ipAddress);
    return this.getMe(userId, ipAddress);
  }

  async changePassword(
    userId: string,
    dto: ChangePasswordDto,
    currentSessionId?: string,
    ipAddress?: string,
  ): Promise<{ message: string }> {
    const prisma = (this.authRepository as any).db;
    const user = await prisma.user.findUnique({ where: { id: userId } });
    if (!user) throw new NotFoundException('User not found');

    if (!user.passwordHash) {
      throw new BadRequestException('User does not have a password configured');
    }

    const isMatch = await bcrypt.compare(dto.currentPassword, user.passwordHash);
    if (!isMatch) {
      throw new UnauthorizedException('Current password does not match');
    }

    const newHash = await bcrypt.hash(dto.newPassword, 10);
    await prisma.user.update({
      where: { id: userId },
      data: { passwordHash: newHash },
    });

    if (currentSessionId) {
      await this.authRepository.invalidateOtherSessions(userId, currentSessionId);
    } else {
      await prisma.userSession.deleteMany({ where: { userId } });
      await prisma.refreshToken.deleteMany({ where: { userId } });
    }

    await this.authRepository.createAuditLog(userId, 'PASSWORD_CHANGED', 'User changed password', ipAddress);
    return { message: 'Password changed successfully' };
  }

  private async dbUserFetch(userId: string) {
    if (this.authRepository.findUserById) {
      return await this.authRepository.findUserById(userId);
    }
    const prisma = (this.authRepository as any).db;
    return await prisma?.user?.findUnique({ where: { id: userId } });
  }

  getRolesPermissionsMapping() {
    return {
      roles: Object.keys(this.permissionMap),
      permissions: Array.from(new Set(Object.values(this.permissionMap).flat())),
    };
  }
}
