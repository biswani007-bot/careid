import { Body, Controller, HttpCode, HttpStatus, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '@modules/auth/infrastructure/guards/roles.guard';
import { Roles } from '@modules/auth/infrastructure/decorators/roles.decorator';
import {
  CreateAppointmentWalletPassDto,
  CreateGoogleWalletSaveLinkDto,
  GoogleWalletSaveLinkResponse,
} from './google-wallet.dto';
import { GoogleWalletService } from './google-wallet.service';

@ApiTags('Google Wallet')
@ApiBearerAuth()
@UseGuards(AuthGuard('jwt'), RolesGuard)
@Controller('wallet/google')
export class GoogleWalletController {
  constructor(private readonly googleWalletService: GoogleWalletService) {}

  @Post('save-link')
  @Roles('PATIENT')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Generate a signed Save to Google Wallet URL for Digital Health ID (TEST)' })
  async createSaveLink(
    @Req() req: any,
    @Body() dto: CreateGoogleWalletSaveLinkDto,
  ): Promise<GoogleWalletSaveLinkResponse> {
    const userId = req.user?.userId || req.user?.id || req.user?.sub;
    return this.googleWalletService.createSaveLink(userId, dto);
  }

  @Post('appointment-pass/save-link')
  @Roles('PATIENT')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Generate a signed Save to Google Wallet URL for an appointment kiosk pass' })
  async createAppointmentPassSaveLink(
    @Req() req: any,
    @Body() dto: CreateAppointmentWalletPassDto,
  ): Promise<GoogleWalletSaveLinkResponse> {
    const userId = req.user?.userId || req.user?.id || req.user?.sub;
    return this.googleWalletService.createAppointmentPassSaveLink(userId, dto);
  }
}
